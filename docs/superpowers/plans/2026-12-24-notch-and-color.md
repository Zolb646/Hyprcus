# Color, Notch and App Implementation Plan

**Goal:** Vivid wallpaper palettes, a morphing notch, and an app that previews a theme by wearing it.

**Architecture:** Rust samples palettes and owns the theme document. `Look.qml` derives every UI color from the five palette entries. The notch replaces bar, island and popup card when `shell` is `notch`. The app draws the selected theme and styles its own panes from it.

**Tech Stack:** Rust 2024, image 0.25, Quickshell 0.3, Qt 6.

**Spec:** `docs/superpowers/specs/2026-12-24-notch-and-color-design.md`

## Global Constraints

- No new dependency. The five-color palette format stays.
- Themes without `shell` resolve to `classic`; Stillwater and Ossuary keep their layout.
- Never write the user's Hyprland config or bindings. Live tests only in a nested compositor.
- Text on background at least 7:1, accent on background at least 4.5:1.

## Review Focus

- Greyscale or transparent wallpaper: neutral palette, no crash.
- Light palettes made by hand: panel text stays readable.
- Long theme names and many themes: list scrolls, names elide.
- No media, Wi-Fi, Bluetooth or battery: the row is absent, not empty.
- Theme deleted or image missing while the app is open: a message, not a blank window.

## Tasks

### 1. Palette sampling
Files: create `src/color.rs`; modify `src/main.rs`, `src/schema.json`, `tests/native.rs`.
Produces `color::palette(&DynamicImage) -> [String; 5]` and `hytheme create NAME --wallpaper IMAGE`.
- [ ] Unit tests: contrast limits over six synthetic images, repeatability, greyscale neutral, small vivid area wins, lake accent warm
- [ ] CLI test: create from image sets `shell` notch, `color_mode` automatic; bundled themes stay classic
- [ ] Implement; `cargo test` passes

### 2. Look
Files: create `qml/Look.qml`; modify Launcher, Switcher, Inbox, Dock, Island, Desktop.
Produces `Look { theme }` with `bg surface raised ink muted line accent onAccent second family round`.
- [ ] Replace literals; test that restyled files contain no hex colors

### 3. Notch
Files: create `qml/Notch.qml`, `qml/Controls.qml`; modify `qml/Desktop.qml`, `tests/native-live.sh`.
- [ ] States: rest, playing, level, controls, media, apps, themes, walls, notifications
- [ ] Existing IPC methods open the matching state; reserved space constant
- [ ] Screenshot each state in the sandbox

### 4. App
Files: create `qml/Stage.qml` (wallpaper plus bar drawing); rewrite `qml/Gallery.qml`; restyle `qml/Chrome.qml`.
- [ ] Theme tile, settings tile, All settings, new-from-wallpaper, empty state, narrow layout
- [ ] Screenshots on four wallpapers at 1240x780 and 850 wide

### 5. Finish
- [ ] README, `docs/THEMES.md`; fmt, clippy, tests, isolated live test; fresh review
