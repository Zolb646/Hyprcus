use super::*;
pub fn render(t: &V, p: &Path) -> Result<()> {
    for app in [
        "foot",
        "kitty",
        "ghostty",
        "gtk",
        "qt",
        "rofi",
        "wofi",
        "waybar",
        "swaync",
        "hyprlock",
        "fastfetch",
    ] {
        let options = &t["components"][app];
        if options["enabled"] == false {
            continue;
        }
        let palette = options.get("palette").unwrap_or(&t["palette"]);
        let s = |k: &str| t[k].as_str().unwrap();
        let color = |i: usize| palette[i].as_str().unwrap();
        let (bg, tile, fg, a, b) = (color(0), color(1), color(2), color(3), color(4));
        let (base, text, accent, surface) = (&bg[1..], &fg[1..], &a[1..], &tile[1..]);
        let font = s("font");
        let alpha = &t["alpha"];
        let rounding = &t["rounding"];
        let css = format!("* {{font-family:\"{font}\";color:{fg};}} window {{background:{bg};}}");
        let put = |file: &str, content: String| fs::write(p.join(file), content);
        match app{
 "foot"=>put("foot.ini",format!("[main]\nfont=JetBrains Mono:spacing=100:size=11\n[colors]\nbackground={base}\nforeground={text}\nalpha={alpha}\n"))?,
 "kitty"=>put("kitty.conf",format!("background {bg}\nforeground {fg}\ncolor4 {a}\nbackground_opacity {alpha}\n"))?,
 "ghostty"=>put("ghostty.conf",format!("background = {base}\nforeground = {text}\nbackground-opacity = {alpha}\n"))?,
 "gtk"=>{fs::create_dir_all(p.join("themes/Hytheme/gtk-3.0"))?;put("themes/Hytheme/gtk-3.0/gtk.css",format!("{css} button {{background:{tile};}}"))?}
 "qt"=>put("style.qss",format!("QWidget {{background:{bg};color:{fg};}} QPushButton {{background:{tile};}}"))?,
 "wofi"=>put("wofi.css",format!("{css} #entry:selected {{background:{tile};}} #input {{background:{bg};}}"))?,
 "rofi"=>put("rofi.rasi",format!("* {{background-color:{bg};text-color:{fg};}} element selected {{background-color:{tile};text-color:{a};}}"))?,
 "waybar"=>{put("waybar.json",json!({"position":t["edge"],"modules-left":["hyprland/workspaces"],"modules-center":["clock"],"modules-right":["battery","pulseaudio"]}).to_string())?;put("waybar.css",format!("{css} #workspaces button.active {{background:{tile};color:{a};}}"))?}
 "swaync"=>{let(y,x)=s("notification").split_once('-').unwrap();put("swaync.json",json!({"positionX":x,"positionY":y}).to_string())?;put("swaync.css",format!("{css} .notification {{background:{tile};border-radius:{rounding}px;}}"))?}
 "fastfetch"=>put("fastfetch.json",json!({"display":{"color":{"keys":a,"title":b}},"modules":["title","os","wm","cpu","memory","colors"]}).to_string())?,
 "hyprlock"=>{let side=s("lock");let x=match side{"left"=>180,"right"=>-180,_=>0};put("lock.conf",format!("background {{\n color = rgb({base})\n}}\nlabel {{\n text = $TIME\n color = rgb({text})\n font_family = {font}\n font_size = 66\n halign = {side}\n position = {x}, 160\n}}\ninput-field {{\n halign = {side}\n position = {x}, 0\n outer_color = rgb({accent})\n inner_color = rgb({surface})\n font_color = rgb({text})\n rounding = {rounding}\n}}\n"))?}
 _=>unreachable!()
 }
    }
    Ok(())
}
pub fn launch(app: &str, args: &[String]) -> Result<()> {
    let p = session::current()?.context("No active session")?;
    let t: V = serde_json::from_slice(&fs::read(p.join("theme.json"))?)?;
    ensure!(t["components"][app]["enabled"] != false, "Adapter disabled");
    let toolkit = matches!(app, "gtk" | "qt");
    let mut cmd = Command::new(if toolkit {
        args.first().context("Supply an application")?.as_str()
    } else {
        app
    });
    cmd.env("XCURSOR_THEME", t["cursor"].as_str().unwrap());
    match app {
        "foot" => cmd.arg("-c").arg(p.join("foot.ini")),
        "kitty" => cmd.arg("--config").arg(p.join("kitty.conf")),
        "ghostty" => cmd.arg(format!(
            "--config-file={}",
            p.join("ghostty.conf").display()
        )),
        "wofi" => cmd
            .arg("--style")
            .arg(p.join("wofi.css"))
            .args(["--show", "drun"]),
        "rofi" => cmd
            .arg("-theme")
            .arg(p.join("rofi.rasi"))
            .args(["-show", "drun"]),
        "waybar" | "swaync" => cmd
            .arg("-c")
            .arg(p.join(format!("{app}.json")))
            .arg("-s")
            .arg(p.join(format!("{app}.css"))),
        "fastfetch" => cmd.arg("--config").arg(p.join("fastfetch.json")),
        "hyprlock" => cmd.arg("-c").arg(p.join("lock.conf")),
        "qt" => cmd.arg("-stylesheet").arg(p.join("style.qss")),
        "gtk" => cmd.env("GTK_THEME", "Hytheme").env(
            "XDG_DATA_DIRS",
            format!(
                "{}:{}",
                p.display(),
                env::var("XDG_DATA_DIRS").unwrap_or("/usr/local/share:/usr/share".into())
            ),
        ),
        _ => bail!("Unknown adapter"),
    };
    Err(cmd.args(&args[usize::from(toolkit)..]).exec().into())
}

#[cfg(test)]
#[test]
fn terminal_profiles_keep_desktop_fonts_out() {
    let mut theme = model::blank();
    theme["font"] = json!("Inter");
    let dir = tempfile::tempdir().unwrap();
    render(&theme, dir.path()).unwrap();
    for file in ["foot.ini", "kitty.conf", "ghostty.conf"] {
        let config = fs::read_to_string(dir.path().join(file)).unwrap();
        assert!(!config.contains("Inter"), "{file}");
        if file == "foot.ini" {
            assert!(config.contains("spacing=100"));
        }
    }
}
