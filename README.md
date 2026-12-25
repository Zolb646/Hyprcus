# Hyprcus

**Pick a wallpaper. Your whole Hyprland desktop follows.**

![Switching themes from the island while the desktop and Zed change color](previews/demo.gif)

- **One switch changes everything.** Wallpaper, bar, borders, launcher and terminal profiles change together. Zed, VS Code, T3 Code and Chrome can [follow too](docs/USAGE.md#application-adapters).
- **An island instead of a bar.** It sits on any edge of the screen, rests as a small black shape, shows what is playing and opens into controls, music with synced lyrics, a timer, tasks, apps, notifications and themes. Scroll and click to switch themes without moving the pointer.
- **Themes from any image.** Hyprcus samples a readable palette from your wallpaper. Change the rest in a gallery that previews itself.

Your Hyprland config is never edited, and `hytheme reset` brings your old look back.

## Install

You need Hyprland 0.53.x, [Quickshell](https://quickshell.org) 0.3.2 as `qs`, Qt 6 Quick Controls, Zenity and Rust 1.89+.

```sh
git clone https://github.com/Zolb646/Hyprcus.git
cd Hyprcus
./install
hytheme doctor     # checks what is missing
hytheme sandbox    # try it in a nested window first
```

Keep the checkout, the installed command runs from it. Hyprcus is experimental and tested on Ubuntu with Hyprland 0.53.3. Arch and Fedora are untested, so [reports](https://github.com/Zolb646/Hyprcus/issues) are welcome.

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

A theme is a `theme.json` and an image, no code needed. Seven are included, and their [wallpaper sources](themes/SOURCES.md) are listed. See the [theme format](docs/THEMES.md) and [contributing](CONTRIBUTING.md).

[Architecture](docs/ARCHITECTURE.md) · [Testing](docs/TESTING.md) · [MIT license](LICENSE)
