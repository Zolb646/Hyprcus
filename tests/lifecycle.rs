// Theme switches against a stand-in compositor: a socket that answers like Hyprland and
// scripts named `qs` and `Hyprland`. No desktop is needed, so failure cases can be tested too.
use std::{
    fs,
    io::{Read, Write},
    os::unix::{fs::PermissionsExt, net::UnixListener},
    path::{Path, PathBuf},
    process::{Command, Output},
    sync::{Arc, Mutex},
    thread::sleep,
    time::{Duration, Instant},
};

#[derive(Default)]
struct Desk {
    log: Vec<String>,
    // What Hyprland answers to a fragment, and what it lists under /configerrors.
    refuse: bool,
    errors: String,
    // The open windows, as /clients lists them. Empty means none.
    clients: String,
}
struct Rig {
    tmp: tempfile::TempDir,
    desk: Arc<Mutex<Desk>>,
}
fn script(path: &Path, body: &str) {
    fs::write(path, format!("#!/bin/sh\n{body}")).unwrap();
    fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
}
impl Rig {
    /// `provider` is what Hyprland names as its config provider. Before 0.55 it names none.
    fn new(version: &'static str, provider: &'static str) -> Self {
        let tmp = tempfile::tempdir().unwrap();
        let p = tmp.path();
        let hypr = p.join("run/hypr/test");
        for dir in ["home", "bin", "layers", "config/hypr"] {
            fs::create_dir_all(p.join(dir)).unwrap();
        }
        fs::create_dir_all(&hypr).unwrap();
        // The shell: it shows its two layers until it is told to stop.
        script(
            &p.join("bin/qs"),
            &format!(
                "dir=$(dirname \"$2\")\n[ -e {0}/broken ] && {{ echo no display; exit 1; }}\n\
                 echo \"HC_LUA=$HC_LUA\"\n: >{0}/layers/$HC_NS\ntrap 'rm -f {0}/layers/$HC_NS; exit 0' TERM\n\
                 while [ -d \"$dir\" ]; do sleep .05; done\n",
                p.display()
            ),
        );
        script(&p.join("bin/Hyprland"), "echo config ok\n");
        // Without systemd-run the shell is started directly.
        script(&p.join("bin/systemd-run"), "exit 1\n");
        let desk = Arc::new(Mutex::new(Desk::default()));
        let socket = UnixListener::bind(hypr.join(".socket.sock")).unwrap();
        let (state, layers) = (desk.clone(), p.join("layers"));
        std::thread::spawn(move || {
            for stream in socket.incoming() {
                let mut stream = stream.unwrap();
                let mut buf = vec![0; 65536];
                let n = stream.read(&mut buf).unwrap();
                let ask = String::from_utf8_lossy(&buf[..n]).into_owned();
                let mut desk = state.lock().unwrap();
                let answer = match ask.as_str() {
                    "/version" => format!("Hyprland {version} built from branch v{version}\n"),
                    "j/status" if provider.is_empty() => "unknown request".into(),
                    "j/status" => format!("{{\"configProvider\": \"{provider}\"}}"),
                    "/configerrors" => desk.errors.clone(),
                    "j/clients" if desk.clients.is_empty() => "[]".into(),
                    "j/clients" => desk.clients.clone(),
                    "/reload" => {
                        desk.errors.clear();
                        "ok".into()
                    }
                    "/layers" => fs::read_dir(&layers)
                        .unwrap()
                        .flatten()
                        .map(|f| {
                            let ns = f.file_name().into_string().unwrap();
                            format!("namespace: {ns}-bar, pid: 1\nnamespace: {ns}-wall, pid: 1\n")
                        })
                        .collect(),
                    _ if desk.refuse => {
                        desk.errors = "bad line".into();
                        "error: bad line".into()
                    }
                    _ => "ok".into(),
                };
                desk.log.push(ask);
                let _ = stream.write_all(answer.as_bytes());
            }
        });
        Rig { tmp, desk }
    }
    fn path(&self, p: &str) -> PathBuf {
        self.tmp.path().join(p)
    }
    fn run(&self, args: &[&str]) -> Output {
        Command::new(env!("CARGO_BIN_EXE_hytheme"))
            .args(args)
            .env("HOME", self.path("home"))
            .env("HYTHEME_HOME", self.path("data"))
            .env("XDG_CONFIG_HOME", self.path("config"))
            .env("XDG_RUNTIME_DIR", self.path("run"))
            .env("HYPRLAND_INSTANCE_SIGNATURE", "test")
            .env(
                "PATH",
                format!("{}:/usr/bin:/bin", self.path("bin").display()),
            )
            .output()
            .unwrap()
    }
    fn ok(&self, args: &[&str]) -> String {
        let out = self.run(args);
        assert!(
            out.status.success(),
            "{args:?}: {}",
            String::from_utf8_lossy(&out.stderr)
        );
        String::from_utf8(out.stdout).unwrap().trim().into()
    }
    fn fails(&self, args: &[&str]) -> String {
        let out = self.run(args);
        assert!(!out.status.success(), "{args:?} should fail");
        String::from_utf8(out.stderr).unwrap()
    }
    fn stack(&self) -> Vec<PathBuf> {
        let v: serde_json::Value =
            serde_json::from_slice(&fs::read(self.path("data/session.json")).unwrap()).unwrap();
        serde_json::from_value(v["stack"].clone()).unwrap()
    }
    fn generations(&self) -> Vec<PathBuf> {
        let mut dirs: Vec<PathBuf> = fs::read_dir(self.path("data"))
            .into_iter()
            .flatten()
            .flatten()
            .map(|e| e.path())
            .filter(|p| p.file_name().unwrap().to_str().unwrap().starts_with("gen-"))
            .collect();
        dirs.sort();
        dirs
    }
    fn take_log(&self) -> Vec<String> {
        std::mem::take(&mut self.desk.lock().unwrap().log)
    }
}
impl Drop for Rig {
    fn drop(&mut self) {
        // Stand-in shells stop when their folder disappears.
        for dir in self.generations() {
            let _ = fs::remove_dir_all(dir);
        }
    }
}
fn sent<'a>(log: &'a [String], start: &str) -> Vec<&'a str> {
    log.iter()
        .filter(|l| l.starts_with(start))
        .map(String::as_str)
        .collect()
}

#[test]
fn each_hyprland_gets_the_commands_it_understands() {
    // 0.55 and 0.56 read either language, so the version alone does not decide.
    for (version, provider) in [
        ("0.53.3", ""),
        ("0.55.0", "hyprlang"),
        ("0.55.0", "lua"),
        ("0.57.2", "lua"),
    ] {
        let rig = Rig::new(version, provider);
        rig.ok(&["apply", "stillwater"]);
        let log = rig.take_log();
        let (evals, keywords) = (sent(&log, "/eval "), sent(&log, "/keyword source "));
        let told = fs::read_to_string(rig.stack()[0].join("shell.log")).unwrap();
        let word = if provider == "lua" { "1" } else { "0" };
        assert_eq!(told.trim(), format!("HC_LUA={word}"), "{version}");
        if provider == "lua" {
            assert!(keywords.is_empty(), "{version}: {keywords:?}");
            let last = evals.last().unwrap();
            assert!(last.contains("dofile("), "{version}: {last}");
            assert!(last.contains("hypr.lua"), "{version}: {last}");
        } else {
            assert!(evals.is_empty(), "{version}: {evals:?}");
            assert!(
                keywords[0].ends_with("hypr.conf"),
                "{version}: {keywords:?}"
            );
        }
        assert_eq!(rig.ok(&["current"]), "stillwater");
    }
}
#[test]
fn an_unsupported_hyprland_is_named_and_left_alone() {
    let rig = Rig::new("0.52.1", "");
    let err = rig.fails(&["apply", "stillwater"]);
    assert!(err.contains("0.52.1"), "{err}");
    assert!(rig.generations().is_empty());
}
#[test]
fn a_switch_does_not_run_the_users_config_again() {
    let rig = Rig::new("0.57.2", "lua");
    rig.ok(&["apply", "stillwater"]);
    rig.ok(&["apply", "almond-blossom"]);
    assert!(sent(&rig.take_log(), "/reload").is_empty());
    // Leaving the theme is the one case that needs the user's own config back.
    rig.ok(&["reset"]);
    assert_eq!(sent(&rig.take_log(), "/reload").len(), 1);
    assert_eq!(rig.ok(&["current"]), "default");
}
#[test]
fn a_theme_survives_an_upgrade_of_hyprland() {
    let old = Rig::new("0.53.3", "");
    old.ok(&["apply", "stillwater"]);
    let dir = old.stack().pop().unwrap();
    // A generation made by an earlier version has only the old fragment.
    let _ = fs::remove_file(dir.join("hypr.lua"));
    let new = Rig::new("0.57.2", "lua");
    fs::create_dir_all(new.path("data")).unwrap();
    let kept = new.path("data/gen-kept");
    assert!(
        Command::new("cp")
            .arg("-r")
            .args([&dir, &kept])
            .status()
            .unwrap()
            .success()
    );
    fs::write(
        new.path("data/session.json"),
        serde_json::json!({ "stack": [kept] }).to_string(),
    )
    .unwrap();
    new.ok(&["resume"]);
    let log = new.take_log();
    assert!(sent(&log, "/keyword").is_empty(), "{log:?}");
    assert!(sent(&log, "/eval ").last().unwrap().contains("dofile("));
}
#[test]
fn a_refused_theme_leaves_the_running_one_in_place() {
    for (version, provider) in [("0.53.3", ""), ("0.57.2", "lua")] {
        let rig = Rig::new(version, provider);
        rig.ok(&["apply", "stillwater"]);
        let before = rig.stack();
        rig.desk.lock().unwrap().refuse = true;
        rig.fails(&["apply", "almond-blossom"]);
        rig.desk.lock().unwrap().refuse = false;
        assert_eq!(rig.stack(), before);
        assert_eq!(
            rig.generations(),
            before,
            "{version}: the failed copy stays"
        );
        assert_eq!(rig.ok(&["current"]), "stillwater");
        // Errors a refused fragment leaves behind must not block the next switch.
        rig.ok(&["apply", "almond-blossom"]);
    }
}
#[test]
fn errors_in_the_users_own_config_do_not_block_a_theme() {
    let rig = Rig::new("0.53.3", "");
    rig.desk.lock().unwrap().errors = "hyprland.conf line 4: no such option".into();
    rig.ok(&["apply", "stillwater"]);
    rig.ok(&["reset"]);
    assert_eq!(rig.ok(&["current"]), "default");
}
#[test]
fn a_shell_that_does_not_start_brings_the_old_theme_back() {
    let rig = Rig::new("0.57.2", "lua");
    rig.ok(&["apply", "stillwater"]);
    let before = rig.stack();
    rig.take_log();
    fs::write(rig.path("broken"), "").unwrap();
    let err = rig.fails(&["apply", "almond-blossom"]);
    assert!(err.contains("no display"), "{err}");
    assert_eq!(rig.stack(), before);
    assert_eq!(rig.generations(), before);
    let log = rig.take_log();
    let old = before[0].display().to_string();
    assert!(
        sent(&log, "/eval ").last().unwrap().contains(&old),
        "{log:?}"
    );
}
#[test]
fn old_generations_are_removed_and_undo_still_works() {
    let rig = Rig::new("0.53.3", "");
    fs::create_dir_all(rig.path("data")).unwrap();
    // Left by a version that kept everything: listed ones and forgotten ones.
    let listed: Vec<PathBuf> = (0..12)
        .map(|i| rig.path(&format!("data/gen-old{i:02}")))
        .collect();
    let forgotten = rig.path("data/gen-forgotten");
    for dir in listed.iter().chain([&forgotten]) {
        fs::create_dir_all(dir).unwrap();
        for (name, text) in [
            ("id", "stillwater"),
            ("theme.json", "{}"),
            ("shell.qml", ""),
        ] {
            fs::write(dir.join(name), text).unwrap();
        }
    }
    // The user's own things in the same folder, one of them with a similar name.
    fs::create_dir_all(rig.path("data/gen-notes")).unwrap();
    fs::write(rig.path("data/gen-notes/todo.txt"), "mine").unwrap();
    fs::write(rig.path("data/island-level"), "mine").unwrap();
    fs::write(
        rig.path("data/session.json"),
        serde_json::json!({ "stack": listed }).to_string(),
    )
    .unwrap();
    rig.ok(&["apply", "stillwater"]);
    rig.ok(&["apply", "almond-blossom"]);
    let stack = rig.stack();
    assert_eq!(stack.len(), 6, "{stack:?}");
    assert!(stack.iter().all(|p| p.is_dir()));
    assert!(!forgotten.exists());
    assert!(!listed[0].exists());
    assert_eq!(
        fs::read_to_string(rig.path("data/gen-notes/todo.txt")).unwrap(),
        "mine"
    );
    assert!(rig.path("data/island-level").exists());
    rig.ok(&["rollback"]);
    assert_eq!(rig.ok(&["current"]), "stillwater");
    // The undone copy has no way back, so it goes too.
    assert!(!stack[5].exists());
    assert_eq!(rig.stack().len(), 5);
}

#[test]
fn a_file_dialog_floats_once_it_is_open() {
    // This test stands in for the dialog's process, which has to be alive.
    let pid = std::process::id();
    for (version, provider) in [("0.53.3", ""), ("0.57.2", "lua")] {
        let rig = Rig::new(version, provider);
        let desk = rig.desk.clone();
        std::thread::spawn(move || {
            sleep(Duration::from_millis(200));
            desk.lock().unwrap().clients = format!("[{{\"pid\": 1}}, {{\"pid\": {pid}}}]");
        });
        rig.ok(&["place", &pid.to_string()]);
        let log = rig.take_log();
        let orders = sent(&log, "/dispatch ");
        for word in ["float", "900", "focus", "center", "top"] {
            assert!(
                orders.iter().any(|o| o.contains(word)),
                "{word}: {orders:?}"
            );
        }
        for order in &orders {
            assert_eq!(order.contains("hl.dsp."), provider == "lua", "{order}");
        }
        // A Lua Hyprland says ok to orders for a window that does not exist, so it is asked first.
        let first = log.iter().position(|l| l.starts_with("/dispatch")).unwrap();
        assert!(sent(&log[..first], "j/clients").len() > 1, "{log:?}");
    }
}

#[test]
fn a_file_dialog_that_was_closed_is_not_waited_for() {
    let rig = Rig::new("0.57.2", "lua");
    let mut dialog = Command::new("true").spawn().unwrap();
    dialog.wait().unwrap();
    let start = Instant::now();
    rig.ok(&["place", &dialog.id().to_string()]);
    assert!(start.elapsed() < Duration::from_secs(1));
    assert!(sent(&rig.take_log(), "/dispatch").is_empty());
}
