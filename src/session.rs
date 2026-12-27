use super::*;
use serde::{Deserialize, Serialize};
use std::{
    io::{Read, Write},
    os::unix::net::UnixStream,
    process::Stdio,
    thread::sleep,
    time::Duration,
};
#[derive(Serialize, Deserialize, Default)]
struct State {
    stack: Vec<PathBuf>,
}
fn state() -> Result<State> {
    let file = data().join("session.json");
    if !file.exists() {
        return Ok(State::default());
    }
    Ok(serde_json::from_slice(&fs::read(file)?)?)
}
pub fn current() -> Result<Option<PathBuf>> {
    Ok(state()?.stack.pop())
}
pub fn ipc(request: &str) -> Result<String> {
    let socket = PathBuf::from(env::var("XDG_RUNTIME_DIR")?)
        .join("hypr")
        .join(env::var("HYPRLAND_INSTANCE_SIGNATURE")?)
        .join(".socket.sock");
    let mut stream = UnixStream::connect(socket)?;
    stream.set_read_timeout(Some(Duration::from_secs(4)))?;
    stream.write_all(request.as_bytes())?;
    let mut s = String::new();
    stream.read_to_string(&mut s)?;
    Ok(s.trim().into())
}
pub fn hypr_dir() -> PathBuf {
    env::var_os("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| home().join(".config"))
        .join("hypr")
}
// Hyprland starts nothing on its own. A login brings the theme back only when
// the user's config runs `hytheme resume`.
pub fn starts_at_login(dir: &Path) -> bool {
    fs::read_dir(dir)
        .into_iter()
        .flatten()
        .flatten()
        .filter(|e| e.path().extension().is_some_and(|x| x == "conf"))
        .filter_map(|e| fs::read_to_string(e.path()).ok())
        .any(|s| {
            s.lines().any(|l| {
                let l = l.trim_start();
                l.starts_with("exec") && l.contains("hytheme") && l.contains("resume")
            })
        })
}
pub fn check() -> Result<()> {
    ensure!(
        ipc("/version")?
            .lines()
            .next()
            .unwrap_or("")
            .contains("0.53."),
        "Live updates require Hyprland 0.53.x"
    );
    ensure!(
        ipc("/configerrors")?.is_empty(),
        "Existing compositor errors"
    );
    Ok(())
}
pub fn verify(file: &Path) -> Result<()> {
    let out = Command::new("Hyprland")
        .arg("--verify-config")
        .arg("-c")
        .arg(file)
        .output()?;
    let log = String::from_utf8_lossy(&out.stdout);
    ensure!(
        out.status.success() && log.contains("config ok"),
        "Invalid fragment: {log}"
    );
    Ok(())
}
fn reload(dir: Option<&PathBuf>) -> Result<()> {
    ensure!(ipc("/reload")? == "ok", "Reload failed");
    sleep(Duration::from_millis(220));
    if let Some(path) = dir {
        let response = ipc(&format!(
            "/keyword source {}",
            path.join("hypr.conf").display()
        ))?;
        ensure!(response == "ok", "{response}")
    }
    let errors = ipc("/configerrors")?;
    ensure!(errors.is_empty(), "{errors}");
    Ok(())
}
fn stop(dir: &Path) {
    if let Ok(pid) = fs::read_to_string(dir.join("pid"))
        && let Ok(pid) = pid.parse::<u32>()
        && pid > 1
        && let Ok(args) = fs::read(format!("/proc/{pid}/cmdline"))
        && args
            .split(|c| *c == 0)
            .any(|a| a == dir.join("shell.qml").as_os_str().as_encoded_bytes())
    {
        let _ = Command::new("kill").arg(pid.to_string()).status();
    }
}
fn namespace(dir: &Path) -> String {
    format!("hyprcus-{}", dir.file_name().unwrap().to_string_lossy())
}
// A shell started from a terminal that lives in its own systemd scope, such as an editor's,
// is killed when that scope stops. Where systemd can give the shell a scope of its own it gets one.
fn own_scope(cmd: Command) -> Command {
    let scope = ["--user", "--scope", "--quiet", "--collect"];
    let works = Command::new("systemd-run")
        .args(scope)
        .arg("true")
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .is_ok_and(|s| s.success());
    if !works {
        return cmd;
    }
    // systemd-run replaces itself with the command, so the recorded pid is still the shell's.
    let mut run = Command::new("systemd-run");
    run.args(scope)
        .arg("--")
        .arg(cmd.get_program())
        .args(cmd.get_args());
    for (k, v) in cmd.get_envs() {
        if let Some(v) = v {
            run.env(k, v);
        }
    }
    run
}
// Hyprland keeps listing a layer whose client is gone, with pid -1, until it has faded out.
fn shown(layers: &str, name: &str) -> bool {
    layers
        .lines()
        .any(|l| l.contains(name) && !l.contains("pid: -1"))
}
// Hyprland lists a layer before anything is drawn on it. The old shell has to stay until the
// new wallpaper is there, or the screen goes black in between. A screen that is off draws
// nothing, so this gives up after a second.
fn painted(dir: &Path, screens: usize) {
    for _ in 0..50 {
        let log = fs::read_to_string(dir.join("shell.log")).unwrap_or_default();
        if log.matches("wallpaper drawn").count() >= screens {
            break;
        }
        sleep(Duration::from_millis(20));
    }
    sleep(Duration::from_millis(40));
}
fn start(dir: &Path, previous: Option<&PathBuf>) -> Result<()> {
    let tag = namespace(dir);
    let log = fs::File::create(dir.join("shell.log"))?;
    let mut launch = own_scope(qs(&dir.join("shell.qml"))?);
    // Only call async-signal-safe setsid between fork and exec.
    // Keep the shell alive after its launching terminal closes.
    unsafe {
        launch.pre_exec(|| {
            if libc::setsid() < 0 {
                return Err(std::io::Error::last_os_error());
            }
            Ok(())
        });
    }
    if let Some(old) = previous {
        launch.env("HC_PREVIOUS", old.join("wall.png"));
        // The new picture is drawn only over a different one, in ink that shows on it.
        if dir.join("lines.png").is_file()
            && fs::read(old.join("wall.png")).ok() != fs::read(dir.join("wall.png")).ok()
        {
            let bright = fs::read_to_string(old.join("tone"))
                .ok()
                .and_then(|v| v.parse::<f32>().ok())
                .is_some_and(|v| v > 0.6);
            launch.env("HC_INK", if bright { "#17171b" } else { "#f4f1ea" });
        }
        launch.env(
            "HC_SAME",
            if fs::read(old.join("id"))? == fs::read(dir.join("id"))? {
                "1"
            } else {
                "0"
            },
        );
    }
    let mut proc = launch
        .env("HC_NS", &tag)
        .env("HC_KEY", fs::read_to_string(dir.join("id"))?)
        .env("HC_THEME", fs::read_to_string(dir.join("theme.json"))?)
        .env("HC_WALL", dir.join("wall.png"))
        .stdin(Stdio::null())
        .stdout(log.try_clone()?)
        .stderr(log)
        .spawn()?;
    let ready = (|| -> Result<()> {
        fs::write(dir.join("pid"), proc.id().to_string())?;
        for _ in 0..60 {
            sleep(Duration::from_millis(70));
            if proc.try_wait()?.is_some() {
                break;
            }
            let layers = ipc("/layers")?;
            if shown(&layers, &format!("{tag}-bar")) && shown(&layers, &format!("{tag}-wall")) {
                painted(dir, layers.matches(&format!("{tag}-wall")).count());
                return Ok(());
            }
        }
        bail!(
            "Quickshell failed: {}",
            fs::read_to_string(dir.join("shell.log"))?
        )
    })();
    if ready.is_err() {
        let _ = proc.kill();
        let _ = proc.wait();
    }
    ready
}
// Optional user-managed integration. Never run it in a preview session.
fn sync_panels() {
    if data() != home().join(".local/share/hytheme")
        || !home()
            .join(".config/systemd/user/hyprcus-panels.service")
            .is_file()
    {
        return;
    }
    if !Command::new("systemctl")
        .args(["--user", "start", "hyprcus-panels.service"])
        .status()
        .is_ok_and(|s| s.success())
    {
        eprintln!("Could not synchronize user panels. Check hyprcus-panels.service.");
    }
}

pub fn switch(
    action: &str,
    new: Option<(&str, V)>,
    expected: Option<&PathBuf>,
) -> Result<Option<PathBuf>> {
    fs::create_dir_all(data())?;
    let lock = fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(data().join("session.lock"))?;
    lock.lock()?;
    let mut s = state()?;
    let old = s.stack.last().cloned();
    if expected.is_some() && expected != old.as_ref() {
        return Ok(old);
    }
    check()?;
    if data().join("active").exists() {
        bail!("Run ./hytheme-gtk reset from the v0.1.1 checkout before switching")
    }
    if let Some((k, t)) = new {
        let fragment = model::fragment(&t)?;
        let temp = tempfile::Builder::new().prefix("gen-").tempdir_in(data())?;
        let p = temp.path();
        fs::write(p.join("hypr.conf"), fragment)?;
        verify(&p.join("hypr.conf"))?;
        for name in [
            "Launcher.qml",
            "Dock.qml",
            "LakeBar.qml",
            "BoneRail.qml",
            "Island.qml",
            "Switcher.qml",
            "Backdrop.qml",
            "Inbox.qml",
            "Look.qml",
            "Notch.qml",
            "Glass.qml",
            "Rail.qml",
            "Day.qml",
            "Today.qml",
            "Widget.qml",
            "Lyrics.qml",
            "Controls.qml",
            "Player.qml",
            "Radios.qml",
            "Ear.qml",
            "Meter.qml",
            "Ends.qml",
            "Deck.qml",
            "Photo.qml",
            "Filmstrip.qml",
        ] {
            fs::copy(root().join("qml").join(name), p.join(name))?;
        }
        adapters::render(&t, p)?;
        fs::write(p.join("theme.json"), t.to_string())?;
        fs::write(p.join("id"), k)?;
        fs::copy(root().join("qml/Desktop.qml"), p.join("shell.qml"))?;
        let config = hypr_dir().join("hyprland.conf");
        if config.is_file() {
            fs::copy(config, p.join("baseline.conf"))?;
        }
        let img = model::wall(&t)?;
        let picture = image::open(&img)?;
        if t["wallpaper"] == "" {
            fs::copy(img, p.join("wall.png"))?;
        } else {
            picture.thumbnail(3840, 2160).save(p.join("wall.png"))?;
            if t["reveal"] == "sketch" {
                sketch::maps(&picture, p)?;
            }
        }
        fs::write(p.join("tone"), sketch::tone(&picture).to_string())?;
        s.stack.push(temp.keep())
    } else {
        match action {
            "reset" => s.stack.clear(),
            "rollback" => {
                s.stack.pop().context("No earlier generation")?;
            }
            "resume" => {
                let dir = old.as_ref().context("No saved theme")?;
                reload(Some(dir))?;
                if !shown(&ipc("/layers")?, &namespace(dir))
                    && let Err(e) = start(dir, None)
                {
                    reload(None)?;
                    return Err(e);
                }
                sync_panels();
                return Ok(old);
            }
            _ => bail!("Unknown action"),
        }
    }
    let target = s.stack.last();
    if target == old.as_ref() {
        return Ok(old);
    }
    let result = (|| -> Result<()> {
        reload(target)?;
        if let Some(p) = target {
            start(p, old.as_ref())?
        }
        let mut file = tempfile::NamedTempFile::new_in(data())?;
        serde_json::to_writer(&mut file, &s)?;
        file.persist(data().join("session.json"))?;
        Ok(())
    })();
    if let Err(err) = result {
        if let Some(p) = target {
            stop(p)
        }
        reload(old.as_ref()).context(format!("Recovery failed after {err}"))?;
        return Err(err);
    }
    if let Some(p) = old {
        stop(&p)
    }
    if let Err(err) = sync::refresh(target.map(|p| p.as_path()), false) {
        eprintln!("App sync skipped: {err}")
    }
    if let Err(err) = sync::chrome_color(target.map(|p| p.as_path())) {
        eprintln!("Chrome color skipped: {err}")
    }
    sync_panels();
    Ok(target.cloned())
}
#[cfg(test)]
#[test]
fn login_line_counts_only_when_it_runs_resume() {
    let dir = tempfile::tempdir().unwrap();
    assert!(!starts_at_login(dir.path()));
    fs::write(
        dir.path().join("hyprland.conf"),
        "# exec-once = hytheme resume\nbind = SUPER, U, exec, ~/.local/bin/hytheme gallery\n",
    )
    .unwrap();
    assert!(!starts_at_login(dir.path()));
    fs::write(
        dir.path().join("hyprland.conf.bak"),
        "exec-once = hytheme resume\n",
    )
    .unwrap();
    assert!(!starts_at_login(dir.path()));
    fs::write(
        dir.path().join("startup.conf"),
        "exec-once = ~/.local/bin/hytheme resume\n",
    )
    .unwrap();
    assert!(starts_at_login(dir.path()));
}
