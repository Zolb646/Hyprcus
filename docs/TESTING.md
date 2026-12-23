# Verification

Run from the repository root:

```sh
/usr/bin/python3 -m unittest -v
ruff check engine tests hytheme
ruff format --check engine tests hytheme
./hytheme doctor
```

For live testing create a disposable nested Hyprland 0.53.x session with an independent D-Bus session, XDG_RUNTIME_DIR under /tmp, XDG_CONFIG_HOME, XDG_CACHE_HOME and HYTHEME_HOME directly inside that runtime directory. Use an empty config with one output and a harmless test keybinding. Run from a terminal inside it:

```sh
HYTHEME_TEST=isolated /usr/bin/python3 -m tests.live
```

Never point the test at a normal session. It resets the selected theme, applies all discovered themes, queries actual rounding and keybindings, simulates a failed shell startup, checks the old layer, tests custom rounding and stale preview protection, then resets. For visual checks launch the gallery, inspect the preview and try live changes. Verify shell.log and hyprctl configerrors. Keep captures free of private titles, notifications, images and track names.

## Tested scope

Ubuntu host, Hyprland 0.53.3, nested Wayland and headless output. All eight built-ins were applied and captured. Tested configuration verification, generation failure recovery, timed CLI preview, rollback, reset and gallery mapping. Foot config check, Ghostty validation and Fastfetch launch were exercised. Other adapter tests cover generation only. No authentication, lock, hardware control, long-running battery, multi-monitor, cross-distribution or Lua backend certification.
