use super::*;
use model::Dialect;
use serde::{Deserialize, Serialize};
use std::{
    io::{Read, Write},
    os::{
        fd::{AsRawFd, FromRawFd, OwnedFd},
        unix::net::UnixStream,
    },
    process::Stdio,
    thread::sleep,
    time::{Duration, Instant},
};
// The theme on screen and the ones `rollback` can still go back to.
const KEEP: usize = 6;
#[derive(Serialize, Deserialize, Default)]
struct State {
    stack: Vec<PathBuf>,
    #[serde(default)]
    disabled: bool,
}
fn save_state(s: &State) -> Result<()> {
    let mut file = tempfile::NamedTempFile::new_in(data())?;
    serde_json::to_writer(&mut file, s)?;
    file.persist(data().join("session.json"))?;
    Ok(())
}
fn state() -> Result<State> {
    let file = data().join("session.json");
    if !file.exists() {
        return Ok(State::default());
    }
    let mut s: State = serde_json::from_slice(&fs::read(file)?)?;
    // A generation whose folder was deleted by hand cannot be shown again.
    s.stack.retain(|p| p.join("theme.json").is_file());
    Ok(s)
}
/// One change at a time. The lock is held until the returned file is dropped.
fn lock() -> Result<fs::File> {
    fs::create_dir_all(data())?;
    let file = fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(data().join("session.lock"))?;
    file.lock()?;
    Ok(file)
}
pub fn current() -> Result<Option<PathBuf>> {
    Ok(state()?.stack.pop())
}
/// One of the sockets of the Hyprland this runs in.
pub fn connect(name: &str) -> Result<UnixStream> {
    let socket = PathBuf::from(env::var("XDG_RUNTIME_DIR")?)
        .join("hypr")
        .join(env::var("HYPRLAND_INSTANCE_SIGNATURE").context("Run this inside Hyprland")?)
        .join(name);
    UnixStream::connect(socket).context("Hyprland does not answer")
}
pub fn ipc(request: &str) -> Result<String> {
    let mut stream = connect(".socket.sock")?;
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
pub fn starts_at_login(dir: &Path, dialect: Dialect) -> bool {
    fn search(dir: &Path, dialect: Dialect, depth: u8) -> bool {
        fs::read_dir(dir).into_iter().flatten().flatten().any(|e| {
            let path = e.path();
            if path.is_dir() {
                return depth > 0 && search(&path, dialect, depth - 1);
            }
            let (kind, comment, key) = match dialect {
                Dialect::Conf => ("conf", "#", "bind"),
                Dialect::Lua => ("lua", "--", "hl.bind"),
            };
            path.extension().is_some_and(|x| x == kind)
                && fs::read_to_string(path).is_ok_and(|s| {
                    s.lines().map(str::trim_start).any(|l| {
                        !l.starts_with(comment)
                            && !l.starts_with(key)
                            && l.contains("hytheme")
                            && l.contains("resume")
                    })
                })
        })
    }
    // Configs are often split over a few folders.
    search(dir, dialect, 3)
}
/// The line that makes a login bring the theme back.
pub fn login_line(dialect: Dialect) -> String {
    let program = program();
    let usual = home().join(".local/bin/hytheme").canonicalize();
    let name = if usual.is_ok_and(|p| p == program) {
        "~/.local/bin/hytheme".into()
    } else {
        program.display().to_string()
    };
    match dialect {
        Dialect::Conf => format!("exec-once = {name} resume"),
        Dialect::Lua => {
            format!(r#"hl.on("hyprland.start", function() hl.exec_cmd("{name} resume") end)"#)
        }
    }
}
pub type Version = (u32, u32);
/// The version in "Hyprland 0.57.2 built from branch ..." or "foot version: 1.29.0 +pgo ...".
/// Words further on may be numbers of something else.
pub fn version(text: &str) -> Option<Version> {
    text.split_whitespace().take(3).find_map(|word| {
        let mut n = word.split('.');
        Some((n.next()?.parse().ok()?, n.next()?.parse().ok()?))
    })
}
fn installed() -> Option<Version> {
    let out = Command::new("Hyprland").arg("--version").output().ok()?;
    version(&String::from_utf8_lossy(&out.stdout))
}
/// The language a freshly started Hyprland reads.
pub fn installed_dialect() -> Dialect {
    if installed().is_some_and(|v| v >= (0, 55)) {
        Dialect::Lua
    } else {
        Dialect::Conf
    }
}
/// The language the running Hyprland reads. 0.55 and 0.56 know both, so it has to be asked.
pub fn dialect() -> Dialect {
    match ipc("j/status") {
        Err(_) => installed_dialect(),
        Ok(answer)
            if serde_json::from_str(&answer).is_ok_and(|v: V| v["configProvider"] == "lua") =>
        {
            Dialect::Lua
        }
        Ok(_) => Dialect::Conf,
    }
}
pub fn check() -> Result<()> {
    let answer = ipc("/version")?;
    let line = answer.lines().next().unwrap_or("");
    // A build without a readable version gets the benefit of the doubt.
    ensure!(
        version(line).is_none_or(|v| v >= (0, 53)),
        "Hyprcus needs Hyprland 0.53 or newer. This is {line}"
    );
    Ok(())
}
/// Let Hyprland read a fragment before it changes anything on screen.
pub fn verify(file: &Path) -> Result<()> {
    let out = Command::new("Hyprland")
        .arg("--verify-config")
        .arg("-c")
        .arg(file)
        .output()
        .context("Could not run Hyprland to check the look")?;
    let log = String::from_utf8_lossy(&out.stdout);
    if out.status.success() && log.contains("config ok") {
        return Ok(());
    }
    // Between an upgrade and the next login the program on disk is not the one that runs and
    // may read another language. The running one still refuses a bad line by itself.
    if let (Some(disk), Ok(live)) = (installed(), ipc("/version"))
        && version(&live).is_some_and(|live| live != disk)
    {
        return Ok(());
    }
    bail!("Invalid fragment: {log}")
}
/// Give Hyprland the look of a generation. The fragment is written anew each time, so a theme
/// saved under an older Hyprland still works after an upgrade.
fn dress(dir: &Path) -> Result<()> {
    let dialect = dialect();
    let mut t = model::saved(dir)?;
    // The generation has its own copy of the wallpaper. The original may be gone.
    for k in ["wallpaper", "screenshot"] {
        t[k] = json!("")
    }
    let file = dir.join(dialect.file());
    fs::write(&file, model::fragment(&t, dialect)?)?;
    // The user's own config may have errors too. Only new ones are the theme's.
    let before = ipc("/configerrors")?;
    let answer = ipc(&match dialect {
        Dialect::Conf => format!("/keyword source {}", file.display()),
        Dialect::Lua => format!("/eval dofile({file:?})"),
    })?;
    ensure!(answer == "ok", "{answer}");
    let errors = ipc("/configerrors")?;
    ensure!(errors.is_empty() || errors == before, "{errors}");
    if dialect == Dialect::Conf {
        // 0.53 keeps the rules of a sourced file unused until a window rule is set. This one
        // matches nothing. Later versions use them at once, so its answer does not matter.
        let _ = ipc("/keyword windowrule[hyprcus]:enable 1");
    }
    Ok(())
}
/// Float the window of `pid` on top once it is open. Hyprland would tile a file dialog behind the
/// gallery that asked for it.
pub fn place(pid: u32) -> Result<()> {
    let lua = dialect() == Dialect::Lua;
    for _ in 0..200 {
        if !Path::new("/proc").join(pid.to_string()).exists() {
            break;
        }
        // Lua answers "ok" for a window that does not exist, so look for it first.
        let windows: V = serde_json::from_str(&ipc("j/clients")?)?;
        if windows
            .as_array()
            .is_some_and(|all| all.iter().any(|w| w["pid"] == pid))
        {
            let orders = if lua {
                let window = format!("window = \"pid:{pid}\"");
                [
                    format!("hl.dsp.window.float({{ action = \"enable\", {window} }})"),
                    format!("hl.dsp.window.resize({{ x = 900, y = 620, {window} }})"),
                    format!("hl.dsp.focus({{ {window} }})"),
                    format!("hl.dsp.window.center({{ {window} }})"),
                    format!("hl.dsp.window.alter_zorder({{ mode = \"top\", {window} }})"),
                ]
            } else {
                [
                    format!("setfloating pid:{pid}"),
                    format!("resizewindowpixel exact 900 620,pid:{pid}"),
                    format!("focuswindow pid:{pid}"),
                    "centerwindow".into(),
                    format!("alterzorder top,pid:{pid}"),
                ]
            };
            for order in orders {
                ipc(&format!("/dispatch {order}"))?;
            }
            break;
        }
        sleep(Duration::from_millis(50));
    }
    Ok(())
}
/// Go back to the user's own config.
fn undress() -> Result<()> {
    ensure!(ipc("/reload")? == "ok", "Reload failed");
    sleep(Duration::from_millis(220));
    Ok(())
}
/// Dress the desktop again. Hyprland drops the look of the theme when it reads its config anew.
pub fn look() -> Result<()> {
    let _lock = lock()?;
    current()?.map_or(Ok(()), |dir| dress(&dir))
}
/// The process of a generation's shell while it runs. Its environment tells, because after a
/// crash Quickshell goes on as the same process without its arguments.
pub fn shell(dir: &Path) -> Option<u32> {
    let pid = fs::read_to_string(dir.join("pid")).ok()?.parse().ok()?;
    let name = format!("HC_NS={}", namespace(dir));
    fs::read(format!("/proc/{pid}/environ"))
        .ok()?
        .split(|c| *c == 0)
        .any(|v| v == name.as_bytes())
        .then_some(pid)
}
fn stop(dir: &Path) {
    if let Some(pid) = shell(dir) {
        unsafe { libc::kill(pid as i32, libc::SIGTERM) };
    }
}
/// Whether a generation's shell has quit. One that was just stopped gets a second for it.
fn gone(dir: &Path) -> bool {
    for _ in 0..50 {
        if shell(dir).is_none() {
            return true;
        }
        sleep(Duration::from_millis(20));
    }
    false
}
/// Delete the generations `rollback` can no longer reach. Only folders this program made are
/// touched, and none whose shell still runs.
fn sweep(stack: &[PathBuf]) {
    let kept: Vec<_> = stack.iter().flat_map(|p| p.canonicalize()).collect();
    for entry in fs::read_dir(data()).into_iter().flatten().flatten() {
        let dir = entry.path();
        if !entry.file_name().to_string_lossy().starts_with("gen-")
            || !["shell.qml", "theme.json", "id"]
                .iter()
                .all(|f| dir.join(f).is_file())
            || dir.canonicalize().map_or(true, |p| kept.contains(&p))
        {
            continue;
        }
        if gone(&dir) {
            let _ = fs::remove_dir_all(&dir);
        }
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
        match v {
            Some(v) => run.env(k, v),
            None => run.env_remove(k),
        };
    }
    run
}
/// Whether a living process shows a layer of this name. Hyprland lists the layers of a shell that
/// has died for a moment longer.
fn shown(layers: &str, name: &str) -> bool {
    layers
        .lines()
        .filter(|l| l.contains(name))
        .filter_map(|l| l.rsplit("pid: ").next()?.trim().parse::<u32>().ok())
        .any(|pid| fs::read(format!("/proc/{pid}/cmdline")).is_ok_and(|line| !line.is_empty()))
}
/// A shell reads its own copy of the QML files, so an update never changes one that runs.
fn furnish(dir: &Path) -> Result<()> {
    for entry in fs::read_dir(root().join("qml"))? {
        let path = entry?.path();
        let name = path.file_name().unwrap().to_str().unwrap_or("");
        let name = match name {
            // These belong to the gallery and the Chrome helper, which start on their own.
            "Gallery.qml" | "Stage.qml" | "Chrome.qml" => continue,
            "Desktop.qml" => "shell.qml",
            _ => name,
        };
        // Written, not copied: an installed file may be read-only.
        fs::write(dir.join(name), fs::read(&path)?)?;
    }
    Ok(())
}
/// The wallpaper as this generation keeps it.
fn picture(dir: &Path) -> PathBuf {
    let jpeg = dir.join("wall.jpg");
    if jpeg.is_file() {
        jpeg
    } else {
        dir.join("wall.png")
    }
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
    // After a quick undo the last shell of this folder may still be quitting. Its layers carry
    // the same names, so it would pass for the new one.
    stop(dir);
    ensure!(gone(dir), "The last shell of this theme does not quit");
    furnish(dir)?;
    let log = fs::File::create(dir.join("shell.log"))?;
    let mut launch = own_scope(qs(&dir.join("shell.qml")));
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
    // A shell that is brought back would inherit these from the one that died.
    launch
        .env_remove("HC_PREVIOUS")
        .env_remove("HC_SAME")
        .env_remove("HC_INK");
    let wall = picture(dir);
    // Between two equal pictures there is no change to play.
    if let Some(old) = previous
        && fs::read(picture(old)).ok() != fs::read(&wall).ok()
    {
        launch.env("HC_PREVIOUS", picture(old));
        // The new picture is drawn over the old one, in ink that shows on it.
        if dir.join("lines.png").is_file() {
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
        // Programs opened from the dock and the launcher start in the folder the shell works in.
        .current_dir(home())
        .env("HC_NS", &tag)
        .env("HC_LUA", if dialect() == Dialect::Lua { "1" } else { "0" })
        .env("HC_KEY", fs::read_to_string(dir.join("id"))?)
        .env("HC_THEME", model::saved(dir)?.to_string())
        .env("HC_WALL", wall)
        .stdin(Stdio::null())
        .stdout(log.try_clone()?)
        .stderr(log)
        .spawn()?;
    let ready = (|| -> Result<()> {
        fs::write(dir.join("pid"), proc.id().to_string())?;
        for _ in 0..400 {
            sleep(Duration::from_millis(20));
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
/// Sleep until a process has ended.
fn outlive(pid: u32) -> Result<()> {
    let fd = unsafe { libc::syscall(libc::SYS_pidfd_open, pid, 0) };
    if fd < 0 {
        let error = std::io::Error::last_os_error();
        // It has ended already.
        ensure!(error.raw_os_error() == Some(libc::ESRCH), error);
        return Ok(());
    }
    let fd = unsafe { OwnedFd::from_raw_fd(fd as i32) };
    let mut end = libc::pollfd {
        fd: fd.as_raw_fd(),
        events: libc::POLLIN,
        revents: 0,
    };
    while unsafe { libc::poll(&mut end, 1, -1) } < 0 {
        let error = std::io::Error::last_os_error();
        ensure!(error.kind() == std::io::ErrorKind::Interrupted, error);
    }
    Ok(())
}
/// Bring the shell of a generation back when it dies while its theme is in use. Quickshell does
/// that only after a crash, and not for one in its first ten seconds.
pub fn keep(dir: &Path) -> Result<()> {
    let program = env::var_os("HC_BIN").context("Only the shell starts its keeper")?;
    // One keeper is enough. A shell that restarted itself asks for another.
    let own = fs::File::open(dir.join("id"))?;
    if own.try_lock().is_err() {
        return Ok(());
    }
    let mut deaths = 0;
    loop {
        let start = Instant::now();
        if let Some(pid) = shell(dir) {
            outlive(pid)?;
        }
        if !dir.exists() {
            return Ok(());
        }
        // A switch may have ended it. Once that is done, the session names another theme.
        let turn = lock()?;
        if current()?.is_none_or(|now| namespace(&now) != namespace(dir)) {
            return Ok(());
        }
        // Without Hyprland the session is over.
        check()?;
        if shell(dir).is_some() {
            continue;
        }
        drop(turn);
        deaths = if start.elapsed() < Duration::from_secs(60) {
            deaths + 1
        } else {
            1
        };
        if deaths > 3 {
            ipc(
                "/notify 3 15000 0 Hyprcus has stopped because its shell keeps closing. Run hytheme resume to see why.",
            )?;
            return Ok(());
        }
        // The program on disk may be newer than this process, so it does the work. A start that
        // fails counts as one more death.
        let _ = Command::new(&program).arg("resume").status();
    }
}
// Optional user-managed integration. Never run it in a preview session.
fn sync_panels(active: bool) {
    if data() != home().join(".local/share/hytheme") {
        return;
    }
    if !home()
        .join(".config/systemd/user/hyprcus-panels.service")
        .is_file()
    {
        // Leave a custom panel manager in charge when one is configured.
        let marker = data().join("noctalia-hidden");
        if !active && !marker.exists() {
            return;
        }
        let action = if active { "bar-hide" } else { "bar-show" };
        if Command::new("noctalia")
            .args(["msg", action])
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .status()
            .is_ok_and(|s| s.success())
        {
            let result = if active {
                fs::write(marker, b"")
            } else {
                fs::remove_file(marker)
            };
            if let Err(e) = result {
                eprintln!("Could not record Noctalia bar state: {e}");
            }
        } else if !active {
            eprintln!("Could not restore the bar. Run noctalia msg bar-show.");
        }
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

// Puts the wallpaper into a new generation, with its brightness and the maps that draw it.
// A kept generation with the same picture has them already.
fn wallpaper(t: &V, kept: &[PathBuf], dir: &Path) -> Result<()> {
    let img = model::wall(t)?;
    let sketched = t["wallpaper"] != "" && t["reveal"] == "sketch";
    let files = ["tone", "lines.png", "drawn.png", "filled.png"];
    let files = &files[..if sketched { 4 } else { 1 }];
    let bytes = fs::read(&img)?;
    let same = |old: &&PathBuf| {
        let wall = picture(old);
        files.iter().all(|f| old.join(f).is_file())
            && wall.metadata().is_ok_and(|m| m.len() == bytes.len() as u64)
            && fs::read(wall).is_ok_and(|b| b == bytes)
    };
    if let Some(old) = kept.iter().rev().find(same) {
        let wall = picture(old);
        fs::copy(&wall, dir.join(wall.file_name().context("No wallpaper")?))?;
        for f in files {
            fs::copy(old.join(f), dir.join(f))?;
        }
        return Ok(());
    }
    let mut picture = image::open(&img)?;
    if picture.width() > 3840 || picture.height() > 2160 {
        picture = picture.thumbnail(3840, 2160);
        picture.save(dir.join("wall.png"))?
    } else {
        let png = img
            .extension()
            .is_some_and(|e| e.eq_ignore_ascii_case("png"));
        fs::write(dir.join(if png { "wall.png" } else { "wall.jpg" }), bytes)?;
    }
    if sketched {
        sketch::maps(&picture, dir)?;
    }
    fs::write(dir.join("tone"), sketch::tone(&picture).to_string())?;
    Ok(())
}
pub fn switch(
    action: &str,
    new: Option<(&str, V)>,
    expected: Option<&PathBuf>,
) -> Result<Option<PathBuf>> {
    let _lock = lock()?;
    let mut s = state()?;
    let old = s.stack.last().cloned();
    if expected.is_some() && expected != old.as_ref() {
        return Ok(old);
    }
    // Serialize the schedule check with disable, including a switch already queued by watch.
    if s.disabled && matches!(action, "scheduled" | "resume") {
        return Ok(old);
    }
    if old.is_none() && matches!(action, "reset" | "disable") && !data().join("active").exists() {
        if action == "disable" && !s.disabled {
            s.disabled = true;
            save_state(&s)?;
        }
        if data().join("noctalia-hidden").exists() {
            sync_panels(false);
        }
        return Ok(None);
    }
    check()?;
    if data().join("active").exists() {
        bail!("Run ./hytheme-gtk reset from the v0.1.1 checkout before switching")
    }
    // Deleted again when anything below fails.
    let mut made = None;
    if let Some((k, t)) = new {
        let temp = tempfile::Builder::new().prefix("gen-").tempdir_in(data())?;
        let p = temp.path();
        let dialect = dialect();
        let fragment = p.join(dialect.file());
        fs::write(&fragment, model::fragment(&t, dialect)?)?;
        std::thread::scope(|side| {
            let wallpaper = side.spawn(|| wallpaper(&t, &s.stack, p));
            verify(&fragment)?;
            adapters::render(&t, p)?;
            wallpaper.join().expect("the wallpaper thread")
        })?;
        fs::write(p.join("theme.json"), t.to_string())?;
        fs::write(p.join("id"), k)?;
        if action != "preview" {
            s.disabled = false;
        }
        s.stack.push(p.into());
        s.stack.drain(..s.stack.len().saturating_sub(KEEP));
        made = Some(temp)
    } else {
        match action {
            "disable" => {
                s.disabled = true;
                s.stack.clear();
            }
            "reset" => s.stack.clear(),
            "rollback" => {
                s.stack.pop().context("No earlier generation")?;
            }
            "resume" => {
                let dir = old.as_ref().context("No saved theme")?;
                dress(dir)?;
                if !shown(&ipc("/layers")?, &namespace(dir))
                    && let Err(e) = start(dir, None)
                {
                    undress()?;
                    return Err(e);
                }
                sync_panels(true);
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
        match target {
            Some(p) => {
                dress(p)?;
                start(p, old.as_ref())?
            }
            None => undress()?,
        }
        save_state(&s)?;
        Ok(())
    })();
    if let Err(err) = result {
        if let Some(p) = target {
            stop(p)
        }
        undress()
            .and_then(|_| old.as_ref().map_or(Ok(()), |p| dress(p)))
            .context(format!("Recovery failed after {err}"))?;
        return Err(err);
    }
    if let Some(temp) = made {
        let _ = temp.keep();
    }
    if let Some(p) = old {
        stop(&p)
    }
    sweep(&s.stack);
    if let Err(err) = sync::refresh(target.map(|p| p.as_path()), false) {
        eprintln!("App sync skipped: {err}")
    }
    if let Err(err) = sync::chrome_color(target.map(|p| p.as_path())) {
        eprintln!("Chrome color skipped: {err}")
    }
    sync_panels(target.is_some());
    Ok(target.cloned())
}
#[cfg(test)]
#[test]
fn login_line_counts_only_when_it_runs_resume() {
    use Dialect::*;
    let tmp = tempfile::tempdir().unwrap();
    let dir = tmp.path();
    let put = |name: &str, text: &str| fs::write(dir.join(name), text).unwrap();
    assert!(!starts_at_login(dir, Conf));
    put(
        "hyprland.conf",
        "# exec-once = hytheme resume\nbind = SUPER, U, exec, ~/.local/bin/hytheme gallery\nbind = SUPER, R, exec, hytheme resume\n",
    );
    put("hyprland.conf.bak", "exec-once = hytheme resume\n");
    assert!(!starts_at_login(dir, Conf));
    fs::create_dir(dir.join("parts")).unwrap();
    put("parts/startup.conf", &login_line(Conf));
    assert!(starts_at_login(dir, Conf));
    // After the move to Lua the old files are no longer read.
    assert!(!starts_at_login(dir, Lua));
    put(
        "hyprland.lua",
        "-- hytheme resume\nhl.bind(\"SUPER + R\", hl.dsp.exec_cmd(\"hytheme resume\"))\n",
    );
    assert!(!starts_at_login(dir, Lua));
    put(
        "startup.lua",
        "hl.on(\"hyprland.start\", function ()\n  hl.exec_cmd(\"hytheme resume\")\nend)\n",
    );
    assert!(starts_at_login(dir, Lua));
}
#[cfg(test)]
#[test]
fn the_suggested_login_line_is_recognized() {
    for (dialect, name) in [(Dialect::Conf, "a.conf"), (Dialect::Lua, "a.lua")] {
        let dir = tempfile::tempdir().unwrap();
        fs::write(dir.path().join(name), login_line(dialect)).unwrap();
        assert!(starts_at_login(dir.path(), dialect), "{dialect:?}");
    }
    // The folder names in the line are the user's own.
    let dir = tempfile::tempdir().unwrap();
    let line = "exec-once = /home/bindi/bin/hytheme resume";
    fs::write(dir.path().join("a.conf"), line).unwrap();
    assert!(starts_at_login(dir.path(), Dialect::Conf));
}
#[cfg(test)]
#[test]
fn versions_are_read_from_what_hyprland_prints() {
    assert_eq!(
        version("Hyprland 0.57.2 built from branch v0.57.2 at commit 11cbc6c5"),
        Some((0, 57))
    );
    assert_eq!(version("foot version: 1.25.0 +pgo +ime"), Some((1, 25)));
    assert_eq!(
        version("Hyprland, built from branch main (1.5 scale)"),
        None
    );
    assert_eq!(version("config ok"), None);
    assert_eq!(version(""), None);
}
