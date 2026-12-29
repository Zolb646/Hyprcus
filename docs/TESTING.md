# Testing

You need Rust. The tests start no desktop and do not touch yours.

```sh
cargo fmt --check
cargo clippy --release --all-targets -- -D warnings
cargo test --release
```

They cover theme packages, malformed documents, the installer, schedules, both config languages and the switch itself, including the failures: a refused fragment, a shell that does not start, an upgrade of Hyprland with a saved theme. A small stand-in answers for Hyprland. On CachyOS, test monitor selection with simulated displays and no compositor using

```sh
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_outputs.qml
```

This covers unplugging, invalid geometry, output reordering, losing all screens, reconnection and clearing the preference. To check the rendered shell separately, `./hytheme sandbox` opens the gallery in a window of its own.

## A live test

`tests/native-live.sh` needs jq and a Hyprland that may be thrown away, never the one you work in. Start one nested or in a container with

- its own `XDG_RUNTIME_DIR` under `/tmp`,
- `HYTHEME_HOME` set to `$XDG_RUNTIME_DIR/data`,
- its own `XDG_CONFIG_HOME`, Wayland socket and `HYPRLAND_INSTANCE_SIGNATURE`.

Inside it, run `HYTHEME_TEST=isolated bash tests/native-live.sh`. It switches themes, opens each panel, tries the timed preview, makes a shell fail on purpose and checks that the theme comes back after a new login. One Quickshell error in the output is expected.

## What has been tried

Hyprland 0.57 with a Lua config on Arch, and 0.53 with `hyprland.conf` on Ubuntu. Of Fedora only its Quickshell 0.2.1 has been tried, with the Hyprland from Arch. The Wi-Fi and Bluetooth lists have been tried with stand-ins for NetworkManager and BlueZ. Try notifications, media keys and both radios on real hardware.
