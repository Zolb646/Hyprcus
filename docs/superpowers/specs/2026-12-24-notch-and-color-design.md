# Color, notch and app: stages 1 to 3

Status: approved 2026-12-24.

## Why

Generated themes look dull and the shell looks like several unrelated apps. The target is the look of current Quickshell desktops: the wallpaper leads, every color comes from it, and one small surface changes shape instead of many panels opening.

## Goals

- A palette sampled from a wallpaper is vivid, readable and recognizably from that image.
- Every shell panel takes its colors, font and corner radius from the active theme.
- The Hyprcus app looks as good as the desktops it makes, and shows a theme before it is applied.
- A theme can replace its bar and popups with one notch that morphs between states.

Not in these stages: desktop widgets (4) and new bundled themes (5). Each gets its own design. The app moved ahead of both at the user's request.

Must not happen: existing themes changing layout, changes to the user's Hyprland config or key bindings, copied paid code or wallpapers.

## Approaches

- A. Notch only. Clean, but an empty desktop and themes that differ only in color.
- B. Widget desktop only. Strong first impression, hidden as soon as windows open.
- C. Notch plus widgets chosen per theme, delivered in five stages. **Chosen by the user.** More work, but themes differ in structure.

## Stage 1: color

**Sampling.** `src/main.rs` averages the whole image into one pixel today. Replace that with a new `src/color.rs`:

1. Shrink the image to at most 128 px and convert to OKLCH.
2. Group pixels by hue, weighted by chroma. Near-grey pixels do not vote for a hue.
3. Background and raised surface take the hue covering the most area, dark with low chroma.
4. Accent is the group with the best balance of chroma and area, so a small vivid moon beats a large dull sky. Its lightness is raised until readable.
5. The second accent is the best group at least 40 degrees away, or a shifted accent if there is none.
6. Text is near-white with a trace of the background hue.

Guarantees: text on background at least 7:1, accent on background at least 4.5:1, same image gives the same palette, greyscale images stay neutral. Palettes stay dark. The five-color format is unchanged, so packages, adapters and app sync keep working. No new dependency.

**Creating a theme.** `hytheme create NAME --wallpaper IMAGE` samples the palette immediately. New themes start with the notch and Inter, falling back to the system font when Inter is missing.

**One source for style.** A new `qml/Look.qml` derives background, surface, raised, text, muted, line, accent, text-on-accent, font and radius from the theme. Launcher, Switcher, Inbox, Dock, Island and the Desktop panels use it in place of their own hex values. Gallery and Chrome follow in stage 3.

## Stage 2: notch

**Setting.** New schema field `shell`: `classic` or `notch`. A theme file without it means `classic`, so Stillwater and Ossuary keep their bars. `notch` replaces the bar, media island and popup card. The dock setting is independent.

**States.** One surface at the top center:

| State | Shows | Opened by |
| --- | --- | --- |
| Rest | workspace dots, clock, battery | default |
| Playing | album art, clock, level bars | playback |
| Level | volume or brightness | a change, for 1.5 s |
| Controls | Wi-Fi, Bluetooth, volume, brightness, current track | click |
| Media | art, transport, seek | click the art |
| Apps, themes, wallpapers, notifications | existing content, restyled | existing commands and IPC |

Scroll changes volume, middle-click toggles playback, right-click opens themes. Escape or an outside click returns to rest. Workspace dots remain clickable.

**Motion.** Size and radius move together on one spring of about 320 ms while content crossfades. Zero speed disables it.

**Structure.** `qml/Notch.qml` owns the surface and state. Controls and media move from `Desktop.qml` into their own files, used by both shells. The notch lives in a full-screen overlay window whose input mask covers only the notch while closed. The existing `-bar` window stays as a transparent strip reserving space, because session startup waits for that namespace.

**Edge cases.** Hide the notch over fullscreen windows. Take keyboard focus only while open. Hide Wi-Fi or Bluetooth when the machine lacks them. Mako keeps ownership of notifications, so live toasts do not appear in the notch.

## Stage 3: the app

The first mockup (preview frame, settings sidebar, card strip, pill buttons) was rejected as generic. The notch mockup was accepted.

**Idea.** The app is the preview. The selected theme's wallpaper fills the window, its notch, bar or rail is drawn in place, and the app's own panes are tiles using that theme's gap, border, corner radius, colors and font. Changing Corners changes the corners of the pane being used. The app therefore looks different in every theme, including where its bar sits.

**Theme list.** A small tile at the bottom left, next to the rail if there is one. Theme names only, each in its own font, the selected one filled with the accent. No thumbnails: moving through the list changes the whole window. Below it: New from wallpaper, Import folder. Long lists scroll.

**Settings.** One tile at the bottom right, only as tall as its content:

- The palette as one flush strip across the top edge. Click a color to edit it.
- Wallpaper / Original / Custom as plain text choices.
- Notch / Top bar / Left rail as plain text choices.
- Gaps, corners, border, blur, speed. The line under each row is its slider.
- All settings expands the tile with every remaining field. No setting is removed.
- Try for 10 seconds, then Apply as a full-width row at the bottom edge.

Undo appears above Apply after a switch. Export, reset and Chrome setup live in All settings. The wallpaper is aligned toward the open area so the tiles cover as little of the subject as possible. Blur and shadow are approximations; Try is the exact check.

**Avoid.** Cards, pill buttons, thumbnail grids, a fixed app color scheme, decoration that does not come from the selected theme.

**Other states.** New theme starts by choosing a wallpaper, then a name; an empty collection shows the same start. Existing shortcuts still work. In narrow windows the settings tile covers the full width and the list becomes one row. Panes stay opaque enough for text to remain readable on any wallpaper, and keyboard focus is shown by the theme's active border.

## Verification

- Rust tests: contrast limits, repeatability, greyscale input, and Stillwater's lake image producing a warm accent.
- Tests that old themes resolve to `classic` and that no hex colors remain in the restyled files.
- Existing `cargo test`, clippy and `tests/native-live.sh` with a notch fixture, inside the nested compositor.
- Screenshots of every notch state and of the app at 1240x780 and 850 px wide, on a blue, green, red and greyscale wallpaper, reviewed before the work is called done.
- The app driven end to end in the sandbox: new theme from a wallpaper, edit, try, apply, undo.

## Left to the builder

Exact spacing, scoring weights and spring values, tuned from screenshots.
