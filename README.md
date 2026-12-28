# Hyprcus

**Pick a wallpaper. Your whole Hyprland desktop follows.**

![Switching themes from the island while the desktop and Zed change color](previews/demo.gif)

- **One switch changes everything.** Wallpaper, bar, borders, launcher and the colors of new terminal windows change together. Zed, VS Code, T3 Code and Chrome can [follow too](docs/USAGE.md#application-adapters).
- **An island instead of a bar.** It sits on any edge of the screen, rests as a clock, shows what is playing and opens into controls with your Wi-Fi networks and Bluetooth devices, music with synced lyrics, a timer, tasks, apps, notifications and themes. Scroll and click to switch themes without moving the pointer.
- **A dock that feels familiar.** Icons grow under the pointer, apps stay where you keep them, and you can drag them into the order you like.
- **Themes from any image.** Hyprcus samples a readable palette from your wallpaper. Change the rest in a gallery that previews itself.

Your Hyprland config is never edited, and `hytheme reset` brings your old look back.

## Themes

Seven themes come with it, each with its own island, colors and terminal palette. Here are six of them. Artwork sources are in [themes/SOURCES.md](themes/SOURCES.md).

| ![Great Wave](previews/themes/great-wave.jpg) | ![Cosmic Cliffs](previews/themes/cosmic-cliffs.jpg) | ![Almond Blossom](previews/themes/almond-blossom.jpg) |
| :---: | :---: | :---: |
| **Great Wave** `great-wave` | **Cosmic Cliffs** `cosmic-cliffs` | **Almond Blossom** `almond-blossom` |
| ![Rosenberg](previews/themes/rosenberg.jpg) | ![Omori Night](previews/themes/omori-night.jpg) | ![Red Fuji](previews/themes/red-fuji.jpg) |
| **Rosenberg** `rosenberg` | **Omori Night** `omori-night` | **Red Fuji** `red-fuji` |

Made one you like? [Send it in](CONTRIBUTING.md), new themes are the easiest way to contribute.

## The dock

![Icons growing under the pointer, the right-click menu and dragging an icon to a new place](previews/dock.gif)

Turn it on in the gallery under All settings, on the bottom or either side. Right-click an app to keep it, and drag icons to reorder them.

## Install

You need Hyprland 0.53 or newer, [Quickshell](https://quickshell.org) as `qs`, Qt 6 Quick Controls, Zenity and Rust 1.89+. Both kinds of Hyprland config work, `hyprland.conf` and `hyprland.lua`.

```sh
git clone https://github.com/Zolb646/Hyprcus.git
cd Hyprcus
./install          # on Arch: cd packaging && makepkg -si
hytheme doctor     # checks what is missing
hytheme sandbox    # try it in a nested window first
```

The checkout is not needed afterwards. To bring your theme back after every login, add the line `./install` prints to your Hyprland config. It is one of these:

```ini
exec-once = ~/.local/bin/hytheme resume
```

```lua
hl.on("hyprland.start", function() hl.exec_cmd("~/.local/bin/hytheme resume") end)
```

To remove Hyprcus, run `~/.local/share/hyprcus/uninstall`. Your own themes stay.

It is used every day on Ubuntu with Hyprland 0.53.3 and tested on Arch with 0.57.2, there without a real screen. Please [report](https://github.com/Zolb646/Hyprcus/issues) what does not work on yours.

## Use

```sh
hytheme gallery                                       # browse and edit themes
hytheme create hills --wallpaper ~/Pictures/hills.jpg # make one from an image
hytheme apply hills
hytheme sync                                          # let supported apps follow
hytheme rollback                                      # undo the last switch
```

| On the island | Does |
| --- | --- |
| Hover | Date and battery, or the current song |
| Click | Controls, or playback while music plays |
| Right-click | Themes. Scroll to browse, click to apply |
| Middle-click | Play or pause |
| Scroll | Volume |

The [usage guide](docs/USAGE.md) covers keybindings, wallpapers, Chrome, schedules and recovery.

## Make a theme

A theme is a `theme.json` and an image, no code needed. See the [theme format](docs/THEMES.md) and [contributing](CONTRIBUTING.md).

[Architecture](docs/ARCHITECTURE.md) · [Testing](docs/TESTING.md) · [MIT license](LICENSE)
