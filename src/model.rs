use super::*;
use std::sync::LazyLock;
static SPEC: LazyLock<V> =
    LazyLock::new(|| serde_json::from_str(include_str!("schema.json")).unwrap());
pub fn id(k: &str) -> Result<()> {
    ensure!(
        (1..=48).contains(&k.len())
            && k.as_bytes()[0].is_ascii_lowercase()
            && k.bytes()
                .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == b'-'),
        "Invalid preset ID: {k}"
    );
    Ok(())
}
pub fn list() -> Result<Vec<String>> {
    let mut keys = vec![];
    for root in [root().join("themes"), data().join("themes")] {
        if !root.exists() {
            continue;
        }
        for f in fs::read_dir(root)? {
            let f = f?;
            let k = f.file_name().to_string_lossy().into_owned();
            if id(&k).is_ok() && f.path().join("theme.json").is_file() {
                keys.push(k)
            }
        }
    }
    keys.sort();
    keys.dedup();
    Ok(keys)
}
fn palette(v: &V) -> bool {
    v.as_array().is_some_and(|a| {
        a.len() == 5
            && a.iter().all(|x| {
                x.as_str().is_some_and(|s| {
                    s.len() == 7
                        && s.starts_with('#')
                        && s[1..].bytes().all(|c| c.is_ascii_hexdigit())
                })
            })
    })
}
pub fn validate(t: &V) -> Result<()> {
    let obj = t.as_object().context("Expected theme object")?;
    let base = SPEC["default"].as_object().unwrap();
    ensure!(
        base.len() == obj.len() && base.keys().all(|k| obj.contains_key(k)) && t["version"] == 1,
        "Unexpected schema"
    );
    for (k, choices) in SPEC["choices"].as_object().unwrap() {
        ensure!(choices.as_array().unwrap().contains(&t[k]), "Invalid {k}")
    }
    for (k, b) in SPEC["ranges"].as_object().unwrap() {
        let n = t[k].as_f64().with_context(|| k.clone())?;
        ensure!(
            n >= b[0].as_f64().unwrap()
                && n <= b[1].as_f64().unwrap()
                && (t[k].is_u64()
                    || matches!(k.as_str(), "alpha" | "active" | "inactive" | "speed")),
            "Invalid {k}"
        )
    }
    for k in ["name", "author", "description", "font", "icons", "cursor"] {
        let s = t[k].as_str().context("Expected text")?;
        ensure!(
            s.len() <= 200 && !s.chars().any(char::is_control),
            "Invalid {k}"
        );
        if matches!(k, "font" | "icons" | "cursor") {
            ensure!(
                !s.is_empty()
                    && s.bytes()
                        .all(|b| b.is_ascii_alphanumeric() || b" ._-".contains(&b)),
                "Invalid {k}"
            )
        }
    }
    ensure!(
        palette(&t["palette"]) && matches!(t["workspace_count"].as_u64(), Some(1..=10)),
        "Invalid palette or workspace count"
    );
    let curve = t["curve"].as_array().context("curve")?;
    ensure!(
        curve.len() == 4
            && curve
                .iter()
                .enumerate()
                .all(|(i, v)| v.as_f64().is_some_and(|x| if i % 2 == 0 {
                    (0.0..=1.0).contains(&x)
                } else {
                    x.abs() <= 2.0
                })),
        "Invalid curve"
    );
    for k in ["modules", "quick", "pins", "tabs"] {
        let a = t[k].as_array().context("Invalid group")?;
        let mut seen = vec![];
        let groups = if k == "modules" {
            ensure!(a.len() == 3, "Expected three groups");
            a.as_slice()
        } else {
            std::slice::from_ref(&t[k])
        };
        let allowed = if k == "modules" {
            &SPEC[k]
        } else {
            &SPEC["parts"][k]
        };
        for g in groups {
            for item in g.as_array().context("Invalid group")? {
                ensure!(
                    allowed.as_array().unwrap().contains(item) && !seen.contains(&item),
                    "Invalid {k}"
                );
                seen.push(item)
            }
        }
        ensure!(!seen.is_empty(), "Empty {k}")
    }
    for (k, v) in t["components"].as_object().context("components")? {
        ensure!(
            SPEC["apps"].as_array().unwrap().contains(&json!(k)),
            "Unknown adapter"
        );
        for (field, x) in v.as_object().context("adapter")? {
            ensure!(
                (field == "enabled" && x.is_boolean()) || (field == "palette" && palette(x)),
                "Invalid adapter"
            )
        }
    }
    for k in ["wallpaper", "screenshot"] {
        let s = t[k].as_str().context("Invalid image")?;
        if !s.is_empty() {
            let p = Path::new(s);
            ensure!(
                p.is_absolute()
                    && p.is_file()
                    && !p.is_symlink()
                    && p.metadata()?.len() <= 24 * 1024 * 1024,
                "Invalid image"
            );
            let (w, h) = image::image_dimensions(p)?;
            ensure!(u64::from(w) * u64::from(h) <= 32_000_000, "Image too large")
        }
    }
    Ok(())
}
fn tweaks(k: &str) -> PathBuf {
    data().join("tweaks").join(format!("{k}.json"))
}
/// Whether the user changed this theme when applying it.
pub fn changed(k: &str) -> bool {
    tweaks(k).is_file()
}
/// Keep what the user changed about a theme, so every later switch to it uses the same choices.
pub fn remember(k: &str, t: &V) -> Result<()> {
    let base = stock(k)?;
    let own: serde_json::Map<String, V> = t
        .as_object()
        .context("Expected theme object")?
        .iter()
        .filter(|(field, v)| base.get(field.as_str()).is_some_and(|b| b != *v))
        .map(|(field, v)| (field.clone(), v.clone()))
        .collect();
    let path = tweaks(k);
    if own.is_empty() {
        return forget(k);
    }
    let dir = path.parent().unwrap();
    fs::create_dir_all(dir)?;
    let mut file = tempfile::NamedTempFile::new_in(dir)?;
    serde_json::to_writer_pretty(&mut file, &own)?;
    file.persist(path)?;
    Ok(())
}
pub fn forget(k: &str) -> Result<()> {
    match fs::remove_file(tweaks(k)) {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => Err(e.into()),
        _ => Ok(()),
    }
}
/// A theme with the user's own changes on top.
pub fn load(k: &str) -> Result<V> {
    let base = stock(k)?;
    let Ok(own) = fs::read(tweaks(k)) else {
        return Ok(base);
    };
    let mut t = base.clone();
    if let Ok(own) = serde_json::from_slice::<serde_json::Map<String, V>>(&own) {
        t.as_object_mut().unwrap().extend(own);
    }
    Ok(match validate(&t) {
        Ok(()) => t,
        Err(e) => {
            eprintln!("Ignoring saved changes to {k}: {e}");
            base
        }
    })
}
/// A theme exactly as its package describes it.
pub fn stock(k: &str) -> Result<V> {
    id(k)?;
    let p = root().join("themes").join(k);
    read_theme(
        if p.exists() {
            p
        } else {
            data().join("themes").join(k)
        },
        0,
    )
}
pub fn read_theme(dir: PathBuf, depth: u8) -> Result<V> {
    let path = dir.join("theme.json");
    ensure!(
        depth < 12 && !path.is_symlink() && path.metadata()?.len() < 131072,
        "Invalid package or inheritance cycle"
    );
    let mut obj: serde_json::Map<String, V> = serde_json::from_slice(&fs::read(path)?)?;
    let mut t = if let Some(parent) = obj.remove("extends") {
        let key = parent.as_str().context("extends")?;
        id(key)?;
        let p = root().join("themes").join(key);
        read_theme(
            if p.exists() {
                p
            } else {
                data().join("themes").join(key)
            },
            depth + 1,
        )?
    } else {
        SPEC["default"].clone()
    };
    for k in ["wallpaper", "screenshot"] {
        if let Some(s) = obj.get(k).and_then(V::as_str).filter(|s| !s.is_empty()) {
            ensure!(
                Path::new(s).file_name() == Some(s.as_ref()),
                "Invalid image path"
            );
            obj.insert(k.into(), json!(dir.join(s)));
        }
    }
    t.as_object_mut().unwrap().extend(obj);
    validate(&t)?;
    Ok(t)
}
pub fn save(mut t: V, out: &Path) -> Result<()> {
    validate(&t)?;
    let parent = out.parent().context("Invalid destination")?;
    fs::create_dir_all(parent)?;
    let tmp = tempfile::tempdir_in(parent)?;
    for k in ["wallpaper", "screenshot"] {
        let s = t[k].as_str().unwrap();
        if !s.is_empty() {
            let name = format!(
                "{k}.{}",
                Path::new(s)
                    .extension()
                    .context("Image extension")?
                    .to_string_lossy()
            );
            fs::copy(s, tmp.path().join(&name))?;
            t[k] = json!(name)
        }
    }
    fs::write(
        tmp.path().join("theme.json"),
        serde_json::to_vec_pretty(&t)?,
    )?;
    ensure!(!out.try_exists()?, "Destination exists");
    fs::rename(tmp.path(), out)?;
    // A new theme must not inherit changes made to an older one with the same name.
    if let Some(k) = out.file_name().and_then(|k| k.to_str())
        && out.parent() == Some(&data().join("themes"))
    {
        forget(k)?
    }
    Ok(())
}
pub fn blank() -> V {
    SPEC["default"].clone()
}
pub fn wall(t: &V) -> Result<PathBuf> {
    let s = t["wallpaper"].as_str().unwrap();
    if s.is_empty() {
        let hex = &t["palette"][0].as_str().context("Missing background")?[1..];
        let rgb = u32::from_str_radix(hex, 16)?.to_be_bytes();
        let dir = data().join("backgrounds");
        fs::create_dir_all(&dir)?;
        let path = dir.join(format!("{hex}.png"));
        if !path.is_file() {
            let mut tmp = tempfile::NamedTempFile::new_in(dir)?;
            image::RgbImage::from_pixel(16, 16, image::Rgb([rgb[1], rgb[2], rgb[3]]))
                .write_to(&mut tmp, image::ImageFormat::Png)?;
            tmp.persist(&path)?;
        }
        Ok(path)
    } else {
        displayable(Path::new(s))
    }
}
/// Qt reads WebP only with an optional plugin, so the shell gets a cached PNG.
pub fn displayable(source: &Path) -> Result<PathBuf> {
    use std::hash::{DefaultHasher, Hash, Hasher};
    if !source
        .extension()
        .is_some_and(|e| e.eq_ignore_ascii_case("webp"))
    {
        return Ok(source.into());
    }
    let meta = fs::metadata(source)?;
    let mut hash = DefaultHasher::new();
    (source, meta.len(), meta.modified()?).hash(&mut hash);
    let dir = data().join("backgrounds");
    fs::create_dir_all(&dir)?;
    let path = dir.join(format!("{:016x}.png", hash.finish()));
    if !path.is_file() {
        let mut tmp = tempfile::NamedTempFile::new_in(dir)?;
        image::open(source)?.write_to(&mut tmp, image::ImageFormat::Png)?;
        tmp.persist(&path)?;
    }
    Ok(path)
}
pub fn fragment(t: &V) -> Result<String> {
    validate(t)?;
    let c = |i: usize| &t["palette"][i].as_str().unwrap()[1..];
    let mut lines = String::new();
    for (k, field) in [
        ("general:border_size", "border"),
        ("general:gaps_in", "gap"),
        ("general:gaps_out", "outer"),
        ("decoration:rounding", "rounding"),
        ("decoration:active_opacity", "active"),
        ("decoration:inactive_opacity", "inactive"),
    ] {
        lines += &format!("{k} = {}\n", t[field])
    }
    lines += &format!(
        "general:layout = {}\ngeneral:col.active_border = rgb({}) rgb({}) {}deg\ngeneral:col.inactive_border = rgb({})\n",
        t["layout"].as_str().unwrap(),
        c(3),
        c(4),
        t["angle"],
        c(1)
    );
    for (k, field) in [("blur", "size"), ("shadow", "range")] {
        let n = t[k].as_u64().unwrap();
        lines += &format!(
            "decoration:{k}:enabled = {}\ndecoration:{k}:{field} = {}\n",
            n > 0,
            n.max(1)
        )
    }
    let speed = t["speed"].as_f64().unwrap();
    lines += &format!("animations:enabled = {}\n", speed > 0.);
    // The shell changes the wallpaper itself. A fade by the compositor would darken it.
    lines += "layerrule = no_anim on, match:namespace ^hyprcus-.*-wall$\n";
    if speed > 0. {
        lines += &format!(
            "bezier = hytheme,{}\n",
            t["curve"]
                .as_array()
                .unwrap()
                .iter()
                .map(V::to_string)
                .collect::<Vec<_>>()
                .join(",")
        );
        for (name, style) in [
            ("windowsIn", "popin 88%"),
            ("windowsOut", "popin 94%"),
            ("workspaces", t["motion"].as_str().unwrap()),
        ] {
            lines += &format!("animation = {name},1,{speed},hytheme,{style}\n")
        }
    }
    Ok(lines)
}
