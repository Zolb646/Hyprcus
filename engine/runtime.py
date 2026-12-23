import contextlib
import fcntl
import json
import os
import signal
import subprocess as sp
import sys
import time
import uuid
from pathlib import Path

from .model import DATA, ROOT, read, require, validate, write
from .render import render

CURRENT = DATA / "active"
GENERATIONS = DATA / "generations"
HISTORY = DATA / "history.json"


def cmd(*args):
    r = sp.run(args, capture_output=True, text=True, timeout=12)
    require(
        not r.returncode,
        (r.stderr + r.stdout).strip() or "Command failed: " + str(args[0]),
    )
    return r.stdout.strip()


def ctl(*a):
    return cmd("hyprctl", *a)


def current():
    return CURRENT.resolve() if CURRENT.exists() else None


def check():
    require(os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"), "Run inside Hyprland")
    require(json.loads(ctl("-j", "monitors")), "No active display")
    require(CURRENT.is_symlink() or not CURRENT.exists(), "Unmanaged active file")
    require(
        not CURRENT.is_symlink() or CURRENT.resolve().parent == GENERATIONS,
        "Unexpected symlink",
    )
    require(
        "0.53." in ctl("version").splitlines()[0],
        "Only Hyprland 0.53.x is enabled for live changes",
    )
    require(not ctl("configerrors"), "Fix existing Hyprland errors before applying")


def verify(path):
    text = cmd("Hyprland", "--verify-config", "-c", str(path / "hypr.conf"))
    require("config ok" in text, text)


def stage(key, d):
    validate(d)
    path = GENERATIONS / uuid.uuid4().hex
    path.mkdir(parents=True, mode=0o700)
    base = (
        Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
        / "hypr/hyprland.conf"
    )
    if base.is_file():
        with (path / "baseline.conf").open("xb") as backup:
            backup.write(base.read_bytes())
        (path / "baseline.conf").chmod(0o600)
    write(path / "theme.json", d)
    write(path / "meta.json", {"id": key})
    render(d, path)
    verify(path)
    return path


def load(path):
    ctl("reload")
    time.sleep(0.25)
    if path:
        result = ctl("keyword", "source", str(path / "hypr.conf"))
        require(result == "ok", result)
    errors = ctl("configerrors")
    require(not errors, errors)


def stop(path):
    if not path or not (path / "pid").exists():
        return
    pid = int((path / "pid").read_text())
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            argv = f.read().split(b"\0")
        if str(path).encode() in argv and b"engine.shell" in argv:
            os.kill(pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    except FileNotFoundError:
        pass


def start(path):
    if not path:
        return
    ready = path / "ready"
    ready.unlink(missing_ok=True)
    with open(path / "shell.log", "w") as log:
        proc = sp.Popen(
            [sys.executable, "-m", "engine.shell", str(path)],
            cwd=ROOT,
            stdout=log,
            stderr=log,
            stdin=sp.DEVNULL,
            start_new_session=True,
        )
    try:
        (path / "pid").write_text(str(proc.pid))
        for _ in range(90):
            if proc.poll() is not None:
                break
            if ready.exists() and "hytheme-" + path.name + "-bar" in ctl("layers"):
                return
            time.sleep(0.08)
        raise RuntimeError(
            "Shell failed to map. " + (path / "shell.log").read_text()[-650:]
        )
    except BaseException:
        if proc.poll() is None:
            proc.terminate()
        raise


@contextlib.contextmanager
def locked():
    DATA.mkdir(parents=True, exist_ok=True)
    with open(DATA / "lock", "a") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        yield


def point(path):
    if not path:
        CURRENT.unlink(missing_ok=True)
        return
    link = DATA / uuid.uuid4().hex
    link.unlink(missing_ok=True)
    link.symlink_to(path)
    os.replace(link, CURRENT)


def switch(target, history):
    old = current()
    if target:
        verify(target)
    try:
        load(target)
        start(target)
        point(target)
        write(HISTORY, {"stack": history})
    except BaseException:
        stop(target)
        point(old)
        load(old)
        raise
    stop(old)


def apply(key, d):
    with locked():
        check()
        dest = stage(key, d)
        old = current()
        stack = read(HISTORY)["stack"] if HISTORY.exists() else []
        switch(dest, stack + [old.name if old else None])
        return dest


def undo(reset=False, expected=None):
    with locked():
        if expected and current() != expected:
            return
        check()
        if reset and not current():
            return
        stack = read(HISTORY)["stack"] if HISTORY.exists() else []
        require(stack or reset, "No earlier generation")
        prev = None if reset else stack.pop()
        if prev:
            require(
                isinstance(prev, str)
                and len(prev) == 32
                and all(c in "0123456789abcdef" for c in prev),
                "Invalid history",
            )
        switch(GENERATIONS / prev if prev else None, [] if reset else stack)


def resume():
    with locked():
        check()
        path = current()
        require(path, "No saved theme")
        if "hytheme-" + path.name + "-bar" in ctl("layers"):
            load(path)
            return
        verify(path)
        load(path)
        try:
            start(path)
        except BaseException:
            load(None)
            raise
