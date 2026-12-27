# Rebuild qml/Symbols.ttf, the icons the shell draws, after adding one to a QML file:
#   uvx --with fonttools python assets/symbols.py MaterialSymbolsRounded.ttf
# The full font is 15 MB: https://github.com/google/material-design-icons (variablefont/)
import re
import sys
from pathlib import Path

from fontTools.subset import Options, Subsetter
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

root = Path(__file__).resolve().parent.parent
used = {
    int(code, 16)
    for file in (root / "qml").glob("*.qml")
    for code in re.findall(r"\\u([ef][0-9a-f]{3})", file.read_text(), re.I)
}
font = TTFont(sys.argv[1])
missing = used - set(font.getBestCmap())
if missing:
    sys.exit(f"Not in this font: {', '.join(map(hex, sorted(missing)))}")
font = instantiateVariableFont(font, {"FILL": 0, "GRAD": 0, "opsz": 24, "wght": 400})
options = Options(layout_features=[], name_IDs=[0, 1, 2, 3, 4, 5, 6], notdef_outline=True)
subsetter = Subsetter(options)
subsetter.populate(unicodes=used)
subsetter.subset(font)
# A name of its own, so an installed Material Symbols font is never mixed up with this one.
name = "Hyprcus Symbols"
for record in list(font["name"].names):
    text = {1: name, 3: name, 4: name, 6: name.replace(" ", "")}.get(record.nameID)
    if text:
        font["name"].setName(text, record.nameID, record.platformID, record.platEncID, record.langID)
font["name"].setName(
    "Changed for Hyprcus: a subset of Material Symbols Rounded. Apache License 2.0", 10, 3, 1, 0x409
)
font.save(root / "qml/Symbols.ttf")
print(f"{len(used)} icons, {(root / 'qml/Symbols.ttf').stat().st_size} bytes")
