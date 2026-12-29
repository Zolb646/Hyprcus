# Using Hyprcus

## Install and try

Run the installer as your regular user, on a Linux Wayland desktop.

```sh
./install
hytheme doctor
hytheme sandbox
```

The installer builds the program, puts it at `~/.local/bin/hytheme` with its files in `~/.local/share/hyprcus`, and registers **Hyprcus** with your desktop launcher. The checkout is not needed afterwards. Run `./install` again to update, then apply a theme to load the new version. Set `PREFIX` to install somewhere else. On Arch, `cd packaging && makepkg -si` builds a package instead. If you used the [first version](LEGACY.md), which copied files into `~/.config`, `./restore` puts your own files back.

Hyprland starts nothing on its own, so a theme is gone after a reboot until something starts it. Add one line to your Hyprland config to bring back the last theme at every login. `hytheme doctor` prints it when it is missing.

```ini
# ~/.config/hypr/hyprland.conf
exec-once = ~/.local/bin/hytheme resume
```

```lua
-- ~/.config/hypr/hyprland.lua
hl.on("hyprland.start", function() hl.exec_cmd("~/.local/bin/hytheme resume") end)
```

**Start with sandbox** if you use Waybar, Islet or another shell. It opens a nested compositor and a gallery with disposable theme storage. Close the nested window to exit. Export wanted presets before leaving. The nested session isolates appearance and IPC, but apps still have your user privileges and may access your home and hardware. Avoid lock, brightness and audio tests there. Use one session per data directory.

Run `hytheme gallery` for your actual session. The window is the preview: it shows the selected theme's wallpaper, bar and colors, and its panes use the theme's own gaps, corners and font. Pick a theme on the left, change it on the right. **New from wallpaper** makes a theme from one image and samples its colors. Colors come from the wallpaper, the original palette or your own swatches. **All settings** holds every other field, saving a copy, export, reset and Chrome. Ctrl+P tries the current edits for ten seconds, Ctrl+Enter applies them and Ctrl+Z undoes a switch.

## Notch

Themes made with `hytheme create` or **New from wallpaper** use one notch in the middle of a screen edge instead of a bar. It starts at the top. Choose Top, Bottom, Left or Right under Notch in the gallery, or set `edge`, to move it. Workspaces and the current app sit at one end of that edge, and Wi-Fi, sound and battery at the other. At rest the notch is the clock. While music plays it shows the cover and bars that follow the sound, and it shows the battery when it is low or charging; the clock then moves to the end beside the battery. On the left and right edges the clock always sits at the end. Hover for the date and battery, or for the song and its buttons. It grows into controls, apps, playback, themes, wallpapers and notifications. Click it for playback while music plays and for controls otherwise, right-click for themes, middle-click to toggle playback and scroll to change the volume. In the theme and wallpaper strips, scroll to browse and click to apply without moving the pointer; right-click or Tab swaps between the two, arrows and Enter work too, and Up and Down choose the colors for a wallpaper. Escape or an outside click closes it. Existing themes keep their bar. Choose Notch, Top bar or Left rail in the gallery, or set `shell` to `notch` or `classic`.

Every connected display gets the wallpaper and dock. In **All settings → Bar and island display**, choose the display for the bar, island, panels and desktop widget. The workspace marks follow that display. Hyprcus remembers your choice across themes and restarts. If you unplug it, the controls move to another available display and return when you reconnect it. Automatic places the notch on the middle display in a left-to-right row of three screens, regardless of connector order. A specific display choice takes priority.

From a terminal, use `hytheme monitor NAME` with a connector from `hyprctl monitors`. Run `hytheme monitor` to print the saved preference (blank for Automatic), or `hytheme monitor auto` to clear it even while disconnected.

**Disable Hyprcus** in the gallery restores your desktop and pauses scheduled theme changes. Click again within five seconds to confirm, or run `hytheme disable` directly. This clears rollback history, keeps your saved themes and leaves login commands in place. A disabled session ignores resume and scheduled switches across logins until you manually apply a theme, including with Next or Random. For a temporary reset that leaves schedules running, use **Restore my own desktop** in All settings or `hytheme reset`.

### Wi-Fi and Bluetooth

On the controls page, click the symbol of Wi-Fi or Bluetooth to turn it on or off, and the rest of the tile to see what is in reach. Click a network to join it; one with a password asks for it first, and asks again if it was wrong. Click a device to connect it, or to pair it if it is new. Click a connected network or device, or the dots that appear on the row, for Disconnect and Forget.

Two things have to be done elsewhere: networks with a company or school login (add them once with `nmtui`, then choose them here) and Bluetooth devices that ask for a code (pair them once with `bluetoothctl`). Wi-Fi needs NetworkManager and Bluetooth needs BlueZ.

### Today, timer and lyrics

The Today page holds a month calendar, a countdown timer and a task list. While the timer runs, the island counts down, and a notification tells you when it ends. Tasks and the timer are kept in `day.json` in the Hyprcus data folder, so they survive theme switches. The calendar shows dates only, not events.

Lyrics are off until you turn them on from the button on the music page. Hyprcus then sends the title and artist of the current song to [LRCLIB](https://lrclib.net) while that page is open. Nothing is sent while lyrics are off.

## Applications

Run `hytheme apps` with a native theme active or click the dock grid. Type a name, navigate with arrows and press Enter. Escape or an outside click dismisses the launcher. The theme's launcher setting selects grid or list mode. The dock shows the configured pins, the apps you keep and up to five other open apps. Click an icon to open the app or bring it forward, and click again to go through its windows. Right-click an app to keep it in the dock, remove it, open a new window or close it. Drag a kept icon to reorder. Your choices are saved in `~/.local/share/hytheme/dock.json` and stay the same in every theme.

## Switching themes

With a theme active, run `hytheme switcher` for quick search or `hytheme overview` for a full-screen gallery. Use arrows and Enter to select, Escape to cancel, and Customize to edit the highlighted preset. The wallpaper changes with a circular reveal when switching presets and a diagonal wipe within a preset. Set speed to zero for instant changes.

`hytheme wallpapers` searches theme images, Pictures, Pictures/Wallpapers, Wallpapers, the Hytheme data directory's wallpapers folder and /usr/share/backgrounds. From theme uses the saved colors, From wallpaper samples the image, and Keep current leaves the palette alone. Edit individual swatches in the gallery. Use Save as for a reusable preset. Applying a wallpaper changes the session without rewriting the source theme.

Hover over active playback for transport buttons. Click the title to expand, middle-click to toggle playback, or right-click to switch themes. Paused playback keeps the artwork until the player closes. With no art, the pause symbol replaces it. All settings in `hytheme gallery` controls placement, scale, motion and content. A volume change uses PipeWire. Brightness helpers can write `Brightness 65%` to `$XDG_RUNTIME_DIR/hyprcus-brightness`. The history drawer (`hytheme notifications`) reads Mako history using busctl and does not replace your notification daemon.

## Dependencies and scope

Use Rust 1.89+ with Cargo, Quickshell as `qs` (0.3.2, or 0.2.1 as Fedora packages it), Qt 6 Quick Controls, Wayland and Hyprland 0.53 or newer. Sandbox uses dbus-run-session. Zenity supplies the native file and color dialogs. The integrated launcher uses Quickshell DesktopEntries. The terminal button opens the terminal named in `$TERMINAL`, or else the first of Foot, Kitty, Ghostty and Alacritty that is installed. Wofi remains an optional external adapter. Install these separately using your distribution's packages.

Hyprcus asks the running Hyprland which config language it uses and speaks that one, so a theme survives an upgrade from `hyprland.conf` to `hyprland.lua`. It refuses to change anything on versions before 0.53. It is used every day on Ubuntu with 0.53.3 and tested on Arch with 0.57.2, there without a real screen.

## Commands

```sh
hytheme create studio
hytheme create hills --wallpaper ~/Pictures/hills.jpg
hytheme create shore --wallpaper ~/Pictures/shore.jpg --set edge=left
hytheme duplicate studio evening
hytheme list
hytheme doctor
hytheme validate studio
hytheme preview studio                     # print PNG path
hytheme preview studio --live 10
hytheme apply studio
hytheme random
hytheme next
hytheme current
hytheme edit evening                          # open the editor
hytheme duplicate studio ice
hytheme edit studio --set rounding=8 --set gap=3 --save-as calm
hytheme apply calm --wallpaper ~/Pictures/hills.jpg --auto --save-as hills
hytheme apply studio --eco
hytheme apply studio --original              # drop your saved changes
hytheme rollback
hytheme reset
hytheme export hills ./my-theme
hytheme discover ./community
hytheme import ./my-theme
hytheme schedule --day studio --night evening --workspace 3=calm
hytheme watch
```

`hytheme watch` follows the schedule until Hyprland ends or you stop it with Ctrl+C. Day is 07:00–19:00 local time. A workspace with a theme of its own comes before day and night and changes the whole session. A theme you pick by hand stays until the schedule asks for another one. If a theme fails three times, a notification says so and the watcher leaves it alone until then.

To follow the schedule after every login, start `hytheme watch` the same way as `hytheme resume`, on a line of its own. Keep the `resume` line: `watch` changes themes, but it does not bring the last one back.

Eco removes blur, shadows, motion and desktop widgets and uses an opaque shell. Static preview writes the wallpaper to a new PNG. Gallery thumbnails use screenshots when available. Use a live preview for exact edits.

### Session behavior

Switching does not reload your Hyprland config. Hyprcus checks an appearance fragment, hands it to the running Hyprland and starts its shell, so your `exec` lines do not run again. Restoring your desktop with reset or disable reloads the config, as does recovery after a failed switch. When you save your config and Hyprland reloads it, the look of the theme comes back by itself. `hytheme resume` brings a theme back after login. No keybinding, monitor or input settings are touched. With default storage, Hyprcus hides Noctalia bars on all displays when applying or resuming a theme and shows them again on reset or disable. This also shows bars you previously hid manually. Use `noctalia msg bar-show` for manual recovery. A custom `hyprcus-panels.service` takes precedence. Other panels may overlap. Optional bindings for `hyprland.conf`, if unused:

```ini
bind = SUPER CTRL, U, exec, ~/.local/bin/hytheme switcher
bind = SUPER SHIFT, U, exec, ~/.local/bin/hytheme overview
bind = SUPER ALT, U, exec, ~/.local/bin/hytheme wallpapers
bind = SUPER ALT, N, exec, ~/.local/bin/hytheme notifications
bind = SUPER CTRL, N, exec, ~/.local/bin/hytheme next
```

The same for `hyprland.lua`:

```lua
hl.bind("SUPER + CTRL + U", hl.dsp.exec_cmd("~/.local/bin/hytheme switcher"))
hl.bind("SUPER + SHIFT + U", hl.dsp.exec_cmd("~/.local/bin/hytheme overview"))
hl.bind("SUPER + ALT + U", hl.dsp.exec_cmd("~/.local/bin/hytheme wallpapers"))
hl.bind("SUPER + ALT + N", hl.dsp.exec_cmd("~/.local/bin/hytheme notifications"))
hl.bind("SUPER + CTRL + N", hl.dsp.exec_cmd("~/.local/bin/hytheme next"))
```

### Chrome setup

With a theme active, click **Chrome** in the gallery or the full-screen overview, or run `hytheme chrome`. Choose **Copy path & open Chrome**. In Chrome, enable **Developer mode** and click **Load unpacked**. In the folder picker press Ctrl+L, Ctrl+V and select the folder. Keep the helper open until you paste. The helper refreshes the active theme file on later switches. Chrome still requires manually reloading the folder. This changes browser colors, not website content.

To have Chrome follow every theme switch instead, run `sudo ./chrome-color install`, then apply a theme. This sets Chrome's `BrowserThemeColor` policy to the theme's background color. Chrome then says it is managed by your organization, every profile gets the color and other Chrome themes cannot be chosen. The installed root helper and its sudoers rule accept only a color or `off`/`uninstall`. Undo with `sudo ./chrome-color uninstall`.

For scripts, `hytheme chrome --prepare` registers just the Chrome manifest and prints the directory without opening a window or touching the clipboard.

### Application adapters

Foot, Kitty, Ghostty and Alacritty open in the theme's colors when you start them from the launcher, from the dock or with `hytheme launch`. That covers the background, text, cursor, selection and the sixteen terminal colors. The font, key bindings and everything else stay as you set them, and no file of yours is changed. Terminals that are already open keep their colors.

A key binding that runs a terminal directly opens it in your own colors. Bind `hytheme launch terminal` to get the theme's.

Optional: `hytheme sync` registers a **Hyprcus Desktop** palette for T3 Code, Zed, VS Code (local color theme extension) and Chrome (theme manifest in `~/.local/share/hytheme/chrome`). Run once with a theme active. It creates files even for absent apps. Select the theme in each editor once. Chrome requires manual installation/reloading. Discord is unsupported. Updating the palette files does not guarantee that a running app will reload them.

The same sync writes the active colors to `~/.local/share/hytheme/colors.json` for your own widgets and scripts: `name`, `appearance` (`dark` or `light`), `background`, `card`, `surface`, `border`, `text`, `muted`, `accent`, `onAccent` and `focus`, each as `#rrggbb`. Read it instead of copying colors by hand, and keep your own defaults for when the file is missing: reset removes it.

Sync runs after successful switches including preview and rollback, separately from the compositor transaction. A failed app update does not roll back the desktop. Hyprcus skips externally modified files. Reset removes unchanged generated files or restores the initial matching copy. The snapshots live in `~/.local/share/hytheme/app-sync`. Sandboxes cannot register integrations.


Quickshell draws a wallpaper on the background layer. Existing wallpaper services may cover it. The shell handles workspace navigation, app search, quick controls, a media panel, desktop widgets. The desktop widget moves away from widgets other programs draw, and hides when no spot is free. Optional helpers include wpctl, brightnessctl, playerctl, swaync-client and makoctl. It leaves the notification bus to the installed daemon. Hardware key events outside the shell do not generate its OSD.

Terminals get their colors as options on the command line. The other adapters receive generated files in each generation. Use `hytheme launch terminal`, `hytheme launch foot`, `hytheme launch kitty`, `hytheme launch ghostty`, `hytheme launch alacritty`, `hytheme launch wofi`, `hytheme launch rofi`, `hytheme launch fastfetch`, `hytheme launch waybar`, `hytheme launch swaync`, `hytheme launch gtk APP` or `hytheme launch qt APP`. Only launch one panel or notification daemon of each kind. GTK 3 and Qt Widgets styling is process-local. Single-instance apps, libadwaita and Qt Quick may ignore it. Icon and cursor settings apply to the shell or compatible child processes. Existing application processes do not automatically reload. `hytheme launch hyprlock` actually locks the session. Review the generated layout and confirm you have working authentication before use.

### Recovery

Changes you apply to a theme, from the gallery or with `--set` and `--wallpaper`, are saved in `~/.local/share/hytheme/tweaks` and used whenever that theme is applied again. The theme itself is not edited. `--eco` and previews are not saved.

Run `hytheme rollback` to restore the previous generation, or `hytheme reset` to return to the on-disk configuration. If the compositor is unhealthy, exit the watcher and restart the session without resume. The CLI writes state to `~/.local/share/hytheme`, or to the absolute path in `HYTHEME_HOME`. Your Hyprland config is never written to. The last six generations are kept for rollback and older ones are removed. They can contain private data, so never upload the state directory. Export only reviewed presets. To uninstall, run `~/.local/share/hyprcus/uninstall`. It takes the theme off, removes the program and its files, and keeps your own themes and saved changes.
