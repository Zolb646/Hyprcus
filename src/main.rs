mod adapters;
mod color;
mod schedule;
mod sync;
use anyhow::{Context, Result, bail, ensure};
use clap::{Args, Parser, Subcommand};
use serde_json::{Value as V, json};
use std::{
    env, fs,
    os::unix::process::CommandExt,
    path::{Path, PathBuf},
    process::Command,
};
mod model;
mod session;
mod sketch;
fn home() -> PathBuf {
    env::var_os("HOME").unwrap().into()
}
/// Linux adds " (deleted)" to the path of a running program whose file was replaced, as an update
/// does. The shell keeps this path for as long as it runs, so it needs the one the new file has.
fn in_use(path: PathBuf) -> PathBuf {
    match path.to_str().and_then(|p| p.strip_suffix(" (deleted)")) {
        Some(now) if !path.exists() => now.into(),
        _ => path,
    }
}
fn program() -> PathBuf {
    in_use(env::current_exe().unwrap())
}
/// The folder with the shell, the themes and the pictures: installed beside the program, or the
/// checkout it was built in.
fn files_of(program: &Path, checkout: &Path) -> Option<PathBuf> {
    let prefix = program.ancestors().nth(2);
    prefix
        .map(|prefix| prefix.join("share/hyprcus"))
        .into_iter()
        .chain(program.ancestors().skip(1).map(Path::to_path_buf))
        .chain([checkout.to_path_buf()])
        .find(|dir| dir.join("qml/Desktop.qml").is_file())
}
fn root() -> PathBuf {
    let program = program();
    files_of(&program, Path::new(env!("CARGO_MANIFEST_DIR"))).unwrap_or_else(|| {
        eprintln!(
            "Hyprcus cannot find its files. They belong in share/hyprcus beside the folder of {}. Install it again",
            program.display()
        );
        std::process::exit(1)
    })
}
fn data() -> PathBuf {
    env::var_os("HYTHEME_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| home().join(".local/share/hytheme"))
}
fn set_fields(t: &mut serde_json::Value, pairs: &[String]) -> Result<()> {
    for pair in pairs {
        let (k, v) = pair.split_once('=').context("Use KEY=JSON")?;
        ensure!(t.get(k).is_some(), "Unknown field");
        t[k] = serde_json::from_str(v).unwrap_or(json!(v))
    }
    Ok(())
}
fn quickshell() -> Command {
    let local = home().join(".local/bin/qs");
    Command::new(if local.is_file() { local } else { "qs".into() })
}
fn qs(path: &Path) -> Command {
    let mut cmd = quickshell();
    cmd.arg("-p")
        .arg(path)
        .env("HC_BIN", program())
        .env("HC_ROOT", root())
        // Quickshell 0.2 leaves this in a shell it has restarted after a crash. Another shell
        // started from there would take itself for the crashed one and quit.
        .env_remove("__QUICKSHELL_CRASH_INFO_FD");
    cmd
}
fn on_path(name: &str) -> bool {
    env::split_paths(&env::var_os("PATH").unwrap_or_default()).any(|d| d.join(name).is_file())
}
/// The font families a theme can ask for, in lower case. Nothing without fontconfig's tools.
fn font_families() -> Option<Vec<String>> {
    let out = Command::new("fc-list")
        .args(["-f", "%{family}\n"])
        .output()
        .ok()?;
    let text = String::from_utf8_lossy(&out.stdout).to_lowercase();
    // Fontconfig picks a font for these by itself.
    let generic = ["sans", "sans serif", "sans-serif", "serif", "monospace"];
    let all = text.split(['\n', ',']).chain(generic);
    Some(all.map(str::to_owned).collect())
}
#[derive(Parser)]
#[command(version)]
struct Cli {
    #[command(subcommand)]
    cmd: Option<Action>,
}
#[derive(Subcommand)]
enum Action {
    /// Toggle the app launcher.
    Apps,
    /// Search the themes by name.
    Switcher,
    /// Let editors, Chrome and your own widgets follow the theme from now on.
    Sync,
    /// Set up the active theme in Google Chrome.
    Chrome {
        /// Prepare only the Chrome package and print its folder.
        #[arg(long)]
        prepare: bool,
    },
    /// Show earlier notifications.
    Notifications,
    /// Put the bar or island on this monitor. Use auto to clear the preference. Omit NAME to print it.
    Monitor { name: Option<String> },
    /// Choose a wallpaper for the active theme.
    Wallpapers,
    /// Print the pictures offered as wallpapers, as JSON.
    Pictures,
    /// Print a path Qt can display for this image.
    #[command(hide = true)]
    Picture { image: PathBuf },
    /// Float the window of this process on top.
    #[command(hide = true)]
    Place { pid: u32 },
    /// Give Hyprland the look of the theme again. The shell runs this after a config reload.
    #[command(hide = true)]
    Look,
    /// Bring this shell back when it dies while its theme is in use.
    #[command(hide = true)]
    Keep { dir: PathBuf },
    /// Show every theme on the full screen.
    Overview,
    /// Follow the schedule until Hyprland ends.
    Watch,
    /// Choose the themes for day, night and single workspaces.
    Schedule {
        #[arg(long, value_name = "THEME")]
        day: String,
        #[arg(long, value_name = "THEME")]
        night: String,
        #[arg(long, value_name = "NAME=THEME")]
        workspace: Vec<String>,
    },
    /// Start an app in the colors of the theme, for example terminal, kitty or wofi.
    Launch {
        app: String,
        #[arg(trailing_var_arg = true, allow_hyphen_values = true)]
        args: Vec<String>,
    },
    /// Browse, edit and apply themes in a window.
    Gallery,
    /// Make a theme and save it under this name.
    Create {
        name: String,
        /// Take the wallpaper and colors from this image.
        #[arg(long)]
        wallpaper: Option<PathBuf>,
        /// Change a field, for example edge=left.
        #[arg(long, value_name = "KEY=JSON")]
        set: Vec<String>,
    },
    /// Print every theme.
    List,
    /// Print every theme with its settings, as JSON.
    Catalog,
    /// Print the colors taken from the wallpaper of a theme, as JSON.
    Palette(Options),
    /// Print the active theme.
    Current,
    /// Check what is missing on this machine.
    Doctor,
    /// Check one theme.
    Validate { theme: String },
    /// Switch to a theme.
    Apply(Options),
    /// Open a theme in the gallery, or change it with --set and --save-as.
    Edit(Options),
    /// Print a picture of a theme, or try it for some seconds with --live.
    Preview(Options),
    /// Switch to the next theme.
    Next,
    /// Switch to any other theme.
    Random,
    /// Take the theme off and return to your own Hyprland look.
    Reset,
    /// Restore your desktop and pause scheduled themes until the next manual apply.
    Disable,
    /// Bring the last theme back. Run this at login.
    Resume,
    /// Undo the last switch.
    Rollback,
    /// Try Hyprcus in a window of its own.
    Sandbox,
    /// Write a theme to a folder you can share.
    Export { theme: String, out: Option<PathBuf> },
    /// Add a theme from a folder.
    Import { path: PathBuf },
    /// Print the themes inside a folder.
    Discover { path: PathBuf },
    /// Copy a theme under a new name.
    Duplicate { theme: String, new: String },
}
#[derive(Args)]
struct Options {
    #[arg(long, hide = true)]
    scheduled: bool,
    theme: String,
    /// Change a field, for example edge=left.
    #[arg(long, value_name = "KEY=JSON")]
    set: Vec<String>,
    /// Go without blur, shadows, motion and desktop widgets.
    #[arg(long)]
    eco: bool,
    /// Use this image as the wallpaper.
    #[arg(long)]
    wallpaper: Option<PathBuf>,
    /// Take the colors from the wallpaper.
    #[arg(long)]
    auto: bool,
    /// Keep the result as a theme of its own.
    #[arg(long, value_name = "NAME")]
    save_as: Option<String>,
    /// Drop your saved changes and use the theme as it was made.
    #[arg(long)]
    original: bool,
    /// Preview only: show it on the desktop for this long, then go back.
    #[arg(long, value_name = "SECONDS")]
    live: Option<u64>,
    /// Preview only: write the picture to this file.
    #[arg(long, value_name = "FILE")]
    out: Option<PathBuf>,
}
fn save_as(k: &str, mut t: V) -> Result<()> {
    model::id(k)?;
    ensure!(
        !model::list()?.iter().any(|x| x == k),
        "Theme already exists"
    );
    t["name"] = json!(k);
    t["screenshot"] = json!("");
    model::save(t, &data().join("themes").join(k))
}
fn gallery(key: &str, t: V) -> Result<()> {
    Err(qs(&root().join("qml/Gallery.qml"))
        .env("HC_KEY", key)
        .env("HC_EDIT", t.to_string())
        .exec()
        .into())
}
fn active() -> Result<String> {
    Ok(match session::current()? {
        Some(p) => fs::read_to_string(p.join("id"))?,
        None => "default".into(),
    })
}
fn sandbox() -> Result<()> {
    let tmp = tempfile::Builder::new().prefix("hyprcus-").tempdir()?;
    let p = tmp.path();
    let (name, text) = match session::installed_dialect() {
        model::Dialect::Conf => (
            "hyprland.conf",
            r#"monitor = ,preferred,auto,1
xwayland:enabled = false
misc:disable_hyprland_logo = true
exec-once = "$HC_BIN" gallery
bind = SUPER, U, exec, "$HC_BIN" gallery
bind = SUPER SHIFT, Escape, exit,
"#,
        ),
        model::Dialect::Lua => (
            "hyprland.lua",
            r#"local gallery = '"$HC_BIN" gallery'
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
hl.config({ xwayland = { enabled = false }, misc = { disable_hyprland_logo = true } })
hl.on("hyprland.start", function() hl.exec_cmd(gallery) end)
hl.bind("SUPER + U", hl.dsp.exec_cmd(gallery))
hl.bind("SUPER + SHIFT + Escape", hl.dsp.exit())
"#,
        ),
    };
    let config = p.join(name);
    fs::write(&config, text)?;
    let result = Command::new("dbus-run-session")
        .args(["--", "Hyprland", "-c"])
        .arg(config)
        .env(
            "WAYLAND_DISPLAY",
            PathBuf::from(env::var("XDG_RUNTIME_DIR")?).join(env::var("WAYLAND_DISPLAY")?),
        )
        .env("HC_BIN", program())
        .env("XDG_RUNTIME_DIR", p)
        .env("HYTHEME_HOME", p.join("data"))
        .env("XDG_CONFIG_HOME", p.join("config"))
        .env("XDG_CACHE_HOME", p.join("cache"))
        .env("HYPRLAND_NO_SD_VARS", "1")
        .env("HYPRLAND_NO_SD_NOTIFY", "1")
        .env_remove("DISPLAY")
        .env_remove("HYPRLAND_INSTANCE_SIGNATURE")
        .env_remove("DBUS_SESSION_BUS_ADDRESS")
        .status()?;
    ensure!(result.success(), "Sandbox exited with {result}");
    Ok(())
}
/// Whether a picture found in a folder can be a wallpaper. Icons and narrow strips, such as a
/// screenshot of a bar, cannot. Two wide screens side by side are under 4:1.
fn fills_screen(w: u32, h: u32) -> bool {
    w.min(h) >= 360 && w <= h * 4 && h <= w * 3
}
fn main() -> Result<()> {
    use Action::*;
    let cmd = Cli::parse().cmd.unwrap_or(Gallery);
    // The shell works in the home folder, where a relative path would lead somewhere else.
    ensure!(
        data().is_absolute(),
        "HYTHEME_HOME has to be an absolute path"
    );
    match &cmd {
        Watch => return schedule::watch(),
        Schedule {
            day,
            night,
            workspace,
        } => return schedule::save(day, night, workspace),
        Launch { app, args } => return adapters::launch(app, args),
        Picture { image } => {
            println!("{}", model::displayable(image)?.display());
            return Ok(());
        }
        Place { pid } => return session::place(*pid),
        Look => return session::look(),
        Keep { dir } => return session::keep(dir),
        Pictures => {
            let mut paths = std::collections::BTreeSet::new();
            for key in model::list()? {
                // A theme's own picture stays on offer after the user picked another one for it.
                for t in [model::load(&key), model::stock(&key)]
                    .into_iter()
                    .flatten()
                {
                    if t["wallpaper"] != "" {
                        paths.insert(model::wall(&t)?);
                    }
                }
            }
            for dir in [
                home().join("Pictures"),
                home().join("Pictures/Wallpapers"),
                home().join("Wallpapers"),
                data().join("wallpapers"),
                PathBuf::from("/usr/share/backgrounds"),
            ] {
                for entry in fs::read_dir(dir).into_iter().flatten().flatten().take(500) {
                    let p = entry.path();
                    if p.is_file()
                        && matches!(
                            p.extension()
                                .and_then(|x| x.to_str())
                                .unwrap_or("")
                                .to_ascii_lowercase()
                                .as_str(),
                            "png" | "jpg" | "jpeg" | "webp"
                        )
                        && image::image_dimensions(&p).is_ok_and(|(w, h)| fills_screen(w, h))
                    {
                        paths.insert(p);
                    }
                }
            }
            println!("{}", json!(paths))
        }
        Chrome { prepare } => {
            let folder = sync::chrome()?;
            if *prepare {
                println!("{}", folder.display());
            } else {
                let browser = [
                    "google-chrome",
                    "google-chrome-stable",
                    "chromium",
                    "chromium-browser",
                ]
                .into_iter()
                .find(|name| on_path(name))
                .unwrap_or("");
                let dir = session::current()?.context("Apply a theme first")?;
                return Err(qs(&root().join("qml/Chrome.qml"))
                    .env("HC_THEME", fs::read_to_string(dir.join("theme.json"))?)
                    .env("HC_FOLDER", folder)
                    .env("HC_BROWSER", browser)
                    .exec()
                    .into());
            }
        }
        Sync => {
            let dir = session::current()?.context("Apply a theme first")?;
            sync::refresh(Some(&dir), true)?
        }
        Monitor { name: None } => println!(
            "{}",
            fs::read_to_string(data().join("monitor"))
                .unwrap_or_default()
                .trim()
        ),
        Monitor { name: Some(name) } => {
            let name = if name == "auto" {
                ""
            } else {
                let found: V = serde_json::from_str(&session::ipc("j/monitors")?)?;
                let names: Vec<&str> = found
                    .as_array()
                    .into_iter()
                    .flatten()
                    .filter_map(|m| m["name"].as_str())
                    .collect();
                ensure!(
                    names.contains(&name.as_str()),
                    "No monitor named {name}. Connected: {}",
                    names.join(", ")
                );
                name.as_str()
            };
            fs::create_dir_all(data())?;
            // Replaced in one step: the running shell watches this file.
            let file = tempfile::NamedTempFile::new_in(data())?;
            fs::write(file.path(), name)?;
            file.persist(data().join("monitor"))?;
        }
        Apps | Switcher | Wallpapers | Overview | Notifications => {
            let method = match cmd {
                Switcher => "themes",
                Notifications => "notifications",
                Wallpapers => "walls",
                Overview => "overview",
                _ => "apps",
            };
            let dir = session::current()?.context("Apply a theme first")?;
            let pid = session::shell(&dir).context("Run hytheme resume first")?;
            return Err(quickshell()
                .args(["ipc", "--pid", &pid.to_string(), "call", "island", method])
                .exec()
                .into());
        }
        Create {
            name,
            wallpaper,
            set,
        } => {
            let mut t = model::blank();
            t["shell"] = json!("notch");
            t["font"] = json!("Inter");
            if let Some(w) = wallpaper {
                t["wallpaper"] = json!(w.canonicalize()?);
                t["color_mode"] = json!("automatic");
            }
            set_fields(&mut t, set)?;
            model::validate(&t)?;
            if t["color_mode"] == "automatic" && t["wallpaper"] != "" {
                t["palette"] = json!(color::palette(&image::open(model::wall(&t)?)?));
            }
            save_as(name, t)?
        }
        Gallery => return gallery(&active()?, V::Null),
        Sandbox => return sandbox(),
        Current => println!("{}", active()?),
        List | Catalog => {
            let mut rows = vec![];
            for k in model::list()? {
                let t = model::load(&k)?;
                if matches!(cmd, List) {
                    println!("{k} {}", t["name"])
                } else {
                    let sample = root().join("previews").join(format!("{k}.png"));
                    let img = if t["screenshot"] != "" {
                        PathBuf::from(t["screenshot"].as_str().unwrap())
                    } else if sample.is_file() {
                        sample
                    } else {
                        model::wall(&t)?
                    };
                    rows.push(json!({"key":k,"theme":t,"image":img,"changed":model::changed(&k),"palette":model::stock(&k)?["palette"]}))
                }
            }
            if matches!(cmd, Catalog) {
                println!("{}", json!(rows))
            }
        }
        Doctor | Validate { .. } => {
            let keys = if let Validate { theme } = &cmd {
                vec![theme.clone()]
            } else {
                session::check()?;
                ensure!(
                    quickshell()
                        .arg("--version")
                        .status()
                        .is_ok_and(|s| s.success()),
                    "Missing Quickshell"
                );
                let errors = session::ipc("/configerrors")?;
                if !errors.is_empty() {
                    println!("Your Hyprland config has errors:\n{errors}")
                }
                model::list()?
            };
            let temp = tempfile::tempdir()?;
            let dialect = session::dialect();
            let file = temp.path().join(dialect.file());
            let mut fonts = std::collections::BTreeMap::<String, Vec<String>>::new();
            for k in keys {
                let t = model::load(&k)?;
                fs::write(&file, model::fragment(&t, dialect)?)?;
                session::verify(&file)?;
                println!("{k} OK");
                let font = t["font"].as_str().unwrap().into();
                fonts.entry(font).or_default().push(k)
            }
            if matches!(cmd, Validate { .. }) {
                return Ok(());
            }
            let have = font_families();
            for (font, themes) in fonts {
                let name = font.to_lowercase();
                // Look.qml also takes the name some distributions give the same font.
                let names = [format!("{name} variable"), name];
                if have
                    .as_ref()
                    .is_some_and(|have| !names.iter().any(|n| have.contains(n)))
                {
                    println!("Missing font {font}, used by {}", themes.join(", "))
                }
            }
            if !on_path("zenity") {
                println!("Missing zenity, which the gallery needs to choose files")
            }
            // A sandbox has its own config, so the hint only fits the real session.
            if data() == home().join(".local/share/hytheme")
                && !session::starts_at_login(&session::hypr_dir(), dialect)
            {
                println!(
                    "Not started at login. Add this line to your Hyprland config:\n  {}",
                    session::login_line(dialect)
                )
            }
        }
        Duplicate { theme, new } => save_as(new, model::load(theme)?)?,
        Export { theme, out } => model::save(
            model::load(theme)?,
            &env::current_dir()?.join(out.clone().unwrap_or_else(|| theme.into())),
        )?,
        Import { path } => {
            let k = path
                .file_name()
                .and_then(|v| v.to_str())
                .context("Missing name")?;
            model::id(k)?;
            ensure!(!model::list()?.iter().any(|x| x == k), "Existing theme");
            model::save(
                model::read_theme(path.canonicalize()?, 0)?,
                &data().join("themes").join(k),
            )?
        }
        Discover { path } => {
            for f in fs::read_dir(path)? {
                let p = f?.path();
                if p.join("theme.json").is_file() {
                    println!(
                        "{} {}",
                        p.display(),
                        model::read_theme(p.canonicalize()?, 0)?["name"]
                    )
                }
            }
        }
        Reset | Disable | Rollback | Resume => {
            session::switch(
                match cmd {
                    Reset => "reset",
                    Disable => "disable",
                    Rollback => "rollback",
                    _ => "resume",
                },
                None,
                None,
            )?;
            // Undo also takes back the changes the undone switch saved.
            if matches!(cmd, Rollback)
                && let Some(dir) = session::current()?
            {
                let k = fs::read_to_string(dir.join("id"))?;
                if model::stock(&k).is_ok() {
                    model::remember(
                        &k,
                        &serde_json::from_slice(&fs::read(dir.join("theme.json"))?)?,
                    )?
                }
            }
        }
        Next | Random => {
            let mut keys = model::list()?;
            ensure!(
                !keys.is_empty(),
                "No themes yet. Run hytheme create my-theme"
            );
            let now = active()?;
            let i = if matches!(cmd, Next) {
                keys.iter()
                    .position(|k| k == &now)
                    .map(|i| (i + 1) % keys.len())
                    .unwrap_or(0)
            } else {
                keys.retain(|k| k != &now);
                ensure!(!keys.is_empty(), "No other theme available");
                std::time::SystemTime::now()
                    .duration_since(std::time::UNIX_EPOCH)?
                    .subsec_nanos() as usize
                    % keys.len()
            };
            let k = &keys[i];
            session::switch("", Some((k, model::load(k)?)), None)?;
            println!("{k}")
        }
        Apply(o) | Preview(o) | Edit(o) | Palette(o) => {
            let mut t = if o.original {
                model::stock(&o.theme)?
            } else {
                model::load(&o.theme)?
            };
            set_fields(&mut t, &o.set)?;
            if let Some(w) = &o.wallpaper {
                t["wallpaper"] = json!(w.canonicalize()?)
            }
            if o.eco {
                for k in ["blur", "shadow", "speed"] {
                    t[k] = json!(0)
                }
                t["desktop"] = json!("none");
                t["alpha"] = json!(1)
            }
            model::validate(&t)?;
            if o.auto {
                t["color_mode"] = json!("automatic");
            }
            if o.auto
                || matches!(cmd, Palette(_))
                || (t["color_mode"] == "automatic" && t["wallpaper"] != "")
            {
                t["palette"] = json!(color::palette(&image::open(model::wall(&t)?)?))
            }
            if matches!(cmd, Palette(_)) {
                println!("{}", t["palette"]);
                return Ok(());
            }
            let k = o.save_as.as_ref().unwrap_or(&o.theme);
            if o.save_as.is_some() {
                save_as(k, t.clone())?
            }
            if matches!(cmd, Edit(_)) {
                if o.save_as.is_none() {
                    return gallery(k, t);
                }
                return Ok(());
            }
            if matches!(cmd, Preview(_)) && o.live.is_none() {
                let mut file = tempfile::Builder::new().suffix(".png").tempfile()?;
                image::open(model::wall(&t)?)?.write_to(&mut file, image::ImageFormat::Png)?;
                let p = if let Some(out) = &o.out {
                    file.persist_noclobber(out)?;
                    out.clone()
                } else {
                    file.keep()?.1
                };
                println!("{}", p.display());
                return Ok(());
            }
            if let Some(n) = o.live {
                ensure!(
                    (1..=300).contains(&n) && matches!(cmd, Preview(_)),
                    "Use preview --live 1..300"
                )
            }
            let action = if o.live.is_some() {
                "preview"
            } else if o.scheduled {
                "scheduled"
            } else {
                "apply"
            };
            let path = session::switch(action, Some((k, t.clone())), None)?;
            let changed = o.original || o.auto || o.wallpaper.is_some() || !o.set.is_empty();
            if matches!(cmd, Apply(_)) && changed && !o.eco && o.save_as.is_none() {
                model::remember(k, &t)?
            }
            if let Some(n) = o.live {
                std::thread::sleep(std::time::Duration::from_secs(n));
                session::switch("rollback", None, path.as_ref())?;
            }
            println!("{k}")
        }
    }
    Ok(())
}
#[cfg(test)]
#[test]
fn the_files_are_found_where_the_program_is() {
    let tmp = tempfile::tempdir().unwrap();
    let files = |dir: &str| {
        let dir = tmp.path().join(dir);
        fs::create_dir_all(dir.join("qml")).unwrap();
        fs::write(dir.join("qml/Desktop.qml"), "").unwrap();
        dir
    };
    let program = tmp.path().join("code/target/release/hytheme");
    let built_in = tmp.path().join("built-in");
    assert_eq!(files_of(&program, &built_in), None);
    files("built-in");
    assert_eq!(files_of(&program, &built_in), Some(built_in.clone()));
    // The checkout was moved after the build.
    let checkout = files("code");
    assert_eq!(files_of(&program, &built_in), Some(checkout));
    let installed = files("code/target/share/hyprcus");
    assert_eq!(files_of(&program, &built_in), Some(installed));
    // `watch` and `keep` run on while an upgrade replaces the program.
    for name in ["/usr/bin/hytheme", "/usr/bin/hytheme (deleted)"] {
        assert_eq!(in_use(name.into()), Path::new("/usr/bin/hytheme"));
    }
}
