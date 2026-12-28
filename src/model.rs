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
/// Saved choices name pictures by their full path. One that came with Hyprcus is looked up where
/// the themes are now, as the checkout it was chosen from may be gone. Any other lost picture is
/// left out, so the theme shows its own.
fn find_pictures(own: &mut serde_json::Map<String, V>) {
    for k in ["wallpaper", "screenshot"] {
        let Some(saved) = own.get(k).and_then(V::as_str).map(PathBuf::from) else {
            continue;
        };
        if saved.as_os_str().is_empty() || saved.is_file() {
            continue;
        }
        // The last three parts are themes/ID/FILE.
        let parts: Vec<_> = saved.iter().collect();
        let tail: PathBuf = parts[parts.len().saturating_sub(3)..].iter().collect();
        let now = root().join(&tail);
        if tail.starts_with("themes") && now.is_file() {
            own.insert(k.into(), json!(now));
        } else {
            eprintln!("Forgetting a picture that is gone: {}", saved.display());
            own.remove(k);
        }
    }
}
/// Keep what the user changed about a theme, so every later switch to it uses the same choices.
pub fn remember(k: &str, t: &V) -> Result<()> {
    let base = stock(k)?;
    let mut own = t.as_object().context("Expected theme object")?.clone();
    find_pictures(&mut own);
    own.retain(|field, v| base.get(field.as_str()).is_some_and(|b| *b != *v));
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
    if let Ok(mut own) = serde_json::from_slice::<serde_json::Map<String, V>>(&own) {
        find_pictures(&mut own);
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
        let dir = data().join("backgrounds");
        fs::create_dir_all(&dir)?;
        let path = dir.join(format!("{hex}.png"));
        if !path.is_file() {
            let mut tmp = tempfile::NamedTempFile::new_in(dir)?;
            image::RgbImage::from_pixel(16, 16, image::Rgb(color::rgb(hex)?))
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
/// The theme of a saved generation. One written by an older version may miss newer fields.
pub fn saved(dir: &Path) -> Result<V> {
    let own: serde_json::Map<String, V> =
        serde_json::from_slice(&fs::read(dir.join("theme.json"))?)?;
    let mut t = blank();
    for (field, v) in t.as_object_mut().unwrap() {
        if let Some(own) = own.get(field) {
            *v = own.clone()
        }
    }
    Ok(t)
}
/// Hyprland reads its settings in its own format or, since 0.55, in Lua. 0.57 reads only Lua.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Dialect {
    Conf,
    Lua,
}
impl Dialect {
    pub fn file(self) -> &'static str {
        match self {
            Dialect::Conf => "hypr.conf",
            Dialect::Lua => "hypr.lua",
        }
    }
}
/// What Hyprland itself has to change for a theme. Every setting is always written, so one
/// theme can follow another without reading the user's config again.
pub fn fragment(t: &V, dialect: Dialect) -> Result<String> {
    use Dialect::*;
    validate(t)?;
    let color = |i: usize| format!("rgb({})", &t["palette"][i].as_str().unwrap()[1..]);
    let word = |s: &str| match dialect {
        Conf => s.to_string(),
        Lua => format!("{s:?}"),
    };
    let mut out = String::new();
    let mut set = |key: &str, mut value: String| {
        if dialect == Conf {
            out += &format!("{key} = {value}\n");
            return;
        }
        // general:col.active_border is { general = { col = { active_border = ... } } }.
        for part in key.rsplit([':', '.']) {
            value = format!("{{ {part} = {value} }}")
        }
        out += &format!("hl.config({value})\n")
    };
    for (key, field) in [
        ("general:border_size", "border"),
        ("general:gaps_in", "gap"),
        ("general:gaps_out", "outer"),
        ("decoration:rounding", "rounding"),
        ("decoration:active_opacity", "active"),
        ("decoration:inactive_opacity", "inactive"),
    ] {
        set(key, t[field].to_string())
    }
    set("general:layout", word(t["layout"].as_str().unwrap()));
    let (from, to, angle) = (color(3), color(4), &t["angle"]);
    set(
        "general:col.active_border",
        match dialect {
            Conf => format!("{from} {to} {angle}deg"),
            Lua => format!("{{ colors = {{ {from:?}, {to:?} }}, angle = {angle} }}"),
        },
    );
    set("general:col.inactive_border", word(&color(1)));
    for (k, field) in [("blur", "size"), ("shadow", "range")] {
        let n = t[k].as_u64().unwrap();
        set(&format!("decoration:{k}:enabled"), (n > 0).to_string());
        set(&format!("decoration:{k}:{field}"), n.max(1).to_string())
    }
    let speed = t["speed"].as_f64().unwrap();
    set("animations:enabled", (speed > 0.).to_string());
    // The shell changes the wallpaper itself. A fade by the compositor would darken it. Hyprland
    // keeps one rule for each name, so a theme change does not add another.
    let walls = "^hyprcus-.*-wall$";
    out += &match dialect {
        Conf => format!(
            "layerrule[hyprcus-wall]:match:namespace = {walls}\nlayerrule[hyprcus-wall]:no_anim = on\n"
        ),
        Lua => format!(
            "hl.layer_rule({{ name = \"hyprcus-wall\", match = {{ namespace = {walls:?} }}, no_anim = true }})\n"
        ),
    };
    if speed > 0. {
        let p: Vec<String> = t["curve"]
            .as_array()
            .unwrap()
            .iter()
            .map(V::to_string)
            .collect();
        out += &match dialect {
            Conf => format!("bezier = hytheme,{}\n", p.join(",")),
            Lua => format!(
                "hl.curve(\"hytheme\", {{ type = \"bezier\", points = {{ {{ {}, {} }}, {{ {}, {} }} }} }})\n",
                p[0], p[1], p[2], p[3]
            ),
        };
        for (leaf, style) in [
            ("windowsIn", "popin 88%"),
            ("windowsOut", "popin 94%"),
            ("workspaces", t["motion"].as_str().unwrap()),
        ] {
            out += &match dialect {
                Conf => format!("animation = {leaf},1,{speed},hytheme,{style}\n"),
                Lua => format!(
                    "hl.animation({{ leaf = {leaf:?}, enabled = true, speed = {speed}, bezier = \"hytheme\", style = {style:?} }})\n"
                ),
            }
        }
    }
    Ok(out)
}
#[cfg(test)]
mod tests {
    use super::*;
    // The old format's keys, in the order they are written, found again in the Lua lines.
    #[test]
    fn every_theme_has_the_same_look_in_both_languages() {
        for k in list().unwrap() {
            let mut t = stock(&k).unwrap();
            for speed in [json!(0), json!(2.5)] {
                t["speed"] = speed;
                let (conf, lua) = (
                    fragment(&t, Dialect::Conf).unwrap(),
                    fragment(&t, Dialect::Lua).unwrap(),
                );
                // One rule in both, though the old format needs a line for each of its fields.
                let (rule, look): (Vec<&str>, Vec<&str>) =
                    conf.lines().partition(|l| l.contains("hyprcus-wall"));
                assert_eq!(
                    rule,
                    [
                        "layerrule[hyprcus-wall]:match:namespace = ^hyprcus-.*-wall$",
                        "layerrule[hyprcus-wall]:no_anim = on"
                    ]
                );
                let (rule, lua): (Vec<&str>, Vec<&str>) =
                    lua.lines().partition(|l| l.contains("hyprcus-wall"));
                assert_eq!(
                    rule,
                    [
                        "hl.layer_rule({ name = \"hyprcus-wall\", match = { namespace = \"^hyprcus-.*-wall$\" }, no_anim = true })"
                    ]
                );
                assert_eq!(look.len(), lua.len(), "{k}");
                for (old, new) in look.into_iter().zip(lua) {
                    let (key, value) = old.split_once(" = ").unwrap();
                    match key {
                        "bezier" => assert!(new.starts_with("hl.curve(\"hytheme\""), "{new}"),
                        "animation" => {
                            let leaf = value.split(',').next().unwrap();
                            assert!(
                                new.starts_with(&format!("hl.animation({{ leaf = {leaf:?}")),
                                "{new}"
                            )
                        }
                        _ => {
                            let path: String = key
                                .split([':', '.'])
                                .map(|part| format!("{{ {part} = "))
                                .collect();
                            assert!(
                                new.starts_with(&format!("hl.config({path}")),
                                "{old} / {new}"
                            )
                        }
                    }
                }
            }
        }
    }
    #[test]
    fn a_generation_from_an_older_version_gets_the_missing_fields() {
        let dir = tempfile::tempdir().unwrap();
        fs::write(
            dir.path().join("theme.json"),
            r#"{"name":"Old","rounding":7,"gone":1}"#,
        )
        .unwrap();
        let t = saved(dir.path()).unwrap();
        assert_eq!(t["rounding"], 7);
        validate(&t).unwrap();
    }
}
