#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Cola num bash interativo com o data/inputrc: um Ctrl+V ou um Insert antes
não estraga a colagem, e o ~/.inputrc do usuário vale por cima."""
import os
import pty
import select
import sys
import tempfile
import time

PASTE = b"\x1b[200~echo co''lado\x1b[201~"
READY = b"pronto> "


def read_prompt(fd, after=b""):
    """A saída do bash até o prompt que vem depois de after."""
    out = b""
    deadline = time.monotonic() + 20
    while after not in out or READY not in out[out.find(after):]:
        if not select.select([fd], [], [], max(0, deadline - time.monotonic()))[0]:
            sys.exit(f"FAIL: o bash não mostrou o prompt: {out!r}")
        out += os.read(fd, 4096)
    return out


def paste_after(keys, user_inputrc=None):
    """A saída do bash para keys, a colagem e Enter."""
    with tempfile.TemporaryDirectory() as home:
        if user_inputrc is not None:
            with open(home + "/.inputrc", "w", encoding="utf-8") as f:
                f.write(user_inputrc)
        pid, fd = pty.fork()
        if pid == 0:
            os.execvpe("bash", ["bash", "--norc", "--noprofile", "-i"],
                       {"PATH": os.environ["PATH"], "HOME": home, "TERM": "xterm-256color", "LC_ALL": "C.UTF-8",
                        "PS1": READY.decode(), "INPUTRC": os.path.abspath("data/inputrc")})
        read_prompt(fd)
        os.write(fd, keys + PASTE + b"\r")
        out = read_prompt(fd, after=b"\r\n")
        os.write(fd, b"exit\r")
        os.waitpid(pid, 0)
        os.close(fd)
        return out


failed = False
for name, keys, user_inputrc, pasted in (
        ("colagem simples", b"", None, True),
        ("Ctrl+V antes de colar", b"\x16", None, True),
        ("Insert antes de colar", b"\x1b[2~", None, True),
        ("Ctrl+V antes de colar, modo vi", b"\x16", "set editing-mode vi\n", True),
        ("Insert antes de colar, modo vi", b"\x1b[2~", "set editing-mode vi\n", True),
        ("quoted-insert devolvido pelo usuário", b"\x16", '"\\C-v": quoted-insert\n', False)):
    result = paste_after(keys, user_inputrc)
    if (b"\r\ncolado\r\n" in result.replace(b"\x1b[?2004l\r", b"")) != pasted:
        print(f"FAIL: {name}: {result!r}")
        failed = True
sys.exit(failed)
