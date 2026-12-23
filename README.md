# Hyprcus • Hytheme

A GTK 3 appearance editor, layer shell and independent CLI for Hyprland 0.53.x. Experimental. Switch layouts, controls, animations, palettes and wallpapers in one local transaction.

![Appearance gallery running on nested Hyprland](previews/gallery.png)

## Try it

Use a persistent checkout on a Linux Wayland desktop. Run the installer as your regular user.

```sh
./install
hytheme doctor
hytheme sandbox
```

The installer creates only a symlink at `~/.local/bin/hytheme`. If that directory is outside PATH, use `./hytheme`. The older `apply`, `restore` and `hyprcus` scripts are a separate [personal setup](docs/LEGACY.md) that writes dotfiles. Leave those alone for this installation.

**Start with sandbox** if you use Waybar, Islet or another shell. It opens a nested compositor and a gallery with disposable theme storage. Close the nested window to exit. Export wanted presets before leaving. The nested session isolates appearance and IPC, but apps still have your user privileges and may access your home and hardware. Avoid lock, brightness and audio tests there. Use one session per data directory.

Run `hytheme gallery` for your actual session. Pick a row with the arrow keys. Use the color buttons or choose an image, then Extract colors. Windows and Shell expose geometry and layout. Details accepts typed values and JSON lists. Save as creates an independent preset with a fresh lowercase ID. Ctrl+P tries the current edits for ten seconds. Ctrl+Enter applies them and Ctrl+Z rolls back a switch. Discard edits reloads the selected preset. Restore desktop removes the overlay and clears the undo stack.

## Eight starting points

| | |
|---|---|
| ![Glass](previews/glass.png) **Glass** • media island, dock, blur | ![Void](previews/void.png) **Void** • black, sharp, instant |
| ![Nordic](previews/nordic.png) **Nordic** • left rail and telemetry | ![Zen](previews/zen.png) **Zen** • sunset hills and soft motion |
| ![Cyberpunk](previews/cyberpunk.png) **Cyberpunk** • neon deck and glow | ![Retro](previews/retro.png) **Retro** • hard edges and right dock |
| ![Monochrome](previews/monochrome.png) **Monochrome** • grayscale and lines | ![Productivity](previews/productivity.png) **Productivity** • tight master layout |

## Dependencies and scope

Python 3.10+ at /usr/bin/python3, Pillow, Pycairo, PyGObject with GI Cairo, GTK 3, GtkLayerShell 0.1 typelib and library, Hyprland and hyprctl. Sandbox also requires dbus-run-session. No root service, network account or background watcher is required.

- Ubuntu or Debian family packages typically include python3-gi, python3-gi-cairo, python3-cairo, python3-pil, gir1.2-gtk-3.0 and gir1.2-gtklayershell-0.1.
- Arch family packages include python-gobject, python-cairo, python-pillow, gtk3 and gtk-layer-shell.
- Fedora family packages include python3-gobject, python3-cairo, python3-pillow, gtk3 and gtk-layer-shell.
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
hytheme edit void                          # terminal prompts in a TTY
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

The optional foreground watcher reads the schedule every four seconds. Day is 07:00–19:00 local. The focused workspace takes precedence and changes the entire session. Stop with Ctrl+C. Eco removes blur, shadows, motion and desktop widgets and uses an opaque shell. Static preview returns a supplied screenshot, bundled capture or wallpaper. Use a live preview for exact edits.

### Session behavior

Switching reloads the on-disk Hyprland config, then sources a verified appearance fragment. This can run existing `exec` directives again and clear other runtime-only changes. Check your config first. No keybinding, monitor or input directives are generated. Existing panels and daemons are left running and may overlap. The shell targets one compositor-selected output. A manual reload clears overrides. Run `hytheme resume` to reapply the saved generation after reload or login. Optional bindings for Hyprland 0.53, if unused:

```ini
bind = SUPER CTRL, U, exec, ~/.local/bin/hytheme gallery
bind = SUPER CTRL, N, exec, ~/.local/bin/hytheme next
```

### Application adapters

Hytheme draws wallpaper itself using a bottom layer. The shell handles workspace navigation, app search, quick controls, a media panel, desktop widgets and feedback overlays. Optional helpers include wpctl, brightnessctl, playerctl, swaync-client and makoctl. It leaves the notification bus to the installed daemon. Hardware key events outside the shell do not generate its OSD.

Installed apps receive generated files in each generation. Use `hytheme launch foot`, `hytheme launch ghostty`, `hytheme launch kitty`, `hytheme launch wofi`, `hytheme launch rofi`, `hytheme launch fastfetch`, `hytheme launch waybar`, `hytheme launch swaync`, `hytheme launch gtk APP` or `hytheme launch qt APP`. Only launch one panel or notification daemon of each kind. GTK 3 and Qt Widgets styling is process-local. Single-instance apps, libadwaita and Qt Quick may ignore it. Icon and cursor settings apply to the shell or compatible child processes. Existing application processes do not automatically reload. `hytheme launch hyprlock` actually locks the session. Review the generated layout and confirm you have working authentication before use.

### Recovery

Run `hytheme rollback` to restore the previous generation, or `hytheme reset` to return to the on-disk configuration. If the compositor is unhealthy, exit the watcher and restart the session without resume. The CLI writes state to `~/.local/share/hytheme` or HYTHEME_HOME. Each generation includes a private copy of the standard hypr/hyprland.conf when present. Includes and alternate config entry points are never rewritten or backed up. Generations can contain private data and accumulate until manually archived. Never upload the state directory. Export only reviewed presets. To uninstall, reset and remove just the installed symlink.

[Theme format](docs/THEMES.md) · [Architecture](docs/ARCHITECTURE.md) · [Verification](docs/TESTING.md) · [Contributing](CONTRIBUTING.md)
