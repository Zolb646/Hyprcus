use std::{
    fs,
    path::{Path, PathBuf},
    process::Command,
};

mod common;

fn cli(dir: &Path, args: &[&str], success: bool) -> String {
    let out = Command::new(env!("CARGO_BIN_EXE_hytheme"))
        .env("HYTHEME_HOME", dir.join("data"))
        .current_dir(dir)
        .args(args)
        .output()
        .unwrap();
    assert_eq!(
        out.status.success(),
        success,
        "{:?} {}",
        args,
        String::from_utf8_lossy(&out.stderr)
    );
    String::from_utf8(out.stdout).unwrap()
}
#[test]
fn a_relative_data_folder_is_refused() {
    // The shell works in the home folder, where the same path would lead somewhere else.
    let dir = tempfile::tempdir().unwrap();
    let out = Command::new(env!("CARGO_BIN_EXE_hytheme"))
        .env("HYTHEME_HOME", "data")
        .current_dir(dir.path())
        .args(["create", "mine"])
        .output()
        .unwrap();
    let err = String::from_utf8(out.stderr).unwrap();
    assert!(!out.status.success(), "a relative path was accepted");
    assert!(err.contains("HYTHEME_HOME"), "{err}");
    assert!(!dir.path().join("data").exists());
}
#[test]
fn round_trip() {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    let initial: serde_json::Value = serde_json::from_str(&cli(p, &["catalog"], true)).unwrap();
    let presets = initial.as_array().unwrap();
    let lake = presets
        .iter()
        .find(|row| row["key"] == "stillwater")
        .unwrap();
    assert!(std::path::Path::new(lake["theme"]["wallpaper"].as_str().unwrap()).is_file());
    cli(p, &["create", "base"], true);
    cli(p, &["create", "base"], false);
    cli(
        p,
        &["edit", "base", "--set", "rounding=18", "--save-as", "mine"],
        true,
    );
    cli(p, &["export", "mine", "copy"], true);
    cli(p, &["import", "copy"], true);
    cli(p, &["import", "copy"], false);
    let rows: serde_json::Value = serde_json::from_str(&cli(p, &["catalog"], true)).unwrap();
    assert_eq!(rows.as_array().unwrap().len(), presets.len() + 3);
    assert_eq!(
        rows.as_array()
            .unwrap()
            .iter()
            .find(|x| x["key"] == "copy")
            .unwrap()["theme"]["rounding"],
        18
    );
}
#[test]
fn bad_input() {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    cli(p, &["create", "base"], true);
    for pair in [
        "layout=tile\nexec = bad",
        "alpha=2",
        "quick=[]",
        "border=-1",
        "foo=true",
        "font=\n",
        "palette=[]",
        "speed=NaN",
        "dock_size=10",
        "dock_zoom=250",
        "dock_zoom=1.5",
        "dock_dots=maybe",
        "island_announce=maybe",
    ] {
        cli(
            p,
            &["edit", "base", "--set", pair, "--save-as", "bad"],
            false,
        );
    }
    fs::create_dir(p.join("bad")).unwrap();
    for doc in [
        r#"{"wallpaper":"../outside.png"}"#,
        r#"{"extends":"../outside"}"#,
        r#"{"version":42}"#,
    ] {
        fs::write(p.join("bad/theme.json"), doc).unwrap();
        cli(p, &["import", "bad"], false);
    }
}
#[test]
fn schedule() {
    let d = tempfile::tempdir().unwrap();
    let p = d.path();
    for key in ["base", "day"] {
        cli(p, &["create", key], true);
    }
    cli(
        p,
        &[
            "schedule",
            "--day",
            "day",
            "--night",
            "base",
            "--workspace",
            "3=base",
        ],
        true,
    );
    assert!(
        fs::read_to_string(p.join("data/schedule.json"))
            .unwrap()
            .contains("base")
    );
    cli(
        p,
        &["schedule", "--day", "missing", "--night", "base"],
        false,
    );
    // Saving it again leaves nothing else behind.
    cli(p, &["schedule", "--day", "base", "--night", "base"], true);
    let mut names: Vec<_> = fs::read_dir(p.join("data"))
        .unwrap()
        .map(|f| f.unwrap().file_name().into_string().unwrap())
        .collect();
    names.sort();
    assert_eq!(names, ["schedule.json", "themes"]);
}

#[test]
fn island_settings_and_palette_modes() {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    for field in [
        "island=invalid",
        "island_size=10",
        "island_content=bad",
        "island_motion=instant",
        "color_mode=bad",
    ] {
        cli(
            p,
            &["edit", "stillwater", "--set", field, "--save-as", "invalid"],
            false,
        );
    }
    cli(
        p,
        &[
            "edit",
            "stillwater",
            "--set",
            "island=bottom",
            "--set",
            "island_size=115",
            "--set",
            "color_mode=automatic",
            "--save-as",
            "night",
        ],
        true,
    );
    let theme: serde_json::Value =
        serde_json::from_slice(&fs::read(p.join("data/themes/night/theme.json")).unwrap()).unwrap();
    assert_eq!(theme["island"], "bottom");
    assert_eq!(theme["island_size"], 115);
    assert_eq!(theme["color_mode"], "automatic");
    assert_ne!(theme["palette"][0], "#081c28");
    cli(p, &["sync"], false);
}

#[test]
fn managed_themes_keep_external_edits() {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    let state = p.join(".local/share/hytheme");
    let generation = state.join("gen-test");
    fs::create_dir_all(&generation).unwrap();
    fs::write(
        state.join("session.json"),
        serde_json::json!({"stack":[generation]}).to_string(),
    )
    .unwrap();
    let sync = |color: &str| {
        fs::write(
            generation.join("theme.json"),
            serde_json::json!({"palette":["#010101","#202020","#fefefe",color,"#808080"]})
                .to_string(),
        )
        .unwrap();
        assert!(
            Command::new(env!("CARGO_BIN_EXE_hytheme"))
                .arg("sync")
                .env("HOME", p)
                .env_remove("HYTHEME_HOME")
                .status()
                .unwrap()
                .success()
        );
    };
    sync("#123456");
    let file = p.join(".t3/userdata/themes/hyprcus-desktop.json");
    assert!(fs::read_to_string(&file).unwrap().contains("#123456"));
    sync("#102030");
    assert!(fs::read_to_string(&file).unwrap().contains("#102030"));
    fs::write(&file, "external edit").unwrap();
    sync("#654321");
    assert_eq!(fs::read_to_string(file).unwrap(), "external edit");
    assert!(
        fs::read_to_string(p.join(".config/zed/themes/hyprcus-desktop.json"))
            .unwrap()
            .contains("#654321")
    );
}

#[test]
fn chrome_setup_only_registers_chrome() {
    let dir = tempfile::tempdir().unwrap();
    let home = dir.path();
    let data = home.join(".local/share/hytheme");
    let generation = data.join("gen-test");
    fs::create_dir_all(&generation).unwrap();
    fs::write(
        data.join("session.json"),
        serde_json::json!({"stack":[generation]}).to_string(),
    )
    .unwrap();
    fs::write(
        generation.join("theme.json"),
        serde_json::json!({"palette":["#010203","#202020","#fefefe","#123456","#808080"]})
            .to_string(),
    )
    .unwrap();
    let prepare = || {
        Command::new(env!("CARGO_BIN_EXE_hytheme"))
            .args(["chrome", "--prepare"])
            .env("HOME", home)
            .env_remove("HYTHEME_HOME")
            .output()
            .unwrap()
    };
    let result = prepare();
    assert!(result.status.success());
    assert_eq!(
        String::from_utf8(result.stdout).unwrap().trim(),
        data.join("chrome").to_str().unwrap()
    );
    let file = data.join("chrome/manifest.json");
    let manifest: serde_json::Value = serde_json::from_slice(&fs::read(&file).unwrap()).unwrap();
    assert_eq!(
        manifest["theme"]["colors"]["frame"],
        serde_json::json!([1, 2, 3])
    );
    for folder in [".t3", ".config", ".vscode"] {
        assert!(!home.join(folder).exists())
    }
    fs::write(&file, "local changes").unwrap();
    assert!(!prepare().status.success());
    assert_eq!(fs::read_to_string(file).unwrap(), "local changes");
}

#[test]
fn create_from_wallpaper() {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    let lake = concat!(env!("CARGO_MANIFEST_DIR"), "/themes/stillwater/lake.png");
    cli(p, &["create", "shore", "--wallpaper", lake], true);
    cli(p, &["create", "plain"], true);
    cli(p, &["create", "lost", "--wallpaper", "none.png"], false);
    let rows: serde_json::Value = serde_json::from_str(&cli(p, &["catalog"], true)).unwrap();
    let theme = |key: &str| {
        let rows = rows.as_array().unwrap();
        rows.iter().find(|x| x["key"] == key).unwrap()["theme"].clone()
    };
    let shore = theme("shore");
    assert_eq!(shore["shell"], "notch");
    assert_eq!(shore["color_mode"], "automatic");
    assert_ne!(shore["palette"], theme("plain")["palette"]);
    assert!(std::path::Path::new(shore["wallpaper"].as_str().unwrap()).starts_with(p));
    assert_eq!(theme("stillwater")["shell"], "classic");
}

#[test]
fn notch_edges() {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    let theme = |key: &str| {
        let rows: serde_json::Value = serde_json::from_str(&cli(p, &["catalog"], true)).unwrap();
        let rows = rows.as_array().unwrap();
        rows.iter().find(|x| x["key"] == key).unwrap()["theme"].clone()
    };
    cli(p, &["create", "plain"], true);
    assert_eq!(theme("plain")["edge"], "top");
    for edge in ["top", "bottom", "left", "right"] {
        let set = format!("edge={edge}");
        let (made, edited) = (format!("made-{edge}"), format!("edited-{edge}"));
        cli(p, &["create", &made, "--set", &set], true);
        cli(
            p,
            &["edit", "plain", "--set", &set, "--save-as", &edited],
            true,
        );
        for key in [made, edited] {
            assert_eq!(theme(&key)["edge"], edge);
            assert_eq!(theme(&key)["shell"], "notch");
        }
    }
    cli(p, &["create", "bad", "--set", "edge=middle"], false);
    cli(p, &["create", "bad", "--set", "side=left"], false);
    cli(
        p,
        &["edit", "plain", "--set", "edge=middle", "--save-as", "bad"],
        false,
    );
    // A package written before notches could move has no edge and stays at the top.
    let old = p.join("old");
    fs::create_dir(&old).unwrap();
    fs::write(
        old.join("theme.json"),
        r#"{"version":1,"name":"Old","shell":"notch"}"#,
    )
    .unwrap();
    cli(p, &["import", "old"], true);
    assert_eq!(theme("old")["edge"], "top");
}

#[test]
fn interface_colors_come_from_the_theme() {
    let dir = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("qml");
    for file in fs::read_dir(dir).unwrap() {
        let path = file.unwrap().path();
        if path.extension().is_none_or(|e| e != "qml") {
            continue;
        }
        // Look holds the fallback palette; Backdrop paints wallpapers.
        if ["Look.qml", "Backdrop.qml"]
            .iter()
            .any(|n| path.ends_with(n))
        {
            continue;
        }
        let text = fs::read_to_string(&path).unwrap();
        for part in text.split("\"#").skip(1) {
            let digits = part.bytes().take_while(u8::is_ascii_hexdigit).count();
            assert!(
                digits < 3,
                "{} has a fixed color: #{part:.8}",
                path.display()
            );
        }
    }
}

#[test]
fn saved_changes_stay_with_the_theme() {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    let row = |key: &str| -> serde_json::Value {
        let rows: Vec<serde_json::Value> =
            serde_json::from_str(&cli(p, &["catalog"], true)).unwrap();
        rows.into_iter().find(|r| r["key"] == key).unwrap()
    };
    let before = row("stillwater");
    assert_eq!(before["changed"], false);
    assert_eq!(before["theme"]["dock_mode"], "hide");
    let tweaks = p.join("data/tweaks");
    fs::create_dir_all(&tweaks).unwrap();
    let file = tweaks.join("stillwater.json");
    fs::write(&file, r#"{"dock":"bottom","rounding":19}"#).unwrap();
    let after = row("stillwater");
    assert_eq!(after["changed"], true);
    assert_eq!(after["theme"]["dock"], "bottom");
    assert_eq!(after["theme"]["rounding"], 19);
    assert_eq!(after["theme"]["name"], before["theme"]["name"]);
    // Picking another picture for a theme must not take its own one off the list.
    let picture = p.join("mine.png");
    image::RgbImage::new(16, 16).save(&picture).unwrap();
    let own = serde_json::json!({"wallpaper": picture});
    fs::write(&file, own.to_string()).unwrap();
    // Pictures in a folder are offered only when they can fill a screen.
    let folder = p.join("data/wallpapers");
    fs::create_dir_all(&folder).unwrap();
    for (name, w, h) in [("wide.png", 1280, 720), ("strip.png", 1920, 44)] {
        image::RgbImage::new(w, h).save(folder.join(name)).unwrap();
    }
    let pictures: Vec<String> = serde_json::from_str(&cli(p, &["pictures"], true)).unwrap();
    assert!(pictures.iter().any(|x| x.ends_with("/wallpapers/wide.png")));
    assert!(!pictures.iter().any(|x| x.ends_with("/strip.png")));
    assert!(pictures.iter().any(|x| x.ends_with("/mine.png")));
    assert!(pictures.iter().any(|x| x.ends_with("/stillwater/lake.png")));
    // Changes that no longer fit must not make the theme unusable.
    fs::write(&file, r#"{"dock":"ceiling"}"#).unwrap();
    assert_eq!(row("stillwater")["theme"], before["theme"]);
    // A new theme does not pick up changes left by an old one of the same name.
    fs::write(tweaks.join("fresh.json"), r#"{"dock":"bottom"}"#).unwrap();
    cli(p, &["create", "fresh"], true);
    assert_eq!(row("fresh")["theme"]["dock"], "off");
}

#[test]
fn only_one_place_in_the_shell_gives_hyprland_orders() {
    // Hyprland takes orders in two languages, so a second place would work on half of them.
    let mut places = vec![];
    for (path, text) in shell_files() {
        for line in text.lines() {
            if line.contains("Hyprland.dispatch(") || line.contains("hyprctl dispatch") {
                places.push(format!("{}: {}", path.display(), line.trim()));
            }
        }
    }
    assert_eq!(places.len(), 1, "{places:#?}");
}

/// Every QML file with its text.
fn shell_files() -> Vec<(PathBuf, String)> {
    fs::read_dir(Path::new(env!("CARGO_MANIFEST_DIR")).join("qml"))
        .unwrap()
        .map(|file| file.unwrap().path())
        .filter(|path| path.extension().is_some_and(|e| e == "qml"))
        .map(|path| (path.clone(), fs::read_to_string(&path).unwrap()))
        .collect()
}
/// The characters a TrueType font has pictures for, read from its cmap table (format 4).
fn characters(font: &[u8]) -> Vec<usize> {
    let short = |at: usize| usize::from(u16::from_be_bytes([font[at], font[at + 1]]));
    let long = |at: usize| (short(at) << 16) | short(at + 2);
    let cmap = (0..short(4))
        .map(|i| 12 + 16 * i)
        .find(|&record| &font[record..record + 4] == b"cmap")
        .map(|record| long(record + 8))
        .unwrap();
    let table = (0..short(cmap + 2))
        .map(|i| cmap + long(cmap + 8 + 8 * i))
        .find(|&table| short(table) == 4)
        .unwrap();
    let ends = short(table + 6);
    (0..ends)
        .step_by(2)
        .flat_map(|i| short(table + 16 + ends + i)..=short(table + 14 + i))
        .collect()
}
#[test]
fn the_icons_come_with_the_shell() {
    let font = Path::new(env!("CARGO_MANIFEST_DIR")).join("qml/Symbols.ttf");
    let have = characters(&fs::read(font).unwrap());
    let mut used = 0;
    for (path, text) in shell_files() {
        let name = path.display();
        // Few desktops have the full font, and without it every icon is an empty box.
        assert!(!text.contains("Material Symbols"), "{name}");
        // assets/symbols.py finds icons only in their \uXXXX form.
        let bare = |c: char| ('\u{e000}'..='\u{f8ff}').contains(&c);
        assert!(!text.contains(bare), "{name}");
        for code in text.split("\\u").skip(1) {
            let Some(code) = code
                .get(..4)
                .and_then(|c| usize::from_str_radix(c, 16).ok())
            else {
                continue;
            };
            if code >= 0xe000 {
                used += 1;
                assert!(
                    have.contains(&code),
                    "{name}: run assets/symbols.py for {code:x}"
                );
            }
        }
    }
    assert!(used > 30, "{used}");
}
#[test]
fn a_lost_picture_costs_only_that_choice() {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    fs::create_dir_all(p.join("data/tweaks")).unwrap();
    let wallpaper = |saved: &str| {
        let own = serde_json::json!({"wallpaper": saved, "rounding": 27});
        fs::write(p.join("data/tweaks/stillwater.json"), own.to_string()).unwrap();
        let rows: serde_json::Value = serde_json::from_str(&cli(p, &["catalog"], true)).unwrap();
        let rows = rows.as_array().unwrap();
        let theme = &rows.iter().find(|r| r["key"] == "stillwater").unwrap()["theme"];
        assert_eq!(theme["rounding"], 27, "{saved}");
        PathBuf::from(theme["wallpaper"].as_str().unwrap())
    };
    let themes = Path::new(env!("CARGO_MANIFEST_DIR")).join("themes");
    // The checkout it was chosen from is gone, but the program still has that picture.
    assert_eq!(
        wallpaper("/gone/Hyprcus/themes/rosenberg/wallpaper.jpg"),
        themes.join("rosenberg/wallpaper.jpg")
    );
    // The user deleted their own picture. The theme shows the one it came with.
    assert!(wallpaper("/gone/holiday.jpg").starts_with(themes.join("stillwater")));
}
/// A theme in use, left by an older version: it has no files for terminals.
fn in_use(components: serde_json::Value) -> tempfile::TempDir {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    let rows: serde_json::Value = serde_json::from_str(&cli(p, &["catalog"], true)).unwrap();
    let mut theme = rows
        .as_array()
        .unwrap()
        .iter()
        .find(|row| row["key"] == "stillwater")
        .unwrap()["theme"]
        .clone();
    theme["components"] = components;
    let generation = p.join("data/gen-old");
    fs::create_dir_all(&generation).unwrap();
    fs::create_dir(p.join("bin")).unwrap();
    fs::write(generation.join("theme.json"), theme.to_string()).unwrap();
    fs::write(
        p.join("data/session.json"),
        serde_json::json!({"stack": [&generation]}).to_string(),
    )
    .unwrap();
    dir
}
/// A stand-in for a terminal. It prints its version, or else what it was given, one per line.
fn install(dir: &Path, app: &str, version: &str) {
    common::script(
        &dir.join("bin").join(app),
        &format!(
            "[ \"$1\" = --version ] && echo '{app} version: {version} (x)' && exit\nprintf '%s\\n' \"$@\"\n"
        ),
    );
}
/// What `hytheme launch NAME -e top` gives the terminal, or what it says when none opens.
fn launch(dir: &Path, name: &str, choice: &str) -> Result<Vec<String>, String> {
    let out = Command::new(env!("CARGO_BIN_EXE_hytheme"))
        .env("HYTHEME_HOME", dir.join("data"))
        .env("PATH", dir.join("bin"))
        .env("TERMINAL", choice)
        .args(["launch", name, "-e", "top"])
        .output()
        .unwrap();
    if !out.status.success() {
        return Err(String::from_utf8(out.stderr).unwrap());
    }
    Ok(String::from_utf8(out.stdout)
        .unwrap()
        .lines()
        .map(String::from)
        .collect())
}

#[test]
fn terminals_keep_the_users_settings_and_take_the_themes_colors() {
    let dir = in_use(serde_json::json!({}));
    let p = dir.path();
    for (app, version, wanted, unwanted) in [
        ("foot", "1.22.3", "colors.background=081c28", "cursor"),
        ("foot", "1.22.3", "colors.bright7=", "initial"),
        (
            "foot",
            "1.25.0",
            "colors.cursor=081c28 ffd19a",
            "colors-dark",
        ),
        (
            "foot",
            "1.25.0",
            "main.initial-color-theme=1",
            "colors-dark",
        ),
        (
            "foot",
            "1.29.0",
            "colors-dark.background=081c28",
            "colors.b",
        ),
        (
            "foot",
            "1.29.0",
            "main.initial-color-theme=dark",
            "colors.b",
        ),
        ("kitty", "0.51.1", "background=#081c28", "colors."),
        ("kitty", "0.51.1", "color15=#", "colors."),
        ("ghostty", "1.4.0", "--background=#081c28", "colors."),
        ("ghostty", "1.4.0", "--palette=15=#", "colors."),
        (
            "alacritty",
            "0.17.0",
            "colors.primary.background=\"#081c28\"",
            "colors-dark",
        ),
        (
            "alacritty",
            "0.17.0",
            "colors.cursor.cursor=\"#ffd19a\"",
            "colors-dark",
        ),
        (
            "alacritty",
            "0.17.0",
            "colors.bright.white=\"#",
            "colors-dark",
        ),
    ] {
        install(p, app, version);
        let given = launch(p, app, "").unwrap();
        assert!(
            given.iter().any(|a| a.starts_with(wanted)),
            "{wanted}: {given:?}"
        );
        assert!(
            !given
                .iter()
                .any(|a| a.starts_with(unwanted) || a.contains(&format!(".{unwanted}"))),
            "{app} {version}: {given:?}"
        );
        // A file of ours in place of theirs would drop their font, keys and padding.
        assert!(
            !given
                .iter()
                .any(|a| a == "-c" || a.starts_with("--config") || a.contains("font")),
            "{given:?}"
        );
        assert_eq!(given[given.len() - 2..], ["-e", "top"]);
    }
    // A theme may give one terminal colors of its own, or leave it alone. It opens either way.
    let dir = in_use(serde_json::json!({
        "foot": {"palette": ["#101112", "#202122", "#f0f1f2", "#a0c0e0", "#e0c0a0"]},
        "kitty": {"enabled": false},
    }));
    install(dir.path(), "foot", "1.29.0");
    install(dir.path(), "kitty", "0.51.1");
    let given = launch(dir.path(), "foot", "").unwrap();
    assert!(
        given.contains(&"colors-dark.background=101112".to_string()),
        "{given:?}"
    );
    assert_eq!(launch(dir.path(), "kitty", "").unwrap(), ["-e", "top"]);
}

#[test]
fn the_terminal_button_opens_a_terminal_the_user_has() {
    let dir = in_use(serde_json::json!({}));
    let p = dir.path();
    let said = launch(p, "terminal", "foot").unwrap_err();
    for name in ["foot", "kitty", "ghostty", "alacritty", "TERMINAL"] {
        assert!(said.contains(name), "{name}: {said}");
    }
    install(p, "alacritty", "0.17.0");
    install(p, "kitty", "0.51.1");
    install(p, "xterm", "390");
    // Without a choice, or with one that is gone, the first one Hyprcus knows.
    for choice in ["", "foot"] {
        let given = launch(p, "terminal", choice).unwrap();
        assert!(
            given.contains(&"background=#081c28".to_string()),
            "{choice}: {given:?}"
        );
    }
    let path = p.join("bin/alacritty");
    for choice in ["alacritty", path.to_str().unwrap()] {
        let given = launch(p, "terminal", choice).unwrap();
        assert!(
            given.contains(&"colors.primary.background=\"#081c28\"".to_string()),
            "{choice}: {given:?}"
        );
    }
    // One it does not know opens the way the user set it up.
    assert_eq!(launch(p, "terminal", "xterm").unwrap(), ["-e", "top"]);
}
