#!/usr/bin/python3
# SPDX-License-Identifier: GPL-2.0-or-later
#
# big-wm-dock-clock: o Relógio e Calendário no lugar do wmclock nas contas
# existentes (X11 e Wayland), uma vez, e a volta ao wmclock (--undo).
#
#   python3 -I tests/dockapps/test_dock_clock.py   (da raiz do repositório)

import os
import re
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_dock_audio import CLOCK, LOGO, TRAY, Base, app, dock_positions, wmstate

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HELPER = os.path.join(ROOT, "session", "lib", "big-wm-dock-clock")
NEW = "big-wm-clock-calendar.DockApp"
OLD = "wmclock.WMClock"


def lists(text):
    """Nome → itens de cada lista de uma linha do Dockapps.plist."""
    return {m.group(1): [t.strip().strip('"') for t in m.group(2).split(",") if t.strip()]
            for m in re.finditer(r"(\w+) = \((.*?)\);", text, re.DOTALL)}


class Clock(Base):
    def run_clock(self, *args):
        env = dict(os.environ, WMAKER_USER_ROOT=self.gnustep, XDG_CONFIG_HOME=self.config, LANG="C",
                   BIG_WM_DOCK_AUDIO=os.path.join(ROOT, "session", "lib", "big-wm-dock-audio"))
        env.pop("DISPLAY", None)
        return subprocess.run([sys.executable, "-I", HELPER, *args], env=env,
                              capture_output=True, text=True, check=True)

    def mark(self, session):
        return os.path.join(self.config, "big-wm", "migrations", f"clock-calendar-2026-12-{session}")

    def test_x11_same_place_and_undo(self):
        clip = [app(OLD, "wmclock", "0,1", autolaunch="No")]
        self.write(self.state, wmstate([LOGO, CLOCK, TRAY], clip,
                                       per_height=("1440", [LOGO, app(OLD, "big-wm-clock", "0,4")])))
        self.run_clock("x11")
        text = self.read(self.state)
        self.assertEqual(dock_positions(text), {"Logo.WMDock": ["0,0"], NEW: ["0,1"],
                                                "wmsystemtray0.wmsystemtray": ["0,2"]})
        self.assertEqual(dock_positions(text, "Applications1440")[NEW], ["0,4"])
        self.assertNotIn(OLD, text)
        # o do Clip também, com o AutoLaunch que o usuário deu
        self.assertRegex(text, r'Name = "big-wm-clock-calendar\.DockApp";\n\s+Command = '
                               r'"big-wm-clock-calendar";\n\s+AutoLaunch = No;')
        self.assert_wings(self.state)
        self.assertTrue(os.path.exists(self.mark("x11")))
        # uma vez: o wmclock posto de volta à mão fica
        self.write(self.state, wmstate([LOGO, CLOCK, TRAY]))
        self.run_clock("x11")
        self.assertIn(OLD, self.read(self.state))

        # a volta pedida: o Relógio e Calendário vira o wmclock no mesmo lugar
        self.write(self.state, wmstate([LOGO, app(NEW, "big-wm-clock-calendar", "0,1"), TRAY]))
        self.run_clock("--undo")
        self.run_clock("x11")
        pos = dock_positions(self.read(self.state))
        self.assertEqual(pos[OLD], ["0,1"])
        self.assertNotIn(NEW, pos)
        self.assertIn('Command = "big-wm-clock";', self.read(self.state))
        self.assert_wings(self.state)
        # o pedido do Wayland continua, o do X11 foi atendido
        undo = os.path.join(self.config, "big-wm", "clock-calendar-undo")
        self.assertEqual(self.read(undo), "wayland\n")

    def test_x11_already_or_new_account(self):
        text = wmstate([LOGO, CLOCK, app(NEW, "big-wm-clock-calendar", "0,2")])
        self.write(self.state, text)
        self.run_clock("x11")
        self.assertEqual(self.read(self.state), text)
        os.unlink(self.state)
        self.run_clock("x11")
        self.assertFalse(os.path.exists(self.state))

    def test_wayland(self):
        dockapps = os.path.join(self.config, "wlmaker", "Dockapps.plist")
        self.write(dockapps, '{\n  Dock = ("big-wm-tray", wmclock, wmpulsemixer);\n  Removed = (wmfsm);\n'
                   '  AfterLaunchers = {\n    Dock = {\n      wmclock = 2;\n    };\n  };\n}\n')
        state = os.path.join(self.config, "wlmaker", "State.plist")
        self.write(state, '{\n  Dock = {\n    Dockapps = (wmclock, "big-wm-tray", wmpulsemixer);\n  };\n}\n')
        self.run_clock("wayland")
        text = self.read(dockapps)
        self.assertEqual(lists(text)["Dock"], ["big-wm-tray", "big-wm-clock-calendar", "wmpulsemixer"])
        self.assertRegex(text, r'"big-wm-clock-calendar" = 2;')
        self.assertIn('Dockapps = ("big-wm-clock-calendar", "big-wm-tray", wmpulsemixer);', self.read(state))

        self.run_clock("--undo")
        self.run_clock("wayland")
        got = lists(self.read(dockapps))
        self.assertEqual(got["Dock"], ["big-wm-tray", "wmclock", "wmpulsemixer"])
        self.assertEqual(got["Removed"], ["wmfsm", "big-wm-clock-calendar"])
        self.assertIn("Dockapps = (wmclock, ", self.read(state))

    def test_wayland_shipped_state_in_place(self):
        """Guards: persisted data: the default State.plist keeps its comments both ways."""
        with open(os.path.join(ROOT, "data", "wlmaker", "State.plist"), encoding="utf-8") as f:
            shipped = f.read()
        # o padrão anterior: a mesma lista em várias linhas, com o wmclock
        before = shipped.replace('      "big-wm-clock-calendar",\n', "      wmclock,\n", 1)
        self.assertNotEqual(before, shipped)
        state = os.path.join(self.config, "wlmaker", "State.plist")
        self.write(state, before)
        self.run_clock("wayland")
        self.assertEqual(self.read(state), shipped)
        self.run_clock("--undo")
        self.run_clock("wayland")
        self.assertEqual(self.read(state), before)

    def test_wayland_removed_stays_removed(self):
        """Guards: persisted data: a clock the user took out of the Dock is not brought back."""
        dockapps = os.path.join(self.config, "wlmaker", "Dockapps.plist")
        self.write(dockapps, '{\n  Dock = ("big-wm-tray");\n  Removed = (wmclock);\n}\n')
        self.run_clock("wayland")
        self.assertEqual(lists(self.read(dockapps))["Removed"], ["big-wm-clock-calendar"])
        self.run_clock("--undo")
        self.run_clock("wayland")
        got = lists(self.read(dockapps))
        self.assertEqual(got["Removed"], ["big-wm-clock-calendar"])
        self.assertEqual(got["Dock"], ["big-wm-tray"])

    def test_wayland_undo_never_migrated(self):
        """Guards: persisted data: --undo from X11 also keeps the new clock off a Wayland Dock that still has wmclock."""
        dockapps = os.path.join(self.config, "wlmaker", "Dockapps.plist")
        self.write(dockapps, '{\n  Dock = ("big-wm-tray", wmclock);\n}\n')
        self.run_clock("--undo")
        self.run_clock("wayland")
        got = lists(self.read(dockapps))
        self.assertEqual(got["Dock"], ["big-wm-tray", "wmclock"])
        self.assertEqual(got["Removed"], ["big-wm-clock-calendar"])

    def test_wayland_own_list_keeps_its_clock(self):
        """Guards: persisted data: a handwritten dockapps list keeps the wmclock place it runs."""
        os.makedirs(os.path.join(self.config, "big-wm"), exist_ok=True)
        self.write(os.path.join(self.config, "big-wm", "dockapps"), "big-wm-tray\nbig-wm-clock  # relógio\n")
        dockapps = os.path.join(self.config, "wlmaker", "Dockapps.plist")
        text = '{\n  Dock = ("big-wm-tray", wmclock);\n}\n'
        self.write(dockapps, text)
        self.run_clock("wayland")
        self.assertEqual(self.read(dockapps), text)
        self.assertTrue(os.path.exists(self.mark("wayland")))

    def test_wayland_undo_without_dockapps(self):
        self.run_clock("--undo")
        self.run_clock("wayland")
        got = lists(self.read(os.path.join(self.config, "wlmaker", "Dockapps.plist")))
        self.assertEqual(got, {"Dock": ["wmclock"], "Removed": ["big-wm-clock-calendar"]})

    def test_wayland_unreadable_retried(self):
        """Guards: persisted data: no one-shot mark while one of the lists cannot be read."""
        for name, broken in (("State.plist", '{\n  Dock = {\n    Dockapps = (wmclock\n  };\n}\n'),
                             ("Dockapps.plist", '{\n  Dock = (wmclock)\n  Order = ();\n}\n')):
            with self.subTest(name=name):
                path = os.path.join(self.config, "wlmaker", name)
                self.write(path, broken)
                self.run_clock("wayland")
                self.assertEqual(self.read(path), broken)
                self.assertFalse(os.path.exists(self.mark("wayland")))
                os.unlink(path)

    def test_shipped_defaults(self):
        """Guards: persisted data: new accounts start with the Clock & Calendar, never wmclock too."""
        with open(os.path.join(ROOT, "data", "GNUstep", "Defaults", "WMState"), encoding="utf-8") as f:
            pos = dock_positions(f.read())
        self.assertEqual(pos[NEW], ["0,1"])
        self.assertNotIn(OLD, pos)
        with open(os.path.join(ROOT, "data", "wlmaker", "State.plist"), encoding="utf-8") as f:
            shipped = f.read()
        self.assertIn('"big-wm-clock-calendar",', shipped)
        self.assertNotRegex(shipped, r"^\s+wmclock,$")


if __name__ == "__main__":
    unittest.main(verbosity=1)
