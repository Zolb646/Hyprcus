"""Run a disposable nested session without inheriting the parent IPC socket."""

import os
import subprocess
import tempfile
from pathlib import Path

from .model import ROOT, require


def sandbox():
    from .runtime import check

    check()
    env = os.environ.copy()
    with tempfile.TemporaryDirectory(prefix="hytheme-") as directory:
        base = Path(directory)
        display = Path(env["XDG_RUNTIME_DIR"]) / env["WAYLAND_DISPLAY"]
        require(display.is_socket(), "Missing parent Wayland socket")
        for key in [
            "HYPRLAND_INSTANCE_SIGNATURE",
            "DISPLAY",
            "DBUS_SESSION_BUS_ADDRESS",
            "WAYLAND_SOCKET",
        ]:
            env.pop(key, None)
        env.update(
            WAYLAND_DISPLAY=str(display),
            XDG_RUNTIME_DIR=directory,
            XDG_CONFIG_HOME=str(base / "config"),
            XDG_CACHE_HOME=str(base / "cache"),
            HYTHEME_HOME=str(base / "state"),
            HYPRLAND_NO_SD_VARS="1",
            HYPRLAND_NO_SD_NOTIFY="1",
            HYTHEME_ROOT=str(ROOT),
        )
        config = base / "hyprland.conf"
        config.write_text("""monitor = ,preferred,auto,1
xwayland {
 enabled = false
}
misc {
 disable_hyprland_logo = true
}
bind = SUPER SHIFT, Escape, exit,
bind = SUPER, U, exec, "$HYTHEME_ROOT/hytheme" gallery
exec-once = "$HYTHEME_ROOT/hytheme" gallery
""")
        subprocess.run(
            ["dbus-run-session", "--", "Hyprland", "-c", str(config)],
            env=env,
            check=True,
        )
