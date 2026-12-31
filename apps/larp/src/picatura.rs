mod budget;

pub(super) fn start() {
    let mode = "qhd60";
    let set = |key: &str, value: &str| {
        // SAFETY: this module is Windows-only and runs at startup.
        unsafe { std::env::set_var(key, value) };
    };
    // Keep the native generator available without third-party proxies.
    for key in ["LARP_MFG_UNLOCKER", "LARP_DLSS_INT8_FG"] {
        // SAFETY: Windows-only, startup, process-local environment.
        unsafe { std::env::remove_var(key) };
    }
    set("PICATURA_PROFILE", mode);
    set("PICATURA_REPORT", mode);
    if let Ok(exe) = std::env::current_exe()
        && let Some(root) = exe.parent()
    {
        for (var, folder, dll) in [
            ("LARP_STREAMLINE_DIR", "streamline", "sl.interposer.dll"),
            ("LARP_DLSS_PATH", "dlss", "nvngx_dlss.dll"),
        ] {
            let path = root.join(folder);
            if path.join(dll).is_file() && std::env::var_os(var).is_none() {
                // SAFETY: Windows-only, startup, process-local environment.
                unsafe { std::env::set_var(var, path) };
            }
        }
    }
    eprintln!("U picatura 2.0.1 | {mode} | FG via F10");
    let compact = std::env::var("PICATURA_OUTPUT").as_deref() == Ok("1080");
    set("LARP_RESOLUTION", if compact { "1920x1080" } else { "2560x1440" });
    set("LARP_FRAME_RATE", "60");
    set("LARP_UPSCALER", "dlss");
    set("LARP_UPSCALER_SCALE", if compact { "0.4" } else { "0.33333334" });
    set("LARP_RR", "off");
    set("LARP_NO_TEARING", "1");
    set("LARP_REFLEX", "on");
    set("LARP_REFLEX_CPU_SLEEP", "auto");
    set("LARP_PRESENT_MAX_INFLIGHT", "1");
    set("LARP_LAZY_PIPELINES", "0");
    set("LARP_PRELOAD_NO_DEPTH", "auto");
    set("LARP_CUT_PSO_PRELOAD", "1");
    set("LARP_WARM_SIBLINGS", "1");
    set("LARP_IN_WORLD_PIPELINE_WORKERS", "2");
    set("LARP_FRAME_CATCH_UP", "1");
    set("LARP_DRAW_SCALE", "0.50");
    set("LARP_CROWD_DENSITY", "0.60");
    set("LARP_TRAFFIC_DENSITY", "0.70");
}

// Percent of the most constrained budget. Missing channels use -1.
fn pressure(raw: &str) -> Option<u8> {
    let body = raw.trim().strip_prefix('[')?.strip_suffix(']')?;
    let mut fields = body.split(',');
    let mut peak = None;
    for (limit, max) in [(70,100), (60,100), (16384, i32::MAX)] {
        let n = fields.next()?.trim().parse::<i32>().ok()?;
        if (0..=max).contains(&n) {
            let ratio = (i64::from(n) * 100 / limit).min(255) as u8;
            peak = peak.max(Some(ratio));
        }
    }
    if fields.next().is_some() { None } else { peak }
}

#[test]
fn sensors() {
    assert_eq!(pressure("[70,60,16384]"), Some(100));
    assert_eq!(pressure("[71,-1,-1]"), Some(101));
    assert_eq!(pressure("[-1,72,100]"), Some(120));
    assert_eq!(pressure("[-1,-1,20480]"), Some(125));
    assert_eq!(pressure("[-1,-1,-1]"), None);
    assert_eq!(pressure("[]"), None);
}

fn load_sample(path: &std::path::Path) -> Option<u8> {
    let path = path.with_extension("gpu");
    if path.metadata().ok()?.modified().ok()?.elapsed().ok()?.as_secs() >= 7 {
        return None;
    }
    pressure(&std::fs::read_to_string(path).ok()?)
}

/// Keep frame starts distinct from successful Present calls even without F9.
/// Counters, sorting, feedback and disk writes run off the game threads.
pub(super) fn telemetry() {
    let adaptive = std::env::var("PICATURA_PROFILE").is_ok_and(|v| v == "qhd60");
    let path = std::env::var_os("PICATURA_METRICS").map(std::path::PathBuf::from);
    if path.is_none() && !adaptive { return; }
    let _ = std::thread::Builder::new().name("picatura-fps".into()).spawn(move || {
        use std::io::Write;
        use std::time::{Duration, Instant};
        let mut file = path.as_ref().and_then(|p| std::fs::File::create(p).ok());
        let mut controller = budget::Budget::default();
        larp_gpu::frame::cadence::enable();
        let mut last = larp_gpu::frame::current();
        let mut t = Instant::now();
        loop {
            std::thread::sleep(Duration::from_secs(1));
            let now = Instant::now();
            let elapsed = now.duration_since(t).as_secs_f64();
            let count = larp_gpu::frame::current();
            let fps = count.saturating_sub(last) as f64 / elapsed;
            let gap = larp_gpu::frame::take_gap_us() as f64 / 1000.0;
            let mut intervals = larp_gpu::frame::cadence::sample().unwrap_or_default();
            last = count;
            t = now;
            let world = larp_gpu::world_drawn_for().is_some_and(|d| d >= Duration::from_secs(4));
            let measured = controller.factor();
            if adaptive {
                let load = path.as_deref().and_then(load_sample);
                controller.step(&intervals, world && elapsed < 1.5, load);
                if measured != controller.factor() {
                    let hooks = larp_hle::population::ambient_budget(controller.factor());
                    eprintln!("U picatura | ambient {}% | crowd {} traffic {}", controller.factor(), hooks.0, hooks.1);
                }
            }
            if let Some(writer) = file.as_mut() {
                let result = if intervals.is_empty() {
                    writeln!(writer, "{fps:.1},{gap:.1}")
                } else {
                    intervals.sort_unstable();
                    let rate = intervals.len() as f64 / elapsed;
                    let p95 = budget::percentile(&intervals, 95) as f64 / 1000.0;
                    let p99 = budget::percentile(&intervals, 99) as f64 / 1000.0;
                    let max = *intervals.last().unwrap() as f64 / 1000.0;
                    let slow = intervals.iter().filter(|&&us| us > 25_000).count();
                    let playing = u8::from(world);
                    writeln!(writer, "{fps:.1},{gap:.1},{rate:.1},{p95:.2},{p99:.2},{max:.2},{slow},{measured},{playing}")
                };
                if result.is_err() { file = None; }
            }
        }
    });
}
