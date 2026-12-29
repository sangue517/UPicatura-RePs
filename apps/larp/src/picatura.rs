//! Per-process, opt-in experiments. Never edit the game's settings file.
fn profile(name: &str) -> Option<&'static str> {
    match name.trim() {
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
    set("LARP_FRAME_GENERATION", "off");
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
    eprintln!("U picatura | {mode} | 60 fps target | FG off");
}

#[cfg(test)]
#[test]
fn profiles_are_explicit() {
    assert_eq!(profile("city\r\n"), Some("city"));
    assert_eq!(profile(""), None);
    assert_eq!(profile("other"), None);
}
