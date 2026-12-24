// Only files registered locally by the user can be refreshed. Theme packages
// cannot choose a destination, command, extension or setting.
use super::*;

fn documents(t: &V) -> Result<Vec<(PathBuf, V)>> {
    let p = t["palette"].as_array().context("Missing palette")?;
    let (bg, surface, fg, accent, focus) = (&p[0], &p[1], &p[2], &p[3], &p[4]);
    let rgb = |v: &V| -> Result<V> {
        let n = u32::from_str_radix(v.as_str().context("color")?.trim_start_matches('#'), 16)?;
        Ok(json!([n >> 16, n >> 8 & 255, n & 255]))
    };
    let name = "Hyprcus Desktop";
    Ok(vec![
        (
            home().join(".t3/userdata/themes/hyprcus-desktop.json"),
            json!({"name":name,"appearance":"dark","canvas":bg,"accent":accent,"colors":{"text":fg,"surface":surface,"focus":focus}}),
        ),
        (
            home().join(".config/zed/themes/hyprcus-desktop.json"),
            json!({"name":name,"author":"Hyprcus","themes":[{"name":name,"appearance":"dark","style":{"background":bg,"surface.background":surface,"editor.background":bg,"text":fg,"text.accent":accent,"border.focused":focus,"terminal.background":bg,"terminal.foreground":fg}}]}),
        ),
        (
            home().join(".vscode/extensions/hyprcus.desktop-1.0.0/themes/hyprcus.json"),
            json!({"name":name,"type":"dark","colors":{"editor.background":bg,"editor.foreground":fg,"sideBar.background":surface,"activityBar.background":bg,"statusBar.background":surface,"focusBorder":focus,"button.background":accent,"button.foreground":bg,"terminal.background":bg}}),
        ),
        (
            home().join(".vscode/extensions/hyprcus.desktop-1.0.0/package.json"),
            json!({"name":"desktop","publisher":"hyprcus","displayName":name,"version":"1.0.0","engines":{"vscode":"^1.75.0"},"categories":["Themes"],"contributes":{"themes":[{"label":name,"uiTheme":"vs-dark","path":"./themes/hyprcus.json"}]}}),
        ),
        (
            data().join("chrome/manifest.json"),
            json!({"manifest_version":3,"version":"1.0","name":name,"theme":{"colors":{"frame":rgb(bg)?,"toolbar":rgb(surface)?,"tab_text":rgb(fg)?,"bookmark_text":rgb(fg)?,"ntp_background":rgb(bg)?,"ntp_text":rgb(fg)?,"ntp_link":rgb(accent)?}}}),
        ),
    ])
}
pub fn refresh(dir: Option<&Path>, register: bool) -> Result<()> {
    write_profiles(dir, register, false)
}

pub fn chrome() -> Result<PathBuf> {
    let dir = session::current()?.context("Apply a theme before connecting Chrome")?;
    write_profiles(Some(&dir), true, true)?;
    Ok(data().join("chrome"))
}

fn write_profiles(dir: Option<&Path>, register: bool, chrome_only: bool) -> Result<()> {
    let base = data().join("app-sync");
    if !register && !base.is_dir() {
        return Ok(());
    }
    ensure!(
        data() == home().join(".local/share/hytheme"),
        "App sync is unavailable in isolated sessions"
    );
    fs::create_dir_all(&base)?;
    let t = match dir {
        Some(path) => serde_json::from_slice(&fs::read(path.join("theme.json"))?)?,
        None => model::blank(),
    };
    for (path, doc) in documents(&t)? {
        if chrome_only && path != data().join("chrome/manifest.json") {
            continue;
        }
        let last = base.join(path.strip_prefix(home())?);
        fs::create_dir_all(last.parent().unwrap())?;
        let backup = last.with_extension("original");
        if !last.exists() && !register {
            continue;
        }
        if path.is_symlink() || path.parent().is_some_and(Path::is_symlink) {
            ensure!(!chrome_only, "Chrome theme path is a symbolic link");
            continue;
        }
        if path.try_exists()? {
            let bytes = fs::read(&path)?;
            if last.exists() {
                if bytes != fs::read(&last)? {
                    ensure!(
                        !chrome_only,
                        "Chrome theme contains local changes. Kept {}",
                        path.display()
                    );
                    eprintln!("Keeping external changes to {}", path.display());
                    continue;
                }
            } else {
                ensure!(
                    serde_json::from_slice::<V>(&bytes)? == doc,
                    "Existing file: {}",
                    path.display()
                );
                fs::write(&backup, bytes)?;
            }
        }
        let parent = path.parent().unwrap();
        fs::create_dir_all(parent)?;
        let bytes = if dir.is_some() {
            serde_json::to_vec_pretty(&doc)?
        } else if backup.is_file() {
            fs::read(&backup)?
        } else {
            if path.exists() {
                fs::remove_file(&path)?
            }
            continue;
        };
        let temp = tempfile::NamedTempFile::new_in(parent)?;
        fs::write(temp.path(), &bytes)?;
        temp.persist(&path)?;
        fs::write(last, bytes)?;
    }
    Ok(())
}
