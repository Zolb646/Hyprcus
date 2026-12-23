"""Render complete managed artifacts. Nothing here writes into an app's configuration."""

import math
import shutil

from .model import APPS, write


def hypr(d):
    bg, t, fg, a, b = [x[1:] for x in d["palette"]]
    vals = {
        "general:layout": d["layout"],
        "general:border_size": d["border"],
        "general:col.active_border": f"rgb({a}) rgb({b}) {d['angle']}deg",
        "general:col.inactive_border": f"rgb({t})",
        "general:gaps_in": d["gap"],
        "general:gaps_out": d["outer"],
        "decoration:rounding": d["rounding"],
        "decoration:active_opacity": d["active"],
        "decoration:inactive_opacity": d["inactive"],
        "decoration:blur:enabled": int(bool(d["blur"])),
        "decoration:blur:size": max(d["blur"], 1),
        "decoration:shadow:enabled": int(bool(d["shadow"])),
        "decoration:shadow:range": max(d["shadow"], 1),
        "decoration:shadow:color": f"rgba({a}55)"
        if d["pattern"] == "cyberpunk"
        else "rgba(00000066)",
        "animations:enabled": int(bool(d["speed"])),
    }
    lines = [f"{k} = {v}" for k, v in vals.items()]
    if d["speed"]:
        lines.append("bezier = hytheme," + ",".join(map(str, d["curve"])))
        for key, style in [
            ("windowsIn", "popin 88%"),
            ("windowsOut", "popin 94%"),
            ("windowsMove", ""),
            ("workspaces", d["motion"]),
        ]:
            lines.append(
                f"animation = {key},1,{d['speed']},hytheme" + ("," + style if style else "")
            )
    return "\n".join(lines) + "\n"


def auto(path):
    import colorsys

    from PIL import Image

    with Image.open(path) as im:
        im.thumbnail((96, 96))
        colors = im.convert("RGB").quantize(12).convert("RGB").getcolors()

    def hsv(c):
        return colorsys.rgb_to_hsv(*(v / 255 for v in c))

    h, s, _ = hsv(max(colors, key=lambda x: x[0] ** 0.55 * hsv(x[1])[1] * hsv(x[1])[2])[1])

    def color(t, v, shift=0):
        return "#%02x%02x%02x" % tuple(
            int(255 * x) for x in colorsys.hsv_to_rgb((h + shift) % 1, min(t, s), v)
        )

    return [
        color(0.42, 0.14),
        color(0.34, 0.24),
        color(0.08, 0.97),
        color(0.53, 1),
        color(0.44, 0.94, 0.14),
    ]


def wallpaper(d, path, w=1600, h=900):
    if d["wallpaper"]:
        from PIL import Image, ImageOps

        with Image.open(d["wallpaper"]) as im:
            ImageOps.fit(im.convert("RGB"), (w, h)).save(path)
        return
    import cairo

    surf = cairo.ImageSurface(cairo.FORMAT_RGB24, w, h)
    c = cairo.Context(surf)
    c.scale(w / 1600, h / 900)

    def col(i):
        return tuple(bytes.fromhex(d["palette"][i][1:])[j] / 255 for j in range(3))

    def ink(i, a=1):
        c.set_source_rgba(*col(i), a)

    def rect(x, y, w, h):
        c.rectangle(x, y, w, h)
        c.fill()

    ink(0)
    c.paint()
    style = d["pattern"]
    if style in ("glass", "monochrome"):
        for i in range(5):
            x, y = 1250 - i * 170, 260 + i * 126
            g = cairo.RadialGradient(x - 110, y - 160, 0, x, y, 410)
            g.add_color_stop_rgba(0, *col(3 + i % 2), 0.84)
            g.add_color_stop_rgba(1, *col(1), 0.24)
            c.set_source(g)
            c.arc(x, y, 410, 0, 6.29)
            c.fill()
            ink(2, 0.22)
            c.arc(x, y, 410, 0, 6.29)
            c.stroke()
    elif style in ("zen", "nordic"):
        ink(3)
        c.arc(1030, 353, 146, 0, 6.29)
        c.fill()
        for i in range(6):
            ink(1 if i % 2 else 4, 0.55 + i * 0.07)
            for x in range(0, 1610, 10 if style == "zen" else 160):
                c.line_to(
                    x,
                    410 + i * 85 + 85 * math.sin(x / 220 + i) + 45 * math.sin(x / 89 + i),
                )
            c.line_to(1600, 900)
            c.line_to(0, 900)
            c.fill()
    elif style in ("cyberpunk", "retro"):
        for y in range(-207, 210, 12):
            n = int(math.sqrt(210**2 - y * y))
            ink(3 if y > 0 else 4)
            rect(800 - n, 310 + y, 2 * n, 8)
        ink(3, 0.6)
        for i in range(-14, 15):
            c.move_to(800 + 28 * i, 540)
            c.line_to(800 + 110 * i, 900)
        for i in range(15):
            c.move_to(0, 540 + i * i * 2)
            c.line_to(1600, 540 + i * i * 2)
        c.stroke()
    elif style == "void":
        ink(2, 0.48)
        c.arc(800, 450, 186, 0, 6.29)
        c.stroke()
    else:
        ink(3, 0.17)
        for x in range(0, 1600, 40):
            for y in range(0, 900, 40):
                rect(x, y, 2, 2)
    surf.write_to_png(str(path))


def installed():
    from ctypes.util import find_library

    found = [x for x in APPS if x not in ("gtk", "qt") and shutil.which(x)]
    if shutil.which("gtk-launch") or find_library("gtk-3"):
        found.append("gtk")
    if any(find_library(lib) for lib in ("Qt6Widgets", "Qt5Widgets")):
        found.append("qt")
    return found


def render(d, out):
    def put(n, s):
        (out / n).write_text(s + "\n")

    put("hypr.conf", hypr(d))
    wallpaper(d, out / "wall.png")
    for app in installed():
        opt = d["components"].get(app, {})
        if not opt.get("enabled", True):
            continue
        bg, t, fg, a, b = opt.get("palette", d["palette"])
        font = d["font"]
        css = f'* {{font-family:"{font}";color:{fg};}} window {{background:{bg};}}'
        if app == "waybar":
            write(
                out / "waybar.json",
                {
                    "position": d["edge"],
                    "modules-left": ["hyprland/workspaces"],
                    "modules-center": ["clock"],
                    "modules-right": ["battery", "pulseaudio"],
                },
            )
            put(
                "waybar.css",
                css + f" #workspaces button.active {{background:{t};color:{a};}}",
            )
        if app == "wofi":
            put(
                "wofi.css",
                css + f" #entry:selected {{background:{t};}} #input {{background:{bg};}}",
            )
        if app == "rofi":
            put(
                "rofi.rasi",
                f"* {{background-color:{bg};text-color:{fg};}} element selected {{background-color:{t};text-color:{a};}}",
            )
        if app == "kitty":
            put(
                "kitty.conf",
                f"font_family {font}\nbackground {bg}\nforeground {fg}\ncolor4 {a}\nbackground_opacity {d['alpha']}",
            )
        if app == "ghostty":
            put(
                "ghostty.conf",
                f"font-family = {font}\nbackground = {bg[1:]}\nforeground = {fg[1:]}\nbackground-opacity = {d['alpha']}",
            )
        if app == "foot":
            put(
                "foot.ini",
                f"[main]\nfont={font}:size=11\n[colors]\nbackground={bg[1:]}\nforeground={fg[1:]}\nalpha={d['alpha']}",
            )
        if app == "swaync":
            y, x = d["notification"].split("-")
            write(out / "swaync.json", {"positionX": x, "positionY": y})
            put(
                "swaync.css",
                css + f" .notification {{background:{t};border-radius:{d['rounding']}px;}}",
            )
        if app == "gtk":
            put("gtk.css", css + f" button {{background:{t};}}")
            folder = out / "themes/Hytheme/gtk-3.0"
            folder.mkdir(parents=True)
            shutil.copyfile(out / "gtk.css", folder / "gtk.css")
        if app == "qt":
            put(
                "style.qss",
                f"QWidget {{background:{bg};color:{fg};}} QPushButton {{background:{t};}}",
            )
        if app == "fastfetch":
            write(
                out / "fastfetch.json",
                {
                    "display": {"color": {"keys": a, "title": b}},
                    "modules": ["title", "os", "wm", "cpu", "memory", "colors"],
                },
            )
        if app == "hyprlock":
            x = {"center": 0, "left": 180, "right": -180}[d["lock"]]
            put(
                "lock.conf",
                f"""background {{
 color = rgb({bg[1:]})
}}
label {{
 text = $TIME
 color = rgb({fg[1:]})
 font_family = {font}
 font_size = 66
 halign = {d["lock"]}
 position = {x}, 160
}}
input-field {{
 halign = {d["lock"]}
 position = {x}, 0
 outer_color = rgb({a[1:]})
 inner_color = rgb({t[1:]})
 font_color = rgb({fg[1:]})
 rounding = {d["rounding"]}
}}""",
            )
