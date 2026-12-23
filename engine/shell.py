"""One self-contained layer shell process for each generation."""

import datetime
import json
import os
import shutil
import subprocess as sp
import sys
from pathlib import Path

from .model import HOME, ROOT, read

path = Path(sys.argv[1])
d = read(path / "theme.json")
os.environ["XCURSOR_THEME"] = d["cursor"]
local = HOME / ".config/hypr/tools/usr/lib/x86_64-linux-gnu/girepository-1.0"
if local.exists():
    os.environ.setdefault("GI_TYPELIB_PATH", str(local))
import cairo
import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, Gio, GLib, Gtk
from gi.repository import GtkLayerShell as L

bg, tile, fg, a, b = d["palette"]


def output(*args):
    try:
        return sp.check_output(args, text=True, stderr=sp.DEVNULL, timeout=1).strip()
    except (OSError, sp.SubprocessError):
        return ""


def run(*args):
    if shutil.which(str(args[0])):
        sp.Popen(args, stderr=sp.DEVNULL, stdout=sp.DEVNULL)


def dispatch(*args):
    run("hyprctl", "dispatch", *args)


def app(name):
    run(ROOT / "hytheme", "launch", name)


def rgba(color, alpha):
    return "rgba(%s,%s,%s,%s)" % (*bytes.fromhex(color[1:]), alpha)


css = Gtk.CssProvider()
radius = d["radius"]
time = int(d["speed"] * 45)
hover = "background:" + tile if d["hover"] == "fill" else "box-shadow: inset 0 0 0 1px " + a
css.load_from_data(
    f"""
* {{font: 600 13px "{d["font"]}";color:{fg};min-width:0;min-height:0;text-shadow:none;box-shadow:none;}}
window {{background:transparent;}}
#surface,#cluster,tooltip {{background:{rgba(bg, d["alpha"])};border-radius:{radius}px;padding:3px;}}
#floating {{background:{bg};border-radius:{radius}px;padding:18px;border:1px solid {tile};}}
button {{background:transparent;border-radius:{max(0, radius - 3)}px;border:none;padding:6px;transition:{time}ms ease;}}
button:hover,button:focus {{{hover};}}
#active {{background:{a};}} #active label {{color:{bg};}}
#island {{background:{tile};padding:5px 14px;}}
#cluster,#surface {{border:1px solid {rgba(fg, 0.12)};padding:4px 9px;}}
#cluster #island {{background:transparent;}}
#other label {{color:{rgba(fg, 0.55)};}}
#large {{font-size:48px;font-weight:300;letter-spacing:-2px;}} #accent {{color:{a};}}
#quiet {{color:{b};font-size:12px;}}
entry {{background:{tile};color:{fg};padding:10px;border:none;}}
""".encode()
)
Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), css, 800)
Gtk.Settings.get_default().set_property("gtk-icon-theme-name", d["icons"])
Gtk.Settings.get_default().set_property("gtk-enable-animations", bool(time))
windows = []


def layer(tag, edge="", level=L.Layer.TOP, span=False, margin=12):
    w = Gtk.Window()
    windows.append(w)
    w.set_resizable(False)
    L.init_for_window(w)
    L.set_namespace(w, "hytheme-" + path.name + "-" + tag)
    L.set_layer(w, level)
    w.set_visual(w.get_screen().get_rgba_visual())
    for pos in edge.split("-"):
        if pos:
            k = getattr(L.Edge, pos.upper())
            L.set_anchor(w, k, True)
            L.set_margin(w, k, margin)
    if span:
        for k in (
            (L.Edge.LEFT, L.Edge.RIGHT)
            if edge in ["top", "bottom"]
            else (L.Edge.TOP, L.Edge.BOTTOM)
        ):
            L.set_anchor(w, k, True)
            L.set_margin(w, k, margin)
        L.auto_exclusive_zone_enable(w)
    return w


def box(v=False, name="", space=4):
    return Gtk.Box(
        orientation=Gtk.Orientation.VERTICAL if v else Gtk.Orientation.HORIZONTAL,
        name=name,
        spacing=space,
    )


def text(s, name=""):
    return Gtk.Label(label=s, name=name)


def button(s, fn, tip="", icon=""):
    w = Gtk.Button(label=s, tooltip_text=tip or None, can_focus=False)
    if icon:
        w.set_image(Gtk.Image.new_from_icon_name(icon, Gtk.IconSize.LARGE_TOOLBAR))
        w.set_always_show_image(True)
    w.connect("clicked", lambda *_: fn())
    return w


def panel(tag, edge, child):
    w = layer(tag, edge, L.Layer.OVERLAY, margin=d["height"] + d["margin"] + 12)
    rev = Gtk.Revealer(
        transition_duration=time,
        transition_type=Gtk.RevealerTransitionType.CROSSFADE
        if d["transition"] == "fade"
        else Gtk.RevealerTransitionType.SLIDE_DOWN,
    )
    rev.add(child)
    w.add(rev)

    def toggle(*_):
        if w.is_visible():
            rev.set_reveal_child(False)
            GLib.timeout_add(time + 5, lambda: w.hide() or False)
        else:
            w.show_all()
            rev.set_reveal_child(True)

    w.connect(
        "key-press-event",
        lambda _, e: toggle() if e.keyval == Gdk.KEY_Escape else False,
    )
    L.set_keyboard_mode(w, L.KeyboardMode.ON_DEMAND)
    return toggle


def inform(s, is_osd=False):
    w = layer(
        "notice",
        d["osd"] if is_osd else d["notification"],
        L.Layer.OVERLAY,
        margin=60 + d["margin"],
    )
    content = box(False, "floating")
    content.add(text(s))
    w.add(content)
    w.show_all()

    def done():
        w.destroy()
        windows.remove(w)
        return False

    GLib.timeout_add(1600, done)


def volume(delta):
    if shutil.which("wpctl"):
        output("wpctl", "set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@", delta)
        inform(output("wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"), True)


def light(delta):
    if shutil.which("brightnessctl"):
        output("brightnessctl", "set", delta)
        inform("Backlight   " + output("brightnessctl", "get"), True)
    else:
        inform("brightnessctl is not installed")


def controls(kind):
    row = box()
    for name, cmd in [
        ("Previous", "previous"),
        ("Play / Pause", "play-pause"),
        ("Next", "next"),
    ]:
        row.add(button(name, lambda c=cmd: run("playerctl", c)))
    return row


def quickslider(title, fn, minus, plus):
    r = box()
    r.pack_start(text(title), True, True, 8)
    r.add(button("−", lambda: fn(minus)))
    r.add(button("+", lambda: fn(plus)))
    return r


edge = d["edge"]
vert = edge in ["left", "right"]
side = d["panel"] if d["panel"] != "center" else ""
quick = box(True, "floating", 10)
quick.add(text(d["name"], "large"))


def appearance():
    run(ROOT / "hytheme", "gallery")


quick_parts = {
    "volume": lambda: quickslider("Volume", volume, "5%-", "5%+"),
    "brightness": lambda: quickslider("Brightness", light, "5%-", "+5%"),
    "media": lambda: controls("quick"),
    "appearance": lambda: button("Appearance", appearance),
    "next": lambda: button("Next theme", lambda: run(ROOT / "hytheme", "next")),
    "apps": lambda: button("Applications", lambda: (toggle(), menu())),
}
for part in d["quick"]:
    quick.add(quick_parts[part]())
toggle = panel("quick", side, quick)
quick.add(button("Close", toggle))
music = box(True, "floating", 10)
track = text("Now playing", "accent")
music.add(track)
music.add(controls("music"))
expand = panel("island", edge, music)
music.add(button("Collapse", expand))
apps = box(True, "floating", 8)
search = Gtk.SearchEntry(placeholder_text="Search applications")
apps.add(search)
grid = Gtk.Grid(row_spacing=4, column_spacing=5)
apps.add(grid)
menu = panel("apps", side, apps)
entries = sorted(
    [x for x in Gio.AppInfo.get_all() if x.should_show()],
    key=lambda x: x.get_display_name(),
)


def results(*_):
    for c in grid.get_children():
        grid.remove(c)
    n = 3 if d["launcher"] == "grid" else 1
    for i, item in enumerate(
        [x for x in entries if search.get_text().lower() in x.get_display_name().lower()][
            : n * 5
        ]
    ):

        def launch(x=item):
            menu()
            x.launch([], None)

        icon = item.get_icon()
        grid.attach(
            button(
                item.get_display_name()[:16],
                launch,
                icon=icon.to_string() if icon else "",
            ),
            i % n,
            i // n,
            1,
            1,
        )
    grid.show_all()


search.connect("changed", results)
search.connect(
    "activate",
    lambda *_: grid.get_child_at(0, 0).clicked() if grid.get_child_at(0, 0) else None,
)
results()
apps.add(button("Close", menu))
wp = layer("wall", "", L.Layer.BOTTOM, margin=0)
for k in [L.Edge.TOP, L.Edge.BOTTOM, L.Edge.RIGHT, L.Edge.LEFT]:
    L.set_anchor(wp, k, True)
L.set_exclusive_zone(wp, -1)
surf = cairo.ImageSurface.create_from_png(str(path / "wall.png"))


def draw(w, c):
    width, height = w.get_allocated_width(), w.get_allocated_height()
    scale = max(width / surf.get_width(), height / surf.get_height())
    c.translate(
        (width - scale * surf.get_width()) / 2, (height - scale * surf.get_height()) / 2
    )
    c.scale(scale, scale)
    c.set_source_surface(surf)
    c.paint()
    return True


wp.set_app_paintable(True)
wp.connect("draw", draw)
wp.show_all()
wp.input_shape_combine_region(cairo.Region())
bar = layer("bar", edge, span=True, margin=d["margin"])
body = box(vert, "rail" if d["pattern"] in ("glass", "zen", "cyberpunk") else "surface")
body.set_size_request(d["height"] if vert else -1, -1 if vert else d["height"])
bar.add(body)
dynamic = {}
buttons = {}


def widget(name):
    if name == "workspaces":
        wrap = box(vert, space=1)
        for i in range(1, d["workspace_count"] + 1):
            title = {"numbers": str(i), "dots": "●", "lines": "━"}[d["indicator"]]
            buttons[i] = button(title, lambda n=i: dispatch("workspace", str(n)), str(i))
            wrap.add(buttons[i])
        return wrap
    if name == "title" and vert:
        return text("▥")
    icons = {
        "apps": "view-app-grid-symbolic",
        "settings": "preferences-system-symbolic",
        "light": "display-brightness-symbolic",
        "sound": "audio-volume-high-symbolic",
        "alerts": "preferences-system-notifications-symbolic",
        "media": "media-playback-start-symbolic",
    }
    funcs = {
        "apps": menu,
        "island": expand,
        "media": expand,
        "settings": toggle,
        "sound": toggle,
        "light": toggle,
        "alerts": lambda: (
            run("swaync-client", "-t")
            if shutil.which("swaync-client")
            else run("makoctl", "restore")
        ),
    }
    if name in icons:
        return button("", funcs[name], name, icons[name])
    btn = button("", funcs.get(name, toggle), name)
    dynamic[name] = btn
    if name == "island":
        btn.set_name("island")
    return btn


groups = []
for modules in d["modules"]:
    group = box(vert, "cluster" if body.get_name() == "rail" else "", space=3)
    for name in modules:
        group.add(widget(name))
    groups.append(group)
body.pack_start(groups[0], False, False, 0)
body.set_center_widget(groups[1])
body.pack_end(groups[2], False, False, 0)
bar.show_all()
if d["dock"] != "off":
    dock = layer("dock", d["dock"])
    r = box(d["dock"] != "bottom", "surface")
    actions = {
        "apps": ("view-app-grid-symbolic", menu),
        "terminal": (
            "utilities-terminal-symbolic",
            lambda: app(
                next((x for x in ("foot", "kitty", "ghostty") if shutil.which(x)), "foot")
            ),
        ),
        "files": ("folder-symbolic", lambda: run("xdg-open", str(HOME))),
        "media": ("media-playback-start-symbolic", expand),
        "settings": ("preferences-system-symbolic", toggle),
        "appearance": ("applications-graphics-symbolic", appearance),
    }
    for pin in d["pins"]:
        icon, fn = actions[pin]
        r.add(button("", fn, pin, icon))
    L.auto_exclusive_zone_enable(dock)
    dock.add(r)
    dock.show_all()
if d["desktop"] != "none":
    desk = layer(
        "desktop",
        "left" if edge == "right" or d["dock"] == "right" else "right",
        L.Layer.BOTTOM,
        margin=90,
    )
    card = box(True, "floating", 8)
    desk.add(card)
    card.add(text(datetime.datetime.now().strftime("%A   %d %b").upper(), "quiet"))
    info = text("", "large" if d["desktop"] == "clock" else "accent")
    card.add(info)
    if d["desktop"] == "media":
        card.add(controls("desk"))
    desk.show_all()


def tick():
    now = datetime.datetime.now()
    ws = json.loads(output("hyprctl", "-j", "activeworkspace") or "{}").get("id")
    for n, btn in buttons.items():
        btn.set_name("active" if n == ws else "other")
    stat = Path("/proc/meminfo").read_text().splitlines()
    ram = str(round(100 - 100 * int(stat[2].split()[1]) / int(stat[0].split()[1]))) + "%"
    batt = next(Path("/sys/class/power_supply").glob("BAT*/capacity"), None)
    song = (
        output("playerctl", "metadata", "--format", "{{artist}} · {{title}}")[:32]
        if shutil.which("playerctl")
        else ""
    )
    song = song or "Play music"
    track.set_text(song)
    if d["desktop"] != "none":
        info.set_text(
            {
                "media": song,
                "clock": now.strftime("%H:%M"),
                "stats": "RAM   " + ram + "    /    Load   %.1f" % os.getloadavg()[0],
            }[d["desktop"]]
        )
    values = {
        "title": json.loads(output("hyprctl", "-j", "activewindow") or "{}").get(
            "class", ""
        )[:20],
        "clock": now.strftime("%H\n%M" if vert else "%H:%M"),
        "monitor": ram if vert else "RAM " + ram,
        "island": "♫" if vert else "♫    " + song,
        "battery": batt.read_text().strip() + "%" if batt else "AC",
    }
    for name, btn in dynamic.items():
        btn.set_label(values[name])
    return True


if time:
    Gtk.Widget.set_opacity(wp, 0)

    def fade():
        Gtk.Widget.set_opacity(wp, min(1, Gtk.Widget.get_opacity(wp) + 17 / max(17, time)))
        return Gtk.Widget.get_opacity(wp) < 0.999

    GLib.timeout_add(16, fade)
tick()
GLib.timeout_add_seconds(3 if not time else 1, tick)
GLib.timeout_add(350, lambda: (path / "ready").touch() or False)
Gtk.main()
