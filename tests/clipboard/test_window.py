#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""The Clipboard window (Super+V): menu, star, pin, sorting, filter, search,
edit with undo, keys, private mode, live reload, copying an image, items
deleted elsewhere while the window is open and Preferences.

Run with DISPLAY on a private X server (Xvfb):
    test_window.py /path/to/big-wm-clipboard
The window is driven from inside GTK (no xdotool): the button handler gets
synthetic events, the menu items are activated as a click would and dialogs
run through a stand-in for Gtk.Dialog.run.
"""
import importlib.machinery
import importlib.util
import os
import shutil
import sqlite3
import struct
import subprocess
import sys
import tempfile
import time
import zlib

sys.dont_write_bytecode = True    # nothing in session/bin/__pycache__

tmp = tempfile.mkdtemp(prefix="bwm-clip-")
os.environ.update(HOME=tmp, XDG_CONFIG_HOME=tmp + "/config", XDG_DATA_HOME=tmp + "/data",
                  XDG_RUNTIME_DIR=tmp + "/rt", XDG_SESSION_TYPE="x11", LC_ALL="C.UTF-8",
                  LANGUAGE="C", GDK_BACKEND="x11", NO_AT_BRIDGE="1", GIO_USE_VFS="local",
                  PATH="/usr/bin:/bin")
os.environ.pop("WAYLAND_DISPLAY", None)
os.makedirs(tmp + "/rt", mode=0o700)
loader = importlib.machinery.SourceFileLoader("big_wm_clipboard", sys.argv[1])
spec = importlib.util.spec_from_loader(loader.name, loader)
cb = importlib.util.module_from_spec(spec)
loader.exec_module(cb)

import gi  # noqa: E402
gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gdk, Gio, Gtk  # noqa: E402


def png(width, height):
    """A valid RGB PNG built by hand (PNG specification: IHDR, IDAT, IEND)."""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    rows = b"".join(b"\0" + b"\x00\x80\xff" * width for _ in range(height))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


conf = cb.load_conf()
# Session-only at first: Preferences later turns on the database on disk,
# whose folder the window must start following then.
cb.save_preferences(conf, {"persist": "false"})
for i, text in enumerate(("alpha", "beta", "gamma")):
    cb.store(conf, text, now=1000 + i)
cb.set_favorite(conf, "alpha", True)
IMAGE = png(6, 4)
cb.store_item(conf, None, {"image/png": IMAGE}, now=900)
DB = cb.db_path(conf)
failures = []
menus = []
dialog_actions = []
Gtk.Menu.popup_at_pointer = lambda menu, _event: menus.append(menu)


def fake_run(dialog):
    """Gtk.Dialog.run: the next action of the test, with the dialog."""
    return dialog_actions.pop(0)(dialog)


Gtk.Dialog.run = fake_run


def check(cond, msg):
    if not cond:
        failures.append(msg)
        print("FAIL:", msg, flush=True)


def column(sql, *args):
    return [row[0] for row in sqlite3.connect(DB).execute(sql, args)]


def field(text, name):
    rows = column(f"SELECT {name} FROM items WHERE text = ?", text)
    return rows[0] if rows else None


def pump(seconds=0.0):
    end = time.monotonic() + seconds
    while True:
        while Gtk.events_pending():
            Gtk.main_iteration_do(False)
        if time.monotonic() >= end:
            return
        time.sleep(0.02)


def shown(win):
    return [win.by_id[row[0]].text or "<image>" for row in win.store]


def click(win, text, button, col="content"):
    pump()                      # the rows are laid out before the "click"
    for row in win.store:
        if (win.by_id[row[0]].text or "<image>") == text:
            rect = win.tree.get_cell_area(row.path, win.sort_columns[col])
            break
    else:
        raise AssertionError(f"{text} not listed")
    ev = Gdk.EventButton()
    ev.type = Gdk.EventType.BUTTON_PRESS
    ev.button = button
    ev.x, ev.y = rect.x + 4, rect.y + rect.height / 2
    return win.on_button(win.tree, ev)


def key(win, name, state=0):
    ev = Gdk.EventKey()
    ev.type = Gdk.EventType.KEY_PRESS
    ev.keyval = Gdk.keyval_from_name(name)
    ev.state = state
    return win.on_key(win, ev)


def search(win, text):
    """Types in the search; GtkSearchEntry reports it only 150 ms later."""
    win.search.set_text(text)
    win.search.emit("search-changed")
    pump()


def menu_labels(menu):
    return [i.get_label() for i in menu.get_children() if not isinstance(i, Gtk.SeparatorMenuItem)]


def activate(menu, label):
    for item in menu.get_children():
        if not isinstance(item, Gtk.SeparatorMenuItem) and item.get_label() == label:
            item.activate()
            pump()
            return
    raise AssertionError(f"{label} not in the menu")


def find(widget, kind):
    if isinstance(widget, kind):
        return widget
    if isinstance(widget, Gtk.Container):
        for child in widget.get_children():
            found = find(child, kind)
            if found is not None:
                return found
    return None


def button(dialog, label):
    stack = [dialog]
    while stack:
        widget = stack.pop()
        if isinstance(widget, Gtk.Button) and widget.get_label() == label:
            return widget
        if isinstance(widget, Gtk.Container):
            stack.extend(widget.get_children())
    raise AssertionError(f"{label} not in the dialog")


def shown_error(dialog):
    """The text of the dialog's visible error line, or None."""
    stack = [dialog]
    while stack:
        widget = stack.pop()
        if isinstance(widget, Gtk.Label) and widget.get_visible() and widget.get_text().startswith("Not "):
            return widget.get_text()
        if isinstance(widget, Gtk.Container):
            stack.extend(widget.get_children())
    return None


def edit_to(text, response, steps=()):
    def action(dialog):
        find(dialog, Gtk.TextView).get_buffer().set_text(text)
        for step in steps:
            button(dialog, step).clicked()
        return response
    return action


def scenario():
    win = next(w for w in Gtk.Window.list_toplevels() if w.get_title() == "Clipboard")
    pump()
    check(shown(win) == ["gamma", "beta", "alpha", "<image>"], "history in copy order, favorites included")
    check([p.get_width() for p in win.pixbufs.values()] == [6], "the image shows its thumbnail")

    click(win, "beta", 3)
    labels = menu_labels(menus[-1])
    check(labels[0] == "Copy" and labels[-1] == "Delete" and
          {"Edit...", "View...", "Add to favorites", "Pin to the top", "Label..."} <= set(labels),
          f"menu of an ordinary item: {labels}")
    activate(menus[-1], "Add to favorites")
    check(field("beta", "favorite") == 1, "Add to favorites marks the item")
    click(win, "beta", 3)
    activate(menus[-1], "Remove from favorites")
    check(field("beta", "favorite") == 0, "Remove from favorites unmarks the item")
    click(win, "<image>", 3)
    labels = menu_labels(menus[-1])
    check("Save image as..." in labels and "Edit..." not in labels, f"menu of an image: {labels}")

    click(win, "gamma", 1, col="favorite")
    check(field("gamma", "favorite") == 1, "a click on the star marks the favorite")

    # Pinned items stay on top whatever the order.
    click(win, "beta", 3)
    activate(menus[-1], "Pin to the top")
    check(field("beta", "pinned") == 1 and shown(win)[0] == "beta", "Pin to the top puts the item first")
    cb.store(conf, "Ábaco", now=1500)
    cb.store(conf, "zebra", now=1600)
    win.reload()
    win.sort_columns["content"].clicked()
    check(shown(win)[:6] == ["beta", "Ábaco", "alpha", "gamma", "<image>", "zebra"],
          f"Content sorts by text, accents ignored, pinned first: {shown(win)}")
    win.sort_columns["content"].clicked()
    check(shown(win)[:3] == ["beta", "zebra", "<image>"], f"a second click reverses the order: {shown(win)}")
    saved = cb.load_conf()
    check((saved["sort"], saved["order"]) == ("content", "desc"), "the order is kept in the preferences")
    win.sort_columns["used"].clicked()
    check(shown(win)[:3] == ["beta", "zebra", "Ábaco"], f"Copied on sorts by time: {shown(win)}")
    win.sort_columns["favorite"].clicked()
    check(shown(win)[:3] == ["beta", "gamma", "alpha"], f"★ puts favorites first: {shown(win)}")
    win.sort_columns["used"].clicked()

    # Search without accents, filter by kind.
    cb.store(conf, "Ação https", now=1700)
    cb.store(conf, "https://example.com/x", now=1800)
    win.reload()
    search(win, "acao")
    check(shown(win) == ["Ação https"], f"search ignores accents: {shown(win)}")
    search(win, "")
    win.filter_combo.set_active_id("link")
    pump()
    check(shown(win) == ["https://example.com/x"], f"the Links filter: {shown(win)}")
    win.filter_combo.set_active_id("image")
    check(shown(win) == ["<image>"], f"the Images filter: {shown(win)}")
    win.filter_combo.set_active_id("pinned")
    check(shown(win) == ["beta"], f"the Pinned filter: {shown(win)}")
    win.filter_combo.set_active_id("all")

    # Edit: Undo and Redo, then Save replaces the item (keeping the pin);
    # Undo back to the original leaves nothing to save; Save as new keeps
    # the original.
    win.select_id(column("SELECT id FROM items WHERE text = 'beta'")[0])
    dialog_actions.append(edit_to("beta editado", Gtk.ResponseType.OK, ["Undo", "Redo"]))
    key(win, "e", Gdk.ModifierType.CONTROL_MASK)
    check(field("beta", "id") is None and field("beta editado", "pinned") == 1,
          "Save replaces the text and keeps the pin")
    win.select_id(column("SELECT id FROM items WHERE text = 'gamma'")[0])
    dialog_actions.append(edit_to("gamma 2", 1, ["Undo"]))
    key(win, "e", Gdk.ModifierType.CONTROL_MASK)
    check(field("gamma 2", "id") is None and field("gamma", "favorite") == 1,
          "Undo brings the original back: nothing is saved")
    dialog_actions.append(edit_to("gamma 2", 1))
    key(win, "e", Gdk.ModifierType.CONTROL_MASK)
    check(field("gamma 2", "id") is not None and field("gamma", "favorite") == 1,
          "Save as new keeps the original")

    # Delete acts on the list, never on the text typed in the search.
    win.search.grab_focus()
    search(win, "zeb")
    check(not key(win, "Delete") and field("zebra", "id") is not None, "Delete in the search edits the search")
    search(win, "")

    key(win, "P", Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.SHIFT_MASK)
    check(cb.private_on() and win.private_button.get_active(), "Ctrl+Shift+P turns the private mode on")
    key(win, "P", Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.SHIFT_MASK)
    check(not cb.private_on(), "Ctrl+Shift+P turns it off")

    # A change made by someone else (wmcliphist) shows up by itself.
    cb.store(conf, "delta", now=2000)
    for _ in range(100):
        pump(0.02)
        if "delta" in shown(win):
            break
    check("delta" in shown(win), "the window follows the database (inotify)")
    # Its own reads (SQLite's -wal and -shm) must not wake it again.
    pump(0.5)
    reloads = []
    real_reload = win.reload
    win.reload = lambda: reloads.append(1) or real_reload()
    pump(1.5)
    win.reload = real_reload
    check(len(reloads) == 0, f"an idle window does not reload ({len(reloads)} reloads in 1.5 s)")

    # The menu acts on the item it was opened on, even when the list reloads
    # under it (wmcliphist adds a copy and the selection moves).
    click(win, "alpha", 3)
    cb.store(conf, "epsilon", now=3000)
    win.reload()
    win.tree.get_selection().select_path(Gtk.TreePath.new_from_indices([1]))
    pump()
    activate(menus[-1], "Delete")
    check(field("alpha", "id") is None and field("epsilon", "favorite") == 0,
          "the menu deletes the item it was opened on, not the one selected after a reload")

    # View, QR code and Save image as act on the item of the menu.
    seen = []

    def look(dialog):
        seen.append((dialog.get_title(), find(dialog, Gtk.Image) is not None))
        return Gtk.ResponseType.CLOSE

    dialog_actions.append(look)
    click(win, "<image>", 3)
    activate(menus[-1], "View...")
    click(win, "gamma", 3)
    # qrencode is optional: without it the menu does not offer the QR code.
    if shutil.which("qrencode"):
        dialog_actions.append(look)
        activate(menus[-1], "QR code...")
        check(seen == [("View item", True), ("QR code", True)], f"View and QR code show a picture: {seen}")
    else:
        labels = menu_labels(menus[-1])
        check(seen == [("View item", True)] and "QR code..." not in labels,
              f"View shows a picture and no QR code without qrencode: {seen} {labels}")
    saved = Gio.File.new_for_path(tmp + "/saved.png")
    Gtk.FileChooserNative.run = lambda _chooser: Gtk.ResponseType.ACCEPT
    Gtk.FileChooserNative.get_file = lambda _chooser: saved
    click(win, "<image>", 3)
    activate(menus[-1], "Save image as...")
    check(saved.load_bytes()[0].get_data() == IMAGE, "Save image as writes the copied image")

    # An image goes back to the clipboard, served by the hidden window.
    click(win, "<image>", 3)
    activate(menus[-1], "Copy")
    clipboard = Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD)
    ok, atoms = clipboard.wait_for_targets()
    names = [a.name() for a in atoms] if ok else []
    data = clipboard.wait_for_contents(Gdk.Atom.intern("image/png", False))
    check("image/png" in names and data is not None and bytes(data.get_data()) == IMAGE
          and not win.get_visible(), f"Copy of an image: served by the hidden window ({names})")
    win.serving = None

    # Formatted text goes back with its HTML, and text/plain stays UTF-8.
    cb.store_item(conf, "Olá mundo", {"text/html": "<b>Olá</b> mundo".encode()}, now=4000)
    win.reload()
    click(win, "Olá mundo", 3)
    activate(menus[-1], "Copy")
    html = clipboard.wait_for_contents(Gdk.Atom.intern("text/html", False))
    plain = clipboard.wait_for_contents(Gdk.Atom.intern("text/plain", False))
    check(html is not None and bytes(html.get_data()) == "<b>Olá</b> mundo".encode()
          and plain is not None and bytes(plain.get_data()) == "Olá mundo".encode(),
          f"Copy of formatted text: HTML and UTF-8 text/plain ({plain and bytes(plain.get_data())})")
    win.serving = None

    # Deleted elsewhere with the menu open: Copy says so instead of putting
    # the text alone on the clipboard.
    click(win, "Olá mundo", 3)
    cb.delete_item(conf, next(it for it in win.data if it.text == "Olá mundo"))
    activate(menus[-1], "Copy")
    check(win.status.get_text().startswith("Not copied") and win.serving is None,
          f"Copy of an item deleted elsewhere: {win.status.get_text()!r}")

    # Deleted elsewhere with the editor open: the draft stays, with the
    # error, and nothing is written.
    cb.store(conf, "theta", now=5000)
    win.reload()
    theta = next(it for it in win.data if it.text == "theta")
    win.select_id(theta.id)
    errors = []

    def delete_then_save(dialog):
        cb.delete_item(conf, theta)
        find(dialog, Gtk.TextView).get_buffer().set_text("theta 2")
        return Gtk.ResponseType.OK

    def note_error(dialog):
        errors.append((shown_error(dialog), find(dialog, Gtk.TextView).get_buffer().props.text))
        return Gtk.ResponseType.CANCEL

    dialog_actions.extend((delete_then_save, note_error))
    key(win, "e", Gdk.ModifierType.CONTROL_MASK)
    check(len(errors) == 1 and errors[0][0] is not None and errors[0][1] == "theta 2"
          and field("theta 2", "id") is None and field("theta", "id") is None,
          f"Save of an item deleted elsewhere keeps the draft open: {errors}")

    # Preferences saved without touching the private mode keeps what another
    # process switched meanwhile.
    def private_elsewhere(dialog):
        cb.set_private(True)
        return Gtk.ResponseType.OK

    dialog_actions.append(private_elsewhere)
    win.preferences()
    check(cb.private_on() and win.private_button.get_active(),
          "Preferences did not switch off the private mode turned on elsewhere")
    cb.set_private(False)

    # Keeping the history on disk: the window follows the new database.
    def keep_on_disk(dialog):
        button(dialog, "Keep the history after restarting the computer").set_active(True)
        return Gtk.ResponseType.OK

    pump(0.5)                   # no reload pending from the private mode
    dialog_actions.append(keep_on_disk)
    win.preferences()
    pump(0.5)                   # nor from the session database going away
    on_disk = cb.load_conf()
    check(cb.flag(on_disk, "persist") and cb.db_path(on_disk) != DB, "Preferences moved the history to disk")
    cb.store(on_disk, "iota", now=6000)
    for _ in range(100):
        pump(0.02)
        if "iota" in shown(win):
            break
    check("iota" in shown(win), "the window follows the database on disk after Preferences")

    # Paste: Shift+Insert reads PRIMARY in xterm and in the VS Code terminal.
    copied = []
    cb.copy_to_clipboard = lambda data, mime=None, selection="clipboard": copied.append((selection, data)) or True
    win.copy_item(next(it for it in win.data if it.text == "iota"), paste=True)
    check(copied == [("clipboard", "iota"), ("primary", "iota")], "Paste sets CLIPBOARD and PRIMARY")
    win.destroy()


Gtk.main = scenario
Gtk.main_quit = lambda *_: None
cb.gui(conf)

# Super+V twice in a hurry: the second start signals a window still being
# built. A runtime directory of their own: this process holds the lock of tmp.
os.makedirs(tmp + "/rt2", mode=0o700)
env = dict(os.environ, XDG_RUNTIME_DIR=tmp + "/rt2")
for delay in (0.05, 0.1, 0.15, 0.2):
    first = subprocess.Popen([sys.executable, "-I", sys.argv[1]], env=env, stderr=subprocess.DEVNULL)
    time.sleep(delay)
    second = subprocess.Popen([sys.executable, "-I", sys.argv[1]], env=env, stderr=subprocess.DEVNULL)
    time.sleep(1.5)
    alive = [p.poll() is None for p in (first, second)]
    check(sum(alive) == 1, f"two starts {delay} s apart leave one window: {alive}")
    for p in (first, second):
        p.terminate()
        p.wait()
shutil.rmtree(tmp)
print("ok" if not failures else f"{len(failures)} failure(s)")
sys.exit(1 if failures else 0)
