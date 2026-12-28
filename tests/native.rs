use std::{fs, process::Command};
fn cli(dir: &std::path::Path, args: &[&str], success: bool) -> String {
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
