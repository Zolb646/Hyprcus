use super::*;

/// The terminals Hyprcus can color, in the order it looks for one.
const TERMINALS: [&str; 4] = ["foot", "kitty", "ghostty", "alacritty"];

pub fn render(t: &V, p: &Path) -> Result<()> {
    for app in [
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
        let rounding = &t["rounding"];
        let css = format!("* {{font-family:\"{font}\";color:{fg};}} window {{background:{bg};}}");
        let put = |file: &str, content: String| fs::write(p.join(file), content);
        match app{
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
/// The terminal named by $TERMINAL, or the first known one that is installed.
fn chosen() -> Result<String> {
    env::var("TERMINAL")
        .into_iter()
        .chain(TERMINALS.map(String::from))
        .find(|name| on_path(name))
        .with_context(|| {
            format!(
                "No terminal found. Install {} or set TERMINAL",
                TERMINALS.join(", ")
            )
        })
}
/// Options that lay the theme's colors over the user's own settings of a terminal.
fn colors(program: &str, t: &V) -> Result<Vec<String>> {
    // $TERMINAL may hold a full path.
    let app = Path::new(program)
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or_default();
    let own = &t["components"][app];
    if own["enabled"] == false {
        return Ok(vec![]);
    }
    let palette = own.get("palette").unwrap_or(&t["palette"]);
    let mut five = [[0; 3]; 5];
    for (i, c) in five.iter_mut().enumerate() {
        *c = color::rgb(palette[i].as_str().context("Missing palette")?)?;
    }
    let [bg, _, text, accent, _] = five;
    let hex = |[r, g, b]: [u8; 3]| format!("{r:02x}{g:02x}{b:02x}");
    let text = hex(color::legible(text, bg));
    let mark = hex(color::legible(accent, bg));
    let bg = hex(bg);
    let alpha = &t["alpha"];
    let sixteen = color::terminal(five).map(hex).into_iter().enumerate();
    let mut set = vec![];
    match app {
        "foot" => {
            // 1.23 brought a second set of colors, which the user may have made the first, and
            // moved the cursor to the other colors. 1.26 renamed both sets.
            let out = Command::new(program).arg("--version").output()?;
            let version = session::version(&String::from_utf8_lossy(&out.stdout));
            let version = version.unwrap_or((1, 26));
            let (part, first) = if version < (1, 26) {
                ("colors", "1")
            } else {
                ("colors-dark", "dark")
            };
            set.extend([
                format!("{part}.background={bg}"),
                format!("{part}.foreground={text}"),
                format!("{part}.selection-background={mark}"),
                format!("{part}.selection-foreground={bg}"),
                format!("{part}.alpha={alpha}"),
            ]);
            if version >= (1, 23) {
                set.push(format!("{part}.cursor={bg} {mark}"));
                set.push(format!("main.initial-color-theme={first}"));
            }
            set.extend(sixteen.map(|(i, c)| {
                let row = if i < 8 { "regular" } else { "bright" };
                format!("{part}.{row}{}={c}", i % 8)
            }));
        }
        "kitty" => {
            set.extend([
                format!("background=#{bg}"),
                format!("foreground=#{text}"),
                format!("cursor=#{mark}"),
                format!("cursor_text_color=#{bg}"),
                format!("selection_background=#{mark}"),
                format!("selection_foreground=#{bg}"),
                format!("background_opacity={alpha}"),
            ]);
            set.extend(sixteen.map(|(i, c)| format!("color{i}=#{c}")));
        }
        "ghostty" => {
            set.extend([
                format!("background=#{bg}"),
                format!("foreground=#{text}"),
                format!("cursor-color=#{mark}"),
                format!("cursor-text=#{bg}"),
                format!("selection-background=#{mark}"),
                format!("selection-foreground=#{bg}"),
                format!("background-opacity={alpha}"),
            ]);
            set.extend(sixteen.map(|(i, c)| format!("palette={i}=#{c}")));
        }
        "alacritty" => {
            set.extend([
                format!("colors.primary.background=\"#{bg}\""),
                format!("colors.primary.foreground=\"#{text}\""),
                format!("colors.cursor.cursor=\"#{mark}\""),
                format!("colors.cursor.text=\"#{bg}\""),
                format!("colors.selection.background=\"#{mark}\""),
                format!("colors.selection.text=\"#{bg}\""),
                format!("window.opacity={alpha}"),
            ]);
            let names = [
                "black", "red", "green", "yellow", "blue", "magenta", "cyan", "white",
            ];
            set.extend(sixteen.map(|(i, c)| {
                let row = if i < 8 { "normal" } else { "bright" };
                format!("colors.{row}.{}=\"#{c}\"", names[i % 8])
            }));
        }
        _ => {}
    }
    Ok(if app == "ghostty" {
        set.into_iter().map(|o| format!("--{o}")).collect()
    } else {
        set.into_iter().flat_map(|o| ["-o".into(), o]).collect()
    })
}
pub fn launch(app: &str, args: &[String]) -> Result<()> {
    let p = session::current()?.context("No active session")?;
    let t: V = serde_json::from_slice(&fs::read(p.join("theme.json"))?)?;
    // A terminal the theme leaves alone still opens, without colors.
    let terminal = app == "terminal" || TERMINALS.contains(&app);
    ensure!(
        terminal || t["components"][app]["enabled"] != false,
        "Adapter disabled"
    );
    let toolkit = matches!(app, "gtk" | "qt");
    let program = match app {
        "gtk" | "qt" => args.first().context("Supply an application")?.clone(),
        "terminal" => chosen()?,
        _ => app.into(),
    };
    let mut cmd = Command::new(&program);
    cmd.env("XCURSOR_THEME", t["cursor"].as_str().unwrap());
    match app {
        _ if terminal => cmd.args(colors(&program, &t)?),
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
