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
    cli(
        p,
        &["edit", "glass", "--set", "rounding=18", "--save-as", "mine"],
        true,
    );
    cli(p, &["export", "mine", "copy"], true);
    cli(p, &["import", "copy"], true);
    cli(p, &["import", "copy"], false);
    let rows: serde_json::Value = serde_json::from_str(&cli(p, &["catalog"], true)).unwrap();
    assert_eq!(rows.as_array().unwrap().len(), 10);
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
    for pair in [
        "layout=tile\nexec = bad",
        "alpha=2",
        "quick=[]",
        "border=-1",
        "foo=true",
        "font=\n",
        "palette=[]",
        "speed=NaN",
    ] {
        cli(
            p,
            &["edit", "void", "--set", pair, "--save-as", "bad"],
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
    cli(
        p,
        &[
            "schedule",
            "--day",
            "zen",
            "--night",
            "void",
            "--workspace",
            "3=glass",
        ],
        true,
    );
    assert!(
        fs::read_to_string(p.join("data/schedule.json"))
            .unwrap()
            .contains("glass")
    );
    cli(
        p,
        &["schedule", "--day", "missing", "--night", "void"],
        false,
    );
}
