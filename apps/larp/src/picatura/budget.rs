//! A slow controller for ambient density only. Never change resolution, queue
//! order, game time or power limits while playing.
#[derive(Default)]
pub(super) struct Budget {
    level: u8,
    pressure: u8,
    slack: u8,
    cooldown: u8,
}

impl Budget {
    pub(super) fn factor(&self) -> u8 { 100 - 5 * self.level }

    pub(super) fn step(&mut self, samples: &[u32], world: bool, load: Option<u8>) {
        if !world || !(20..=85).contains(&samples.len()) || samples.iter().any(|&us| us >= 200_000) {
            self.pressure = 0;
            self.slack = 0;
            return;
        }
        if self.cooldown > 0 {
            self.cooldown -= 1;
            return;
        }
        let slow = samples.iter().filter(|&&us| us > 18_500).count();
        let late = slow * 5 >= samples.len();
        let heavy = late || load.is_some_and(|g| g > 100);
        let light = slow <= 1 && samples.len() >= 58 && load.is_none_or(|g| g <= 92);
        self.pressure = if heavy { self.pressure.saturating_add(1) } else { 0 };
        self.slack = if light { self.slack.saturating_add(1) } else { 0 };
        if self.pressure >= (if late { 2 } else { 4 }) && self.level < 5 {
            self.level += 1;
        } else if self.slack >= 12 && self.level > 0 {
            self.level -= 1;
        } else {
            return;
        }
        self.pressure = 0;
        self.slack = 0;
        self.cooldown = if late { 2 } else { 5 };
    }
}

pub(super) fn percentile(sorted: &[u32], p: usize) -> u32 {
    sorted[(sorted.len() * p).div_ceil(100) - 1]
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn ignores_menu_and_isolated_hitches() {
        let mut b = Budget::default();
        for _ in 0..60 {
            b.step(&[27000; 37], false, Some(99));
            let mut s = [16667; 60];
            s[9] = 90000;
            b.step(&s, true, None);
        }
        assert_eq!(b.factor(), 100);
    }
    #[test]
    fn reacts_slowly_and_recovers() {
        let mut b = Budget::default();
        for _ in 0..3 { b.step(&[16666; 60], true, Some(106)); }
        assert_eq!(b.factor(), 100);
        b.step(&[16666; 60], true, Some(105));
        assert_eq!(b.factor(), 95);
        for _ in 0..100 { b.step(&[25000; 40], true, None); }
        assert_eq!(b.factor(), 75);
        for _ in 0..120 { b.step(&[16667; 60], true, Some(75)); }
        assert_eq!(b.factor(), 100);
        assert_eq!(percentile(&[10,20,30,40],95),40);
    }
}
