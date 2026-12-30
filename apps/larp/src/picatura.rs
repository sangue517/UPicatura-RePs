//! Windows-only, process-local profiles. Old Test60 files cannot enable FG.
mod budget;

fn profile(name: &str) -> &'static str {
    match name.trim() {
        "adaptive60" => "adaptive60",
        "smooth4070" => "smooth4070",
        "steady40" => "steady40",
        "gpu50" => "gpu50",
        "cpu50" => "cpu50",
        "manual50" => "manual50",
        "queue50" => "queue50",
        _ => "start50",
    }
}

pub(super) fn start() {
    let dir = std::env::var_os("LOCALAPPDATA")
        .map(|p| std::path::PathBuf::from(p).join("U-picatura"));
    let selected = std::env::var("PICATURA_PROFILE").ok()
        .or_else(|| dir.as_ref().and_then(|d| std::fs::read_to_string(d.join("v1.txt")).ok()));
    let mode = profile(selected.as_deref().unwrap_or_default());
    let set = |key: &str, value: &str| {
        // SAFETY: this module is Windows-only and runs at startup.
        unsafe { std::env::set_var(key, value) };
    };
    set("LARP_FRAME_GENERATION", "off");
    // No proxies are needed for native game frames.
    for key in ["LARP_MFG_UNLOCKER", "LARP_DLSS_INT8_FG"] {
        // SAFETY: Windows-only, startup, process-local environment.
        unsafe { std::env::remove_var(key) };
    }
    if selected.is_some() && dir.as_ref().is_some_and(|p| p.is_dir()) {
        set("PICATURA_REPORT", mode);
    }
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
    eprintln!("U picatura 1.2.0 | {mode} | FG off");
    if mode == "manual50" { return; }
    set("LARP_RESOLUTION", "1920x1080");
    let adaptive = mode == "adaptive60";
    let smooth = adaptive || matches!(mode, "smooth4070" | "steady40");
    set("LARP_FRAME_RATE", if mode == "steady40" { "40" } else { "60" });
    set("LARP_UPSCALER", "dlss");
    set("LARP_UPSCALER_SCALE", if smooth || mode == "gpu50" { "0.5" } else { "0.58" });
    set("LARP_RR", "off");
    set("LARP_VSYNC", "0");
    set("LARP_REFLEX", if adaptive { "on" } else { "boost" });
    set("LARP_REFLEX_CPU_SLEEP", "auto");
    set("LARP_PRESENT_MAX_INFLIGHT", if mode == "queue50" { "1" } else { "2" });
    set("LARP_LAZY_PIPELINES", "0");
    set("LARP_PRELOAD_NO_DEPTH", "auto");
    set("LARP_CUT_PSO_PRELOAD", "1");
    set("LARP_WARM_SIBLINGS", "1");
    if smooth {
        // Leave urgent requests to the scheduler; trim background compilation in gameplay.
        set("LARP_IN_WORLD_PIPELINE_WORKERS", "2");
        set("LARP_FRAME_CATCH_UP", "1");
        set("LARP_DRAW_SCALE", if adaptive { "0.60" } else { "0.70" });
        set("LARP_CROWD_DENSITY", if adaptive { "0.60" } else { "0.65" });
        set("LARP_TRAFFIC_DENSITY", if adaptive { "0.70" } else { "0.75" });
        return;
    }
    let cpu = mode == "cpu50";
    set("LARP_SUBMIT_AHEAD", if cpu { "1" } else { "0" });
    set("LARP_DRAW_SCALE", if cpu { "0.60" } else { "0.80" });
    set("LARP_CROWD_DENSITY", if cpu { "0.50" } else { "0.75" });
    set("LARP_TRAFFIC_DENSITY", if cpu { "0.65" } else { "0.85" });
}

#[test]
fn profiles_are_explicit() {
    assert_eq!(profile("adaptive60"), "adaptive60");
    assert_eq!(profile("smooth2x"), "start50");
    assert_eq!(profile("smooth4070"), "smooth4070");
    assert_eq!(profile("steady40"), "steady40");
    assert_eq!(profile(""), "start50");
    assert_eq!(profile("cpu50\r\n"), "cpu50");
}

/// The launcher writes a value from the existing GPU sensor. Stale or
/// unavailable readings cannot trigger pressure. No GPU queries on render threads.
fn gpu_sample(path: &std::path::Path) -> Option<u8> {
    let path = path.with_extension("gpu");
    if path.metadata().ok()?.modified().ok()?.elapsed().ok()?.as_secs() >= 7 {
        return None;
    }
    std::fs::read_to_string(path).ok()?.trim().parse::<u8>().ok().filter(|n| *n <= 100)
}

/// Keep frame starts distinct from successful Present calls even without F9.
/// Counters, sorting, feedback and disk writes run off the game threads.
pub(super) fn telemetry() {
    let adaptive = std::env::var("PICATURA_PROFILE").is_ok_and(|v| v == "adaptive60");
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
                let gpu = path.as_deref().and_then(gpu_sample);
                controller.step(&intervals, world && elapsed < 1.5, gpu);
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
