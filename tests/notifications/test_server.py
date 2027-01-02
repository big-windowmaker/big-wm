#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Conformance and robustness of big-wm-notifications on a private bus.

Run inside dbus-run-session with DISPLAY on a private X server (Xvfb):
    test_server.py /path/to/big-wm-notifications /path/to/slow-fsync.so
HOME and the XDG directories point to a temporary directory.
"""
import os
import shutil
import signal
import stat
import struct
import subprocess
import sys
import tempfile
import time
import zlib

from gi.repository import Gio, GLib

BIN = sys.argv[1]
FDO = ("org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications")
CTL = ("org.bigwindowmaker.Notifications", "/org/bigwindowmaker/Notifications", "org.bigwindowmaker.Notifications")
GTK = ("org.gtk.Notifications", "/org/gtk/Notifications", "org.gtk.Notifications")
failures = []


def check(cond, msg):
    if not cond:
        failures.append(msg)
        print("FAIL:", msg, flush=True)


tmp = tempfile.mkdtemp(prefix="bwn-test-")
env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=tmp + "/config", XDG_STATE_HOME=tmp + "/state",
           XDG_DATA_HOME=tmp + "/data", XDG_CACHE_HOME=tmp + "/cache", LC_ALL="C.UTF-8",
           GDK_BACKEND="x11", NO_AT_BRIDGE="1", GIO_USE_VFS="local", GVFS_DISABLE_FUSE="1",
           LD_PRELOAD=sys.argv[2])
env.pop("XDG_SESSION_ID", None)
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
signals = []
bus.signal_subscribe(None, FDO[2], None, FDO[1], None, Gio.DBusSignalFlags.NONE,
                     lambda c, s, p, i, name, params: signals.append((name, params.unpack())))


def pump(seconds):
    end = time.monotonic() + seconds
    ctx = GLib.MainContext.default()
    while time.monotonic() < end:
        ctx.iteration(False)
        time.sleep(0.01)


def call(target, method, args=None, conn=bus):
    return conn.call_sync(target[0], target[1], target[2], method, args, None,
                          Gio.DBusCallFlags.NO_AUTO_START, 5000, None).unpack()


def notify(app="Test", rid=0, icon="", summary="s", body="b", actions=(), hints=None, timeout=-1, conn=bus):
    return call(FDO, "Notify", GLib.Variant("(susssasa{sv}i)",
                (app, rid, icon, summary, body, list(actions), hints or {}, timeout)), conn)[0]


def new_sender():
    """A connection of its own: another sender, with its own balloon rate."""
    return Gio.DBusConnection.new_for_address_sync(
        Gio.dbus_address_get_for_bus_sync(Gio.BusType.SESSION, None),
        Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION,
        None, None)


def png_of_zeros(path, side):
    """An RGBA PNG of side x side zeros: about 560 KB on disk at 12000, side * side * 4 bytes decoded."""
    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

    z = zlib.compressobj(9)
    row = bytes(1 + 4 * side)  # filter byte, pixels
    idat = b"".join(z.compress(row) for _ in range(side)) + z.flush()
    with open(path, "wb") as fh:
        fh.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", side, side, 8, 6, 0, 0, 0))
                 + chunk(b"IDAT", idat) + chunk(b"IEND", b""))


def reset_peak(pid):
    with open(f"/proc/{pid}/clear_refs", "w", encoding="ascii") as fh:
        fh.write("5")  # VmHWM starts again from the current resident size


def peak_mib(pid):
    with open(f"/proc/{pid}/status", encoding="utf-8") as fh:
        return next(int(line.split()[1]) // 1024 for line in fh if line.startswith("VmHWM:"))


def status():
    dnd, unread, total, toasts = call(CTL, "GetStatus")
    return {"dnd": dnd, "unread": unread, "total": total, "toasts": toasts}


def start():
    p = subprocess.Popen([BIN], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    for _ in range(100):
        try:
            call(FDO, "GetServerInformation")
            return p
        except GLib.Error:
            time.sleep(0.05)
    p.kill()  # alive but silent: stop it, then read what it said
    raise SystemExit("server did not start: " + p.communicate(timeout=5)[1].decode(errors="replace")[-2000:])


def closed(nid, since=0):
    return [s for s in signals[since:] if s[0] == "NotificationClosed" and s[1][0] == nid]


p = start()

# 1. Information and capabilities (nothing announced that is not done).
info = call(FDO, "GetServerInformation")
check(info[0] == "Big WM Notifications" and info[3] == "1.2", f"server information {info}")
caps = set(call(FDO, "GetCapabilities")[0])
check(caps == {"actions", "body", "body-markup", "icon-static"}, f"capabilities {caps}")

# 2. Notify / CloseNotification -> NotificationClosed(id, 3).
a = notify(summary="close me")
check(a > 0, "Notify returns an id")
call(FDO, "CloseNotification", GLib.Variant("(u)", (a,)))
pump(0.3)
check([s[1][1] for s in closed(a)] == [3], f"closed by call: {closed(a)}")
call(FDO, "CloseNotification", GLib.Variant("(u)", (999999,)))  # unknown: no error

# 3. replaces_id: same sender keeps the id; unknown id gives a new one.
b = notify(summary="v1")
b2 = notify(rid=b, summary="v2")
check(b2 == b, "replaces_id keeps the id")
c = notify(rid=424242, summary="unknown replace")
check(c not in (0, 424242), f"unknown replaces_id gets a new id ({c})")
mine = notify(app="Owner", summary="mine", timeout=0)
taken = notify(app="Intruder", rid=mine, summary="taken", timeout=100, conn=new_sender())
check(taken != mine, "replaces_id of another sender and application gets a new id")

# 4. Expiry: NotificationClosed(id, 1) after the sender's timeout.
d = notify(summary="expire", timeout=1500)
pump(2.5)
check([s[1][1] for s in closed(d)] == [1], f"expired: {closed(d)}")

# 5. Critical never expires by itself.
e = notify(summary="critical", hints={"urgency": GLib.Variant("y", 2)}, timeout=-1)
pump(1.0)
check(closed(e) == [], "critical stays open")
call(FDO, "CloseNotification", GLib.Variant("(u)", (e,)))

# 6. Malformed and hostile input: the server answers and keeps running.
bad_images = [
    GLib.Variant("(iiibiiay)", (100000, 100000, 400000, True, 8, 4, b"\x00" * 16)),
    GLib.Variant("(iiibiiay)", (10, 10, 40, True, 8, 4, b"\x00" * 10)),
    # Enough bytes for w*h*channels (all GdkPixbuf checks), not for the stride.
    GLib.Variant("(iiibiiay)", (512, 512, 64 << 20, True, 8, 4, b"\x00" * (512 * 512 * 4))),
    GLib.Variant("(iiibiiay)", (-1, 5, 0, False, 8, 3, b"")),
    GLib.Variant("(iiibiiay)", (4, 4, 16, True, 16, 4, b"\x00" * 64)),
    GLib.Variant("s", "not an image"),
]
for img in bad_images:
    notify(summary="bad image", hints={"image-data": img}, timeout=100)
good = GLib.Variant("(iiibiiay)", (2, 2, 8, True, 8, 4, b"\xff\x00\x00\xff" * 4))
check(notify(summary="good image", hints={"image-data": good}, timeout=100) > 0, "valid image-data")
notify(summary="x" * 100000, body="<b>" * 5000 + "y" * 1000000, timeout=100)
notify(app="\x00\x01ctl", summary="\x1b[31mred", body="<a href='file:///etc/passwd'>x</a><img src=x>",
       actions=["", "empty key", "a\nb", "newline", "ok", "OK"] + [f"k{i}" for i in range(40)], timeout=100)
notify(summary="path", hints={"image-path": GLib.Variant("s", "/nonexistent/x.png"),
                              "desktop-entry": GLib.Variant("s", "../../etc/passwd"),
                              "urgency": GLib.Variant("u", 99)}, timeout=100)
check(p.poll() is None, "server survives hostile input")

# 6a. A FIFO named as an image or an icon is refused unopened: open() would
#     block the server until a writer comes. A sender of its own: the app
#     icon is loaded only for a balloon, and the default sender is near its rate.
fifo = tmp + "/fifo.png"
os.mkfifo(fifo)
fifo_sender = new_sender()
try:
    notify(summary="fifo image", hints={"image-path": GLib.Variant("s", fifo)}, timeout=100, conn=fifo_sender)
    notify(summary="fifo uri", hints={"image-path": GLib.Variant("s", "file://" + fifo)}, timeout=100,
           conn=fifo_sender)
    notify(icon=fifo, summary="fifo icon", timeout=100, conn=fifo_sender)
    call(GTK, "AddNotification", GLib.Variant("(ssa{sv})", ("org.test.Fifo", "f1", {
        "title": GLib.Variant("s", "fifo"), "icon": Gio.FileIcon.new(Gio.File.new_for_path(fifo)).serialize()})))
    status()
except GLib.Error as err:
    p.kill()
    raise SystemExit(f"FAIL: a FIFO image blocks the server ({err.message})") from err

# 6b. An image declaring 12000 x 12000 pixels is refused before it is
#     decoded: decoded, it takes about 550 MiB of the server's memory.
bomb = tmp + "/bomb.png"
png_of_zeros(bomb, 12000)
reset_peak(p.pid)
notify(summary="bomb path", hints={"image-path": GLib.Variant("s", bomb)}, timeout=100, conn=new_sender())
check(peak_mib(p.pid) < 256, f"image-path declaring 12000 x 12000 decoded: peak {peak_mib(p.pid)} MiB")
with open(bomb, "rb") as fh:
    bomb_icon = Gio.BytesIcon.new(GLib.Bytes.new(fh.read())).serialize()
reset_peak(p.pid)
call(GTK, "AddNotification", GLib.Variant("(ssa{sv})", ("org.test.Bomb", "b1", {
    "title": GLib.Variant("s", "bomb"), "icon": bomb_icon})))
check(peak_mib(p.pid) < 256, f"GNotification icon declaring 12000 x 12000 decoded: peak {peak_mib(p.pid)} MiB")

# 6c. A replacement after the balloon is gone pops nothing up; its old
#     (hidden) expiry never closes the replacement. A sender of its own:
#     beyond its rate, the first would expire at once.
repl = new_sender()
h = notify(app="Repl", summary="first", timeout=5000, conn=repl)
pump(0.2)
call(CTL, "ToggleCenter")  # balloons go away, h expires later (hidden)
pump(0.3)
call(CTL, "ToggleCenter")
h2 = notify(app="Repl", rid=h, summary="second", timeout=0, conn=repl)
check(h2 == h, "replacement keeps the id")
pump(5.2)
check(closed(h) == [], f"the superseded expiry did not close the replacement: {closed(h)}")
call(FDO, "CloseNotification", GLib.Variant("(u)", (h,)))
pump(0.2)

# 7. Flood: one sender, 80 notifications; at most 3 balloons, still alive.
for i in range(80):
    notify(summary=f"flood {i}", timeout=60000)
pump(0.5)
st = status()
check(p.poll() is None and st["toasts"] <= 3, f"flood: {st}")
check(st["total"] >= 80, f"flood kept in the history: {st}")
# Beyond 20 in 10 s, a sender gets no balloon: the rest expire at once for it.
rater = new_sender()
rated = [notify(app="Rate", summary=f"rate {i}", timeout=60000, conn=rater) for i in range(25)]
pump(0.3)
got = [[s[1][1] for s in closed(i)] for i in rated]
check(got == [[]] * 20 + [[1]] * 5, f"balloons per sender: {got}")

# 8. Do not disturb: no balloons, the history goes on, persisted; the
#    user's own keys, edited by hand and not reloaded yet, stay.
conf_path = tmp + "/config/big-wm/notifications.conf"
os.makedirs(os.path.dirname(conf_path), exist_ok=True)
hand = "[Notifications]\n# my settings\nTimeout=10\nPosition=bottom-left\nMutedApps=Spotify;\n"
with open(conf_path, "w", encoding="utf-8") as fh:
    fh.write(hand)
os.chmod(conf_path, 0o600)
call(CTL, "SetDoNotDisturb", GLib.Variant("(b)", (True,)))
before = status()
f = notify(summary="quiet", timeout=-1)
pump(0.3)
st = status()
check(st["dnd"] and st["toasts"] == 0 and st["total"] >= before["total"], f"dnd: {st}")
check([s[1][1] for s in closed(f)] == [1], "dnd: no balloon, expired for the sender")
del signals[:]
check(notify(summary="quiet again", timeout=-1, rid=f) == f, "dnd: the replacement keeps the id")
pump(0.3)
check([s[1][1] for s in closed(f)] == [1], "dnd: a replacement with no balloon expires too")
alarm = new_sender()
crit = [notify(app="Alarm", summary=f"critical {i}", hints={"urgency": GLib.Variant("y", 2)}, conn=alarm)
        for i in range(4)]
pump(0.3)
check(status()["toasts"] == 3, f"dnd: critical ones pop up: {status()}")
call(FDO, "CloseNotification", GLib.Variant("(u)", (crit[0],)), conn=alarm)
pump(0.3)
check(status()["toasts"] == 3, f"dnd: the critical one that waited pops up: {status()}")
waits = notify(app="Alarm", summary="critical 4", hints={"urgency": GLib.Variant("y", 2)}, conn=alarm)
notify(app="Alarm", summary="not critical any more", timeout=300, rid=waits, conn=alarm)
call(FDO, "CloseNotification", GLib.Variant("(u)", (crit[1],)), conn=alarm)
pump(2)
check([s[1][1] for s in closed(waits)] == [1], "dnd: one that waited and lost its balloon expires")
for i in crit[2:]:
    call(FDO, "CloseNotification", GLib.Variant("(u)", (i,)), conn=alarm)
with open(conf_path, encoding="utf-8") as fh:
    conf = fh.read()
check(conf == hand.replace("Spotify;\n", "Spotify;\nDoNotDisturb=true\n"), f"dnd persisted, hand edits kept: {conf!r}")
check(stat.S_IMODE(os.stat(conf_path).st_mode) == 0o600, "dnd: the mode the user gave the file stays")
damaged = hand + "a line without an equals sign\n"
with open(conf_path, "w", encoding="utf-8") as fh:
    fh.write(damaged)
call(CTL, "SetDoNotDisturb", GLib.Variant("(b)", (False,)))
with open(conf_path, encoding="utf-8") as fh:
    conf = fh.read()
check(conf == damaged, f"a file that does not parse is left alone: {conf!r}")
os.unlink(conf_path)

# 9. Clicking an action button (X11, xdotool): ActionInvoked + closed(2).
if shutil.which("xdotool"):
    # Another application (the flood above used up this sender's rate).
    clicker = new_sender()
    # An invalid key is not offered: "Go" is the first button.
    g = notify(app="Clicker", summary="action", body="body", actions=["bad\nkey", "Bad", "go", "Go"], timeout=0,
               conn=clicker)
    pump(0.8)
    ids = subprocess.run(["xdotool", "search", "--name", "^big-wm-notification$"], capture_output=True,
                         text=True, env=env).stdout.split()
    target = None
    for w in ids:
        geo = subprocess.run(["xdotool", "getwindowgeometry", "--shell", w], capture_output=True,
                             text=True).stdout
        vals = dict(line.split("=") for line in geo.split())
        if target is None or int(vals["Y"]) < target[1]:  # the newest is at the top
            target = (int(vals["X"]), int(vals["Y"]), int(vals["WIDTH"]), int(vals["HEIGHT"]))
    if target:
        x, y, w, h = target
        # The button needs the pointer's enter before the click (as a person).
        subprocess.run(["xdotool", "mousemove", str(x + 28), str(y + h - 20)])
        pump(0.3)
        subprocess.run(["xdotool", "click", "1"])
        pump(0.8)
        inv = [s for s in signals if s[0] == "ActionInvoked" and s[1][0] == g]
        check(inv and inv[0][1][1] == "go", f"ActionInvoked: {inv}")
        check([s[1][1] for s in closed(g)] == [2], f"action dismisses: {closed(g)}")
    else:
        check(False, "no toast window found for the click")

# 10. A second server exits and leaves the name alone.
p2 = subprocess.Popen([BIN], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
check(p2.wait(timeout=10) == 0, "second instance exits 0")
check(p.poll() is None, "first instance still running")

# 11. History: written on exit, 0600 in a 0700 directory, read back.
total = status()["total"]
p.send_signal(signal.SIGTERM)
p.wait(timeout=10)
hist = tmp + "/state/big-wm/notifications-history"
check(os.path.exists(hist), "history written")
if os.path.exists(hist):
    check(stat.S_IMODE(os.stat(hist).st_mode) == 0o600, "history mode 0600")
    check(stat.S_IMODE(os.stat(os.path.dirname(hist)).st_mode) == 0o700, "history dir 0700")
    with open(hist, "wb") as fh_bad:  # damaged file: the server still starts
        fh_bad.write(b"\x00garbage" * 100)
p = start()
check(p.poll() is None, "starts with a damaged history")
p.send_signal(signal.SIGTERM)
p.wait(timeout=10)
# A history of a newer version (after a downgrade) stays as it is.
newer = GLib.Variant("(ua(usssssyxb))", (2, [(1, "App", "", "", "newer", "", 1, 0, False)])).get_data_as_bytes()
with open(hist, "wb") as fh:
    fh.write(newer.get_data())
p = start()
notify(summary="after a downgrade", timeout=100)
p.send_signal(signal.SIGTERM)
p.wait(timeout=10)
with open(hist, "rb") as fh:
    check(fh.read() == newer.get_data(), "a newer history is kept")
shutil.rmtree(tmp + "/state")
p = start()
for i in range(3):
    notify(summary=f"keep {i}", timeout=100)
pump(0.5)
p.send_signal(signal.SIGTERM)
p.wait(timeout=10)
p = start()
st = status()
check(st["total"] == 3, f"history read back: {st} (before restart {total})")

# 11b. org.gtk.Notifications (GNotification): added, replaced by id,
#      removed; invalid application ids refused.
before = status()["total"]
note = {"title": GLib.Variant("s", "Mensagem"), "body": GLib.Variant("s", "<b>oi</b> & tchau"),
        "default-action": GLib.Variant("s", "app.open"),
        "buttons": GLib.Variant("aa{sv}", [{"label": GLib.Variant("s", "Responder"),
                                           "action": GLib.Variant("s", "app.reply"),
                                           "target": GLib.Variant("s", "x")},
                                          {"label": GLib.Variant("s", "mau"),
                                           "action": GLib.Variant("s", "win.not-app")}])}
call(GTK, "AddNotification", GLib.Variant("(ssa{sv})", ("org.test.Gapp", "m1", note)))
call(GTK, "AddNotification", GLib.Variant("(ssa{sv})", ("org.test.Gapp", "m1", note)))
check(status()["total"] == before + 1, "GNotification added once (same id replaces)")
since = len(signals)
call(GTK, "RemoveNotification", GLib.Variant("(ss)", ("org.test.Gapp", "m1")))
pump(0.2)
check(any(x[0] == "NotificationClosed" and x[1][1] == 3 for x in signals[since:]), "GNotification removed")
try:
    call(GTK, "AddNotification", GLib.Variant("(ssa{sv})", ("not an id", "m2", note)))
    check(False, "invalid application id refused")
except GLib.Error:
    pass
check(p.poll() is None, "server alive after GNotification calls")

# 12. Clear empties the history and dismisses what is still open (2).
k = notify(app="Open", summary="still open", timeout=0)
since = len(signals)  # ids restart after a restart: only this instance's
call(CTL, "Clear")
pump(0.3)
check(status()["total"] == 0, "clear")
got = [x[1][1] for x in signals[since:] if x[0] == "NotificationClosed" and x[1][0] == k]
check(got == [2], f"clear tells the sender: {got}")

# 13. At most 256 open: beyond that, the oldest open ones close (4).
since = len(signals)
capper = new_sender()
capped = [notify(app="Cap", summary=f"open {i}", timeout=0, conn=capper) for i in range(260)]
pump(0.3)
got = [[s[1][1] for s in closed(i, since)] for i in capped]
check(got == [[4]] * 4 + [[]] * 256, f"open cap: {[x for x in got if x]} closed of 260")

# 14. The bell has no tooltip while the panel is open: on X11 the panel's
# grab hides the pointer leaving the icon, and the tray kept the tooltip.
SNI = ("org.freedesktop.Notifications", "/StatusNotifierItem", "org.freedesktop.DBus.Properties")
tips = []
bus.signal_subscribe(None, "org.kde.StatusNotifierItem", "NewToolTip", "/StatusNotifierItem", None,
                     Gio.DBusSignalFlags.NONE, lambda *a: tips.append(1))


def tooltip_title():
    return call(SNI, "Get", GLib.Variant("(ss)", ("org.kde.StatusNotifierItem", "ToolTip")))[0][2]


check(tooltip_title() == "Notifications", f"closed panel: tooltip {tooltip_title()!r}")
call(CTL, "ToggleCenter")
pump(0.5)
check(tooltip_title() == "" and tips, f"open panel: tooltip {tooltip_title()!r}, {len(tips)} NewToolTip")
opened = len(tips)
call(CTL, "ToggleCenter")
pump(0.5)
check(tooltip_title() == "Notifications" and len(tips) > opened, f"closed again: tooltip {tooltip_title()!r}")

p.send_signal(signal.SIGTERM)
p.wait(timeout=10)
shutil.rmtree(tmp, ignore_errors=True)
if failures:
    print(f"{len(failures)} failure(s)")
    sys.exit(1)
print("ok")
