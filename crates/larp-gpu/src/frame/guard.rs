//! Per-thread sleep overshoot history. Begin conservatively and only shorten
//! the final busy wait after 64 actual sleeps. Keep the existing upper bound.
use std::cell::Cell;
use std::sync::OnceLock;
use std::time::Duration;

#[derive(Clone, Copy)]
struct History {
    tail: u64,
    peak: u64,
    count: u8,
}

impl History {
    const fn new() -> Self {
        Self { tail: 1500, peak: 0, count: 0 }
    }

    fn observe(&mut self, overshoot: u64) {
        self.peak = self.peak.max(overshoot);
        self.count += 1;
        if overshoot >= self.tail.saturating_sub(100) {
            self.tail = 1500;
        }
        if self.count == 64 {
            self.tail = self.peak.saturating_add(250).clamp(450, 1500).max(self.tail - 150);
            self.count = 0;
            self.peak = 0;
        }
    }
}

thread_local! {
    static HISTORY: Cell<History> = const { Cell::new(History::new()) };
}

pub(super) fn enabled() -> bool {
    static ACTIVE: OnceLock<bool> = OnceLock::new();
    *ACTIVE.get_or_init(|| std::env::var("PICATURA_PROFILE").is_ok_and(|v| v == "qhd60" || v == "ultra30"))
}

pub(super) fn margin() -> Duration {
    Duration::from_micros(HISTORY.with(|h| h.get().tail))
}

pub(super) fn update(overshoot: Duration) {
    HISTORY.with(|h| {
        let mut v = h.get();
        v.observe(overshoot.as_micros().min(100_000) as u64);
        h.set(v);
    });
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn gradually_shortens_and_immediately_backs_off() {
        let mut h = History::new();
        for _ in 0..63 { h.observe(50); }
        assert_eq!(h.tail, 1500);
        h.observe(50);
        assert_eq!(h.tail, 1350);
        for _ in 0..640 { h.observe(50); }
        assert_eq!(h.tail, 450);
        h.observe(700);
        assert_eq!(h.tail, 1500);
        for _ in 0..2000 { h.observe(1800); }
        assert_eq!(h.tail, 1500);
    }
}
