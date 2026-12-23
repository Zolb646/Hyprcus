import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

from engine import model as m
from engine import render as r
from engine import runtime as rt


class Themes(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        p = patch.object(m, "USER", self.root / "themes")
        p.start()
        self.addCleanup(p.stop)

    def test_builtin_layouts(self):
        self.assertEqual(len(m.ids()), 8)
        seen = set()
        for k in m.ids():
            d = m.resolve(k)
            seen.add(str(d["modules"]))
            self.assertFalse(
                any(x in r.hypr(d) for x in ["bind =", "monitor =", "exec =", "source ="])
            )
        self.assertEqual(len(seen), 8)

    def test_values(self):
        for key, value in [
            ("gap", True),
            ("active", float("nan")),
            ("speed", 13),
            ("font", "Sans\nexec = bad"),
            ("layout", "exec"),
            ("modules", [[], [], ["exec"]]),
            ("components", {"gtk": {"cmd": "bad"}}),
            ("palette", ["red"] * 5),
            ("unknown", 1),
        ]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                m.validate(dict(m.resolve("void"), **{key: value}))

    def test_inherit(self):
        m.write(m.USER / "mine/theme.json", dict(extends="glass", rounding=0))
        self.assertEqual(m.resolve("mine")["rounding"], 0)
        self.assertEqual(m.resolve("mine")["modules"], m.resolve("glass")["modules"])
        m.write(m.USER / "glass2/theme.json", dict(extends="glass2"))
        with self.assertRaises(ValueError):
            m.resolve("glass2")

    def test_package(self):
        asset = self.root / "photo.png"
        Image.new("RGB", (4, 4), "tomato").save(asset)
        d = dict(m.resolve("zen"), wallpaper=str(asset), palette=r.auto(asset))
        m.save("mine", d)
        asset.unlink()
        self.assertTrue(Path(m.resolve("mine")["wallpaper"]).is_file())
        with self.assertRaises(ValueError):
            m.save("mine", m.resolve("void"))

    def test_traversal(self):
        folder = m.USER / "bad"
        folder.mkdir(parents=True)
        img = self.root / "other.png"
        Image.new("RGB", (4, 4)).save(img)
        (folder / "link.png").symlink_to(img)
        for val in ["../../other.png", str(img), "link.png"]:
            m.write(folder / "theme.json", dict(wallpaper=val))
            with self.assertRaises(ValueError):
                m.resolve("bad")
        (folder / "theme.json").write_bytes(b" " * 131072)
        with self.assertRaises(ValueError):
            m.resolve("bad")

    def test_components(self):
        with patch.object(r, "installed", return_value=m.APPS):
            d = m.resolve("retro")
            d["components"] = {
                "foot": {"enabled": False},
                "gtk": {"palette": ["#abcdef"] * 5},
            }
            r.render(d, self.root)
            self.assertFalse((self.root / "foot.ini").exists())
            self.assertIn("#abcdef", (self.root / "gtk.css").read_text())
            for f in [
                "lock.conf",
                "style.qss",
                "kitty.conf",
                "ghostty.conf",
                "rofi.rasi",
                "wofi.css",
                "swaync.css",
                "fastfetch.json",
                "waybar.json",
            ]:
                self.assertTrue((self.root / f).exists())

    def test_cli(self):
        def call(*args):
            return subprocess.check_output(
                [m.ROOT / "hytheme", *args],
                cwd=self.root,
                env=dict(os.environ, HYTHEME_HOME=str(self.root / "data")),
                text=True,
            )

        call("edit", "void", "--set", "rounding=20", "--save-as", "test")
        call("export", "test", "copy")
        call("import", "copy")
        self.assertIn("copy", call("list"))
        self.assertEqual(m.read(self.root / "copy/theme.json")["rounding"], 20)
        self.assertIn("copy", call("discover", "."))

    def test_backup(self):
        source = self.root / "hypr/hyprland.conf"
        source.parent.mkdir()
        source.write_text("bind = SUPER, T, exec, true")
        with (
            patch.dict(os.environ, XDG_CONFIG_HOME=str(self.root)),
            patch.object(rt, "GENERATIONS", self.root / "gens"),
            patch.object(rt, "verify"),
        ):
            dest = rt.stage("void", m.resolve("void"))
            self.assertEqual((dest / "baseline.conf").read_bytes(), source.read_bytes())
            self.assertEqual((dest / "baseline.conf").stat().st_mode & 0o777, 0o600)
