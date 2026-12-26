# Native verification

Run from a persistent checkout with Rust, Quickshell and compatible Hyprland installed.

```sh
./install
cargo fmt --check
cargo clippy --release --all-targets -- -D warnings
cargo test --release
./hytheme doctor
./hytheme sandbox
```

The offline integration tests check package round trips, malformed documents and schedule creation. For live testing install jq and use a disposable nested 0.53.x compositor with its own XDG_RUNTIME_DIR under /tmp, independent XDG_CONFIG_HOME, Wayland socket, HYPRLAND_INSTANCE_SIGNATURE and HYTHEME_HOME set to $XDG_RUNTIME_DIR/data. Run `HYTHEME_TEST=isolated bash tests/native-live.sh` only inside that session. It resets themes, creates two temporary presets and applies both, checks each feature panel, reserved space, bindings and rounding, exercises timed preview, deliberately fails shell startup and verifies recovery, then stops the shell and reloads the config the way a new login would and checks that `hytheme resume` restores the theme. An expected Quickshell failure is printed.

For a manual GUI check, launch the desktop entry, press Ctrl+Enter, close the gallery and confirm the bar and dock remain. Run hytheme reset to return to baseline. Test notifications, media, hardware keys and authentication only on appropriate hardware. No multi-monitor, non-Ubuntu or Lua backend certification.
