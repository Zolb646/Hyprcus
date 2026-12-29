use super::*;
use std::{
    io::{BufRead, BufReader, ErrorKind},
    os::unix::net::UnixStream,
    process::Stdio,
    thread::sleep,
    time::{Duration, Instant},
};
pub fn save(day: &str, night: &str, ws: &[String]) -> Result<()> {
    model::load(day)?;
    model::load(night)?;
    let mut rules = json!({"day":day,"night":night,"workspaces":{}});
    for item in ws {
        let (name, key) = item.split_once('=').context("Use NAME=THEME")?;
        model::load(key)?;
        rules["workspaces"][name] = json!(key)
    }
    fs::create_dir_all(data())?;
    let mut file = tempfile::NamedTempFile::new_in(data())?;
    serde_json::to_writer(&mut file, &rules)?;
    file.persist(data().join("schedule.json"))?;
    Ok(())
}
fn rules() -> Result<V> {
    let file = data().join("schedule.json");
    let text = fs::read(&file)
        .context("No schedule yet. Run hytheme schedule --day THEME --night THEME")?;
    serde_json::from_slice(&text).with_context(|| format!("Cannot read {}", file.display()))
}
/// The hour on the user's clock.
fn hour() -> i32 {
    // Both calls only touch the clock's own data and `local`, and nothing here changes TZ.
    unsafe {
        let now = libc::time(std::ptr::null_mut());
        let mut local = std::mem::zeroed();
        // A running program notices another time zone only when it asks again.
        libc::tzset();
        libc::localtime_r(&now, &mut local);
        local.tm_hour
    }
}
/// The theme the schedule has for this workspace and hour.
fn wanted() -> Result<String> {
    let rules = rules()?;
    let workspace: V = serde_json::from_str(&session::ipc("j/activeworkspace")?)?;
    let part = if (7..19).contains(&hour()) {
        "day"
    } else {
        "night"
    };
    rules["workspaces"]
        .get(workspace["name"].as_str().unwrap_or(""))
        .unwrap_or(&rules[part])
        .as_str()
        .map(String::from)
        .context("schedule.json names no theme")
}
/// Switch when the schedule wants another theme than before. `tries` are left for `theme`.
fn follow(theme: &mut String, tries: &mut u8) -> Result<()> {
    let key = wanted()?;
    if key != *theme {
        (*theme, *tries) = (key, 3);
    }
    // One picked by hand stays until then.
    if active()? == *theme {
        *tries = 0;
    }
    if *tries == 0 {
        return Ok(());
    }
    // The program on disk may be newer than this process, so it does the work.
    if Command::new(program())
        .args(["apply", theme, "--scheduled"])
        .stdout(Stdio::null())
        .status()
        .is_ok_and(|s| s.success())
    {
        *tries = 0;
        return Ok(());
    }
    eprintln!("Could not switch to {theme}");
    *tries -= 1;
    // A theme whose shell cannot start would flash up every minute.
    if *tries == 0 {
        session::ipc(&format!(
            "/notify 3 15000 0 Hyprcus could not switch to {theme}. Run hytheme apply {theme} to see why."
        ))?;
    }
    Ok(())
}
fn listen() -> Result<BufReader<UnixStream>> {
    Ok(BufReader::new(session::connect(".socket2.sock")?))
}
/// Wait for another workspace, a minute at most. False when Hyprland has hung up.
fn wait(events: &mut BufReader<UnixStream>) -> bool {
    let end = Instant::now() + Duration::from_secs(60);
    // Hyprland cuts long events, also in the middle of a letter, so they are read as bytes.
    let mut line = vec![];
    loop {
        let left = end.saturating_duration_since(Instant::now());
        if left.is_zero() {
            return true;
        }
        if events.get_ref().set_read_timeout(Some(left)).is_err() {
            return false;
        }
        line.clear();
        match events.read_until(b'\n', &mut line) {
            Ok(0) => return false,
            Ok(_) if line.starts_with(b"workspace>>") || line.starts_with(b"focusedmon>>") => {
                return true;
            }
            Ok(_) => {}
            Err(e) => return matches!(e.kind(), ErrorKind::WouldBlock | ErrorKind::TimedOut),
        }
    }
}
/// Follow the schedule until Hyprland ends.
pub fn watch() -> Result<()> {
    rules()?;
    let mut events = listen()?;
    let (mut theme, mut tries) = (String::new(), 0);
    loop {
        if let Err(e) = follow(&mut theme, &mut tries) {
            // A child Hyprland left behind can hold the event socket open, so this one tells.
            if session::connect(".socket.sock").is_err() {
                return Ok(());
            }
            eprintln!("{e:#}");
        }
        if !wait(&mut events) {
            // It also hangs up on a listener that fell behind.
            sleep(Duration::from_secs(1));
            if let Ok(again) = listen() {
                events = again;
            }
        }
    }
}
