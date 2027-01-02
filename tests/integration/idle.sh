#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# big-wm-idle (inatividade): num Xvfb e num wlmaker headless próprios, com
# barramento, HOME e $XDG_RUNTIME_DIR temporários (nunca a sessão de quem
# roda o teste):
#  X11      o LockAfter vira o tempo do protetor de tela do X; um pedido
#           (org.freedesktop.ScreenSaver.Inhibit) segura o protetor além do
#           prazo; ao soltar, a contagem recomeça do zero; um programa que
#           sai sem UnInhibit solta; o controle (eventos evdev num pipe)
#           segura; Gamepad=false, Inhibit=false e LockAfter=0 valem ao vivo.
#  Wayland  (wlmaker com ScreenLock.SettingsFile) o mesmo arquivo dá o tempo
#           do bloqueio; um pedido segura; ao soltar, não bloqueia na hora.
#  Escurecimento (Fade, LockAfter=33): X11, o protetor ativa aos 3 s, a
#           gama cai e volta com atividade, sem Fade o protetor ativa no
#           prazo; Wayland, o aviso do ext-idle-notify aos 3 s pega a gama dos
#           monitores e um pedido a devolve, sem bloquear.
#  Bloqueio, monitor e suspensão: X11, o big-wm-idle chama o big-wm-lock
#           --idle e o Suspend do logind (de mentira, no barramento do teste)
#           a partir da ativação do protetor; atividade cancela; Wayland, o
#           logind recebe o Suspend e o monitor nunca é desligado (no wlroots
#           um monitor desligado some, como desconectado: o wlmaker caiu).
#
# uso: idle.sh <big-wm-idle>   (WLMAKER=... para outro wlmaker)
set -u
here=$(cd "${0%/*}" && pwd)
idle=$(cd "${1%/*}" && pwd)/${1##*/}
wlmaker=${WLMAKER:-$(command -v wlmaker || true)}
for t in dbus-daemon python3; do
	command -v "$t" >/dev/null || { echo "idle: sem $t, pulado" >&2; exit 77; }
done
python3 -I -c 'from gi.repository import Gio' 2>/dev/null || { echo "idle: sem python-gobject, pulado" >&2; exit 77; }

dir=$(mktemp -d)
pids=()
cleanup() {
	[ "${#pids[@]}" -gt 0 ] && kill "${pids[@]}" 2>/dev/null
	wait 2>/dev/null
	rm -rf "$dir"
}
trap cleanup EXIT
mkdir -p "$dir/rt" "$dir/home/.config/big-wm" "$dir/safebin"
chmod 700 "$dir/rt"
# Nada do sistema de verdade: nem desligar, nem o systemd do usuário.
for c in systemctl loginctl reboot poweroff halt shutdown systemd-run dbus-update-activation-environment \
	big-wm-session-ctl; do
	printf '#!/bin/sh\nexit 1\n' >"$dir/safebin/$c"
	chmod +x "$dir/safebin/$c"
done
# O bloqueio de mentira só anota; com o arquivo menu (um menu aberto segura o
# teclado), ele falha depois dos segundos escritos no arquivo.
cat >"$dir/safebin/big-wm-lock" <<EOF2
#!/bin/sh
echo "big-wm-lock \$*" >>"$dir/lock.log"
[ -e "$dir/menu" ] || exit 0
sleep "\$(cat "$dir/menu")"
exit 1
EOF2
chmod +x "$dir/safebin/big-wm-lock"
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET
export HOME=$dir/home XDG_CONFIG_HOME=$dir/home/.config XDG_RUNTIME_DIR=$dir/rt PATH=$dir/safebin:$PATH
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent BIG_WM_LOCK_GAMEPAD=0
cat >"$dir/bus.conf" <<EOF
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-BUS Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig><type>session</type><listen>unix:dir=$dir/rt</listen>
<policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>
EOF
# Endereço e PID em arquivos: o daemon (--fork) herdaria o pipe de um $(...)
# e o teste esperaria por ele.
dbus-daemon --config-file="$dir/bus.conf" --fork --print-address=3 --print-pid=4 \
	3>"$dir/bus.addr" 4>"$dir/bus.pid" </dev/null >/dev/null 2>&1 ||
	{ echo "idle: o dbus-daemon não subiu, pulado" >&2; exit 77; }
pids+=("$(cat "$dir/bus.pid")")
DBUS_SESSION_BUS_ADDRESS=$(head -n1 "$dir/bus.addr")
export DBUS_SESSION_BUS_ADDRESS
# Um logind de mentira no mesmo barramento (o "de sistema" do teste): anota
# os pedidos de suspensão.
DBUS_SYSTEM_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS
python3 -I - "$dir/suspend.log" <<'PYEOF' &
import sys
from gi.repository import Gio, GLib
xml = ("<node><interface name='org.freedesktop.login1.Manager'><method name='Suspend'>"
       "<arg type='b' direction='in'/></method></interface></node>")
iface = Gio.DBusNodeInfo.new_for_xml(xml).interfaces[0]
def call(conn, sender, path, i, method, params, inv):
    with open(sys.argv[1], "a") as f:
        f.write("Suspend\n")
    inv.return_value(None)
def acquired(conn, name):
    conn.register_object("/org/freedesktop/login1", iface, call, None, None)
Gio.bus_own_name(Gio.BusType.SYSTEM, "org.freedesktop.login1", 0, acquired, None, None)
GLib.MainLoop().run()
PYEOF
pids+=($!)

bad=0
fail() {
	echo "FALHOU: $*" >&2
	bad=$((bad + 1))
}
conf() { # grava o idle.conf como a janela grava (renomeando por cima)
	printf '[Idle]\n%s\n' "$*" | tr ' ' '\n' >"$dir/home/.config/big-wm/idle.conf.new"
	mv "$dir/home/.config/big-wm/idle.conf.new" "$dir/home/.config/big-wm/idle.conf"
}
# Um programa que pede a tela ligada: segura por $1 s; "uninhibit" termina o
# pedido e espera mais $3 s; "exit" sai sem terminar; "show" também, mas
# escreve o cookie do pedido logo que o recebe. O "uninhibit" escreve
# "pedido" quando o pedido vale e "fim MS" com a
# hora em que mandou terminar.
client() {
	python3 -I - "$@" <<'EOF'
import sys, time
from gi.repository import Gio, GLib
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
def call(m, args, t):
    return bus.call_sync("org.freedesktop.ScreenSaver", "/org/freedesktop/ScreenSaver",
                         "org.freedesktop.ScreenSaver", m, args,
                         GLib.VariantType(t) if t else None, 0, 20000, None)
c = call("Inhibit", GLib.Variant("(ss)", ("idle-test", "video")), "(u)")[0]
if sys.argv[2] == "show":
    print(c, flush=True)
elif sys.argv[2] == "uninhibit":
    print("pedido", flush=True)
time.sleep(float(sys.argv[1]))
if sys.argv[2] == "uninhibit":
    end = int(time.time() * 1000)
    call("UnInhibit", GLib.Variant("(u)", (c,)), None)
    print("fim", end, flush=True)
    time.sleep(float(sys.argv[3]))
EOF
}
pad() { # eventos evdev (tipo código valor ...) no pipe do controle de teste
	python3 -I -c 'import struct, sys
f = open(sys.argv[1], "wb", buffering=0)
a = [int(x, 0) for x in sys.argv[2:]]
for i in range(0, len(a), 3):
    f.write(struct.pack("llHHi", 0, 0, a[i], a[i + 1], a[i + 2]) + struct.pack("llHHi", 0, 0, 0, 0, 0))' "$dir/pad" "$@"
}
mkfifo "$dir/pad"
exec 7<>"$dir/pad"
start_idle() {
	BIG_WM_IDLE_TEST_PAD_FD=7 "$idle" --verbose 2>>"$dir/idle.log" &
	ipid=$!
	pids+=("$ipid")
	for _ in $(seq 50); do
		python3 -I -c 'from gi.repository import Gio
b = Gio.bus_get_sync(Gio.BusType.SESSION)
r = b.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner",
                __import__("gi.repository.GLib", fromlist=["GLib"]).Variant("(s)", ("org.freedesktop.ScreenSaver",)),
                None, 0, 1000, None)
raise SystemExit(0 if r[0] else 1)' 2>/dev/null && return 0
		sleep 0.1
	done
	fail "big-wm-idle não atendeu o org.freedesktop.ScreenSaver: $(tail -n3 "$dir/idle.log")"
	return 1
}
stop_idle() {
	kill -TERM "$ipid" 2>/dev/null
	for _ in $(seq 30); do kill -0 "$ipid" 2>/dev/null || break; sleep 0.1; done
	kill -0 "$ipid" 2>/dev/null && { fail "big-wm-idle não saiu com SIGTERM"; kill -9 "$ipid"; }
	wait "$ipid" 2>/dev/null
}

# == X11 ====================================================================
xvfb=${BIG_WM_TEST_XVFB:-$(command -v Xvfb || true)}
ran=0
if [ -n "$xvfb" ] && command -v xset >/dev/null && cc -o "$dir/xssq" -x c - -lX11 -lXss 2>/dev/null <<'EOF'
#include <X11/Xlib.h>
#include <X11/extensions/scrnsaver.h>
#include <stdio.h>
int main(void) {
    Display *d = XOpenDisplay(NULL);
    if (!d) return 1;
    XScreenSaverInfo *i = XScreenSaverAllocInfo();
    XScreenSaverQueryInfo(d, DefaultRootWindow(d), i);
    puts(i->state == ScreenSaverOn ? "on" : "off");
    return 0;
}
EOF
then
	ran=1
	n=90
	while [ -e "/tmp/.X11-unix/X$n" ] || [ -e "/tmp/.X$n-lock" ]; do n=$((n + 1)); done
	"$here/xvfb" ":$n" -noreset -nolisten tcp -screen 0 640x480x24 >/dev/null 2>&1 &
	xpid=$!
	pids+=("$xpid")
	for _ in $(seq 50); do [ -e "/tmp/.X11-unix/X$n" ] && break; sleep 0.1; done
	export DISPLAY=:$n XDG_SESSION_TYPE=x11
	saver() { # descrição on|off
		local s
		s=$("$dir/xssq")
		[ "$s" = "$2" ] || fail "X11: $1: protetor $s (esperado $2)"
	}
	conf LockAfter=3 Gamepad=true Inhibit=true
	if start_idle; then
		xset q | grep -q 'timeout:  3 .*cycle:  0' ||
			fail "X11: LockAfter=3 não virou o tempo do protetor (ciclo 0): $(xset q | grep timeout)"
		sleep 3.5
		saver "sem atividade, 3,5 s com prazo de 3 s" on
		# Os ScreenSaverNotify, que o xss-lock recebe (ele bloqueia no ON):
		# nenhum ON durante o pedido nem quando ele acaba, só o prazo depois.
		ssmon=
		cc -o "$dir/ssmon" -x c - -lX11 -lXss 2>/dev/null <<'EOF2' && ssmon=$dir/ssmon
#define _GNU_SOURCE
#include <X11/Xlib.h>
#include <X11/extensions/scrnsaver.h>
#include <stdio.h>
#include <time.h>
int main(void) {
    Display *d = XOpenDisplay(NULL);
    int ev, er;
    if (!d || !XScreenSaverQueryExtension(d, &ev, &er)) return 1;
    XScreenSaverSelectInput(d, DefaultRootWindow(d), ScreenSaverNotifyMask);
    XSync(d, False);
    puts("pronto");
    fflush(stdout);
    for (;;) {
        XEvent e;
        XNextEvent(d, &e);
        if (e.type == ev + ScreenSaverNotify && ((XScreenSaverNotifyEvent *)&e)->state == ScreenSaverOn) {
            struct timespec t;
            clock_gettime(CLOCK_BOOTTIME, &t);
            printf("ON %lld\n", (long long)t.tv_sec * 1000 + t.tv_nsec / 1000000);
            fflush(stdout);
        }
    }
}
EOF2
		ms() { awk '{printf "%d\n", $1 * 1000}' /proc/uptime; }
		if [ -n "$ssmon" ]; then
			"$ssmon" >"$dir/ss.log" &
			pids+=($!)
			for _ in $(seq 30); do grep -q pronto "$dir/ss.log" 2>/dev/null && break; sleep 0.1; done
		fi
		xset s reset
		client 6 uninhibit 0 &
		cpid=$!
		sleep 4.5
		saver "com um pedido, 4,5 s" off
		wait "$cpid"
		t_end=$(ms)
		sleep 1
		saver "logo depois do UnInhibit (a contagem recomeça)" off
		sleep 2.5
		saver "3,5 s depois do UnInhibit" on
		if [ -n "$ssmon" ]; then
			kill "${pids[-1]}" 2>/dev/null
			first_on=$(awk '/^ON/ {print $2; exit}' "$dir/ss.log")
			# CLOCK_BOOTTIME e /proc/uptime contam do boot: a diferença é o
			# atraso do ON depois do fim do pedido.
			if [ -z "$first_on" ]; then
				fail "X11: nenhum ScreenSaverNotify ON depois do prazo"
			elif [ $((first_on - t_end)) -lt 2500 ]; then
				fail "X11: ScreenSaverNotify ON $((first_on - t_end)) ms depois do fim do pedido (o xss-lock bloquearia antes do prazo)"
			fi
		fi
		xset s reset
		client 1.5 exit
		sleep 0.5
		saver "o programa saiu sem UnInhibit" off
		sleep 3.5
		saver "3,5 s depois do programa sair" on
		# Só quem pediu termina o pedido: o UnInhibit de outro programa com
		# o cookie dele não solta a tela.
		xset s reset
		client 5 show >"$dir/cookie" &
		cpid=$!
		for _ in $(seq 200); do [ -s "$dir/cookie" ] && break; sleep 0.1; done
		xset s reset # num computador ocupado o pedido pode demorar mais que o prazo
		python3 -I -c 'import sys
from gi.repository import Gio, GLib
Gio.bus_get_sync(Gio.BusType.SESSION).call_sync("org.freedesktop.ScreenSaver", "/org/freedesktop/ScreenSaver",
    "org.freedesktop.ScreenSaver", "UnInhibit", GLib.Variant("(u)", (int(sys.argv[1]),)), None, 0, 3000, None)' \
			"$(cat "$dir/cookie")" || fail "X11: UnInhibit de outro programa respondeu com erro"
		sleep 4
		saver "UnInhibit de outro programa (o pedido continua)" off
		wait "$cpid"
		xset s reset
		pad 3 0 900 # ruído do analógico perto do centro
		sleep 3.5
		saver "só ruído do analógico" on
		xset s reset
		pad 1 0x130 1 1 0x130 0 # botão A
		sleep 5
		saver "botão do controle há 5 s" off
		conf LockAfter=3 Gamepad=false Inhibit=true
		sleep 0.7
		saver "Gamepad=false solta o controle" off
		sleep 3.3
		saver "Gamepad=false, 4 s depois" on
		conf LockAfter=0 Gamepad=false
		sleep 0.7
		xset q | grep -q 'timeout:  0 ' || fail "X11: LockAfter=0 não desligou o protetor"
		conf LockAfter=3 Inhibit=false Gamepad=false
		sleep 0.7
		xset s reset
		client 4 uninhibit 0 &
		cpid=$!
		sleep 3.6
		saver "Inhibit=false: pedido ignorado" on
		wait "$cpid"
		# Escurecimento: a gama do CRTC (o Xvfb começa com zeros: uma linear
		# antes) cai depois da ativação e volta com atividade.
		if cc -o "$dir/gam" -x c - -lX11 -lXrandr 2>/dev/null <<'EOF2'
#include <X11/Xlib.h>
#include <X11/extensions/Xrandr.h>
#include <stdio.h>
int main(int argc, char **argv) {
    (void)argv;
    Display *d = XOpenDisplay(NULL);
    if (!d) return 1;
    XRRScreenResources *r = XRRGetScreenResourcesCurrent(d, DefaultRootWindow(d));
    if (!r || r->ncrtc < 1) return 1;
    XRRCrtcGamma *g = XRRGetCrtcGamma(d, r->crtcs[0]);
    if (!g || g->size < 2) return 1;
    if (argc > 1) {
        for (int i = 0; i < g->size; i++) g->red[i] = g->green[i] = g->blue[i] = i * 65535 / (g->size - 1);
        XRRSetCrtcGamma(d, r->crtcs[0], g);
        XSync(d, False);
    }
    printf("%u\n", g->red[g->size - 1]);
    return 0;
}
EOF2
		then
			"$dir/gam" linear >/dev/null
			conf LockAfter=33 Gamepad=false Inhibit=true Fade=true
			sleep 0.7
			xset q | grep -q 'timeout:  3 .*cycle:  0' ||
				fail "X11: Fade com LockAfter=33: esperado protetor aos 3 s: $(xset q | grep timeout)"
			xset s reset
			sleep 4.5
			g=$("$dir/gam")
			[ "${g:-65535}" -lt 65000 ] || fail "X11: 1,5 s depois da ativação a gama não caiu ($g)"
			xset s reset
			sleep 0.4
			g=$("$dir/gam")
			[ "$g" = 65535 ] || fail "X11: a atividade não devolveu a gama ($g)"
			conf LockAfter=33 Gamepad=false Inhibit=true Fade=false
			sleep 0.7
			xset q | grep -q 'timeout:  33 .*cycle:  0' ||
				fail "X11: Fade=false: esperado protetor aos 33 s com ciclo 0: $(xset q | grep timeout)"
		fi
		# Bloqueio aos 6 s e suspensão aos 8 s, escurecendo por 5 s antes
		# (o protetor ativa a 1 s); atividade no meio cancela os dois.
		conf LockAfter=6 ScreenOff=0 SuspendAfter=8 Fade=true FadeSeconds=5 Gamepad=false Inhibit=true
		sleep 0.7
		xset q | grep -q 'timeout:  1 ' || fail "X11: protetor no começo do escurecimento (1 s): $(xset q | grep timeout)"
		: >"$dir/lock.log"
		: >"$dir/suspend.log"
		xset s reset
		sleep 4
		# Usando o computador dos 4 aos 9 s (escurecia desde 1 s).
		for _ in $(seq 10); do
			xset s reset
			sleep 0.5
		done
		[ -s "$dir/lock.log" ] && fail "X11: bloqueou com atividade desde os 4 s: $(cat "$dir/lock.log")"
		[ -s "$dir/suspend.log" ] && fail "X11: suspendeu com atividade desde os 4 s"
		xset s reset
		sleep 9
		grep -qx 'big-wm-lock --idle' "$dir/lock.log" || fail "X11: sem o big-wm-lock --idle aos 6 s: $(cat "$dir/lock.log")"
		grep -q Suspend "$dir/suspend.log" || fail "X11: sem o Suspend do logind aos 8 s"
		# O bloqueador que não abriu é tentado de novo enquanto a tela está
		# parada, e não depois de alguém voltar.
		conf LockAfter=3 ScreenOff=0 SuspendAfter=0 Fade=false Gamepad=false Inhibit=true
		sleep 0.7
		: >"$dir/lock.log"
		echo 0 >"$dir/menu"
		xset s reset
		sleep 20
		rm "$dir/menu"
		[ "$(tr '\n' '|' <"$dir/lock.log")" = 'big-wm-lock --idle|big-wm-lock --idle again|' ] ||
			fail "X11: bloqueio que não abriu, esperado um de novo em 15 s: $(cat "$dir/lock.log")"
		# O bloqueador demora a desistir: falha quando a pessoa já voltou. O
		# ponteiro, e não o "xset s reset": este manda um OFF a cada vez, que
		# cancela qualquer nova tentativa.
		if command -v xdotool >/dev/null; then
			echo 2 >"$dir/menu"
			: >"$dir/lock.log"
			xset s reset
			sleep 4
			for i in $(seq 20); do
				xdotool mousemove "$((100 + i))" 100
				sleep 1
			done
			[ "$(cat "$dir/lock.log")" = 'big-wm-lock --idle' ] ||
				fail "X11: tentou bloquear de novo com alguém usando: $(cat "$dir/lock.log")"
		else
			echo "idle: sem xdotool: o teste do bloqueio depois que alguém volta pulado" >&2
		fi
		rm -f "$dir/menu"
		conf LockAfter=6 ScreenOff=0 SuspendAfter=8 Fade=true FadeSeconds=5 Gamepad=false Inhibit=true
		sleep 0.7
		# Um pedido que chega com a tela já escurecendo (o protetor ativo) tira
		# os prazos: suspender o protetor do X não o desativa.
		: >"$dir/lock.log"
		: >"$dir/suspend.log"
		xset s reset
		sleep 2
		client 9 uninhibit 0 &
		cpid=$!
		sleep 8
		[ -s "$dir/lock.log" ] && fail "X11: bloqueou durante um pedido que chegou no escurecimento: $(cat "$dir/lock.log")"
		[ -s "$dir/suspend.log" ] && fail "X11: suspendeu durante um pedido que chegou no escurecimento"
		wait "$cpid"
		# Preferências trocadas com o protetor já ativo (o XSetScreenSaver não o
		# desativa): a contagem recomeça e o bloqueio vem no novo prazo.
		xset s reset
		sleep 2
		: >"$dir/lock.log"
		conf LockAfter=6 ScreenOff=20 SuspendAfter=0 Fade=true FadeSeconds=5 Gamepad=false Inhibit=true
		sleep 7.5
		grep -qx 'big-wm-lock --idle' "$dir/lock.log" ||
			fail "X11: sem bloqueio depois de trocar as preferências com o protetor ativo: $(cat "$dir/lock.log")"
		# Com DPMS (Xorg; o Xvfb não tem), o monitor no mesmo tempo do
		# protetor: o protetor ativa 1 s antes e o bloqueio vem no prazo.
		if xset q | grep -q 'DPMS is'; then
			: >"$dir/lock.log"
			conf LockAfter=3 ScreenOff=3 SuspendAfter=0 Fade=false Gamepad=false Inhibit=true
			sleep 0.7
			xset q | grep -q 'timeout:  2 ' || fail "X11: com DPMS aos 3 s o protetor devia ativar aos 2 s: $(xset q | grep timeout)"
			xset s reset
			sleep 4.5
			grep -qx 'big-wm-lock --idle' "$dir/lock.log" ||
				fail "X11: DPMS no tempo do bloqueio: sem o big-wm-lock --idle aos 3 s: $(cat "$dir/lock.log")"
			xset dpms force on
		else
			echo "idle: sem DPMS no servidor X: o teste do monitor no tempo do bloqueio pulado" >&2
		fi
		# SimulateUserActivity segura a tela também com o controle desligado.
		conf LockAfter=3 ScreenOff=0 SuspendAfter=0 Fade=false Gamepad=false Inhibit=true
		sleep 0.7
		xset s reset
		python3 -I -c 'from gi.repository import Gio
Gio.bus_get_sync(Gio.BusType.SESSION).call_sync("org.freedesktop.ScreenSaver", "/org/freedesktop/ScreenSaver",
    "org.freedesktop.ScreenSaver", "SimulateUserActivity", None, None, 0, 3000, None)'
		sleep 3.5
		saver "SimulateUserActivity com Gamepad=false, 3,5 s depois" off
		stop_idle
	fi
	kill "$xpid" 2>/dev/null
	wait "$xpid" 2>/dev/null
	unset DISPLAY
else
	echo "idle: sem Xvfb, xset ou libXss: parte X11 pulada" >&2
fi

# == Wayland ================================================================
# Só com um wlmaker que lê o ScreenLock.SettingsFile (LockAfter=) e recomeça
# a contagem quando o último inibidor acaba.
# E que aceita o Config.plist.in: um sem AppKey recusa a configuração inteira.
if [ -n "$wlmaker" ] && grep -qa 'LockAfter=' "$wlmaker" && grep -qa 'AppKey' "$wlmaker" && [ -r "$here/../../data/wlmaker/Config.plist.in" ]; then
	ran=1
	sed -e '/^    ScreenLock = {/,/^    };/c\    ScreenLock = {\n        IdleSeconds = 600;\n        Command = "/usr/bin/touch '"$dir"'/locked";\n        SettingsFile = "~/.config/big-wm/idle.conf";\n    };' \
		-e '/^    Autostart = (/,/^    );/c\    Autostart = ();' \
		"$here/../../data/wlmaker/Config.plist.in" | sed -e "s/@XKB_LAYOUT@/us/" -e "s/@XKB_[A-Z]*@//g" -e "s/@ACUTE_CEDILLA@/Never/" >"$dir/Config.plist"
	conf LockAfter=0
	WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 \
		"$wlmaker" --config_file="$dir/Config.plist" --log_to_stderr >"$dir/wlmaker.log" 2>&1 &
	pids+=($!)
	sock=
	for _ in $(seq 100); do
		sock=$(find "$dir/rt" -maxdepth 1 -name 'wayland-[0-9]*' ! -name '*.lock' | head -1)
		[ -n "$sock" ] && break
		sleep 0.1
	done
	if [ -z "$sock" ]; then
		fail "Wayland: o wlmaker headless não subiu: $(tail -n3 "$dir/wlmaker.log")"
	else
		export WAYLAND_DISPLAY=$sock XDG_SESSION_TYPE=wayland
		locked() { # descrição sim|não
			local got=não
			[ -e "$dir/locked" ] && got=sim
			[ "$got" = "$2" ] || fail "Wayland: $1: bloqueado=$got (esperado $2)"
		}
		if start_idle; then
			# O prazo de 3 s só vale com o pedido já feito, e conta do fim dele
			# pelo relógio do programa: um computador ocupado atrasa os dois.
			client 5 uninhibit 0 >"$dir/client.log" &
			cpid=$!
			for _ in $(seq 200); do grep -q pedido "$dir/client.log" && break; sleep 0.1; done
			conf LockAfter=3
			wait "$cpid"
			for _ in $(seq 150); do [ -e "$dir/locked" ] && break; sleep 0.1; done
			locked "até 15 s depois do UnInhibit" sim
			released=$(sed -n 's/^fim //p' "$dir/client.log")
			at=$(LC_ALL=C stat -c %.3Y "$dir/locked" 2>/dev/null | tr -d .)
			if [ -z "$released" ]; then
				fail "Wayland: o pedido não terminou com o UnInhibit"
			elif [ -n "$at" ] && [ $((at - released)) -lt 2500 ]; then
				fail "Wayland: bloqueou $((at - released)) ms depois do UnInhibit (esperado: 3000)"
			fi
			stop_idle
			# Escurecimento: o aviso aos 3 s (o bloqueio seria aos 33 s).
			rm -f "$dir/locked"
			conf LockAfter=33 Fade=true
			: >"$dir/idle.log"
			# Brilho médio da tela (grim, PPM): o headless com pixman recusa a
			# gama, então é a camada translúcida que escurece.
			shot() {
				command -v grim >/dev/null || { echo -; return; }
				grim -t ppm "$dir/shot.ppm" 2>/dev/null || { echo -; return; }
				python3 -I -c 'import sys
d = open(sys.argv[1], "rb").read()
w, h = (int(x) for x in d[:64].split()[1:3])
p = d[len(d) - w * h * 3:][::97]
print(sum(p) * 100 // (len(p) * 255))' "$dir/shot.ppm"
			}
			before=$(shot)
			if start_idle; then
				sleep 9
				grep -q 'escurecendo' "$dir/idle.log" || fail "Wayland: sem o aviso do ext-idle-notify aos 3 s"
				grep -Eq 'gama de [0-9]+ pontos|camada translúcida' "$dir/idle.log" ||
					fail "Wayland: nem a gama nem a camada escureceram um monitor"
				during=$(shot)
				if [ "$before" != - ] && [ "$during" != - ] && [ "$before" -gt 10 ]; then
					[ "$during" -lt $((before * 90 / 100)) ] ||
						fail "Wayland: 6 s escurecendo, a tela não escureceu (brilho $before% -> $during%)"
				fi
				client 1 uninhibit 0
				grep -q 'brilho de volta' "$dir/idle.log" || fail "Wayland: um pedido não devolveu o brilho"
				after=$(shot)
				[ "$after" = "$before" ] || fail "Wayland: depois do pedido o brilho não voltou ($before% -> $after%)"
				locked "escurecendo, LockAfter=33" não
				stop_idle
			fi
			# Suspensão aos 8 s; o ScreenOff (6 s) não desliga o monitor no
			# Wayland.
			conf LockAfter=0 ScreenOff=6 SuspendAfter=8 Fade=true FadeSeconds=5
			: >"$dir/suspend.log"
			if start_idle; then
				sleep 9.5
				grep -q 'Output power' "$dir/wlmaker.log" &&
					fail "Wayland: o monitor foi desligado: $(grep -i 'output power' "$dir/wlmaker.log" | tail -2)"
				grep -q Suspend "$dir/suspend.log" || fail "Wayland: sem o Suspend do logind aos 8 s"
				locked "LockAfter=0" não
				stop_idle
			fi
		fi
	fi
else
	echo "idle: sem um wlmaker com ScreenLock.SettingsFile (LockAfter=) e AppKey: parte Wayland pulada" >&2
fi

[ "$ran" = 1 ] || { echo "idle: sem Xvfb e sem wlmaker, pulado" >&2; exit 77; }
if [ "$bad" -gt 0 ]; then
	echo "--- big-wm-idle" >&2
	tail -n 30 "$dir/idle.log" >&2
	exit 1
fi
echo "idle: tudo certo"
