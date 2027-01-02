//! Successful DXGI Present intervals. These do not measure scanout or input latency.
//! Fixed storage and try_lock keep the reporting thread off the present critical path.
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Instant;

// Pack valid readings and additional frames in one atomic window.
static DLSS: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);
pub(crate) fn report_dlss(shown: u32) {
    if shown > 0 && ENABLED.load(Ordering::Relaxed) {
        DLSS.fetch_add((1u64 << 32) + u64::from(shown - 1), Ordering::Relaxed);
    }
}
pub fn take_dlss() -> (u32, u32) {
    let v = DLSS.swap(0, Ordering::Relaxed);
    ((v >> 32) as u32, v as u32)
}
#[test]
fn dlss_counts_only_observed_frames() {
    enable();
    report_dlss(0);
    report_dlss(1);
    report_dlss(2);
    assert_eq!(take_dlss(), (2,1));
    assert_eq!(take_dlss(), (0,0));
}
static ENABLED: AtomicBool = AtomicBool::new(false);
static MISSED: AtomicBool = AtomicBool::new(false);
static WINDOW: Mutex<Window> = Mutex::new(Window::new());

struct Window {
    last: Option<Instant>,
    us: [u32; 256],
    count: usize,
}

impl Window {
    const fn new() -> Self {
        Self { last: None, us: [0; 256], count: 0 }
    }

    fn record(&mut self, now: Instant) {
        if let Some(last) = self.last.replace(now) {
            if self.count < self.us.len() {
                let elapsed = now.saturating_duration_since(last).as_micros();
                self.us[self.count] = elapsed.min(u128::from(u32::MAX)) as u32;
            }
            self.count = self.count.saturating_add(1);
        }
    }
}

pub fn enable() {
    ENABLED.store(true, Ordering::Release);
}

pub(crate) fn presented() {
    if !ENABLED.load(Ordering::Acquire) { return; }
    if let Ok(mut w) = WINDOW.try_lock() {
        w.record(Instant::now());
    } else {
        MISSED.store(true, Ordering::Relaxed);
    }
}

/// A missed or overflowing sample is never used for feedback.
pub fn sample() -> Option<Vec<u32>> {
    let (values, n) = {
        let mut w = WINDOW.lock().ok()?;
        let n = std::mem::take(&mut w.count);
        (w.us, n)
    };
    if MISSED.swap(false, Ordering::Relaxed) || n == 0 || n > values.len() {
        return None;
    }
    Some(values[..n].to_vec())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn interval_spans_windows() {
        let t = Instant::now();
        let mut w = Window::new();
        w.record(t);
        w.record(t + std::time::Duration::from_micros(16667));
        assert_eq!(w.us[0], 16667);
        w.count = 0;
        w.record(t + std::time::Duration::from_micros(40000));
        assert_eq!(w.us[0], 23333);
    }
    #[test]
    fn overflow_and_contention_are_not_scored() {
        enable();
        let lock = WINDOW.lock().unwrap();
        presented();
        drop(lock);
        assert!(sample().is_none());
        for _ in 0..260 { presented(); }
        assert!(sample().is_none());
        presented();
        assert_eq!(sample().unwrap().len(), 1);
    }
}
