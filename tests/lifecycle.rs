// Theme switches against a stand-in compositor: a socket that answers like Hyprland and
// scripts named `qs` and `Hyprland`. No desktop is needed, so failure cases can be tested too.
use std::{
    fs,
    io::{Read, Write},
    os::unix::net::UnixListener,
    path::{Path, PathBuf},
    process::{Command, Output},
    sync::{Arc, Mutex},
    thread::sleep,
    time::{Duration, Instant},
};

mod common;
use common::script;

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
        // The shell: it shows its two layers until it is told to stop. After a crash (here USR1)
        // Quickshell runs on as the same process without its arguments. Like the real shell it
        // asks for a keeper. With the file `crash` every shell dies soon after it came up.
        script(
            &p.join("bin/qs"),
            &format!(
                "[ \"$1\" = --version ] && exit 0\ndir=$(dirname \"${{2:-$HC_WALL}}\")\n[ -e {0}/broken ] && {{ echo no display; exit 1; }}\n\
                 [ -n \"$2\" ] && [ -n \"$__QUICKSHELL_CRASH_INFO_FD\" ] && {{ echo Cannot restart.; exit 1; }}\n\
                 echo \"HC_LUA=$HC_LUA\"\necho \"before: $HC_PREVIOUS\"\necho \"works in $(pwd -P)\"\necho $$ >{0}/layers/$HC_NS\necho $$ >>{0}/starts\n\
                 setsid \"$HC_BIN\" keep \"$dir\" </dev/null >/dev/null 2>&1 &\n\
                 trap 'rm -f {0}/layers/$HC_NS; exit 0' TERM\ntrap 'export __QUICKSHELL_CRASH_INFO_FD=9; exec \"$0\"' USR1\n\
                 while [ -d \"$dir\" ]; do sleep .05; [ -e {0}/crash ] && {{ sleep .3; exit 1; }}; done\n",
                p.display()
            ),
        );
        script(&p.join("bin/Hyprland"), "echo config ok\n");
        // Where systemd runs, the shell gets a scope of its own. Elsewhere it is started directly.
        script(
            &p.join("bin/systemd-run"),
            if provider == "lua" {
                "while [ \"$1\" != -- ] && [ \"$1\" != true ]; do shift; done\n[ \"$1\" = -- ] && shift\nexec \"$@\"\n"
            } else {
                "exit 1\n"
            },
        );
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
                            // Right after its client died, a layer is still listed as before.
                            let pid = fs::read_to_string(f.path()).unwrap_or_default();
                            let pid = pid.trim();
                            format!("namespace: {ns}-bar, pid: {pid}\nnamespace: {ns}-wall, pid: {pid}\n")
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
        self.command(args).output().unwrap()
    }
    fn command(&self, args: &[&str]) -> Command {
        let mut cmd = Command::new(env!("CARGO_BIN_EXE_hytheme"));
        cmd.args(args)
            .env("HOME", self.path("home"))
            .env("HYTHEME_HOME", self.path("data"))
            .env("XDG_CONFIG_HOME", self.path("config"))
            .env("XDG_RUNTIME_DIR", self.path("run"))
            .env("HYPRLAND_INSTANCE_SIGNATURE", "test")
            .env(
                "PATH",
                format!("{}:/usr/bin:/bin", self.path("bin").display()),
            );
        cmd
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
    /// The process recorded for the theme on screen.
    fn shell(&self) -> String {
        fs::read_to_string(self.stack().pop().unwrap().join("pid")).unwrap_or_default()
    }
    /// How many shells have come up so far.
    fn starts(&self) -> usize {
        let list = fs::read_to_string(self.path("starts")).unwrap_or_default();
        list.lines().count()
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
        assert!(
            told.starts_with(&format!("HC_LUA={word}\n")),
            "{version}: {told}"
        );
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
fn programs_opened_from_the_shell_start_in_the_users_home() {
    // They work in the folder of the shell, which must not be the one hytheme was called from.
    let rig = Rig::new("0.57.2", "lua");
    let out = rig
        .command(&["apply", "stillwater"])
        .current_dir(rig.path("layers"))
        .output()
        .unwrap();
    assert!(
        out.status.success(),
        "{}",
        String::from_utf8_lossy(&out.stderr)
    );
    let log = fs::read_to_string(rig.stack()[0].join("shell.log")).unwrap();
    let home = rig.path("home").canonicalize().unwrap();
    assert!(
        log.contains(&format!("works in {}\n", home.display())),
        "{log}"
    );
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

/// Whether a process runs. A dead one that nobody has collected yet has no command line.
fn alive(pid: &str) -> bool {
    pid.parse::<u32>().is_ok()
        && fs::read(format!("/proc/{pid}/cmdline")).is_ok_and(|line| !line.is_empty())
}
fn signal(pid: &str, name: &str) {
    let sent = Command::new("kill").args(["-s", name, pid]).status();
    assert!(sent.unwrap().success());
}
/// Wait for something another process does.
fn soon(mut done: impl FnMut() -> bool) -> bool {
    let start = Instant::now();
    while !done() {
        if start.elapsed() > Duration::from_secs(10) {
            return false;
        }
        sleep(Duration::from_millis(20));
    }
    true
}
#[test]
fn the_look_comes_back_after_a_config_reload() {
    for (version, provider, order) in [
        ("0.53.3", "", "/keyword source "),
        ("0.57.2", "lua", "/eval "),
    ] {
        let rig = Rig::new(version, provider);
        // Without a theme there is nothing to put back.
        rig.ok(&["look"]);
        assert!(sent(&rig.take_log(), order).is_empty(), "{version}");
        rig.ok(&["apply", "stillwater"]);
        rig.take_log();
        rig.ok(&["look"]);
        let log = rig.take_log();
        assert_eq!(sent(&log, order).len(), 1, "{version}: {log:?}");
        // Another reload would announce itself and ask for the look again, without end.
        assert!(sent(&log, "/reload").is_empty(), "{version}: {log:?}");
        rig.ok(&["reset"]);
        rig.take_log();
        rig.ok(&["look"]);
        assert!(sent(&rig.take_log(), order).is_empty(), "{version}");
    }
}
#[test]
fn a_shell_that_restarted_itself_is_still_known() {
    for (version, provider) in [("0.53.3", ""), ("0.57.2", "lua")] {
        let rig = Rig::new(version, provider);
        rig.ok(&["apply", "stillwater"]);
        let pid = rig.shell();
        signal(&pid, "USR1");
        let arguments = || fs::read_to_string(format!("/proc/{pid}/cmdline")).unwrap();
        assert!(soon(|| !arguments().contains("shell.qml")));
        // A theme picked on the island is applied with the environment of that shell.
        let environment = fs::read_to_string(format!("/proc/{pid}/environ")).unwrap();
        let out = Command::new(env!("CARGO_BIN_EXE_hytheme"))
            .args(["apply", "almond-blossom"])
            .env_clear()
            .envs(environment.split('\0').filter_map(|v| v.split_once('=')))
            .output()
            .unwrap();
        let said = String::from_utf8_lossy(&out.stderr);
        assert!(out.status.success(), "{version}: {said}");
        assert!(soon(|| !alive(&pid)), "{version}: two shells run at once");
    }
}
#[test]
fn a_dead_shell_comes_back_until_its_theme_is_left() {
    let rig = Rig::new("0.57.2", "lua");
    rig.ok(&["apply", "stillwater"]);
    rig.ok(&["apply", "almond-blossom"]);
    let log = rig.stack().pop().unwrap().join("shell.log");
    let told = || fs::read_to_string(&log).unwrap();
    assert!(told().contains("wall.png"));
    for round in 0..2 {
        let pid = rig.shell();
        signal(&pid, "KILL");
        let back = soon(|| rig.shell() != pid && alive(&rig.shell()));
        let log = || rig.desk.lock().unwrap().log.join(" | ");
        assert!(back, "round {round}, {} starts: {}", rig.starts(), log());
        // It does not play the change from the theme before it once more.
        assert!(soon(|| told().contains("before: \n")), "{}", told());
    }
    let pid = rig.shell();
    rig.ok(&["reset"]);
    assert!(soon(|| !alive(&pid)));
    sleep(Duration::from_millis(400));
    assert_eq!(rig.starts(), 4);
}
#[test]
fn a_shell_that_keeps_dying_is_given_up() {
    // One dies soon after it came up, the other never comes up again.
    for (fault, starts) in [("crash", 4), ("broken", 1)] {
        let rig = Rig::new("0.57.2", "lua");
        rig.ok(&["apply", "stillwater"]);
        fs::write(rig.path(fault), "").unwrap();
        signal(&rig.shell(), "KILL");
        // There is no bar left that could tell the user, so Hyprland does.
        let told = || !sent(&rig.desk.lock().unwrap().log, "/notify ").is_empty();
        assert!(soon(told), "{fault}");
        sleep(Duration::from_millis(400));
        assert_eq!(rig.starts(), starts, "{fault}");
        assert!(!alive(&rig.shell()), "{fault}");
        fs::remove_file(rig.path(fault)).unwrap();
        rig.ok(&["resume"]);
        assert!(alive(&rig.shell()), "{fault}");
    }
}

#[test]
fn an_undo_after_the_program_moved_saves_no_change() {
    let rig = Rig::new("0.57.2", "lua");
    rig.ok(&["apply", "stillwater"]);
    // As if the theme had been applied from a checkout that is gone by now.
    let file = rig.stack()[0].join("theme.json");
    let mut theme: serde_json::Value = serde_json::from_slice(&fs::read(&file).unwrap()).unwrap();
    let picture = Path::new(theme["wallpaper"].as_str().unwrap());
    let inside = picture.strip_prefix(env!("CARGO_MANIFEST_DIR")).unwrap();
    let gone = Path::new("/gone").join(inside);
    theme["wallpaper"] = serde_json::json!(gone);
    fs::write(&file, theme.to_string()).unwrap();
    rig.ok(&["apply", "almond-blossom"]);
    rig.ok(&["rollback"]);
    assert_eq!(rig.ok(&["current"]), "stillwater");
    assert!(!rig.path("data/tweaks/stillwater.json").exists());
}
#[test]
fn doctor_names_what_is_missing() {
    let rig = Rig::new("0.53.3", "");
    let rows: serde_json::Value = serde_json::from_str(&rig.ok(&["catalog"])).unwrap();
    let fonts: std::collections::BTreeSet<&str> = rows
        .as_array()
        .unwrap()
        .iter()
        .map(|row| row["theme"]["font"].as_str().unwrap())
        .filter(|font| *font != "Sans")
        .collect();
    assert!(!fonts.is_empty());
    let doctor = |installed: Vec<String>| {
        let list = installed.join("\n");
        script(&rig.path("bin/fc-list"), &format!("echo '{list}'\n"));
        // Nothing but the stand-ins, and the data folder of a real session.
        let out = rig
            .command(&["doctor"])
            .env("PATH", rig.path("bin"))
            .env_remove("HYTHEME_HOME")
            .output()
            .unwrap();
        let err = String::from_utf8_lossy(&out.stderr);
        assert!(out.status.success(), "{err}");
        String::from_utf8(out.stdout).unwrap()
    };
    let said = doctor(vec![]);
    for font in &fonts {
        assert!(said.contains(&format!("Missing font {font},")), "{said}");
    }
    assert!(said.contains("Missing zenity"), "{said}");
    // The usual short path would lead nowhere here.
    let program = env!("CARGO_BIN_EXE_hytheme");
    let line = format!("exec-once = {program} resume");
    assert!(said.contains(&line), "{said}");

    script(&rig.path("bin/zenity"), "");
    fs::create_dir_all(rig.path("home/.local/bin")).unwrap();
    std::os::unix::fs::symlink(program, rig.path("home/.local/bin/hytheme")).unwrap();
    // Some distributions call the same font "Inter Variable", and a font can have several names.
    let variable = |font: &&str| format!("Another Name,{font} Variable");
    let said = doctor(fonts.iter().map(variable).collect());
    assert!(!said.contains("Missing"), "{said}");
    let line = "exec-once = ~/.local/bin/hytheme resume";
    assert!(said.contains(line), "{said}");
}
