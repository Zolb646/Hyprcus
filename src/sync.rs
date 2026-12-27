// Only files registered locally by the user can be refreshed. Theme packages
// cannot choose a destination, command, extension or setting.
use super::*;
use std::process::Stdio;

type Rgb = [u8; 3];

// T3 Code invents every role it is not given from the accent, which clashes with the
// wallpaper colors, so name them all. Status colors stay its own.
fn t3_colors(bg: Rgb, surface: Rgb, fg: Rgb, accent: Rgb, focus: Rgb) -> V {
    let mix = |a: Rgb, b: Rgb, n: f32| -> Rgb {
        std::array::from_fn(|i| {
            (f32::from(a[i]) + (f32::from(b[i]) - f32::from(a[i])) * n).round() as u8
        })
    };
    let side = mix(bg, surface, 0.3);
    let card = mix(bg, surface, 0.55);
    let line = mix(surface, fg, 0.12);
    // Quieter than the text, but still readable on the strongest surface.
    let quiet = (0..=6)
        .rev()
        .map(|n| mix(fg, bg, n as f32 * 0.05))
        .find(|c| color::contrast(*c, surface) >= 4.5)
        .unwrap_or(fg);
    let on = [bg, fg, [0; 3], [255; 3]]
        .into_iter()
        .find(|c| color::contrast(*c, accent) >= 4.5)
        .unwrap_or(bg);
    let mut out = serde_json::Map::new();
    for (value, roles) in [
        (bg, "canvas chrome toolbar terminalBackground"),
        (side, "sidebar"),
        (
            card,
            "surface surfaceRaised surfaceOverlay secondary muted codeBackground",
        ),
        (card, "toolbarControl sidebarControlSurface sidebarRowHover"),
        (
            surface,
            "accentSurface messageSurface toolbarControlHover updateSurface",
        ),
        (
            surface,
            "sidebarRowActive sidebarRowSelected terminalSelection searchMatchBackground",
        ),
        (
            line,
            "border input toolbarBorder sidebarBorder terminalScrollbar",
        ),
        (
            quiet,
            "textMuted mutedForeground placeholder secondaryLabel iconMuted",
        ),
        (quiet, "sidebarMutedForeground terminalScrollbarHover"),
        (
            fg,
            "text toolbarForeground toolbarControlForeground secondaryForeground",
        ),
        (
            fg,
            "accentSurfaceForeground messageForeground codeForeground updateForeground",
        ),
        (
            fg,
            "sidebarForeground terminalForeground searchMatchForeground",
        ),
        (
            accent,
            "accent messageAction update terminalCursor searchMatchActiveBackground",
        ),
        (
            on,
            "accentForeground messageActionForeground searchMatchActiveForeground",
        ),
        (mix(accent, fg, 0.15), "messageActionHover"),
        (focus, "focus"),
    ] {
        let [r, g, b] = value;
        for role in roles.split(' ') {
            out.insert(role.into(), format!("#{r:02x}{g:02x}{b:02x}").into());
        }
    }
    out.into()
}

// Pairs every key in a space-separated list with one of the shades T3 Code gets.
fn roles(shades: &V, table: &[(&str, &str)]) -> serde_json::Map<String, V> {
    table
        .iter()
        .flat_map(|(shade, keys)| {
            keys.split(' ')
                .map(|k| (k.to_string(), shades[*shade].clone()))
        })
        .collect()
}

// Code colors stay in the palette, moved toward the text until they are readable.
fn code_color(c: Rgb, fg: Rgb, bg: Rgb) -> String {
    let [r, g, b] = (0..=10)
        .map(|n| -> Rgb {
            std::array::from_fn(|i| {
                (f32::from(c[i]) + (f32::from(fg[i]) - f32::from(c[i])) * n as f32 / 10.0).round()
                    as u8
            })
        })
        .find(|c| color::contrast(*c, bg) >= 4.5)
        .unwrap_or(fg);
    format!("#{r:02x}{g:02x}{b:02x}")
}

fn zed_style(shades: &V, keyword: &str, string: &str) -> V {
    let mut style = roles(
        shades,
        &[
            (
                "canvas",
                "background editor.background editor.gutter.background terminal.background tab.active_background toolbar.background",
            ),
            (
                "sidebar",
                "panel.background title_bar.background title_bar.inactive_background status_bar.background tab_bar.background tab.inactive_background",
            ),
            (
                "surface",
                "surface.background elevated_surface.background element.background editor.active_line.background editor.subheader.background ghost_element.hover",
            ),
            (
                "accentSurface",
                "element.hover element.active element.selected ghost_element.active ghost_element.selected",
            ),
            (
                "border",
                "border border.variant scrollbar.thumb.background editor.indent_guide panel.indent_guide",
            ),
            (
                "text",
                "text icon editor.foreground editor.active_line_number terminal.foreground",
            ),
            (
                "textMuted",
                "text.muted text.placeholder icon.muted editor.line_number",
            ),
            ("accent", "text.accent icon.accent"),
            (
                "focus",
                "border.focused border.selected panel.focused_border",
            ),
        ],
    );
    let quiet = &shades["textMuted"];
    let mut syntax = serde_json::Map::new();
    for (value, names) in [
        (json!(keyword), "keyword operator tag type constructor enum"),
        (
            json!(string),
            "string string.special function number boolean constant attribute",
        ),
        (
            quiet.clone(),
            "comment comment.doc punctuation punctuation.bracket punctuation.delimiter",
        ),
        (shades["text"].clone(), "variable property"),
    ] {
        for name in names.split(' ') {
            syntax.insert(name.into(), json!({"color":value}));
        }
    }
    style.insert("syntax".into(), syntax.into());
    style.into()
}

fn code_colors(shades: &V) -> V {
    roles(
        shades,
        &[
            ("canvas", "editor.background activityBar.background tab.activeBackground terminal.background panel.background"),
            ("sidebar", "sideBar.background titleBar.activeBackground titleBar.inactiveBackground statusBar.background statusBar.noFolderBackground editorGroupHeader.tabsBackground tab.inactiveBackground"),
            ("surface", "input.background dropdown.background editorWidget.background quickInput.background menu.background list.hoverBackground"),
            ("accentSurface", "list.activeSelectionBackground list.inactiveSelectionBackground"),
            ("border", "sideBar.border titleBar.border statusBar.border tab.border panel.border activityBar.border editorGroup.border"),
            ("text", "foreground editor.foreground sideBar.foreground titleBar.activeForeground statusBar.foreground tab.activeForeground activityBar.foreground list.activeSelectionForeground list.inactiveSelectionForeground editorLineNumber.activeForeground terminal.foreground"),
            ("textMuted", "descriptionForeground editorLineNumber.foreground tab.inactiveForeground titleBar.inactiveForeground activityBar.inactiveForeground input.placeholderForeground"),
            ("accent", "button.background textLink.foreground editorCursor.foreground activityBarBadge.background badge.background"),
            ("accentForeground", "button.foreground activityBarBadge.foreground badge.foreground"),
            ("focus", "focusBorder"),
        ],
    )
    .into()
}

fn documents(t: &V) -> Result<Vec<(PathBuf, V)>> {
    let p = t["palette"].as_array().context("Missing palette")?;
    let (bg, surface, fg, accent, focus) = (&p[0], &p[1], &p[2], &p[3], &p[4]);
    let rgb = |v: &V| -> Result<[u8; 3]> {
        let n = u32::from_str_radix(v.as_str().context("color")?.trim_start_matches('#'), 16)?;
        Ok([(n >> 16) as u8, (n >> 8) as u8, n as u8])
    };
    let shades = t3_colors(rgb(bg)?, rgb(surface)?, rgb(fg)?, rgb(accent)?, rgb(focus)?);
    let keyword = code_color(rgb(accent)?, rgb(fg)?, rgb(bg)?);
    let string = code_color(rgb(focus)?, rgb(fg)?, rgb(bg)?);
    let quiet = &shades["textMuted"];
    let tokens = json!([
        {"scope":["comment","punctuation"],"settings":{"foreground":quiet}},
        {"scope":["keyword","storage","entity.name.tag","entity.name.type","support.type"],"settings":{"foreground":keyword}},
        {"scope":["string","constant","entity.name.function","support.function"],"settings":{"foreground":string}}
    ]);
    let name = "Hyprcus Desktop";
    // Apps derive every color we do not send from this, so a light palette must say so.
    let light = color::is_light(rgb(bg)?, rgb(fg)?);
    let (appearance, ui) = if light {
        ("light", "vs")
    } else {
        ("dark", "vs-dark")
    };
    Ok(vec![
        (
            home().join(".t3/userdata/themes/hyprcus-desktop.json"),
            json!({"name":name,"appearance":appearance,"canvas":bg,"accent":accent,"colors":shades}),
        ),
        (
            home().join(".config/zed/themes/hyprcus-desktop.json"),
            json!({"name":name,"author":"Hyprcus","themes":[{"name":name,"appearance":appearance,"style":zed_style(&shades, &keyword, &string)}]}),
        ),
        (
            home().join(".vscode/extensions/hyprcus.desktop-1.0.0/themes/hyprcus.json"),
            json!({"name":name,"type":appearance,"colors":code_colors(&shades),"tokenColors":tokens}),
        ),
        (
            home().join(".vscode/extensions/hyprcus.desktop-1.0.0/package.json"),
            json!({"name":"desktop","publisher":"hyprcus","displayName":name,"version":"1.0.0","engines":{"vscode":"^1.75.0"},"categories":["Themes"],"contributes":{"themes":[{"label":name,"uiTheme":ui,"path":"./themes/hyprcus.json"}]}}),
        ),
        (
            data().join("chrome/manifest.json"),
            json!({"manifest_version":3,"version":"1.0","name":name,"theme":{"colors":{"frame":rgb(bg)?,"toolbar":rgb(surface)?,"tab_text":rgb(fg)?,"bookmark_text":rgb(fg)?,"ntp_background":rgb(bg)?,"ntp_text":rgb(fg)?,"ntp_link":rgb(accent)?}}}),
        ),
        // The same shades for the user's own widgets and scripts, at a path that never moves.
        (
            data().join("colors.json"),
            json!({"name":t["name"],"appearance":appearance,"background":bg,"card":shades["surface"],"surface":surface,"border":shades["border"],"text":fg,"muted":quiet,"accent":accent,"onAccent":shades["accentForeground"],"focus":focus}),
        ),
    ])
}
pub fn refresh(dir: Option<&Path>, register: bool) -> Result<()> {
    write_profiles(dir, register, false)
}

// Recolors running Chrome windows when the user installed the root helper (see chrome-color).
pub fn chrome_color(dir: Option<&Path>) -> Result<()> {
    let helper = Path::new("/usr/local/libexec/hyprcus-chrome-color");
    if data() != home().join(".local/share/hytheme") || !helper.is_file() {
        return Ok(());
    }
    let color = match dir {
        Some(path) => {
            let t: V = serde_json::from_slice(&fs::read(path.join("theme.json"))?)?;
            t["palette"][0].as_str().context("color")?.to_owned()
        }
        None => "off".into(),
    };
    let set = Command::new("sudo")
        .arg("-n")
        .arg(helper)
        .arg(color)
        .stdin(Stdio::null())
        .output()?;
    ensure!(
        set.status.success(),
        "{}",
        String::from_utf8_lossy(&set.stderr).trim()
    );
    // Chrome reads policies at startup, so only a running one needs the nudge.
    let running = Command::new("pgrep")
        .args(["-x", "chrome"])
        .stdout(Stdio::null())
        .status()?;
    if running.success() {
        Command::new("google-chrome")
            .args(["--refresh-platform-policy", "--no-startup-window"])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn()?;
    }
    Ok(())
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn app_themes_follow_palette_lightness() {
        for (palette, appearance, ui) in [
            (
                ["#f1f5ec", "#d5e4de", "#18363c", "#1f6f78", "#8c5a2b"],
                "light",
                "vs",
            ),
            (
                ["#090909", "#242222", "#eeeae4", "#ff6556", "#91847f"],
                "dark",
                "vs-dark",
            ),
            (
                ["#0f1d33", "#23395a", "#f1e8d2", "#e3b778", "#7fb9b4"],
                "dark",
                "vs-dark",
            ),
            (
                ["#15101c", "#352a40", "#f3eaf0", "#ffb38a", "#8fb4ff"],
                "dark",
                "vs-dark",
            ),
            (
                ["#06262e", "#134650", "#dff0ee", "#f3cf7a", "#5fc0bd"],
                "dark",
                "vs-dark",
            ),
            (
                ["#101a3a", "#24346a", "#f6eedb", "#f0684a", "#8fc3b5"],
                "dark",
                "vs-dark",
            ),
            (
                ["#1a1512", "#3a2f29", "#f1e6dc", "#e0ad8c", "#b3bccb"],
                "dark",
                "vs-dark",
            ),
        ] {
            let docs = documents(&json!({"palette":palette})).unwrap();
            assert_eq!(docs[0].1["appearance"], appearance);
            let role = |name: &str| -> Rgb {
                let hex = docs[0].1["colors"][name].as_str().unwrap();
                let n = u32::from_str_radix(&hex[1..], 16).unwrap();
                [(n >> 16) as u8, (n >> 8) as u8, n as u8]
            };
            for (text, on) in [
                ("text", "canvas"),
                ("text", "surface"),
                ("textMuted", "canvas"),
                ("placeholder", "surface"),
                ("sidebarForeground", "sidebar"),
                ("sidebarMutedForeground", "sidebarRowSelected"),
                ("messageForeground", "messageSurface"),
                ("messageActionForeground", "messageAction"),
            ] {
                let ratio = color::contrast(role(text), role(on));
                assert!(ratio >= 4.5, "{palette:?}: {text} on {on} is {ratio}");
            }
            assert_eq!(docs[1].1["themes"][0]["appearance"], appearance);
            let zed = &docs[1].1["themes"][0]["style"];
            for key in ["panel.background", "tab_bar.background", "text.muted"] {
                assert!(zed[key].is_string(), "{key}");
            }
            for name in ["keyword", "string"] {
                let hex = zed["syntax"][name]["color"].as_str().unwrap();
                let n = u32::from_str_radix(&hex[1..], 16).unwrap();
                let c = [(n >> 16) as u8, (n >> 8) as u8, n as u8];
                assert!(
                    color::contrast(c, role("canvas")) >= 4.5,
                    "{palette:?}: {name}"
                );
            }
            assert_eq!(docs[2].1["type"], appearance);
            let own = &docs[5].1;
            assert_eq!(own["appearance"], appearance);
            let rgb = |k: &str| {
                let n = u32::from_str_radix(&own[k].as_str().unwrap()[1..], 16).unwrap();
                [(n >> 16) as u8, (n >> 8) as u8, n as u8]
            };
            assert!(color::contrast(rgb("onAccent"), rgb("accent")) >= 4.5);
            assert!(color::contrast(rgb("muted"), rgb("surface")) >= 4.5);
            assert_eq!(docs[3].1["contributes"]["themes"][0]["uiTheme"], ui);
        }
    }
}
