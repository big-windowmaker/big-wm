#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Settings > Lock screen: lock.conf round trip and labelled controls.

    test_lock_settings.py /path/to/big-wm-lock-settings
With DISPLAY on a private X server (Xvfb) it also builds the window and
checks that every row label names its control for a screen reader.
"""
import importlib.machinery
import importlib.util
import os
import sys
import tempfile

sys.dont_write_bytecode = True    # nothing in session/bin/__pycache__

tmp = tempfile.mkdtemp(prefix="bwm-lock-settings-")
os.environ.update(HOME=tmp, XDG_CONFIG_HOME=tmp + "/config", XDG_RUNTIME_DIR=tmp,
                  LC_ALL="C.UTF-8", LANGUAGE="C", GDK_BACKEND="x11", NO_AT_BRIDGE="1",
                  GIO_USE_VFS="local", PATH="/usr/bin:/bin")
loader = importlib.machinery.SourceFileLoader("big_wm_lock_settings", sys.argv[1])
ls = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
loader.exec_module(ls)
failures = []


def check(cond, msg):
    if not cond:
        failures.append(msg)
        print("FAIL:", msg, flush=True)


def conf_text():
    with open(ls.CONF, encoding="utf-8", errors="surrogateescape") as f:
        return f.read()


# The lock screen reads integers with atoi(3) and clamps them.
for value, low, high, want in [("4.5", 1, 10, 4), ("abc", 1, 10, 1), (" 7", 0, 90, 7), ("-5", 0, 90, 0),
                               ("12345678901", 1, 10, 10), ("", 0, 90, 0)]:
    got = ls.conf_int(value, low, high)
    check(got == want, f"conf_int({value!r}, {low}, {high}) = {got}, expected {want}")
# One boolean rule for the three readers: false, 0 and no (any case) turn off.
for value, want in [("false", False), ("0", False), ("No", False), ("FALSE", False),
                    ("true", True), ("1", True), ("yes", True), ("other", True)]:
    check(ls.is_on(value) is want, f"is_on({value!r}) is not {want}")

os.makedirs(ls.CONF_DIR)
with open(ls.CONF, "w", encoding="utf-8") as f:
    f.write("[Lock]\nBlur=4.5\nOnScreenGamepad=false\nKeyboardTheme=light\n")
conf = ls.load()
check(conf["KeyboardTheme"] == "light", f"KeyboardTheme=light read as {conf['KeyboardTheme']!r}")
conf["KeyboardTheme"] = "auto"
ls.save(conf)
text = conf_text()
check("KeyboardTheme" not in text, "Automatic theme wrote a KeyboardTheme key")
check("OnScreenGamepad=false\n" in text, "a key this screen does not show was dropped")
check(ls.load()["KeyboardTheme"] == "auto", "no KeyboardTheme key does not read as Automatic")

# A path with a byte that is not UTF-8 opens and stays as it is.
with open(ls.CONF, "wb") as f:
    f.write(b"[Lock]\nImage=/x/caf\xe9.png\n")
ls.save(ls.load())
with open(ls.CONF, "rb") as f:
    check(b"Image=/x/caf\xe9.png\n" in f.read(), "a path that is not UTF-8 was changed")

if os.environ.get("DISPLAY"):
    import gi
    gi.require_version("Gtk", "3.0")
    from gi.repository import Gtk

    with open(ls.CONF, "w", encoding="utf-8") as f:
        f.write("[Lock]\nBlur=4.5\nDim=abc\nOnScreenGamepad=false\n")
    picture = os.fsencode(tmp) + b"/caf\xe9.png"
    with open(picture, "wb"), open(ls.CONF, "ab") as f:
        f.write(b"Background=image\nImage=" + picture + b"\n")
    win = ls.Settings()
    check((win.blur.get_value(), win.dim.get_value()) == (4, 0),
          f"Blur=4.5 Dim=abc shown as {win.blur.get_value()} {win.dim.get_value()}, expected 4 0")
    pending = [win]
    labels = []
    while pending:
        widget = pending.pop()
        if isinstance(widget, Gtk.Label) and widget.get_text().endswith(":"):
            labels.append(widget)
        if isinstance(widget, Gtk.Container):
            pending.extend(widget.get_children())
    check(len(labels) >= 8, f"expected the 8 row labels, found {len(labels)}")
    for label in labels:
        check(label.get_mnemonic_widget() is not None, f"label {label.get_text()!r} names no control")
    theme = win.combos["KeyboardTheme"]
    check(theme.get_active_id() == "auto", f"theme combo shows {theme.get_active_id()!r} without a key")
    win.checks["ShowDate"].set_active(False)
    check("KeyboardTheme" not in conf_text(), "a change elsewhere wrote KeyboardTheme")
    win.on_reset()
    check("KeyboardTheme" not in conf_text(), "Restore defaults wrote KeyboardTheme")
    check("OnScreenGamepad" not in conf_text(), "Restore defaults kept OnScreenGamepad=false")
    # A folder that cannot be written: the window says it, until a save works.
    os.unlink(ls.CONF)
    os.rmdir(ls.CONF_DIR)
    open(ls.CONF_DIR, "w", encoding="utf-8").close()
    win.checks["ShowDate"].set_active(False)
    check(win.unsaved.get_visible() and ls.CONF in win.unsaved.get_text(), "an unsaved change is not reported")
    os.unlink(ls.CONF_DIR)
    win.checks["ShowDate"].set_active(True)
    check(not win.unsaved.get_visible() and "ShowDate=true" in conf_text(), "the saved change still shows the error")

sys.exit(1 if failures else 0)
