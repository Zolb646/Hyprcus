# Hyprcus architecture

Cargo builds one Rust executable, `hytheme`. The gallery and the active shell are separate Quickshell processes that it starts. The QML files, themes and assets are installed next to it, and the program finds them from its own place.

## The program

- `src/main.rs` holds the commands, the JSON catalog and the nested preview environment. `qml/Gallery.qml` sends argument arrays to the program, never a shell line. Zenity supplies the file and color dialogs.
- `src/model.rs` resolves inheritance to a depth of twelve at most, checks untrusted fields against `src/schema.json` and writes the look as a fragment for Hyprland, either in the old config language or in Lua. Imported packages cannot bring QML, shell commands or raw configuration.
- `src/color.rs` picks the automatic palette from the main hues of an image and keeps text and accents readable. `src/sketch.rs` draws the previews.
- `src/session.rs` switches themes and talks to Hyprland through its socket. The next section describes it.
- `src/schedule.rs` runs only when the user asked for a schedule. It waits for another workspace, or for a minute at most.
- `src/adapters.rs` writes opt-in configs for programs started through Hyprcus. `src/sync.rs` colors the user's own programs, also only on request.

## Switching a theme

1. A lock lets only one change happen at a time.
2. A new private folder, a generation, gets the QML, the wallpaper, the theme and the fragment. `Hyprland --verify-config` reads the fragment before anything changes on screen.
3. Hyprland takes the fragment without reading its config again: `keyword source` for `hyprland.conf`, `eval` for `hyprland.lua`. Which one is needed comes from the running Hyprland, not from its version.
4. The new shell starts. The old one stays until the windows of the new one are there and `session.json` has been replaced in one step.
5. If anything fails, the look and the shell from before come back.

The last six generations are kept for `rollback`, older ones are deleted. The user's own config is never changed. Hyprland drops the look when it reads its config again, so the shell asks for it anew. A small keeper brings back a shell that has died. A crash of the machine in the middle of a switch can still leave a mix; `hytheme resume` or `hytheme rollback` repairs it.

Keep the folder in `HYTHEME_HOME` private and use one for each compositor. After an update, run `hytheme apply` to start the new QML.

## The shell

- `qml/Desktop.qml` is the root. It follows Hyprland, PipeWire, UPower and MPRIS through their events. The wallpaper and the dock are on every monitor, the bar or island on one. Only a theme that shows memory reads `/proc/meminfo`, every five seconds.
- With `shell` set to `notch`, `qml/Notch.qml` owns one window for all panels, and the window of the bar is an empty strip that reserves the space. Both follow the edge of the theme. `qml/Stage.qml` draws the same outline for the preview in the gallery.
- `qml/Look.qml` turns a palette into the colors of every surface.
- `qml/Radios.qml` shows Wi-Fi and Bluetooth. `qml/Wifi.qml`, `qml/Blue.qml` and `qml/Meter.qml` are loaded on their own, so a Quickshell built without one of these services loses only that part.

## Limits

- The sandbox has its own XDG folders and D-Bus session but the same rights as the user. It is a preview, not a security boundary. Media, portals and PipeWire may be missing in it.
- Notification daemons and other desktop services that already run are left alone.
- Some settings of older themes, mainly the hover style and the hardware display, have little or no effect.
