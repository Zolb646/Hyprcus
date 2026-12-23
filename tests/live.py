"""Only use a disposable, isolated compositor. See docs/TESTING.md."""

import json
import os
from pathlib import Path
from unittest.mock import patch

from engine import runtime as rt
from engine.model import DATA, ids, resolve


def rounding():
    return json.loads(rt.ctl("-j", "getoption", "decoration:rounding"))["int"]


def check():
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    if not (
        runtime.is_relative_to("/tmp")
        and DATA.parent == runtime
        and os.environ.get("HYTHEME_TEST") == "isolated"
    ):
        raise RuntimeError("Refusing to change a regular desktop")
    rt.check()
    rt.undo(True)
    initial = rounding()
    bindings = rt.ctl("-j", "binds")
    for key in ids():
        d = resolve(key)
        path = rt.apply(key, d)
        assert rounding() == d["rounding"]
        assert rt.current() == path
        assert rt.ctl("-j", "binds") == bindings
        assert not rt.ctl("configerrors")
        print(key, "ok", flush=True)
    previous = rt.current()
    with patch.object(rt, "start", side_effect=RuntimeError("simulated failure")):
        try:
            rt.apply("glass", resolve("glass"))
        except RuntimeError as e:
            assert str(e) == "simulated failure"
        else:
            raise AssertionError("Expected failure")
    assert rt.current() == previous and rounding() == d["rounding"]
    assert previous.name + "-bar" in rt.ctl("layers")
    customized = dict(resolve("glass"), rounding=31, active=0.87)
    preview = rt.apply("glass", customized)
    assert rounding() == 31
    rt.undo(expected=previous)
    assert rt.current() == preview
    rt.undo(expected=preview)
    assert rt.current() == previous and rounding() == d["rounding"]
    rt.undo(True)
    assert (
        rt.current() is None and rounding() == initial and bindings == rt.ctl("-j", "binds")
    )
    print("Failure recovery, customization, preview guard, rollback and reset OK")
    from engine.gallery import Gallery, GLib

    gallery = Gallery("glass", None)
    for key in ids():
        gallery.select(key)
        assert gallery.document() == resolve(key)
    gallery.select("nordic")
    gallery.entries["workspace_count"].set_text("7")
    gallery.apply(False)
    while gallery.busy:
        GLib.MainContext.default().iteration(True)
    assert rt.current(), gallery.status.get_text()
    assert rt.read(rt.current() / "theme.json")["workspace_count"] == 7
    rt.undo()
    assert rt.current() is None
    print("Gallery selection, edit and apply OK")


if __name__ == "__main__":
    check()
