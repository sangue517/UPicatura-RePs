//! Per-process, opt-in experiments. Never edit the game's settings file.
fn profile(name: &str) -> Option<&'static str> {
    match name.trim() {
        "smooth" => Some("smooth"),
        "smooth2x" => Some("smooth2x"),
        "smoothmenu" => Some("smoothmenu"),
        "base" => Some("base"),
        "gpu" => Some("gpu"),
        "city" => Some("city"),
        "quality" => Some("quality"),
        _ => None,
    }
}

pub(super) fn start() {
    let Some(local) = std::env::var_os("LOCALAPPDATA") else { return };
    let path = std::path::PathBuf::from(local).join("U-picatura").join("test60.txt");
    let Ok(text) = std::fs::read_to_string(path) else { return };
    let Some(mode) = profile(&text) else { return };
    let set = |key: &str, value: &str| {
        // SAFETY: Windows only, before application worker threads are started.
        // Fixed ASCII names and values. The parent launcher is unaffected.
        unsafe { std::env::set_var(key, value) };
    };
    set("PICATURA_REPORT", mode);
    let smooth = matches!(mode, "smooth" | "smooth2x" | "smoothmenu");
    if smooth {
        // Keep preload admission and memory checks in pipeline::make.
        set("LARP_LAZY_PIPELINES", "0");
        set("LARP_PRELOAD_NO_DEPTH", "auto");
        set("LARP_CUT_PSO_PRELOAD", "1");
        set("LARP_WARM_SIBLINGS", "1");
        set("LARP_REFLEX", "on");
        if let Ok(exe) = std::env::current_exe()
            && let Some(root) = exe.parent()
        {
            for (var, folder, dll) in [
                ("LARP_STREAMLINE_DIR", "streamline", "sl.interposer.dll"),
                ("LARP_DLSS_PATH", "dlss", "nvngx_dlss.dll"),
            ] {
                let dir = root.join(folder);
                if dir.join(dll).is_file() {
                    // SAFETY: Windows-only startup, as above.
                    unsafe { std::env::set_var(var, dir) };
                }
            }
        }
        // Native RTX 4070 2x only. Do not mix with optional proxy loaders.
        for var in ["LARP_MFG_UNLOCKER", "LARP_DLSS_INT8", "LARP_DLSS_INT8_FG"] {
            // SAFETY: Windows-only startup, as above.
            unsafe { std::env::remove_var(var) };
        }
    }
    let fg = match mode {
        "smoothmenu" => {
            // SAFETY: Windows-only startup. Return these two choices to F10.
            unsafe {
                std::env::remove_var("LARP_FRAME_GENERATION");
                std::env::remove_var("LARP_FRAME_GENERATOR");
            }
            "F10"
        }
        "smooth2x" => {
            set("LARP_FRAME_GENERATOR", "dlss");
            set("LARP_FRAME_GENERATION", "2x");
            "DLSS 2x requested"
        }
        _ => {
            set("LARP_FRAME_GENERATION", "off");
            "off"
        }
    };
    set("LARP_FRAME_RATE", "60");
    if mode != "base" {
        set("LARP_UPSCALER", "dlss");
        set("LARP_UPSCALER_SCALE", if mode == "quality" { "0.6666666666666666" } else { "0.58" });
        set("LARP_RR", "off");
    }
    if mode == "city" {
        set("LARP_DRAW_SCALE", "0.80");
        set("LARP_CROWD_DENSITY", "0.75");
        set("LARP_TRAFFIC_DENSITY", "0.85");
    }
    eprintln!("U picatura | {mode} | 60 fps target | FG {fg}");
}

#[cfg(test)]
#[test]
fn profiles_are_explicit() {
    assert_eq!(profile("city\r\n"), Some("city"));
    for mode in ["smooth", "smooth2x", "smoothmenu"] {
        assert_eq!(profile(mode), Some(mode));
    }
    assert_eq!(profile(""), None);
    assert_eq!(profile("other"), None);
}
