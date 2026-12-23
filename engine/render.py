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
    import random

    rng = random.Random(27)

    def gradient(y, h, *stops):
        g = cairo.LinearGradient(0, y, 0, y + h)
        for t, i, a in stops:
            g.add_color_stop_rgba(t, *col(i), a)
        c.set_source(g)

    def glow(x, y, size, index, alpha):
        g = cairo.RadialGradient(x, y, 0, x, y, size)
        for t, power in [(0, 1), (0.35, 0.46), (1, 0)]:
            g.add_color_stop_rgba(t, *col(index), alpha * power)
        c.set_source(g)
        c.paint()

    if style in ("glass", "monochrome"):
        glow(1190, 210, 910, 4, 0.74)
        glow(460, 570, 760, 3, 0.63)
        for layer in range(7):
            for j in range(130):
                t = j / 129
                y = 260 + layer * 85 + t * 128
                c.move_to(-20, y - 150 * math.cos(layer * 0.9 + t))
                c.curve_to(
                    475,
                    y + 570 - 190 * t,
                    855,
                    y - 690 + layer * 55 + 240 * t,
                    1620,
                    y - 120 + 330 * math.sin(layer * 0.85 + t),
                )
                if not j:
                    c.line_to(1620, 1200)
                    c.line_to(-20, 1200)
                    c.close_path()
                    gradient(
                        y - 240,
                        530,
                        (0, 3 if layer % 2 else 4, 0.75),
                        (0.5, 1, 0.78),
                        (1, 0, 1),
                    )
                    c.fill_preserve()
                c.set_line_width(1.5 if not j else 0.7)
                ink(2 if not j else 3 + layer % 2, 0.68 if not j else 0.21 * (1 - t) ** 3)
                c.stroke()
    elif style in ("zen", "nordic"):
        warm = style == "zen"
        gradient(0, 680, (0, 1, 1), (0.69, 3, 1), (1, 2, 1))
        c.paint()
        glow(1020, 317, 500, 2, 0.55)
        ink(2)
        c.arc(1020, 317, 108 if warm else 60, 0, 6.29)
        c.fill()
        for i in range(8):
            y = 370 + i * 76
            gradient(y - 130, 350, (0, 0, 0.32 + i * 0.09), (1, 1 if i > 4 else 3, 0.95))
            noise = 0
            for x in range(-5, 1610, 3):
                noise = 0.94 * noise + rng.uniform(-3, 3)
                peak = abs(math.sin(x / 225 + i * 0.97))
                z = (
                    y
                    + 65 * math.sin(x / 310 + i)
                    + noise
                    + (
                        35 * math.sin(x / 94 + i)
                        if warm
                        else 185 * peak - 135 + 24 * math.sin(x / 26)
                    )
                )
                c.line_to(x, z)
            c.line_to(1610, 1100)
            c.line_to(-5, 1100)
            c.fill()
        ink(0, 0.8)
        c.set_line_width(2)
        for x, y in [(600, 270), (640, 255), (680, 285), (540, 255), (714, 260)]:
            c.move_to(x - 12, y - 4)
            c.rel_curve_to(5, 0, 10, 1, 12, 6)
            c.rel_curve_to(2, -5, 6, -7, 12, -8)
            c.stroke()
    elif style in ("cyberpunk", "retro"):
        glow(800, 420, 710, 3, 0.68)
        for _ in range(480):
            ink(2, rng.random() * 0.8)
            rect(rng.randrange(1600), rng.randrange(490), 2, 2)
        for y in range(-207, 210, 12):
            n = int(math.sqrt(210**2 - y * y))
            gradient(100, 420, (0, 4, 1), (1, 3, 1))
            rect(800 - n, 310 + y, 2 * n, 10 - y / 55)
        for row in range(3):
            x = 0
            while x < 1600:
                width = rng.randrange(29, 87)
                height = int(
                    (0.13 + abs(800 - x) / 740) * rng.randrange(120, 465) / (1 + row * 0.4)
                )
                ink(1 if not row else 0, 0.92)
                rect(x, 546 - height, width, height)
                ink(4 if row else 3, 0.64)
                rect(x, 546 - height, width, 2)
                for a in range(x + 5, x + width - 5, 9):
                    for b in range(553 - height, 540, 11):
                        if rng.random() < 0.15:
                            rect(a, b, 4, 3)
                x += width
        ink(0)
        rect(0, 545, 1600, 355)
        glow(800, 545, 450, 3, 0.48)
        ink(4, 0.48)
        for i in range(-23, 24):
            c.move_to(800 + 36 * i, 545)
            c.line_to(800 + 146 * i, 900)
        for i in range(15):
            c.move_to(0, 545 + i * i * 2)
            c.line_to(1600, 545 + i * i * 2)
        c.stroke()
    elif style == "void":
        glow(820, 429, 290, 2, 0.38)
        ink(2, 0.83)
        c.arc(803, 447, 186, 0, 6.29)
        c.fill()
        ink(0)
        c.arc(796, 454, 192, 0, 6.29)
        c.fill()
    else:
        glow(1210, 670, 850, 3, 0.22)
        for i in range(115):
            ink(3, 0.1 + i * 0.002)
            c.set_line_width(1)
            c.move_to(-30, 480 + i * 5)
            c.curve_to(760, 1300 - i * 7, 920, -560 + i * 12, 1660, 400 + i * 4)
            c.stroke()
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
