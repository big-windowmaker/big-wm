#!/usr/bin/python3 -I
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Testes sem tela dos wrappers de aplicativos de terceiros (chamado pelo
# tests/run.sh, na raiz do repositório):
#   big-wm-scrcpy    leitura do "adb devices -l" (adb falso)
#   big-wm-airplay   ufw bloqueando ou não o AirPlay, conexões TCP do uxplay
#   (o big-wm-mic-tray, em C, tem o tests/mic-tray/test_mic_tray.py)
#   big-wm-hp        PyQt5 ausente pelo python do HPLIP (python falso)
"""Testes dos wrappers big-wm-scrcpy, big-wm-airplay e big-wm-hp."""

import ipaddress
import json
import os
import socket
import stat
import subprocess
import sys
import tempfile
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
from types import SimpleNamespace

FAILURES = []
# Os módulos carregados de session/bin não deixam __pycache__ no repositório.
sys.dont_write_bytecode = True


def load(path, env=None):
    os.environ.update(env or {})
    loader = SourceFileLoader(os.path.basename(path).replace("-", "_"), path)
    mod = module_from_spec(spec_from_loader(loader.name, loader))
    loader.exec_module(mod)
    return mod


def check(cond, msg):
    if not cond:
        FAILURES.append(msg)


def script(path, text):
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    os.chmod(path, stat.S_IRWXU)
    return path


def test_scrcpy(tmp):
    m = load("session/bin/big-wm-scrcpy")
    adb = script(os.path.join(tmp, "adb"), """#!/bin/sh
cat <<'E'
* daemon not running; starting now at tcp:5037
* daemon started successfully
List of devices attached
R58M123ABC             device usb:1-2 product:a52q model:SM_A525M device:a52q transport_id:3
0123456789ABCDEF       unauthorized usb:1-3 transport_id:4
AAAA                   no permissions (missing udev rules? user is in the plugdev group); see [http://developer.android.com/tools/device.html] usb:1-4 transport_id:5
192.168.0.7:5555       offline transport_id:6

E
""")
    devices = m.list_devices(adb)
    check(devices == [("R58M123ABC", "device", "SM A525M"),
                      ("0123456789ABCDEF", "unauthorized", "0123456789ABCDEF"),
                      ("AAAA", "no permissions", "AAAA"),
                      ("192.168.0.7:5555", "offline", "192.168.0.7:5555")],
          "big-wm-scrcpy: adb devices -l lido errado: %r" % (devices,))
    empty = script(os.path.join(tmp, "adb-empty"), "#!/bin/sh\necho 'List of devices attached'\necho\n")
    check(m.list_devices(empty) == [], "big-wm-scrcpy: sem aparelho deve dar lista vazia")
    check(m.list_devices(os.path.join(tmp, "nao-existe")) is None, "big-wm-scrcpy: adb ausente deve dar None")


def test_airplay(tmp):
    ufw = os.path.join(tmp, "ufw")
    os.makedirs(ufw)
    config = os.path.join(tmp, "config")
    m = load("session/bin/big-wm-airplay", {"BIG_WM_UFW_DIR": ufw, "XDG_CONFIG_HOME": config})
    m.save_name("Sala")
    m.save_name("Sala de estar")
    check(m.read_name() == "Sala de estar", "big-wm-airplay: nome salvo não lido de volta")
    check(os.listdir(os.path.join(config, "big-wm")) == ["airplay.conf"],
          "big-wm-airplay: sobrou arquivo temporário: %r" % os.listdir(os.path.join(config, "big-wm")))

    def rules(enabled, lines):
        with open(os.path.join(ufw, "ufw.conf"), "w", encoding="utf-8") as f:
            f.write("ENABLED=%s\nLOGLEVEL=low\n" % ("yes" if enabled else "no"))
        with open(os.path.join(ufw, "user.rules"), "w", encoding="utf-8") as f:
            f.write("*filter\n" + "\n".join(lines) + "\nCOMMIT\n")

    base = ["-A ufw-user-input -p udp -m multiport --dports 137,138 -j ACCEPT -m comment --comment 'dapp_CIFS'",
            "-A ufw-user-input -p tcp -m multiport --dports 139,445 -j ACCEPT -m comment --comment 'dapp_CIFS'",
            "-A ufw-user-input -p udp --dport 5353 -j ACCEPT",
            "-A ufw-user-input -i virbr0 -j ACCEPT"]
    rules(True, base)
    check(m.firewall_blocks() is True, "big-wm-airplay: ufw da ISO (só mDNS) bloqueia o AirPlay")
    rules(False, base)
    check(m.firewall_blocks() is False, "big-wm-airplay: ufw desligado não bloqueia")
    rules(True, base + ["-A ufw-user-input -p tcp -m multiport --dports 7000,7001,7100 -j ACCEPT "
                        "-m comment --comment 'dapp_UxPlay'"])
    check(m.firewall_blocks() is False, "big-wm-airplay: perfil UxPlay liberado")
    rules(True, base + ["-A ufw-user-input -p tcp --dport 7000:7001 -j ACCEPT"])
    check(m.firewall_blocks() is False, "big-wm-airplay: faixa 7000:7001 liberada")
    check(m.airplay_rules_present() is False, "big-wm-airplay: Fechar as portas sem regra do UxPlay")
    # As portas com o comentário UxPlay, de versões anteriores (o ufw grava o
    # comentário em hexadecimal: 5578506c6179).
    rules(True, base + ["### tuple ### allow tcp 7000:7001 0.0.0.0/0 any 0.0.0.0/0 in comment=5578506c6179",
                        "-A ufw-user-input -p tcp -m multiport --dports 7000:7001 -j ACCEPT"])
    check(m.airplay_rules_present() is True, "big-wm-airplay: sem Fechar as portas com o comentário UxPlay")
    check(m.airplay_open_to_any() is True, "big-wm-airplay: portas com o comentário UxPlay abertas sem aviso")
    rules(True, base + ["-A ufw-user-input -p tcp -m multiport --dports 7000,7001,7100 -j ACCEPT "
                        "-m comment --comment 'dapp_UxPlay'"])
    check(m.airplay_open_to_any() is True, "big-wm-airplay: perfil UxPlay para qualquer origem sem aviso")
    # Configurar rede... libera só a rede local: vale na rede de casa, não em outra.
    lan = ["-A ufw-user-input -p tcp -m multiport --dports 7000,7001,7100 -s 192.168.0.0/24 -j ACCEPT "
           "-m comment --comment 'dapp_UxPlay'"]
    rules(True, base + lan)
    check(m.airplay_open_to_any() is False, "big-wm-airplay: regra só da rede local tomada como aberta")
    # A rede local: só as privadas das interfaces Ethernet e Wi-Fi com rota
    # padrão (nem a VPN que tem a rota padrão, nem a rede pública de um modem
    # em ponte, nem a ponte do Docker).
    routes = {"default": [{"dst": "default", "dev": "enp1s0"}, {"dst": "default", "dev": "tun0"},
                          {"dst": "default", "dev": "wlan0"}],
              "proto": [{"dst": "192.168.0.0/24", "dev": "enp1s0"}, {"dst": "10.8.0.0/24", "dev": "tun0"},
                        {"dst": "200.150.1.0/24", "dev": "wlan0"}, {"dst": "172.17.0.0/16", "dev": "docker0"}]}
    m.subprocess = SimpleNamespace(run=lambda argv, **_: SimpleNamespace(stdout=json.dumps(routes[argv[5]])),
                                   TimeoutExpired=subprocess.TimeoutExpired)
    m.ethernet = lambda dev: dev != "tun0"
    check(m.local_networks() == [ipaddress.ip_network("192.168.0.0/24")],
          f"big-wm-airplay: rede local {m.local_networks()!r}")
    m.subprocess = subprocess
    m.local_networks = lambda: [ipaddress.ip_network("192.168.0.0/24")]
    check(m.firewall_blocks() is False, "big-wm-airplay: perfil UxPlay liberado para a rede local")
    m.local_networks = lambda: [ipaddress.ip_network("10.1.0.0/16")]
    check(m.firewall_blocks() is True, "big-wm-airplay: regra de outra rede tomada como liberada")
    check(m.airplay_rules_present() is True, "big-wm-airplay: sem Fechar as portas com o UxPlay liberado")
    os.unlink(os.path.join(ufw, "user.rules"))
    check(m.firewall_blocks() is False, "big-wm-airplay: regras ilegíveis não viram aviso inventado")
    # Sem o pacote avahi, Configurar rede... (que só liga o serviço) não aparece.
    bindir = os.path.join(tmp, "bin")
    os.makedirs(bindir)
    script(os.path.join(bindir, "uxplay"), "#!/bin/sh\n")
    saved = os.environ["PATH"]
    os.environ["PATH"] = bindir
    try:
        lines, need = m.Window.problems(None)
    finally:
        os.environ["PATH"] = saved
    check(not need and any("avahi" in line for line in lines),
          "big-wm-airplay: sem o avahi instalado: %r" % ((lines, need),))

    srv = socket.socket()
    srv.bind(("127.0.0.1", 0))
    srv.listen(1)
    check(m.established_peers(os.getpid()) == set(), "big-wm-airplay: só LISTEN não é conexão")
    cli = socket.create_connection(srv.getsockname())
    conn, _ = srv.accept()
    check(len(m.established_peers(os.getpid())) >= 1, "big-wm-airplay: conexão TCP estabelecida não vista")
    for s in (cli, conn, srv):
        s.close()


def test_hp(tmp):
    bindir = os.path.join(tmp, "hpbin")
    os.makedirs(bindir)
    script(os.path.join(bindir, "python"), "#!/bin/sh\nexit 1\n")  # sem PyQt5
    script(os.path.join(bindir, "hp-toolbox"), "#!/bin/sh\necho toolbox-aberto\n")
    env = dict(os.environ, PATH=bindir + ":/usr/bin")
    m = load("session/bin/big-wm-hp")
    saved = os.environ["PATH"]
    os.environ["PATH"] = env["PATH"]
    try:
        check(m.pyqt5_present() is False, "big-wm-hp: PyQt5 ausente não detectado")
        script(os.path.join(bindir, "python"), "#!/bin/sh\nexit 0\n")
        check(m.pyqt5_present() is True, "big-wm-hp: PyQt5 presente não detectado")
    finally:
        os.environ["PATH"] = saved
    out = subprocess.run([sys.executable, "-I", "session/bin/big-wm-hp", "toolbox"], env=env,
                         capture_output=True, text=True, timeout=30, check=False)
    check(out.stdout.strip() == "toolbox-aberto", "big-wm-hp: com PyQt5 executa o hp-toolbox (%r)" % out.stdout)


def main():
    with tempfile.TemporaryDirectory() as tmp:
        for name, test in (("scrcpy", test_scrcpy), ("airplay", test_airplay),
                           ("hp", test_hp)):
            sub = os.path.join(tmp, name)
            os.makedirs(sub)
            test(sub)
    for msg in FAILURES:
        print(msg, file=sys.stderr)
    return 1 if FAILURES else 0


if __name__ == "__main__":
    sys.exit(main())
