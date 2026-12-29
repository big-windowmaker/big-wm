#!/usr/bin/python3
# SPDX-License-Identifier: GPL-2.0-or-later
#
# big-wm-dock-layout: o Dock e o Clip do X11 nas posições da sessão Wayland,
# nas contas novas (WMState padrão) e, uma vez, nas que ainda têm o padrão
# anterior.
#
#   python3 -I tests/dockapps/test_dock_layout.py   (da raiz do repositório)

import os
import re
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_dock_audio import LOGO, Base, app, dock_positions, wmstate

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HELPER = os.path.join(ROOT, "session", "lib", "big-wm-dock-layout")
DATA = os.path.join(ROOT, "data")
SHIPPED = os.path.join(DATA, "GNUstep", "Defaults", "WMState")

# O padrão anterior: (WM_CLASS, comando) de cima para baixo.
OLD_DOCK = [("big-wm-clock-calendar.DockApp", "big-wm-clock-calendar"),
            ("big-wm-tabbed-dock-dockapp.DockApp", "big-wm-tabbed-dock-dockapp"),
            ("wmsystemtray0.wmsystemtray", "big-wm-systemtray"),
            ("wmpulsemixer.WmPulseMixer", "wmpulsemixer -w"),
            ("wmusic.DockApp", 'wmusic -c \\"big-wm-open music\\"'),
            ("wmcpuload.DockApp", "wmcpuload"), ("wmmemload.DockApp", "wmmemload"),
            ("wmnet.WMNET", "wmnet"), ("wmake-zones.DockApp", "wmake-zones --dockapp")]
ADDED = [("wmcliphist.Wmcliphist", "wmcliphist"), ("wmshutdown.Wmshutdown", "wmshutdown"),
         ("wmeyes.WMeyes", "wmeyes -w")]
FIREFOX = ("firefox.Firefox", "big-wm-open browser")
FILES = ("big-wm-fileviewer.Big-wm-fileviewer", "big-wm-open files")
ASHYTERM = "org.communitybig.ashyterm.org.communitybig.ashyterm"
LAUNCHER = "big-wm-launcher.BigWMLauncher"

# O nome do ladrilho no State.plist do wlmaker (dockapps e AppID) de cada
# WM_CLASS do X11.
WAYLAND = {"big-wm-clock-calendar.DockApp": "big-wm-clock-calendar", "wmcpuload.DockApp": "wmcpuload",
           "wmmemload.DockApp": "wmmemload", "wmnet.WMNET": "wmnet", "wmusic.DockApp": "wmusic",
           "wmpulsemixer.WmPulseMixer": "wmpulsemixer", "wmshutdown.Wmshutdown": "wmshutdown",
           "wmsystemtray0.wmsystemtray": "big-wm-tray", "wmeyes.WMeyes": "wlmeyes",
           "firefox.Firefox": "firefox", "big-wm-fileviewer.Big-wm-fileviewer": "big-wm-fileviewer",
           ASHYTERM: "org.communitybig.ashyterm", LAUNCHER: "rofi",
           "wmcliphist.Wmcliphist": "wmcliphist", "wmake-zones.DockApp": "wmake-zones-wl",
           "big-wm-tabbed-dock-dockapp.DockApp": "big-wm-tabbed-dock-dockapp"}


def tile(name, command, row, autolaunch="Yes"):
    # WINGs: um nome com hífen pede aspas
    return app(f'"{name}"' if "-" in name else name, command, f"0,{row}", autolaunch)


def everywhere(entry):
    return entry.replace("Lock = ", "Omnipresent = Yes;\n        Lock = ", 1)


def drops(entry, command):
    return entry.replace("Lock = ", f'DropCommand = "{command}";\n        Lock = ', 1)


def old_dock(extra=()):
    return [LOGO.replace("Lock = Yes", "Lock = No")] + [tile(name, command, i)
                     for i, (name, command) in enumerate(OLD_DOCK + list(extra), 1)]


def old_clip():
    return [everywhere(tile(name, command, i, autolaunch="No"))
            for i, (name, command) in enumerate((FIREFOX, FILES), 1)]


def clip_order(text):
    """WM_CLASS dos ladrilhos do Clip das áreas de trabalho, de cima para
    baixo a partir da linha 1, sem buracos."""
    found = {}
    workspaces = text[text.index("Workspaces"):]
    for entry in re.findall(r"\{[^{}]*Position[^{}]*\}", workspaces):
        name = re.search(r'\bName = "?(.*?)"?;', entry).group(1).replace("\\\\.", ".")
        column, row = re.search(r'Position = "(\d+),(\d+)";', entry).groups()
        assert column == "0" and int(row) not in found, entry
        found[int(row)] = name
    assert sorted(found) == list(range(1, len(found) + 1)), found
    return [found[row] for row in sorted(found)]


def dock_order(text):
    rows = {position: name for name, positions in dock_positions(text).items() for position in positions}
    assert sorted(rows, key=lambda p: int(p[2:])) == [f"0,{i}" for i in range(len(rows))], rows
    return [rows[f"0,{i}"] for i in range(1, len(rows))]


def wayland_order():
    """(Dock, Clip) da sessão Wayland: o State.plist padrão."""
    with open(os.path.join(DATA, "wlmaker", "State.plist"), encoding="utf-8") as f:
        text = re.sub(r"^\s*//.*$", "", f.read(), flags=re.MULTILINE)
    lists = [[n.strip().strip('"') for n in m.split(",") if n.strip()]
             for m in re.findall(r"Dockapps = \((.*?)\);", text, re.DOTALL)]
    cells = {int(row): app_id for app_id, row in
             re.findall(r'AppID = "(.*?)";\s*Cell = "0,(\d+)";', text)}
    # a célula livre acima dos lançadores é do primeiro dockapp
    dockapps = iter(n for n in lists[1] if not n.startswith("wlm") or n == "wlmeyes")
    clip = [next(dockapps)] + [cells[row] for row in sorted(cells)] + list(dockapps)
    return lists[0], clip


class Layout(Base):
    def setUp(self):
        super().setUp()
        self.bin = os.path.join(self.config, "bin")
        os.makedirs(self.bin)
        os.makedirs(os.path.join(self.config, "big-wm"))
        for name, _command in ADDED:
            self.program(name.split(".")[0])
        self.attrs = os.path.join(os.path.dirname(self.state), "WMWindowAttributes")
        self.write(self.attrs, '{\n  "big-wm-launcher.BigWMLauncher" = {\n    DontSaveSession = YES;\n  };\n}\n')
        self.done = os.path.join(self.config, "big-wm", "migrations", "dock-layout-2026-12-x11")

    def program(self, name):
        path = os.path.join(self.bin, name)
        self.write(path, "#!/bin/sh\n")
        os.chmod(path, 0o755)

    def put_before(self, name):
        self.write(os.path.join(self.config, "big-wm", f"dock-{name}"), "")

    def run_layout(self):
        env = dict(os.environ, WMAKER_USER_ROOT=self.gnustep, XDG_CONFIG_HOME=self.config, LANG="C",
                   BIGWM_DATADIR=DATA, PATH=self.bin)
        env.pop("DISPLAY", None)
        return subprocess.run([sys.executable, "-I", HELPER, "x11"], env=env,
                              capture_output=True, text=True, check=True).stderr

    def assert_shipped(self, text):
        shipped = self.read(SHIPPED)
        self.assertEqual(dock_order(text), dock_order(shipped))
        self.assertEqual(clip_order(text), clip_order(shipped))

    def test_shipped_state_matches_wayland(self):
        shipped = self.read(SHIPPED)
        dock, clip = wayland_order()
        self.assertEqual([WAYLAND[n] for n in dock_order(shipped)], dock)
        self.assertEqual([WAYLAND[n] for n in clip_order(shipped)], clip)

    def test_new_account_keeps_shipped_file(self):
        shipped = self.read(SHIPPED)
        self.write(self.state, shipped)
        self.run_layout()
        self.assertEqual(self.read(self.state), shipped)
        self.assertTrue(os.path.exists(self.done))

    def test_previous_default(self):
        for extra in ((), ADDED[:1], ADDED):
            with self.subTest(extra=len(extra)):
                # A lista por altura de tela é a que o Window Maker lê: sai.
                self.write(self.state, wmstate(old_dock(extra), old_clip(),
                                               per_height=("768", old_dock(ADDED[:1]))))
                before = self.read(self.state)
                if os.path.exists(self.done):
                    os.unlink(self.done)
                self.run_layout()
                text = self.read(self.state)
                self.assert_shipped(text)
                self.assertNotIn("Applications768", text)
                self.assertEqual(re.findall(r'^    Position = .*$', text, re.MULTILINE),
                                 re.findall(r'^    Position = .*$', before, re.MULTILINE))
                self.assert_wings(self.state)
                self.assertEqual(self.read(self.state + ".bak-dock-layout"), before)
        attrs = self.read(self.attrs)
        self.assertEqual(attrs.count("AlwaysUserIcon = YES;"), 2)
        self.assertRegex(attrs, r'"big-wm-launcher\.BigWMLauncher" = \{\n    Icon = "big-wm-apps\.png";'
                                r'\n    AlwaysUserIcon = YES;\n    DontSaveSession = YES;\n  \};')
        self.assertIn(f'"{ASHYTERM}" = {{\n    Icon = "big-wm-terminal.png";', attrs)
        self.assert_wings(self.attrs)
        # uma vez: o padrão anterior posto de volta à mão fica
        self.write(self.state, before)
        self.run_layout()
        self.assertEqual(self.read(self.state), before)

    def test_commands_window_maker_adds_are_no_choice(self):
        dock, clip = old_dock(ADDED), old_clip()
        dock[-1] = drops(dock[-1], "wmeyes -w %d")
        clip[1] = drops(clip[1], "big-wm-open files %d")
        self.write(self.state, wmstate(dock, clip))
        self.assert_wings(self.state)
        self.run_layout()
        self.assert_shipped(self.read(self.state))

    def test_launchers_saved_in_another_workspace(self):
        text = wmstate(old_dock(ADDED), old_clip())
        first = text[text.index("Workspaces = (") + len("Workspaces = ("):text.rindex(");")].strip()
        empty = re.sub(r"Applications = \(.*\n( *)\);", r"Applications = ();", first, flags=re.DOTALL)
        self.assertNotEqual(first, empty)
        self.write(self.state, text.replace(first, empty + ",\n    " + first))
        self.assert_wings(self.state)
        self.run_layout()
        self.assert_shipped(self.read(self.state))
        self.assert_wings(self.state)

    def test_user_choices_stay(self):
        dock, clip = old_dock(ADDED), old_clip()
        moved = list(dock)
        moved[1], moved[2] = (moved[1].replace('"0,1"', '"0,2"'), moved[2].replace('"0,2"', '"0,1"'))
        cases = {
            "moved": wmstate(moved, clip),
            "removed": wmstate(dock[:5] + dock[6:], clip),
            "added to the Dock": wmstate(dock + [app("wmcube.wmcube", "wmcube", "0,13")], clip),
            "added to the Clip": wmstate(dock, clip + [everywhere(app("gimp.Gimp", "gimp", "0,3", autolaunch="No"))]),
            "other command": wmstate(dock, clip).replace('"wmnet"', '"wmnet -W eth0"'),
            "launcher only in one workspace": wmstate(dock, clip).replace("Omnipresent = Yes", "Omnipresent = No", 1),
            "launcher started with the session":
                wmstate(dock, [clip[0].replace("AutoLaunch = No", "AutoLaunch = Yes"), clip[1]]),
            "other drop command": wmstate(dock, [clip[0], drops(clip[1], "sort-files %d")]),
            "unlocked": wmstate(dock, clip).replace("Lock = Yes", "Lock = No", 1),
            "drawers": wmstate(dock, clip).replace(
                "  Workspaces = ", "  Drawers = (\n    {\n      Name = gaveta;\n    }\n  );\n  Workspaces = "),
        }
        for what, text in cases.items():
            with self.subTest(what):
                self.assertNotEqual(text, wmstate(dock, clip))
                self.write(self.state, text)
                self.assert_wings(self.state)
                self.run_layout()
                self.assertEqual(self.read(self.state), text)
                os.unlink(self.done)

    def test_missing_program_or_removed_by_the_user(self):
        os.unlink(os.path.join(self.bin, "wmeyes"))     # nunca instalado
        self.put_before("wmshutdown")                   # posto uma vez e tirado
        for text in (wmstate(old_dock(ADDED[:1]), old_clip()), self.read(SHIPPED)):
            with self.subTest(text[:40]):
                self.write(self.state, text)
                new_account = "wmshutdown" in text
                self.run_layout()
                out = self.read(self.state)
                self.assertEqual(clip_order(out), clip_order(self.read(SHIPPED))[1:])
                self.assertEqual("wmshutdown" in out, new_account)
                dock_order(out)
                self.assert_wings(self.state)
                os.unlink(self.done)

    def test_dropped_because_the_dock_was_full(self):
        for name, _command in ADDED:
            self.put_before(name.split(".")[0])
        dock = old_dock(ADDED[:2])                      # 12 ladrilhos: 768 linhas
        for height, eyes in (("786", True), ("1080", False)):
            with self.subTest(height):
                self.write(self.state, wmstate(dock, old_clip(), per_height=(height, dock)))
                self.run_layout()
                self.assertEqual("wmeyes" in self.read(self.state), eyes)
                os.unlink(self.done)

    def test_unreadable_state_is_retried(self):
        self.write(self.state, "{ Dock = ")
        self.run_layout()
        self.assertEqual(self.read(self.state), "{ Dock = ")
        self.assertFalse(os.path.exists(self.done))


if __name__ == "__main__":
    unittest.main()
