#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""big-wm-clipboard --capture (X11): formatted text enters the history, and a
copy with the password manager hint never does.

Run with DISPLAY on a private X server (Xvfb):
    test_capture.py /path/to/big-wm-clipboard
"""
import os
import sqlite3
import subprocess
import sys
import tempfile

import gi
os.environ["GDK_BACKEND"] = "x11"  # never the Wayland session of whoever runs the test
gi.require_version("Gdk", "3.0")
gi.require_version("GdkX11", "3.0")
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, GdkX11, Gtk  # noqa: E402

HINT = "x-kde-passwordManagerHint"
deadline_s = 10

with tempfile.TemporaryDirectory(prefix="bwm-capture-") as tmp:
    os.mkdir(tmp + "/rt", mode=0o700)
    env = {"PATH": "/usr/bin:/bin", "DISPLAY": os.environ["DISPLAY"], "HOME": tmp, "LC_ALL": "C.UTF-8",
           "XDG_CONFIG_HOME": tmp + "/config", "XDG_DATA_HOME": tmp + "/data", "XDG_RUNTIME_DIR": tmp + "/rt",
           "XDG_SESSION_TYPE": "x11", "GDK_BACKEND": "x11", "NO_AT_BRIDGE": "1"}

    def capture(formats):
        """Own the clipboard with the formats while --capture reads it."""
        owner = Gtk.Invisible()
        asked = set()

        def serve(_widget, selection, _info, _time):
            target = selection.get_target()
            asked.add(target.name())
            selection.set(target, 8, formats[target.name()])

        owner.connect("selection-get", serve)
        owner.show()
        for name in formats:
            Gtk.selection_add_target(owner, Gdk.SELECTION_CLIPBOARD, Gdk.Atom.intern(name, False), 0)
        owner.get_window().set_events(Gdk.EventMask.PROPERTY_CHANGE_MASK)
        now = GdkX11.x11_get_server_time(owner.get_window())
        assert Gtk.selection_owner_set(owner, Gdk.SELECTION_CLIPBOARD, now), "clipboard not owned"
        reader = subprocess.Popen([sys.executable, "-I", sys.argv[1], "--capture"], env=env)
        for _ in range(deadline_s * 100):
            while Gtk.events_pending():
                Gtk.main_iteration()
            try:
                assert reader.wait(0.01) == 0, f"--capture failed: {reader.returncode}"
                break
            except subprocess.TimeoutExpired:
                continue
        else:
            reader.kill()
            sys.exit("FAIL: --capture did not finish")
        owner.destroy()
        return asked

    def texts():
        with sqlite3.connect(tmp + "/data/big-wm/clipboard.db") as db:
            return [row[0] for row in db.execute("SELECT text FROM items ORDER BY id")]

    capture({"UTF8_STRING": b"plain", "text/html": b"<b>plain</b>"})
    assert texts() == ["plain"], f"formatted text not recorded: {texts()}"
    with sqlite3.connect(tmp + "/data/big-wm/clipboard.db") as db:
        formats = db.execute("SELECT mime, data FROM formats WHERE mime = 'text/html'").fetchall()
    assert formats == [("text/html", b"<b>plain</b>")], f"the formatting was lost: {formats}"
    asked = capture({"UTF8_STRING": b"secret", "text/html": b"<b>secret</b>", HINT: b"secret"})
    assert texts() == ["plain"], f"a password entered the history: {texts()}"
    assert not asked, f"a password was read: {asked}"
