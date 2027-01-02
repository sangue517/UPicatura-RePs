mod budget;

pub(super) fn start() {
    let ultra = std::env::var("PICATURA_PROFILE").as_deref() == Ok("ultra30");
    let mode = if ultra { "ultra30" } else { "qhd60" };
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
    eprintln!("U picatura 2.0.3 | {mode} | FG via F10");
    let compact = std::env::var("PICATURA_OUTPUT").as_deref() == Ok("1080");
    set("LARP_RESOLUTION", if compact { "1920x1080" } else { "2560x1440" });
    set("LARP_FRAME_RATE", if ultra { "30" } else { "60" });
    if ultra {
        set("LARP_FRAME_GENERATION", "off");
        set("LARP_TEXTURE_DETAIL", "full");
        set("LARP_SHARPENER", "rcas");
        set("LARP_SHARPENING", "0.3");
    }
    set("LARP_UPSCALER", "dlss");
    set("LARP_UPSCALER_SCALE", if ultra { "0.6666667" } else if compact { "0.4" } else { "0.33333334" });
    if !ultra {
        set("LARP_DEPTH_OF_FIELD", "off");
        set("LARP_HEAT_HAZE", "off");
        set("LARP_INFLATE_CACHE_MB", "384");
    }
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
    set("LARP_FRAME_CATCH_UP", if ultra { "0" } else { "1" });
    set("LARP_DRAW_SCALE", if ultra { "0.85" } else { "0.45" });
    set("LARP_CROWD_DENSITY", if ultra { "0.75" } else { "0.55" });
    set("LARP_TRAFFIC_DENSITY", if ultra { "0.80" } else { "0.65" });
}

// Percent of the most constrained budget. Missing channels use -1.
fn pressure(raw: &str) -> Option<u8> {
    let body = raw.trim().strip_prefix('[')?.strip_suffix(']')?;
    let mut fields = body.split(',');
    let mut peak = None;
    for (limit, max) in [(70,100), (68,100), (16384, i32::MAX)] {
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
    assert_eq!(pressure("[70,68,16384]"), Some(100));
    assert_eq!(pressure("[71,-1,-1]"), Some(101));
    assert_eq!(pressure("[-1,82,100]"), Some(120));
    assert_eq!(pressure("[-1,-1,20480]"), Some(125));
    assert_eq!(pressure("[-1,-1,-1]"), None);
    assert_eq!(pressure("[]"), None);
}

fn load_sample(path: &std::path::Path) -> Option<String> {
    let path = path.with_extension("gpu");
    if path.metadata().ok()?.modified().ok()?.elapsed().ok()?.as_secs() >= 7 {
        return None;
    }
    let raw = std::fs::read_to_string(path).ok()?;
    pressure(&raw)?;
    Some(raw)
}

/// Keep frame starts distinct from successful Present calls even without F9.
/// Counters, sorting, feedback and disk writes run off the game threads.
pub(super) fn telemetry() {
    let profile = std::env::var("PICATURA_PROFILE").unwrap_or_default();
    let ultra = profile == "ultra30";
    let adaptive = ultra || profile == "qhd60";
    let path = std::env::var_os("PICATURA_METRICS").map(std::path::PathBuf::from);
    if path.is_none() && !adaptive { return; }
    let _ = std::thread::Builder::new().name("picatura-fps".into()).spawn(move || {
        use std::io::Write;
        use std::time::{Duration, Instant};
        let mut file = path.as_ref().and_then(|p| std::fs::File::create(p).ok());
        let mut log = std::env::var_os("LARP_GAME_DIR").and_then(|root| {
            let dir = std::path::PathBuf::from(root).join("logs").join("diagnostics");
            std::fs::create_dir_all(&dir).ok()?;
            let stamp = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).ok()?.as_secs();
            let mut out = std::fs::File::create_new(dir.join(format!("QHD-{stamp}-{}.csv",std::process::id()))).ok()?;
            writeln!(out,"seconds,world,base_present_fps,dlss_samples,dlss_extra_fps,p95_ms,p99_ms,max_ms,gpu_pct,cpu_pct,ram_mib,ambient_pct,background_cap").ok()?;
            Some(out)
        });
        let mut jobs = budget::Background::default();
        let start = Instant::now();
        let mut controller = budget::Budget::new(ultra);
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
            let (readings,extra) = larp_gpu::frame::cadence::take_dlss();
            let raw = path.as_deref().and_then(load_sample);
            let sensors = raw.as_deref().unwrap_or("[-1,-1,-1]").trim().trim_matches(['[',']']);
            let mut values = sensors.split(',').map(|v| v.trim().parse::<i32>().unwrap_or(-1));
            let (gpu,cpu,ram) = (values.next().unwrap_or(-1),values.next().unwrap_or(-1),values.next().unwrap_or(-1));
            if !ultra { larp_hle::modules::dstorage::balance_decoded_cache(ram); }
            let limit = !ultra && jobs.update(world && elapsed < 1.5, &intervals, cpu, ram);
            larp_gpu::pipeline::limit_background(limit);
            if adaptive {
                let load = raw.as_deref().and_then(pressure);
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
                    let slow = intervals.iter().filter(|&&us| us > (if ultra { 45_000 } else { 25_000 })).count();
                    let playing = u8::from(world);
                    if let Some(out) = log.as_mut() {
                        let seconds = start.elapsed().as_secs();
                        let extra_rate = if readings == 0 { String::new() } else { format!("{:.1}", f64::from(extra)/elapsed) };
                        let cap = if limit {1} else {2};
                        if writeln!(out,"{seconds},{playing},{rate:.1},{readings},{extra_rate},{p95:.2},{p99:.2},{max:.2},{gpu},{cpu},{ram},{measured},{cap}").is_err() { log = None; }
                    }
                    writeln!(writer, "{fps:.1},{gap:.1},{rate:.1},{p95:.2},{p99:.2},{max:.2},{slow},{measured},{playing}")
                };
                if result.is_err() { file = None; }
            }
        }
    });
}
