"""Data-only theme documents. Never evaluate strings as configuration or commands."""

import copy
import json
import os
import re
import shutil
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HOME = Path.home()
DATA = Path(os.getenv("HYTHEME_HOME", HOME / ".local/share/hytheme")).resolve()
BUILT = ROOT / "themes"
USER = DATA / "themes"
LIMIT = 24 * 1024 * 1024
MODULES = "apps workspaces title clock island sound light battery settings monitor media alerts".split()
CHOICES = dict(
    edge=["top", "bottom", "left", "right"],
    layout=["dwindle", "master"],
    motion=["slide", "slidevert", "fade", "slidefade"],
    dock=["off", "bottom", "left", "right"],
    desktop=["clock", "stats", "media", "none"],
    indicator=["dots", "numbers", "lines"],
    panel=["left", "center", "right"],
    launcher=["grid", "list"],
    lock=["left", "center", "right"],
    hover=["fill", "outline"],
    transition=["slide", "fade"],
    osd=["top", "bottom"],
    notification=["top-right", "top-left", "bottom-right", "bottom-left"],
    pattern=[
        "void",
        "glass",
        "nordic",
        "cyberpunk",
        "zen",
        "retro",
        "monochrome",
        "productivity",
    ],
)
RANGES = {
    "active": (0.5, 1),
    "inactive": (0.4, 1),
    "rounding": (0, 44),
    "border": (0, 10),
    "gap": (0, 32),
    "outer": (0, 60),
    "blur": (0, 16),
    "shadow": (0, 48),
    "speed": (0, 12),
    "alpha": (0.35, 1),
    "angle": (0, 360),
    "height": (26, 68),
    "radius": (0, 36),
    "margin": (0, 35),
}
PARTS = {
    "quick": ["volume", "brightness", "media", "appearance", "next", "apps"],
    "pins": ["apps", "terminal", "files", "media", "settings", "appearance"],
}
DEFAULT = dict(
    quick=PARTS["quick"][:4],
    pins=PARTS["pins"][:5],
    workspace_count=5,
    name="Untitled",
    author="Hyprcus",
    description="",
    version=1,
    wallpaper="",
    screenshot="",
    active=1.0,
    inactive=0.96,
    rounding=12,
    border=2,
    gap=5,
    outer=10,
    blur=4,
    shadow=14,
    speed=3,
    alpha=0.96,
    angle=45,
    height=38,
    radius=12,
    margin=6,
    curve=[0.22, 1, 0.34, 1],
    palette=["#141416", "#28282a", "#efefef", "#ddccbb", "#aaaaee"],
    font="Sans",
    icons="Adwaita",
    cursor="Adwaita",
    modules=[["apps", "workspaces"], ["island"], ["clock", "settings"]],
    components={},
    **{k: v[0] for k, v in CHOICES.items()},
)
APPS = "waybar wofi rofi kitty ghostty swaync hyprlock fastfetch gtk qt foot".split()


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def ident(s):
    require(
        isinstance(s, str) and re.fullmatch("[a-z][a-z0-9-]{0,47}", s),
        "Invalid theme ID",
    )
    return s


def read(p):
    require(p.is_file() and p.stat().st_size < 131072, "Missing or oversized " + str(p))
    d = json.loads(p.read_text())
    require(type(d) is dict, "Object required")
    return d


def write(p, d):
    p.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", dir=p.parent, delete=False) as f:
        json.dump(d, f, indent=2, allow_nan=False)
    os.replace(f.name, p)


def ids():
    return sorted(
        {p.parent.name for base in [BUILT, USER] for p in base.glob("*/theme.json")}
    )


def validate(d):
    require(
        d.keys() == DEFAULT.keys(),
        "Unknown or missing fields: " + str(d.keys() ^ DEFAULT.keys()),
    )
    require(type(d["version"]) is int and d["version"] == 1, "Unsupported schema")
    for k, (a, b) in RANGES.items():
        require(
            type(d[k])
            in ((float, int) if k in ["active", "inactive", "alpha", "speed"] else (int,))
            and a <= d[k] <= b,
            k,
        )
    require(
        type(d["workspace_count"]) is int and 1 <= d["workspace_count"] <= 10,
        "workspace_count",
    )
    for k, choices in PARTS.items():
        value = d[k]
        require(
            type(value) is list
            and value
            and all(x in choices for x in value)
            and len(set(value)) == len(value),
            k,
        )
    for k, v in CHOICES.items():
        require(d[k] in v, k)
    for k in ["name", "description", "author"]:
        require(type(d[k]) is str and len(d[k]) <= 200 and d[k].isprintable(), k)
    for k in ["font", "icons", "cursor"]:
        require(isinstance(d[k], str) and re.fullmatch(r"[A-Za-z0-9 _.-]{1,60}", d[k]), k)
    for k in ["wallpaper", "screenshot"]:
        if d[k]:
            p = Path(d[k])
            require(p.is_absolute() and p.is_file() and p.stat().st_size <= LIMIT, k)
            from PIL import Image

            with Image.open(p) as im:
                require(
                    im.format in ["PNG", "JPEG", "WEBP"]
                    and im.width * im.height <= 32000000,
                    k,
                )
                im.verify()
        else:
            require(d[k] == "", k)
    c = d["curve"]
    require(
        type(c) is list
        and len(c) == 4
        and all(
            type(n) in (int, float)
            and (0 if i % 2 == 0 else -2) <= n <= (1 if i % 2 == 0 else 2)
            for i, n in enumerate(c)
        ),
        "curve",
    )

    def colors(p):
        require(
            type(p) is list
            and len(p) == 5
            and all(type(x) is str and re.fullmatch("#[a-fA-F0-9]{6}", x) for x in p),
            "palette",
        )

    colors(d["palette"])
    m = d["modules"]
    require(
        type(m) is list and len(m) == 3 and all(type(g) is list for g in m),
        "Three module groups required",
    )
    flat = sum(m, [])
    require(
        flat and all(x in MODULES for x in flat) and len(set(flat)) == len(flat),
        "Invalid or repeated module",
    )
    require(type(d["components"]) is dict, "components")
    for k, v in d["components"].items():
        require(
            k in APPS and type(v) is dict and set(v) <= {"palette", "enabled"},
            "component",
        )
        if "palette" in v:
            colors(v["palette"])
        require(type(v.get("enabled", True)) is bool, "enabled")
    return d


def resolve(key, seen=(), package=None):
    ident(key)
    require(key not in seen and len(seen) < 12, "Inheritance cycle or too deep")
    base = package or ((BUILT / key) if (BUILT / key).is_dir() else USER / key)
    p = base / "theme.json"
    require(not p.is_symlink(), "Symlink not allowed")
    data = read(p)
    parent = data.pop("extends", None)
    d = resolve(parent, seen + (key,)) if parent else copy.deepcopy(DEFAULT)
    for k in ["wallpaper", "screenshot"]:
        if data.get(k):
            name = data[k]
            require(
                type(name) is str
                and re.fullmatch("[A-Za-z0-9_-]+[.](png|jpg|jpeg|webp)", name)
                and not (base / name).is_symlink(),
                "Invalid asset path",
            )
            data[k] = str((base / name).absolute())
    d.update(data)
    return validate(d)


def package(d, dest):
    validate(d)
    require(not dest.exists(), "Destination exists")
    dest.parent.mkdir(parents=True, exist_ok=True)
    out = d.copy()
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        for k in ["wallpaper", "screenshot"]:
            if d[k]:
                src = Path(d[k])
                out[k] = k + src.suffix.lower()
                shutil.copyfile(src, Path(tmp) / out[k])
        write(Path(tmp) / "theme.json", out)
        resolve("test", package=Path(tmp))
        os.rename(tmp, dest)


def save(key, d):
    ident(key)
    require(key not in ids(), "Choose a new ID")
    package(d, USER / key)
