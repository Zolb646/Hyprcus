"""GTK gallery. All session mutations go through the same transaction as the CLI."""

import copy
import json
import tempfile
import threading
from pathlib import Path

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gdk, GdkPixbuf, GLib, Gtk

from . import runtime as rt
from .model import CHOICES, RANGES, ROOT, ids, package, read, resolve, save, validate
from .render import auto, wallpaper


def box(vertical=False, spacing=10):
    return Gtk.Box(orientation=int(vertical), spacing=spacing)


def label(s, name=""):
    return Gtk.Label(label=s, name=name, xalign=0)


def expand(parent, w):
    parent.pack_start(w, True, True, 0)


def scroll(w):
    p = Gtk.ScrolledWindow()
    p.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.AUTOMATIC)
    p.add(w)
    return p


class Gallery:
    def __init__(self, key, d):
        self.busy = False
        self.win = Gtk.Window(
            title="Hyprcus   /   Appearance", default_width=1260, default_height=750
        )
        self.win.connect("destroy", lambda *_: Gtk.main_quit())
        self.win.connect("delete-event", lambda *_: self.busy)
        root = box(False, 0)
        self.win.add(root)
        side = box(True, 14)
        side.set_name("rail")
        root.add(side)
        side.add(label("◈  Hyprcus", "brand"))
        side.add(label("THEME LIBRARY", "eyebrow"))
        self.items = Gtk.ListBox()
        library = scroll(self.items)
        library.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        expand(side, library)
        self.items.set_size_request(205, -1)
        side.add(self.button("Import folder…", self.import_theme))
        side.add(
            self.button(
                "Restore desktop",
                lambda: self.job(lambda: rt.undo(True), "Restored default session"),
            )
        )
        main = box(True, 12)
        main.set_border_width(26)
        expand(root, main)
        header = box()
        expand(header, main_title := label("", "heading"))
        self.title = main_title
        header.add(self.button("Export…", self.export))
        header.add(self.button("Save as…", self.duplicate))
        main.add(header)
        self.split = box(False, 26)
        expand(main, self.split)
        stage = box(True, 14)
        self.stage = stage
        expand(self.split, stage)
        self.image = Gtk.DrawingArea()
        self.image.set_size_request(280, 148)
        self.image.connect("draw", self.paint)
        expand(stage, self.image)
        self.caption = label("", "caption")
        self.caption.set_ellipsize(3)
        stage.add(self.caption)
        stage.add(label("COLOR PALETTE", "eyebrow"))
        self.colors = box()
        stage.add(self.colors)
        self.tools = box()
        stage.add(self.tools)
        self.controls = box(True)
        self.controls.set_name("inspector")
        self.split.pack_end(self.controls, False, True, 0)
        self.win.connect("size-allocate", self.resize)
        self.resize(self.win, self.win.get_allocation())
        self.status = label("", "small")
        self.status.set_ellipsize(3)
        main.add(self.status)
        row = box()
        main.add(row)
        row.add(
            self.button(
                "Undo switch", lambda: self.job(rt.undo, "Previous appearance restored")
            )
        )
        row.add(self.button("Discard edits", lambda: self.select(self.key)))
        row.pack_end(
            self.button("Apply theme", lambda: self.apply(False), "primary"),
            False,
            False,
            0,
        )
        row.pack_end(self.button("Try for 10s", lambda: self.apply(True)), False, False, 0)
        self.items.connect("row-selected", lambda _, r: self.select(r.key) if r else None)
        current = rt.current()
        initial = key or (read(current / "meta.json")["id"] if current else "glass")
        self.refresh(initial if initial in ids() else "glass")
        if d:
            self.select(key, d)
        self.win.connect("key-press-event", self.shortcut)
        self.win.show_all()
        GLib.idle_add(self.preview, d is not None)

    def shortcut(self, win, event):
        if event.state & Gdk.ModifierType.CONTROL_MASK and event.keyval in [
            Gdk.KEY_Return,
            Gdk.KEY_p,
            Gdk.KEY_z,
        ]:
            try:
                if event.keyval == Gdk.KEY_z:
                    self.job(rt.undo, "Previous appearance restored")
                else:
                    self.apply(event.keyval == Gdk.KEY_p)
            except Exception as e:
                self.message(str(e))
            return True
        return False

    def button(self, title, fn, name=""):
        b = Gtk.Button(label=title, name=name)

        def click(*_):
            try:
                fn()
            except Exception as e:
                self.message(str(e))

        b.connect("clicked", click)
        return b

    def message(self, msg):
        self.status.set_text(msg.replace("\n", " "))
        self.status.set_tooltip_text(msg)

    def refresh(self, key):
        for r in self.items.get_children():
            r.destroy()
        for k in ids():
            d = resolve(k)
            r = Gtk.ListBoxRow()
            r.key = k
            row = box()
            row.set_border_width(9)
            r.add(row)
            thumb = d["screenshot"] or ROOT / "previews" / (k + ".png")
            if Path(thumb).is_file():
                row.add(
                    Gtk.Image.new_from_pixbuf(
                        GdkPixbuf.Pixbuf.new_from_file_at_scale(str(thumb), 64, 36, True)
                    )
                )
            else:
                swatch = label("●")
                swatch.set_markup('<span color="' + d["palette"][3] + '">●</span>')
                row.add(swatch)
            name = label(d["name"])
            name.set_max_width_chars(13)
            name.set_ellipsize(3)
            row.add(name)
            self.items.add(r)
            if k == key:
                selected = r
        self.items.show_all()
        self.items.select_row(selected)

    def preview(self, edited=False):
        p = self.d["screenshot"] or ROOT / "previews" / (self.key + ".png")
        with tempfile.TemporaryDirectory() as tmp:
            if edited or not Path(p).is_file():
                p = Path(tmp) / "preview.png"
                wallpaper(self.d, p, 640, 360)
            self.pix = GdkPixbuf.Pixbuf.new_from_file_at_scale(str(p), 1600, 900, True)
            self.image.queue_draw()

    def resize(self, win, rect):
        narrow = rect.width < 1140
        self.split.set_child_packing(self.stage, not narrow, True, 0, Gtk.PackType.START)
        self.image.set_size_request(
            240, max(70, min(235, rect.height - 660)) if narrow else 100
        )
        self.stage.set_spacing(6 if rect.height < 850 else 14)
        self.split.set_orientation(
            Gtk.Orientation.VERTICAL if narrow else Gtk.Orientation.HORIZONTAL
        )
        self.split.set_child_packing(self.controls, narrow, True, 0, Gtk.PackType.END)
        self.controls.set_size_request(-1 if narrow else 350, 105)

    def paint(self, w, c):
        import math

        pix = self.pix
        width, height = w.get_allocated_width(), w.get_allocated_height()
        scale = min(width / pix.get_width(), height / pix.get_height())
        a, b = pix.get_width() * scale, pix.get_height() * scale
        c.translate((width - a) / 2, (height - b) / 2)
        r = min(18, a / 2, b / 2)
        for n, (x, y) in enumerate([(a - r, r), (a - r, b - r), (r, b - r), (r, r)]):
            c.arc(x, y, r, (n - 1) * math.pi / 2, n * math.pi / 2)
        c.close_path()
        c.clip()
        c.scale(scale, scale)
        Gdk.cairo_set_source_pixbuf(c, pix, 0, 0)
        c.paint()

    def select(self, key, d=None):
        self.key = key
        self.d = d or resolve(key)
        self.title.set_text(self.d["name"][:24])
        self.preview(d is not None)
        self.caption.set_text(self.d["description"])
        self.message(
            self.d["edge"].capitalize()
            + " bar    /    "
            + self.d["layout"].capitalize()
            + "    /    "
            + self.d["font"]
            or f"{key}   /   {self.d['edge']} bar   ·   {self.d['layout']}   ·   {self.d['font']}"
        )
        for parent in [self.controls, self.colors, self.tools]:
            for child in parent.get_children():
                child.destroy()
        for i, c in enumerate(self.d["palette"]):
            color = Gdk.RGBA()
            color.parse(c)
            b = Gtk.ColorButton.new_with_rgba(color)
            b.set_tooltip_text(
                ["Background", "Surface", "Text", "Accent", "Gradient end"][i]
            )

            def changed(w, index=i):
                rgb = w.get_rgba()
                self.d["palette"][index] = "#%02x%02x%02x" % tuple(
                    round(x * 255) for x in (rgb.red, rgb.green, rgb.blue)
                )
                self.preview(True)

            b.connect("color-set", changed)
            expand(self.colors, b)
        for s, fn in [
            ("Wallpaper…", self.pick),
            ("Extract colors", self.extract),
            ("Pattern", lambda: self.set_wall("")),
        ]:
            self.tools.add(self.button(s, fn))
        tabs = Gtk.Notebook()
        expand(self.controls, tabs)
        self.entries = {}
        for title, keys in [
            ("Windows", list(RANGES)[:11]),
            ("Shell", list(RANGES)[11:] + list(CHOICES)),
            (
                "Details",
                [
                    "font",
                    "icons",
                    "cursor",
                    "curve",
                    "workspace_count",
                    "modules",
                    "pins",
                    "quick",
                    "components",
                ],
            ),
        ]:
            grid = Gtk.Grid(column_spacing=16, row_spacing=14, margin=12)
            tabs.append_page(scroll(grid), label(title))
            for i, k in enumerate(keys):
                grid.attach(
                    label(
                        {
                            "active": "Active opacity",
                            "inactive": "Inactive opacity",
                            "outer": "Outer gap",
                            "gap": "Inner gap",
                            "angle": "Gradient angle",
                            "alpha": "Shell opacity",
                            "speed": "Motion duration",
                        }.get(k, k.capitalize())
                    ),
                    0,
                    i,
                    1,
                    1,
                )
                if k in RANGES:
                    lo, hi = RANGES[k]
                    step = 0.01 if hi == 1 else 0.1 if k == "speed" else 1
                    w = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, lo, hi, step)
                    w.set_value(self.d[k])
                    w.set_value_pos(Gtk.PositionType.RIGHT)
                    w.connect(
                        "value-changed",
                        lambda x, key=k, s=step: self.d.update(
                            {
                                key: round(x.get_value(), 2)
                                if s < 1
                                else round(x.get_value())
                            }
                        ),
                    )
                elif k in CHOICES:
                    w = Gtk.ComboBoxText()
                    for item in CHOICES[k]:
                        w.append_text(item)
                    w.set_active(CHOICES[k].index(self.d[k]))

                    def change(x, key=k):
                        self.d[key] = x.get_active_text()
                        if key == "pattern":
                            self.set_wall("")

                    w.connect("changed", change)
                else:
                    w = Gtk.Entry(
                        text=self.d[k]
                        if isinstance(self.d[k], str)
                        else json.dumps(self.d[k])
                    )
                    self.entries[k] = w
                w.set_hexpand(True)
                grid.attach(w, 1, i, 1, 1)
        self.controls.show_all()
        self.colors.show_all()
        self.tools.show_all()

    def document(self):
        d = copy.deepcopy(self.d)
        for k, w in self.entries.items():
            d[k] = w.get_text() if isinstance(d[k], str) else json.loads(w.get_text())
        return validate(d)

    def choose(self, action, title):
        dlg = Gtk.FileChooserDialog(title=title, transient_for=self.win, action=action)
        dlg.add_buttons("Cancel", Gtk.ResponseType.CANCEL, "Choose", Gtk.ResponseType.OK)
        try:
            if dlg.run() == Gtk.ResponseType.OK:
                return Path(dlg.get_filename())
        finally:
            dlg.destroy()

    def set_wall(self, p):
        d = self.document()
        d["wallpaper"] = str(p)
        validate(d)
        self.d = d
        self.preview(True)

    def pick(self):
        p = self.choose(Gtk.FileChooserAction.OPEN, "Wallpaper • PNG, JPEG or WebP")
        if p:
            self.set_wall(p)

    def extract(self):
        d = self.document()
        if not d["wallpaper"]:
            raise ValueError("Select a wallpaper first")
        d["palette"] = auto(d["wallpaper"])
        self.select(self.key, d)
        self.preview(True)

    def import_theme(self):
        p = self.choose(Gtk.FileChooserAction.SELECT_FOLDER, "Import theme directory")
        if p:
            save(p.name, resolve(p.name, package=p))
            self.refresh(p.name)

    def export(self):
        p = self.choose(Gtk.FileChooserAction.SAVE, "New package directory")
        if p:
            package(self.document(), p)
            self.message("Exported " + str(p))

    def duplicate(self):
        dlg = Gtk.Dialog(title="Create preset", transient_for=self.win, modal=True)
        dlg.add_buttons("Cancel", Gtk.ResponseType.CANCEL, "Create", Gtk.ResponseType.OK)
        e = Gtk.Entry(placeholder_text="my-theme", margin=16)
        dlg.get_content_area().add(e)
        dlg.show_all()
        ok = dlg.run() == Gtk.ResponseType.OK
        k = e.get_text()
        dlg.destroy()
        if ok:
            d = self.document()
            d.update(name=k.replace("-", " ").title(), screenshot="")
            save(k, d)
            self.refresh(k)

    def job(self, fn, msg):
        self.busy = True
        self.win.set_sensitive(False)
        self.message("Switching…")

        def done(text):
            self.busy = False
            self.win.set_sensitive(True)
            self.message(text)

        def work():
            try:
                fn()
            except Exception as e:
                GLib.idle_add(done, str(e))
            else:
                GLib.idle_add(done, msg)

        threading.Thread(target=work).start()

    def apply(self, preview):
        d = self.document()
        key = self.key

        def action():
            path = rt.apply(key, d)
            if preview:
                import time

                GLib.idle_add(self.message, "Previewing for 10 seconds…")
                time.sleep(10)
                rt.undo(expected=path)

        self.job(action, "Preview finished" if preview else "Applied " + d["name"])


def show(key=None, d=None):
    css = Gtk.CssProvider()
    css.load_from_data(b"""
 * {font-family:"Inter",sans-serif;}
 window,viewport,notebook,stack,header,tabs,list {background:#111216;color:#eeedf5;}
 #rail,#rail viewport,#rail list {background:#0b0c10;}
 #rail {padding:28px 14px;border-right:1px solid #292932;}
 #brand {font-size:24px;font-weight:800;letter-spacing:-1px;color:#d6c8ff;margin-left:10px;}
 #heading {font-size:36px;font-weight:800;letter-spacing:-1.5px;}
 #eyebrow {font-size:10px;font-weight:800;letter-spacing:1.8px;color:#a19aaa;margin-top:12px;}
 #rail #eyebrow {margin-left:10px;}
 #small {font-size:12px;color:#a5a5b7;}
 #caption {font-size:15px;color:#c0becc;}
 button,entry {background:#22232b;border:1px solid #33343c;box-shadow:none;color:#edecf8;text-shadow:none;border-radius:10px;padding:7px 13px;}
 button.color {padding:0;border:0;} colorswatch {border-radius:9px;min-height:48px;}
 row {padding:3px;border-radius:11px;margin:2px 0;color:#bebdcb;font-weight:600;}
 row:hover,button:hover {background:#31303c;color:white;}
 row:selected {background:#302941;color:#e5d7ff;box-shadow:inset 3px 0 #c6abff;}
 #primary {background:#cebbff;color:#201736;font-weight:bold;padding:9px 24px;}
 #primary:hover {background:#e1d6ff;}
 #inspector,notebook,notebook viewport,stack,header,tabs {background:#191a20;border:0;border-radius:14px;}
 #inspector {padding:12px;}
 tab {color:#9695a9;padding:6px 10px;} tab:checked {color:#ddccff;box-shadow:inset 0 -2px #c6aeff;}
 scale trough,scale highlight {border:0;min-height:4px;border-radius:4px;background:#363642;}
 scale highlight {background:#bba2f5;}
 scale slider {background:#e2d7ff;border:0;box-shadow:none;min-width:13px;min-height:13px;margin:-5px;}
 scale value {color:#ccb7fd;font-family:monospace;}
 """)
    Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), css, 800)
    _gallery = Gallery(key, d)
    Gtk.main()
