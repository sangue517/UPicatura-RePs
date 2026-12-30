//! Windows-only, process-local profiles. Old Test60 files cannot enable FG.
fn profile(name: &str) -> &'static str {
    match name.trim() {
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
    let selected = dir.as_ref().and_then(|d| std::fs::read_to_string(d.join("v1.txt")).ok());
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
    eprintln!("U picatura 1.0.0 | {mode} | FG off");
    if mode == "manual50" { return; }
    set("LARP_RESOLUTION", "1920x1080");
    set("LARP_FRAME_RATE", "60");
    set("LARP_UPSCALER", "dlss");
    set("LARP_UPSCALER_SCALE", if mode == "gpu50" { "0.5" } else { "0.58" });
    set("LARP_RR", "off");
    set("LARP_VSYNC", "0");
    set("LARP_REFLEX", "boost");
    set("LARP_REFLEX_CPU_SLEEP", "auto");
    set("LARP_PRESENT_MAX_INFLIGHT", if mode == "queue50" { "1" } else { "2" });
    set("LARP_LAZY_PIPELINES", "0");
    set("LARP_PRELOAD_NO_DEPTH", "auto");
    set("LARP_CUT_PSO_PRELOAD", "1");
    set("LARP_WARM_SIBLINGS", "1");
    let cpu = mode == "cpu50";
    set("LARP_SUBMIT_AHEAD", if cpu { "1" } else { "0" });
    set("LARP_DRAW_SCALE", if cpu { "0.60" } else { "0.80" });
    set("LARP_CROWD_DENSITY", if cpu { "0.50" } else { "0.75" });
    set("LARP_TRAFFIC_DENSITY", if cpu { "0.65" } else { "0.85" });
}

#[test]
fn profiles_are_explicit() {
    assert_eq!(profile("smooth2x"), "start50");
    assert_eq!(profile(""), "start50");
    assert_eq!(profile("cpu50\r\n"), "cpu50");
}
