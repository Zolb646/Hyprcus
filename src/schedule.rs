use super::*;
use std::{
    io::{BufRead, BufReader, Write},
    os::unix::net::UnixStream,
    time::Duration,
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
    let file = data().join("schedule.json");
    if file.exists() {
        let mut bak = tempfile::NamedTempFile::new_in(data())?;
        bak.write_all(&fs::read(&file)?)?;
        bak.keep()?;
    }
    let mut tmp = tempfile::NamedTempFile::new_in(data())?;
    serde_json::to_writer(&mut tmp, &rules)?;
    tmp.persist(file)?;
    Ok(())
}
pub fn watch() -> Result<()> {
    let stream = UnixStream::connect(
        PathBuf::from(env::var("XDG_RUNTIME_DIR")?)
            .join("hypr")
            .join(env::var("HYPRLAND_INSTANCE_SIGNATURE")?)
            .join(".socket2.sock"),
    )?;
    let mut reader = BufReader::new(stream);
    let mut last = String::new();
    loop {
        let rules: V = serde_json::from_slice(&fs::read(data().join("schedule.json"))?)?;
        let ws: V = serde_json::from_str(&session::ipc("j/activeworkspace")?)?;
        let hour = Command::new("date").arg("+%H").output()?.stdout;
        let hour: u8 = std::str::from_utf8(&hour)?.trim().parse()?;
        let key = rules["workspaces"]
            .get(ws["name"].as_str().unwrap_or(""))
            .unwrap_or(
                &rules[if (7..19).contains(&hour) {
                    "day"
                } else {
                    "night"
                }],
            )
            .as_str()
            .context("Invalid rules")?;
        if key != last && key != active()? {
            session::switch("", Some((key, model::load(key)?)), None)?;
        }
        last = key.into();
        let deadline = std::time::Instant::now() + Duration::from_secs(60);
        while let Some(left) = deadline.checked_duration_since(std::time::Instant::now()) {
            reader
                .get_ref()
                .set_read_timeout(Some(left.max(Duration::from_millis(1))))?;
            let mut line = String::new();
            match reader.read_line(&mut line) {
                Ok(0) => return Ok(()),
                Ok(_) if line.starts_with("workspace>>") || line.starts_with("focusedmon>>") => {
                    break;
                }
                Ok(_) => {}
                Err(e)
                    if matches!(
                        e.kind(),
                        std::io::ErrorKind::WouldBlock | std::io::ErrorKind::TimedOut
                    ) =>
                {
                    break;
                }
                Err(e) => return Err(e.into()),
            }
        }
    }
}
