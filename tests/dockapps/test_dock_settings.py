#!/usr/bin/python3
# SPDX-License-Identifier: GPL-2.0-or-later
#
# big-wm-dock-settings: o que o diálogo grava (sem abrir a janela).
#
#   python3 -I tests/dockapps/test_dock_settings.py   (da raiz do repositório)

import os
import shutil
import sys
import tempfile
import unittest
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HELPER = os.path.join(ROOT, "session", "bin", "big-wm-dock-settings")


class DockSettings(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="dock-settings.")
        self.config = os.path.join(self.tmp, "config")
        os.makedirs(os.path.join(self.config, "wlmaker"))
        self.icon = os.path.join(self.tmp, "icon.png")
        open(self.icon, "wb").close()
        os.environ.update(XDG_CONFIG_HOME=self.config, BIGWM_LIBDIR=os.path.join(ROOT, "session", "lib"),
                          WMAKER_USER_ROOT=os.path.join(self.tmp, "GNUstep"))
        sys.dont_write_bytecode = True
        loader = SourceFileLoader("big_wm_dock_settings", HELPER)
        self.ds = module_from_spec(spec_from_loader("big_wm_dock_settings", loader))
        loader.exec_module(self.ds)

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def write(self, path, text):
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)

    def read(self, path):
        with open(path, encoding="utf-8") as f:
            return f.read()

    def launcher(self, app):
        return {"AppID": app, "CommandLine": app, "Icon": self.icon}

    def write_clip(self, *launchers):
        self.write(self.ds.STATE, self.ds.dumps({"Clip": {"Launchers": list(launchers)}}) + "\n")

    def clip(self):
        return self.ds.plist.loads(self.read(self.ds.STATE), "wlmaker")["Clip"]["Launchers"]

    def test_launcher_saved_where_it_moved(self):
        """Guards: persisted data: the edited launcher, never its neighbor."""
        thunar, foot = self.launcher("thunar"), self.launcher("foot")
        self.write_clip(thunar, foot)
        loaded = dict(thunar)
        edited = dict(thunar, CommandLine="thunar --daemon")
        # O wlmaker reordenou o Clip com o diálogo aberto.
        self.write_clip(foot, thunar)
        self.assertTrue(self.ds.save_launcher("Clip", 0, loaded, edited))
        self.assertEqual(self.clip(), [foot, edited])

    def test_launcher_gone_writes_nothing(self):
        """Guards: persisted data: a removed launcher is not recreated."""
        thunar, foot = self.launcher("thunar"), self.launcher("foot")
        self.write_clip(foot)
        before = self.read(self.ds.STATE)
        self.assertFalse(self.ds.save_launcher("Clip", 0, thunar, dict(thunar, CommandLine="x")))
        self.assertEqual(self.read(self.ds.STATE), before)

    def test_unreadable_launchers_are_reported(self):
        for text in ("{ Clip = (", "", "(Clip)"):
            with self.subTest(text=text):
                self.write(self.ds.STATE, text)
                errors = []
                self.ds.show_error = lambda win, text, errors=errors: errors.append(text)
                self.assertEqual(self.ds.run_dialog("launcher", ["Clip", "0"]), 1)
                self.assertEqual(len(errors), 1)
                self.assertIn(self.ds.STATE, errors[0])

    def test_window_icon_key_any_case(self):
        """Guards: persisted data: WINGs keys ignore case, one entry per app."""
        path = os.path.join(self.tmp, "WMWindowAttributes")
        for old in ("Icon = old.png;", "icon = old.png; alwaysUserIcon = NO;",
                    '"ICON" = "old.png"; "AlwaysUserIcon" = NO;'):
            with self.subTest(old=old):
                self.write(path, '{\n  Firefox = {\n    NoTitlebar = YES;\n    %s\n  };\n}\n' % old)
                self.ds.set_window_icon("firefox", self.icon, path)
                doc = self.ds.plist.loads(self.read(path))
                self.assertEqual(doc, {"Firefox": {"NoTitlebar": "YES", "Icon": self.icon,
                                                   "AlwaysUserIcon": "YES"}})

    def test_dockapp_autolaunch_keeps_other_keys(self):
        self.write(self.ds.DOCKAPPS, '{\n  Order = (wmclock, wmusic);\n  Removed = (wmnet);\n'
                   '  AfterLaunchers = {\n    Dock = {\n      wmclock = 2;\n    };\n  };\n}\n')
        self.ds.set_dockapp_autolaunch("wmusic", False)
        self.ds.set_dockapp_autolaunch("wmnet", True)
        doc = self.ds.plist.loads(self.read(self.ds.DOCKAPPS), "wlmaker")
        self.assertEqual(doc, {"Order": ["wmclock", "wmusic"], "Removed": ["wmusic"],
                               "AfterLaunchers": {"Dock": {"wmclock": "2"}}})

    def test_dockapp_autolaunch_new_or_empty_file(self):
        for before in (None, "", "// só comentário\n"):
            with self.subTest(before=before):
                if before is not None:
                    self.write(self.ds.DOCKAPPS, before)
                self.ds.set_dockapp_autolaunch("wmusic", False)
                doc = self.ds.plist.loads(self.read(self.ds.DOCKAPPS), "wlmaker")
                self.assertEqual(doc, {"Removed": ["wmusic"]})

    def test_unreadable_dockapps_stay_intact(self):
        """Guards: persisted data: the Dock and Clip order wlmaker keeps there."""
        for before in (b'{\n  Order = (wmclock, "wmusic);\n}\n', b'{ Order = (\xff); }',
                       b'{\n  Order = (wmclock)\n  Dock = (wmnet);\n}\n', b'{ Order = (wmclock); } x',
                       b'{ Order = (wmclock', b'(wmclock, wmnet)'):
            with self.subTest(text=before):
                with open(self.ds.DOCKAPPS, "wb") as f:
                    f.write(before)
                with self.assertRaises(ValueError):
                    self.ds.set_dockapp_autolaunch("wmusic", False)
                with open(self.ds.DOCKAPPS, "rb") as f:
                    self.assertEqual(f.read(), before)


if __name__ == "__main__":
    unittest.main(verbosity=1)
