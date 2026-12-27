// The installer and the uninstaller, run in a home folder of their own with a stand-in cargo.
use std::{
    fs,
    os::unix::fs::{PermissionsExt, symlink},
    path::{Path, PathBuf},
    process::{Command, Output},
};

mod common;

const CHECKOUT: &str = env!("CARGO_MANIFEST_DIR");
const PROGRAM: &str = "home/.local/bin/hytheme";
const FILES: &str = "home/.local/share/hyprcus";
const ENTRY: &str = "home/.local/share/applications/io.github.Zolb646.Hyprcus.desktop";
// Most tests only look at where things go, so a script that notes its orders will do.
const BUILT: &str = "echo \"$*\" >>\"$HOME/orders\"\n";

struct Home(tempfile::TempDir);
impl Home {
    fn new() -> Self {
        let home = Home(tempfile::tempdir().unwrap());
        home.tool(
            "cargo",
            "mkdir -p \"$CARGO_TARGET_DIR/release\"\n\
             cp \"${0%/*}/built\" \"$CARGO_TARGET_DIR/release/hytheme\"\n",
        );
        home.tool("built", BUILT);
        home
    }
    fn path(&self, p: &str) -> PathBuf {
        self.0.path().join(p)
    }
    fn write(&self, p: &str, text: &str) -> PathBuf {
        let path = self.path(p);
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::write(&path, text).unwrap();
        path
    }
    fn tool(&self, name: &str, body: &str) {
        self.program(&format!("tools/{name}"), body);
    }
    fn program(&self, p: &str, body: &str) {
        let path = self.path(p);
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        common::script(&path, body);
    }
    fn command(&self, program: impl AsRef<Path>) -> Command {
        let mut cmd = Command::new(program.as_ref());
        // Nothing of the desktop these tests run on may leak in.
        cmd.env_clear()
            .env("HOME", self.path("home"))
            .env(
                "PATH",
                format!("{}:/usr/bin:/bin", self.path("tools").display()),
            )
            .env("CARGO_TARGET_DIR", self.path("target"));
        cmd
    }
    fn install(&self) -> Output {
        let script = Path::new(CHECKOUT).join("install");
        self.command(script).output().unwrap()
    }
    fn uninstall(&self) -> Command {
        self.command(self.path(FILES).join("uninstall"))
    }
    fn names(&self, dir: &str) -> Vec<String> {
        let mut names: Vec<String> = fs::read_dir(self.path(dir))
            .unwrap()
            .map(|entry| entry.unwrap().file_name().into_string().unwrap())
            .collect();
        names.sort();
        names
    }
}
fn good(out: Output) -> String {
    let err = String::from_utf8_lossy(&out.stderr);
    assert!(out.status.success(), "{err}");
    String::from_utf8(out.stdout).unwrap()
}
/// Install, and make sure no later step can write through a link into the checkout.
fn installed(home: &Home) {
    good(home.install());
    assert!(!home.path(PROGRAM).is_symlink(), "a link into the checkout");
}

#[test]
fn an_installed_copy_does_not_need_the_checkout() {
    let home = Home::new();
    fs::copy(env!("CARGO_BIN_EXE_hytheme"), home.path("tools/built")).unwrap();
    installed(&home);
    let files = home.path(FILES).canonicalize().unwrap();
    let catalog = home.command(home.path(PROGRAM)).arg("catalog").output();
    let rows: serde_json::Value = serde_json::from_str(&good(catalog.unwrap())).unwrap();
    assert!(rows.as_array().unwrap().len() >= 7);
    for row in rows.as_array().unwrap() {
        for picture in [&row["image"], &row["theme"]["wallpaper"]] {
            let picture = Path::new(picture.as_str().unwrap());
            assert!(
                picture.starts_with(&files) && picture.is_file(),
                "{picture:?}"
            );
        }
    }
    let entry = fs::read_to_string(home.path(ENTRY)).unwrap();
    for line in [
        format!("Exec=\"{}\" gallery", home.path(PROGRAM).display()),
        format!("Icon={}/assets/hyprcus.svg", home.path(FILES).display()),
    ] {
        assert!(entry.lines().any(|l| l == line), "{line}\n{entry}");
    }
}
#[test]
fn installing_again_replaces_the_copy_and_nothing_else() {
    let home = Home::new();
    installed(&home);
    home.write(&format!("{FILES}/qml/Gone.qml"), "");
    home.write(PROGRAM, "an older build");
    home.write("home/.local/share/hytheme/themes/mine/theme.json", "{}");
    installed(&home);
    assert!(!home.path(FILES).join("qml/Gone.qml").exists());
    assert_eq!(
        fs::read(home.path(PROGRAM)).unwrap(),
        fs::read(home.path("tools/built")).unwrap()
    );
    // Nothing is left over from the exchange.
    assert_eq!(home.names("home/.local/bin"), ["hytheme"]);
    assert_eq!(
        home.names("home/.local/share"),
        ["applications", "hyprcus", "hytheme"]
    );
}
#[test]
fn the_installer_leaves_other_programs_alone() {
    for taken in [PROGRAM, "home/.local/share/hyprcus/notes.txt"] {
        let home = Home::new();
        home.write(taken, "mine");
        let out = home.install();
        let err = String::from_utf8_lossy(&out.stderr);
        assert!(!out.status.success(), "{taken}");
        assert!(err.contains("Refusing to replace"), "{taken}: {err}");
        assert_eq!(fs::read_to_string(home.path(taken)).unwrap(), "mine");
        assert!(!home.path(ENTRY).exists(), "{taken}");
    }
    let home = Home::new();
    let other = home.write("other/hytheme", "mine");
    fs::create_dir_all(home.path("home/.local/bin")).unwrap();
    symlink(&other, home.path(PROGRAM)).unwrap();
    assert!(!home.install().status.success());
    assert_eq!(fs::read_link(home.path(PROGRAM)).unwrap(), other);
}
#[test]
fn a_link_into_an_old_checkout_is_replaced() {
    // Up to 0.2 the program was a link. Without the checkout it leads nowhere.
    for there in [true, false] {
        let home = Home::new();
        if there {
            home.write("old/qml/Desktop.qml", "");
            home.write("old/target/release/hytheme", "old build");
            symlink("target/release/hytheme", home.path("old/hytheme")).unwrap();
        }
        fs::create_dir_all(home.path("home/.local/bin")).unwrap();
        symlink(home.path("old/hytheme"), home.path(PROGRAM)).unwrap();
        home.write(ENTRY, "[Desktop Entry]\nExec=\"/old/hytheme\" gallery\n");
        installed(&home);
        let entry = fs::read_to_string(home.path(ENTRY)).unwrap();
        assert!(!entry.contains("/old/"), "{entry}");
        if there {
            let old = fs::read_to_string(home.path("old/target/release/hytheme"));
            assert_eq!(old.unwrap(), "old build");
        }
    }
}
#[test]
fn a_package_holds_the_final_paths() {
    let home = Home::new();
    good(home.command(home.path("tools/cargo")).output().unwrap());
    // Packages build in a step of their own.
    home.tool("cargo", "exit 1\n");
    good(
        home.command("/bin/sh")
            .args(["-c", "umask 077; exec \"$0\""])
            .arg(Path::new(CHECKOUT).join("install"))
            .env("DESTDIR", home.path("package"))
            .env("PREFIX", "/opt/hyprcus-test")
            .output()
            .unwrap(),
    );
    let put = home.path("package/opt/hyprcus-test");
    let desktop = "share/applications/io.github.Zolb646.Hyprcus.desktop";
    let entry = fs::read_to_string(put.join(desktop)).unwrap();
    for line in [
        "Exec=\"/opt/hyprcus-test/bin/hytheme\" gallery",
        "Icon=/opt/hyprcus-test/share/hyprcus/assets/hyprcus.svg",
    ] {
        assert!(entry.lines().any(|l| l == line), "{line}\n{entry}");
    }
    let mode = |p: &str| put.join(p).metadata().unwrap().permissions().mode() & 0o777;
    for p in [
        "bin",
        "bin/hytheme",
        "share/applications",
        "share/hyprcus",
        "share/hyprcus/qml",
        "share/hyprcus/chrome-color",
    ] {
        assert_eq!(mode(p), 0o755, "{p}");
    }
    for p in [
        desktop,
        "share/hyprcus/qml/Desktop.qml",
        "share/hyprcus/themes/stillwater/theme.json",
    ] {
        assert_eq!(mode(p), 0o644, "{p}");
    }
    // A package manager removes its files by itself.
    assert!(!put.join("share/hyprcus/uninstall").exists());
    assert!(!home.path("home").exists(), "a package wrote to the home");
}
#[test]
fn uninstalling_keeps_the_users_own_themes() {
    let home = Home::new();
    installed(&home);
    let mine = home.write("home/.local/share/hytheme/themes/mine/theme.json", "{}");
    // On a running desktop the theme comes off first. While that fails nothing is removed.
    home.program(PROGRAM, "exit 1\n");
    let live = |home: &Home| {
        home.uninstall()
            .env("HYPRLAND_INSTANCE_SIGNATURE", "test")
            .output()
            .unwrap()
    };
    assert!(!live(&home).status.success());
    assert!(home.path(PROGRAM).is_file() && home.path(FILES).is_dir());
    home.program(PROGRAM, BUILT);
    let said = good(live(&home));
    let orders = fs::read_to_string(home.path("home/orders")).unwrap();
    assert_eq!(orders.trim(), "reset");
    for gone in [PROGRAM, FILES, ENTRY] {
        assert!(!home.path(gone).exists(), "{gone}");
    }
    assert!(mine.is_file());
    assert!(said.contains("home/.local/share/hytheme"), "{said}");
}
#[test]
fn the_uninstaller_does_not_touch_a_checkout() {
    for place in ["code/Hyprcus", "code/share/hyprcus"] {
        let home = Home::new();
        home.write(&format!("{place}/Cargo.toml"), "");
        home.write(&format!("{place}/qml/Desktop.qml"), "");
        let script = home.path(place).join("uninstall");
        fs::copy(Path::new(CHECKOUT).join("uninstall"), &script).unwrap();
        let out = home.command("/bin/sh").arg(script).output().unwrap();
        assert!(!out.status.success(), "{place}");
        assert_eq!(home.names(place), ["Cargo.toml", "qml", "uninstall"]);
    }
}
