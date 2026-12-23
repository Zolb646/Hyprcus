import argparse
import datetime
import json
import os
import random
import shutil
import subprocess as sp
import sys
import tempfile
import time
from pathlib import Path

from . import runtime as rt
from .model import (
    APPS,
    DATA,
    ROOT,
    ident,
    ids,
    package,
    read,
    require,
    resolve,
    save,
    validate,
    write,
)
from .render import auto, installed, wallpaper


def active():
    path = rt.current()
    return read(path / "meta.json")["id"] if path else "default"


def watch():
    last = None
    while True:
        rules = read(DATA / "schedule.json")
        ws = json.loads(rt.ctl("-j", "activeworkspace"))["name"]
        h = datetime.datetime.now().hour
        key = rules.get("workspaces", {}).get(ws) or rules.get(
            "day" if 7 <= h < 19 else "night"
        )
        if key and key != last and key != active():
            rt.apply(key, resolve(key))
        last = key
        time.sleep(4)


def launch(app, args):
    path = rt.current()
    require(path, "No active generation")
    flags = {
        "kitty": ["--config", "kitty.conf"],
        "wofi": ["--style", "wofi.css", "--show", "drun"],
        "ghostty": ["--config-file=ghostty.conf"],
        "fastfetch": ["--config", "fastfetch.json"],
        "foot": ["-c", "foot.ini"],
        "hyprlock": ["-c", "lock.conf"],
        "rofi": ["-theme", "rofi.rasi", "-show", "drun"],
        "waybar": ["-c", "waybar.json", "-s", "waybar.css"],
        "swaync": ["-c", "swaync.json", "-s", "swaync.css"],
    }
    d = read(path / "theme.json")
    os.environ.update(
        XCURSOR_THEME=d["cursor"],
        GTK_THEME="Adwaita:dark" if int(d["palette"][0][1:3], 16) < 128 else "Adwaita",
    )
    if app in ("qt", "gtk"):
        require(args, "Supply an application")
        if app == "qt":
            require((path / "style.qss").exists(), "Qt unavailable")
            args[1:1] = ["-stylesheet", str(path / "style.qss")]
        else:
            require((path / "gtk.css").exists(), "GTK unavailable")
            os.environ["GTK_THEME"] = "Hytheme"
            os.environ["XDG_DATA_DIRS"] = (
                str(path)
                + ":"
                + os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share")
            )
        os.execvp(args[0], args)
    require(app in flags and shutil.which(app), "Component unavailable")
    result = []
    for val in flags[app]:
        if val.endswith((".json", ".conf", ".ini", ".rasi", ".css")):
            name = val.split("=")[-1]
            require((path / name).exists(), "Component disabled or unavailable")
            val = val.replace(name, str(path / name))
        result.append(val)
    os.execvp(app, [app] + result + args)


def run():
    p = argparse.ArgumentParser(prog="hytheme")
    sub = p.add_subparsers(dest="cmd")
    for op in [
        "list",
        "random",
        "current",
        "rollback",
        "doctor",
        "reset",
        "resume",
        "watch",
        "gallery",
        "next",
        "sandbox",
    ]:
        sub.add_parser(op)
    for op in [
        "apply",
        "edit",
        "preview",
        "export",
        "import",
        "discover",
        "validate",
        "duplicate",
    ]:
        s = sub.add_parser(op)
        s.add_argument("theme")
        if op == "export":
            s.add_argument("out", nargs="?")
        if op == "duplicate":
            s.add_argument("new")
        if op in ["apply", "edit", "preview"]:
            s.add_argument("--set", action="append", default=[], metavar="KEY=JSON")
            s.add_argument("--wallpaper", type=Path)
            s.add_argument("--auto", action="store_true")
            s.add_argument("--eco", action="store_true")
            s.add_argument("--save-as")
        if op == "preview":
            s.add_argument("--live", type=int, default=0)
            s.add_argument("--out", type=Path)
    schedule = sub.add_parser("schedule")
    schedule.add_argument("--day", required=True)
    schedule.add_argument("--night", required=True)
    schedule.add_argument("--workspace", action="append", default=[], metavar="NAME=THEME")
    s = sub.add_parser("launch")
    s.add_argument("app")
    s.add_argument("args", nargs=argparse.REMAINDER)
    a = p.parse_args()
    op = a.cmd
    if op == "sandbox":
        from .sandbox import sandbox

        return sandbox()
    if op in [None, "gallery"]:
        from .gallery import show

        return show()
    if op == "launch":
        return launch(a.app, a.args)
    if op == "list":
        for key in ids():
            print(key, resolve(key)["name"])
        return
    if op == "doctor":
        print("Detected:", ", ".join(installed()))
        print("Skipped:", ", ".join(set(APPS) - set(installed())))
        rt.check()
        for key in ids():
            with tempfile.TemporaryDirectory() as tmp:
                from .render import hypr

                path = Path(tmp)
                (path / "hypr.conf").write_text(hypr(resolve(key)))
                rt.verify(path)
        print("Validated", len(ids()), "themes")
        return
    if op == "current":
        return print(active())
    if op == "schedule":
        workspaces = dict(rule.split("=", 1) for rule in a.workspace)
        for key in [a.day, a.night, *workspaces.values()]:
            resolve(key)
        path = DATA / "schedule.json"
        if path.exists():
            import uuid

            write(DATA / ("schedule-" + uuid.uuid4().hex + ".json"), read(path))
        write(path, dict(day=a.day, night=a.night, workspaces=workspaces))
        return print(path)
    if op == "watch":
        return watch()
    if op == "resume":
        return rt.resume()
    if op in ["rollback", "reset"]:
        return rt.undo(op == "reset")
    if op in ["next", "random"]:
        pool = ids()
        key = (
            random.choice([k for k in pool if k != active()])
            if op == "random"
            else pool[(pool.index(active()) + 1) % len(pool)]
            if active() in pool
            else pool[0]
        )
        rt.apply(key, resolve(key))
        return print(key)
    if op in ("import", "discover"):
        path = Path(a.theme).resolve()
        if op == "discover":
            for f in sorted(path.glob("*/theme.json")):
                print(f.parent.name, resolve(f.parent.name, package=f.parent)["name"])
            return
        key = ident(path.name)
        save(key, resolve(key, package=path))
        return print(key)
    key = a.theme
    d = resolve(key)
    if op == "export":
        return package(d, Path(a.out or key).absolute())
    if op == "duplicate":
        return save(a.new, d)
    if op == "validate":
        with tempfile.TemporaryDirectory() as tmp:
            from .render import render

            render(d, Path(tmp))
            rt.verify(Path(tmp))
        return print("OK")
    if op == "edit" and not a.save_as and sys.stdin.isatty():
        print(json.dumps(d, indent=2))
        while True:
            entry = input("KEY=JSON (Enter to finish): ").strip()
            if not entry:
                break
            a.set.append(entry)
        a.save_as = input("New preset ID (Enter to cancel): ").strip()
        if not a.save_as:
            return
    for item in a.set:
        k, v = item.split("=", 1)
        try:
            d[k] = json.loads(v)
        except ValueError:
            d[k] = v
    if a.wallpaper:
        d["wallpaper"] = str(a.wallpaper.resolve())
    if a.eco:
        d.update(blur=0, shadow=0, speed=0, alpha=1, desktop="none")
    validate(d)
    if a.auto:
        require(d["wallpaper"], "Select a wallpaper first")
        d["palette"] = auto(d["wallpaper"])
    if a.save_as:
        save(a.save_as, d)
        key = a.save_as
    if op == "edit" and not a.save_as:
        from .gallery import show

        return show(key, d)
    if op == "preview" and not a.live:
        import uuid

        dest = a.out or DATA / (key + "-" + uuid.uuid4().hex[:8] + ".png")
        DATA.mkdir(parents=True, exist_ok=True)
        require(not a.out or not dest.exists(), "Output exists")
        sample = ROOT / "previews" / (key + ".png")
        with dest.open("xb") as handle:
            if not (a.set or a.wallpaper or a.eco or a.auto) and (
                d["screenshot"] or sample.exists()
            ):
                from PIL import Image

                with Image.open(d["screenshot"] or sample) as image:
                    image.save(handle, "PNG")
            else:
                with tempfile.TemporaryDirectory() as temp:
                    image_path = Path(temp) / "preview.png"
                    wallpaper(d, image_path)
                    handle.write(image_path.read_bytes())
        return print(dest)
    if op == "edit":
        return
    if op == "preview":
        require(1 <= a.live <= 300, "Preview duration must be 1–300 seconds")
    target = rt.apply(key, d)
    if op == "preview":
        try:
            time.sleep(a.live)
        finally:
            rt.undo(expected=target)
    print(key)


def main():
    try:
        run()
    except (
        ValueError,
        TypeError,
        KeyError,
        RuntimeError,
        OSError,
        sp.SubprocessError,
    ) as e:
        sys.exit("hytheme: " + str(e))


if __name__ == "__main__":
    main()
