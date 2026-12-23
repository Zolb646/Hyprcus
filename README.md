# Hyprcus • Hytheme

A Rust CLI and desktop appearance editor built with Quickshell and Qt 6 for Hyprland 0.53.x. Experimental. Switch layouts, controls, animations, palettes and wallpapers in one local transaction.

![Appearance gallery running on nested Hyprland](previews/native-gallery.png)

## Try it

Use a persistent checkout on a Linux Wayland desktop. Run the installer as your regular user.

```sh
./install
hytheme doctor
hytheme sandbox
```

The installer builds a release binary, links `~/.local/bin/hytheme` and registers **Hyprcus** with your desktop launcher. Rebuild after moving the checkout. If that directory is outside PATH, use `./hytheme`. The older `apply`, `restore` and `hyprcus` scripts are a separate [personal setup](docs/LEGACY.md) that writes dotfiles. Leave those alone for this installation.

**Start with sandbox** if you use Waybar, Islet or another shell. It opens a nested compositor and a gallery with disposable theme storage. Close the nested window to exit. Export wanted presets before leaving. The nested session isolates appearance and IPC, but apps still have your user privileges and may access your home and hardware. Avoid lock, brightness and audio tests there. Use one session per data directory.

Run `hytheme gallery` for your actual session. Pick a row with the arrow keys. Use the color buttons or choose an image, then Extract. Windows and Shell expose geometry and layout. Details accepts typed values and JSON lists. Save as creates an independent preset with a fresh lowercase ID. Ctrl+P tries the current edits for ten seconds. Ctrl+Enter applies them and Ctrl+Z rolls back a switch. Original reloads the selected preset. Reset removes the overlay and clears the undo stack.

## Applications

Run `hytheme apps` with a native theme active, click the dock grid or select Launch in Glass. Type a name, navigate with arrows and press Enter. Escape or an outside click dismisses the launcher. The theme's launcher setting selects grid or list mode. The dock uses the configured pins and shows up to five additional running application icons for window activation.

## Island and quick switching

Click **◈ Themes** on a horizontal bar or **◈** on a compact rail. Select a thumbnail to apply immediately. The first eight entries also accept number keys. Use Undo to step back or Edit to open the full gallery. The island floats above windows without reserving additional space.

![Quick theme picker](previews/island.png)

Media controls appear only while a player reports active playback with a track title. A paused browser does not occupy the bar. Glass, Monochrome and Cyberpunk show a center capsule. Other presets expose a media button during playback. Hover or click to open the player. Pause hides the panel, so resume in your player or with a media key. The timeline requires a positive duration and support for seeking.

![Media panel with simulated playback](previews/player.png)

Each preset has a primary interaction. Switch presets from the diamond even when no media is playing. Click outside an overlay to dismiss it.

## Eight starting points

| | |
|---|---|
| ![Glass](previews/glass.png) **Glass** • launchpad and playback island | ![Void](previews/void.png) **Void** • black, sharp, instant |
| ![Nordic](previews/nordic.png) **Nordic** • month calendar on the left rail | ![Zen](previews/zen.png) **Zen** • 5, 25 and 50 minute focus timer |
| ![Cyberpunk](previews/cyberpunk.png) **Cyberpunk** • live memory meter and window count | ![Retro](previews/retro.png) **Retro** • Start menu and running task buttons |
| ![Monochrome](previews/monochrome.png) **Monochrome** • numbered workspace overview | ![Productivity](previews/productivity.png) **Productivity** • window switcher on the right rail |

## Dependencies and scope

Use Rust 1.89+ with Cargo, Quickshell (tested with 0.3.2 as `qs`), Qt 6 Quick Controls, Wayland and Hyprland 0.53.x. Sandbox uses dbus-run-session. Zenity supplies the native file and color dialogs. The integrated launcher uses Quickshell DesktopEntries. The terminal shortcut uses Foot. Wofi remains an optional external adapter. Install these separately using your distribution's packages. No Python interpreter is used in the native runtime. The old GTK implementation is available separately as `./hytheme-gtk` for migration. Reset it before applying a native theme.

- Check distribution availability. The tested host is Ubuntu with Hyprland 0.53.3. Arch and Fedora are untested. Other versions are gated for live changes. Current Lua configurations need a separate backend, see [research](docs/PLAN.md). Do not downgrade a working compositor to try this software.

## Commands

```sh
hytheme list
hytheme doctor
hytheme validate glass
hytheme preview nordic                     # print PNG path
hytheme preview glass --live 10
hytheme apply glass
hytheme random
hytheme next
hytheme current
hytheme edit void                          # open the editor
hytheme duplicate glass ice
hytheme edit zen --set rounding=8 --set gap=3 --save-as calm
hytheme apply calm --wallpaper ~/Pictures/hills.jpg --auto --save-as hills
hytheme apply productivity --eco
hytheme rollback
hytheme reset
hytheme export hills ./my-theme
hytheme discover ./community
hytheme import ./my-theme
hytheme schedule --day nordic --night void --workspace 3=zen
hytheme watch
```

The optional foreground watcher listens for workspace changes and rechecks local time at one-minute intervals. Day is 07:00–19:00 local. The focused workspace takes precedence and changes the entire session. Stop with Ctrl+C. Eco removes blur, shadows, motion and desktop widgets and uses an opaque shell. Static preview writes the wallpaper to a new PNG. Gallery thumbnails use screenshots when available. Use a live preview for exact edits.

### Session behavior

Switching reloads the on-disk Hyprland config, then sources a verified appearance fragment. This can run existing `exec` directives again and clear other runtime-only changes. Check your config first. No keybinding, monitor or input directives are generated. Existing panels and daemons are left running and may overlap. The shell targets one compositor-selected output. A manual reload clears overrides. Run `hytheme resume` to reapply the saved generation after reload or login. Optional bindings for Hyprland 0.53, if unused:

```ini
bind = SUPER CTRL, U, exec, ~/.local/bin/hytheme gallery
bind = SUPER CTRL, N, exec, ~/.local/bin/hytheme next
```

### Application adapters

Quickshell draws a wallpaper on the background layer. Existing wallpaper services may cover it. The shell handles workspace navigation, app search, quick controls, a media panel, desktop widgets. Optional helpers include wpctl, brightnessctl, playerctl, swaync-client and makoctl. It leaves the notification bus to the installed daemon. Hardware key events outside the shell do not generate its OSD.

Adapters receive generated files in each generation. Use `hytheme launch foot`, `hytheme launch ghostty`, `hytheme launch kitty`, `hytheme launch wofi`, `hytheme launch rofi`, `hytheme launch fastfetch`, `hytheme launch waybar`, `hytheme launch swaync`, `hytheme launch gtk APP` or `hytheme launch qt APP`. Only launch one panel or notification daemon of each kind. GTK 3 and Qt Widgets styling is process-local. Single-instance apps, libadwaita and Qt Quick may ignore it. Icon and cursor settings apply to the shell or compatible child processes. Existing application processes do not automatically reload. `hytheme launch hyprlock` actually locks the session. Review the generated layout and confirm you have working authentication before use.

### Recovery

Run `hytheme rollback` to restore the previous generation, or `hytheme reset` to return to the on-disk configuration. If the compositor is unhealthy, exit the watcher and restart the session without resume. The CLI writes state to `~/.local/share/hytheme` or HYTHEME_HOME. Each generation includes a private copy of the standard hypr/hyprland.conf when present. Includes and alternate config entry points are never rewritten or backed up. Generations can contain private data and accumulate until manually archived. Never upload the state directory. Export only reviewed presets. To uninstall, reset and remove the installed symlink and io.github.Zolb646.Hyprcus.desktop entry from your user applications directory.

[Theme format](docs/THEMES.md) · [Architecture](docs/ARCHITECTURE.md) · [Verification](docs/TESTING.md) · [Contributing](CONTRIBUTING.md)
