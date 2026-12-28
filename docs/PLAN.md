# Delivery plan

The plan of the first native version, kept for reference. [Architecture](ARCHITECTURE.md) describes what was built.

1. Compare scheme generators with a composable session. Pin the compositor protocol and preserve a baseline.
2. Build strict theme resolution, data-only packages, generation storage, adapters and a CLI. Test invalid input, inheritance and transaction failures.
3. Compose an independent GTK layer shell and a gallery on the same document model. Test all eight layouts, keyboard actions and visual controls.
4. Use a nested Hyprland instance for real apply, rollback and failure tests. Record limits and recovery steps before release.

Tinty focuses on Base16 and Base24 schemes (https://github.com/tinted-theming/tinty). Matugen generates colors and templates (https://github.com/InioX/matugen). Neither format directly describes our live widget tree or generation rollback. The former Hyprcus overlay depends on one user's scripts and writes application files. Hytheme instead stages self-contained generations and only launches programs with explicit config paths.

Reference syntax: https://wiki.hypr.land/0.53.0/Configuring/Variables/ and https://wiki.hypr.land/0.53.0/Configuring/Animations/ . See https://wiki.hypr.land/0.56.0/configuring/basics/variables/ for the Lua migration. Do not infer compatibility from the distro name.
