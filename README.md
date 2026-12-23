# Hyprcus

A personal Hyprland appearance picker and compact Waybar layout inspired by Noctalia. Choose Silver, Ink, Sage, Iris or Auto. Auto samples the wallpaper locally and falls back to Ink for grayscale images.

## Installation

This is an overlay for the author's Ubuntu Hyprland dotfiles, not a standalone distribution. It expects the existing skull wallpaper script, panel, screenshot tools, Islet, Waybar, Foot, Wofi and Mako. It uses Python 3, GTK 3, PyGObject, GdkPixbuf, jq and curl. The weather module queries Open-Meteo for Ulaanbaatar. No personal wallpaper files are bundled.

Run ./apply from a persistent checkout in a running Hyprland session. The installer saves the initial files under ~/.local/state/hyprcus/base. Super + U or the half-circle button opens the picker. Browse selects an image by path. Keep it in place after applying it. The panel and launcher read the new style on next launch. Silver restores the base application colors. Islet uses its own theme.

Run ./restore to copy the initial configuration back. This overwrites later edits to those files. It leaves your current wallpaper and Islet preferences in place. The separate legacy Waybar backup predates this project.
