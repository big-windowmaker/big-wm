#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# big-wm-keyboard num perfil que já existia: entra uma vez, guarda cópia,
# respeita o que o usuário mudou, o undo devolve os arquivos iguais e um
# wlmaker sem as ações novas não recebe nenhuma. Também as regras por
# aplicativo, a sugestão do pacote big-wm-sun-type6 e o layout do X11.
#
#   tests/sun-type6/profile.sh     na raiz do repositório; sai com 1 se falhar

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export LC_ALL=C.UTF-8 PYTHONDONTWRITEBYTECODE=1 BIGWM_LIBDIR=$PWD/session/lib BIG_WM_DATADIR=$PWD/data
unset WAYLAND_DISPLAY XCOMPOSEFILE XDG_CONFIG_HOME WMAKER_USER_ROOT
mkdir -p "$tmp/bin"
printf '#!/bin/sh\n:\n' >"$tmp/bin/logger"; chmod +x "$tmp/bin/logger"
PATH=$tmp/bin:$PATH
echo "ForceCloseSelect AppKey" >"$tmp/wlmaker-novo"
echo "ForceCloseSelect" >"$tmp/wlmaker-velho"

status=0
check() {
	if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FALHA: $1: esperado '$3', obtido '$2'" >&2; status=1; fi
}
kb() { HOME=$home LC_ALL=${lang:-pt_BR.UTF-8} BIGWM_WLMAKER=$tmp/wlmaker-${wl:-novo} session/bin/big-wm-keyboard "$@" 2>/dev/null; }
sums() { (cd "$home" && find . -type f ! -name '*.bak-*' ! -path './.config/big-wm/*' -exec sha256sum {} + | sort -k2); }
value() { # arquivo dialeto dicionário chave
	python3 -I - "$@" <<'P'
import sys
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
sys.dont_write_bytecode = True
l = SourceFileLoader("p", "session/lib/big-wm-plist"); p = module_from_spec(spec_from_loader("p", l)); l.exec_module(p)
v = p.loads(open(sys.argv[1]).read(), sys.argv[2])
for k in sys.argv[3:]:
    v = v.get(k) if isinstance(v, dict) else None
print(" ".join(v) if isinstance(v, list) and all(isinstance(i, str) for i in v) else v)
P
}

# O perfil de antes desta versão: os atalhos de volume e brilho antigos, um
# deles mudado pelo usuário, e Undo usado para outra coisa.
profile() {
	home=$tmp/$1
	mkdir -p "$home/.config/wlmaker" "$home/GNUstep/Defaults"
	cat >"$home/.config/wlmaker/Config.plist" <<'P'
// Meu comentário.
{
    Keyboard = {
        XkbRMLVO = { Rules = "evdev"; Model = "pc105"; Layout = "us"; Variant = "intl"; Options = "ctrl:nocaps"; };
        Repeat = { Delay = 300; Rate = 25; };
    };
    KeyBindings = {
        "Logo+L" = LockScreen;
        "undo" = (ShellExecute, "meu-comando");
        "XF86MonBrightnessDown" = (ShellExecute, "brightnessctl set 5%-");
        "XF86MonBrightnessUp" = (ShellExecute, "brightnessctl set +5%");
        "XF86AudioRaiseVolume" = (ShellExecute, "wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+");
        "XF86AudioLowerVolume" = (ShellExecute, "wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%-"); // passo menor
        "XF86AudioMute" = (ShellExecute, "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle");
    };
}
P
	chmod 600 "$home/.config/wlmaker/Config.plist"
	cat >"$home/GNUstep/Defaults/WindowMaker" <<'P'
{
  FocusMode = sloppy;
  RootMenuKey = F12;
  CloseKey = Find;
}
P
	printf '(Menu, ("Help", SHORTCUT, "XF86AudioPlay", EXEC, "meu-tocador"))\n' >"$home/GNUstep/Defaults/WMRootMenu"
	cfg=$home/.config/wlmaker/Config.plist wm=$home/GNUstep/Defaults/WindowMaker
}

profile a
before=$(sums)
kb migrate x11; kb migrate wayland
check "wlmaker: tecla nova" "$(value "$cfg" wlmaker KeyBindings XF86Copy)" "AppKey Copy"
check "wlmaker: lua bloqueia" "$(value "$cfg" wlmaker KeyBindings XF86ScreenSaver)" LockScreen
check "wlmaker: volume do padrão anterior trocado" "$(value "$cfg" wlmaker KeyBindings XF86AudioRaiseVolume)" "ShellExecute big-wm-media volume up Repeat"
check "wlmaker: volume do usuário fica" "$(value "$cfg" wlmaker KeyBindings XF86AudioLowerVolume)" "ShellExecute wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%-"
check "wlmaker: tecla do usuário fica" "$(value "$cfg" wlmaker KeyBindings undo) $(value "$cfg" wlmaker KeyBindings Undo)" "ShellExecute meu-comando None"
check "wlmaker: opções do usuário ficam" "$(value "$cfg" wlmaker Keyboard XkbRMLVO Options)" ctrl:nocaps
check "wlmaker: Compose só no Sun" "$(value "$cfg" wlmaker Keyboard Devices)" "[{'Match': '0430:0005', 'AddOptions': 'compose:menu,eurosign:4'}]"
check "wlmaker: cedilha no Chromium" "$(value "$cfg" wlmaker Keyboard AcuteCedilla)" Chromium
check "wlmaker: comentários e permissões ficam" "$(head -1 "$cfg") $(stat -c %a "$cfg")" "// Meu comentário. 600"
check "wlmaker: válido" "$(python3 -I tests/plistcheck.py "$cfg" >/dev/null 2>&1; echo $?)" 0
check "X11: tecla nova" "$(value "$wm" wings CommandKeys XF86Copy)" "big-wm-app-key Copy Release"
check "X11: atalho do usuário fica (Find, XF86AudioPlay)" "$(value "$wm" wings CommandKeys Find) $(value "$wm" wings CommandKeys XF86AudioPlay)" "None None"
check "X11: título de menu não é atalho (Help)" "$(value "$wm" wings CommandKeys Help)" "big-wm-app-key Help Release"
check "X11: válido" "$(python3 -I tests/plistcheck.py --wings "$wm" >/dev/null 2>&1; echo $?)" 0
check "uma cópia de cada arquivo" "$(find "$home" -name '*.bak-*' | wc -l)" 2
check "a cópia é o original" "$(sha256sum <"$(echo "$cfg".bak-*)")" "$(grep Config.plist <<<"$before" | sed 's/ .*/  -/')"
check ".XCompose criado" "$(grep -c ccedilla "$home/.XCompose")" 3

once=$(sums)
kb migrate x11; kb migrate wayland; kb migrate wayland
check "repetida, não muda nada" "$(sums)" "$once"
check "repetida, sem cópia nova" "$(find "$home" -name '*.bak-*' | wc -l)" 2

# Quem apaga uma tecla depois não a vê voltar no próximo login.
sed -i '/"XF86Cut"/d' "$cfg"; kb migrate wayland
check "tecla apagada não volta" "$(value "$cfg" wlmaker KeyBindings XF86Cut)" None
kb apply; check "apply a põe de volta" "$(value "$cfg" wlmaker KeyBindings XF86Cut)" "AppKey Cut"

kb undo
check "undo devolve os arquivos iguais" "$(sums)" "$before"
kb migrate x11; kb migrate wayland
check "depois do undo o login não põe de novo" "$(sums)" "$before"
kb apply; check "apply depois do undo" "$(sums | wc -l)" "$(wc -l <<<"$once")"

# Um valor nosso mudado pelo usuário fica no undo.
sed -i 's/"XF86Open" = (AppKey, Open);/"XF86Open" = (ShellExecute, "meu-abrir");/' "$cfg"
echo "# minha linha" >>"$home/.XCompose"
kb undo
check "undo: o que o usuário mudou fica" "$(value "$cfg" wlmaker KeyBindings XF86Open) $(tail -1 "$home/.XCompose")" "ShellExecute meu-abrir # minha linha"

# wlmaker anterior: recusaria o arquivo inteiro.
profile b
wl=velho kb migrate wayland
check "wlmaker anterior: nada muda" "$(value "$cfg" wlmaker KeyBindings XF86Copy)" None
kb migrate wayland
check "wlmaker atualizado: entra no login seguinte" "$(value "$cfg" wlmaker KeyBindings XF86Copy)" "AppKey Copy"
wl=velho kb migrate wayland
check "wlmaker rebaixado: as ações novas saem" "$(grep -c 'AppKey\|WindowRaiseLower' "$cfg")" 0
kb migrate wayland
check "e voltam com o novo" "$(value "$cfg" wlmaker KeyBindings XF86Copy)" "AppKey Copy"

# ~/.XCompose do usuário e outro idioma.
profile c; echo "meu" >"$home/.XCompose"; kb migrate x11
check ".XCompose do usuário intocado" "$(cat "$home/.XCompose")" meu
profile d; lang=pl_PL.UTF-8; kb migrate x11; kb migrate wayland; unset lang
check "outro idioma: ć continua" "$(test -e "$home/.XCompose" && echo sim) $(value "$cfg" wlmaker Keyboard AcuteCedilla)" " None"

# Um arquivo quebrado fica como está; perfil sem wlmaker não ganha um.
profile e; echo "{ Keyboard = {" >"$cfg"; kb migrate wayland
check "arquivo inválido intocado" "$(cat "$cfg")" "{ Keyboard = {"
profile undo; kb apply; cp "$wm" "$tmp/wm"; echo "{ CommandKeys = {" >"$wm"; kb undo
check "undo: arquivo inválido é erro" "$?" 1
cp "$tmp/wm" "$wm"; kb undo
check "undo: com o arquivo de volta, tira as teclas" "$? $(value "$wm" wings CommandKeys XF86Copy)" "0 None"
profile f; rm "$cfg"; kb migrate wayland
check "sem Config.plist: não cria" "$(test -e "$cfg" && echo sim)" ""

# O undo tira só o que o apply pôs: o que já era igual ao padrão fica, e o
# volume que o apply acrescentou sai sem trazer o do padrão anterior.
profile g
cat >"$cfg" <<'P'
{
    Keyboard = { };
    KeyBindings = {
        "XF86Copy" = (AppKey, Copy);
        "XF86ScreenSaver" = LockScreen;
    };
}
P
printf '{\n  CommandKeys = {\n    XF86Copy = ("big-wm-app-key Copy", Release);\n  };\n}\n' >"$wm"
kb migrate x11; kb migrate wayland
check "apply: o volume que faltava entra" "$(value "$cfg" wlmaker KeyBindings XF86AudioMute)" "ShellExecute big-wm-media mute"
kb undo
check "undo: o que já era do usuário fica" \
	"$(value "$cfg" wlmaker KeyBindings XF86Copy)|$(value "$cfg" wlmaker KeyBindings XF86ScreenSaver)|$(value "$wm" wings CommandKeys XF86Copy)" \
	"AppKey Copy|LockScreen|big-wm-app-key Copy Release"
check "undo: sem volume que o usuário nunca teve" "$(value "$cfg" wlmaker KeyBindings XF86AudioMute)|$(value "$wm" wings CommandKeys XF86Paste)" "None|None"

# Um dicionário fechado na mesma linha da última entrada, sem ";": o ";"
# vem antes das linhas novas.
profile h
printf '{ Keyboard = { }; KeyBindings = {"Logo+L" = LockScreen}; }\n' >"$cfg"
kb migrate wayland
check "} na mesma linha: válido e completo" \
	"$(python3 -I tests/plistcheck.py "$cfg" >/dev/null 2>&1; echo $?) $(value "$cfg" wlmaker KeyBindings Logo+L) $(value "$cfg" wlmaker KeyBindings XF86Copy)" \
	"0 LockScreen AppKey Copy"

# Sem poder gravar: uma linha no log, nada de traceback, o login segue.
if [ "$(id -u)" != 0 ]; then
	profile i
	chmod 500 "$home/.config/wlmaker"
	err=$(HOME=$home BIGWM_WLMAKER=$tmp/wlmaker-novo session/bin/big-wm-keyboard migrate wayland 2>&1)
	check "sem permissão: sai com 1, sem traceback" "$?|$(grep -c Traceback <<<"$err")" "1|0"
	chmod 700 "$home/.config/wlmaker"
fi

# Regras por aplicativo (as mesmas do wlmaker).
key() { HOME=$tmp session/bin/big-wm-app-key --show "$@"; }
check "Copiar num editor" "$(key Copy org.kde.kate)" Ctrl+C
check "Copiar num terminal" "$(key Copy org.communitybig.ashyterm)" Ctrl+Shift+C
check "Copiar no xterm: nada" "$(key Copy XTerm)" none
for k in Undo Again Cut Open; do check "$k num terminal: nada" "$(key $k foot)" none; done
check "Abrir no FileViewer" "$(key Open Big-wm-fileviewer)" Return
check "Propriedades no FileViewer" "$(key Props big-wm-fileviewer)" Alt+Return
check "Propriedades num editor" "$(key Props gedit)" "exec: big-wm-open preferences"
check "Refazer no LibreOffice" "$(key Again libreoffice-writer)" Ctrl+Y
check "Máquina virtual: a tecla passa" "$(key Copy virt-manager)" native
check "Ajuda na área de trabalho" "$(key Help)" "exec: big-wm-welcome --shortcuts"
check "Colar na área de trabalho: nada" "$(key Paste)" ""
mkdir -p "$tmp/.config/big-wm"
printf '[terminal]\nCopy = Ctrl+Insert\n[meu]\nmatch = gedit\nFind = F3\n' >"$tmp/.config/big-wm/app-keys.conf"
check "regra do usuário vem antes" "$(key Copy foot) $(key Find gedit) $(key Paste foot)" "Ctrl+Insert F3 Ctrl+Shift+V"
# O "match" do usuário soma aos padrões do sistema, e "; " no fim é comentário.
printf '[terminal]\nmatch = meushell\nPaste = Shift+Insert ; o shell cola assim\n' >"$tmp/.config/big-wm/app-keys.conf"
check "seção do usuário soma padrões" \
	"$(key Copy org.communitybig.ashyterm)|$(key Copy meushell)|$(key Paste meushell)" \
	"Ctrl+Shift+C|Ctrl+Shift+C|Shift+Insert"

# O app-keys.conf é lido como o inih do wlmaker o lê (conferido com ele).
printf '%s\n' '# c' '; c' '[terminal] ; meu' 'match = foot, kitty ; outro' '  myterm' 'Copy: Ctrl+Shift+C' \
	'Paste = a;b' 'Cut = x ;y' '' '   cont depois de branco' '[bad ; x]' 'Find = f' '[ sp ]' 'Help=;h' 'nada' \
	'a ;b = c' 'Undo =   ' $'Props = p\r' '[x]' $'\ttab = t' >"$tmp/ini"
# shellcheck disable=SC2016
check "app-keys.conf como o inih" "$(bash -c 'eval "$(sed -n "/^sections=/,/^# Primeiro valor/p" session/bin/big-wm-app-key)"
load "$1"; for i in "${!names[@]}"; do printf "%s|%s|%s;" "${sections[i]}" "${names[i]}" "${values[i]}"; done' _ "$tmp/ini")" \
	"terminal|match|foot, kitty;terminal|match|myterm;terminal|Copy|Ctrl+Shift+C;terminal|Paste|a;b;terminal|Cut|x;terminal|Cut|cont depois de branco;terminal|Find|f; sp |Help|;h; sp |Undo|; sp |Props|p;x|tab|t;"

# native no X11: XSendEvent pelo big-wm-send-key, nunca o xdotool (o XTEST
# dele passaria pela CommandKey do Window Maker, que chamaria tudo de novo).
mkdir -p "$tmp/ak"
# shellcheck disable=SC2016
printf '#!/bin/sh\ncase $1 in getactivewindow) echo 4242 ;; getwindowclassname) [ "$AK_CLASS" != fechada ] && echo "$AK_CLASS" ;; *) echo "xdotool $*" >>"$AK_LOG" ;; esac\n' >"$tmp/ak/xdotool"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "send-key $*" >>"$AK_LOG"\n' >"$tmp/ak/big-wm-send-key"
chmod +x "$tmp"/ak/*
ak() { # classe [--type] tecla
	: >"$tmp/ak.log"
	HOME=$tmp AK_CLASS=$1 AK_LOG=$tmp/ak.log BIGWM_LIBDIR=$tmp/ak PATH=$tmp/ak:$PATH session/bin/big-wm-app-key "${@:2}"
	tr '\n' '|' <"$tmp/ak.log"
}
check "native no X11: XSendEvent, sem XTEST" "$(ak virt-manager Copy)" "send-key XF86Copy 4242|"
check "atalho no X11: pelo xdotool" "$(ak gedit Copy)" "xdotool key ctrl+c|"
# A última janela fechada ainda é a "ativa" do Window Maker: vale [desktop].
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "welcome $*" >>"$AK_LOG"\n' >"$tmp/ak/big-wm-welcome"
chmod +x "$tmp/ak/big-wm-welcome"
check "janela ativa que já fechou: a regra da área de trabalho" "$(ak fechada Help)" "welcome --shortcuts|"
# Colar do histórico (big-wm-clipboard): Ctrl ainda apertado, e a máquina
# virtual recebe o atalho, porque nenhuma tecla Paste foi apertada.
check "colar do histórico num terminal (regra do usuário)" "$(ak foot --type Paste)" "xdotool key --clearmodifiers shift+Insert|"
check "colar do histórico num editor" "$(ak gedit --type Paste)" "xdotool key --clearmodifiers ctrl+v|"
check "colar do histórico numa máquina virtual" "$(ak virt-manager --type Paste)" "xdotool key --clearmodifiers ctrl+v|"
# Num servidor X próprio, a tecla chega à janela do programa, e só a ela.
xvfb=${BIG_WM_TEST_XVFB:-$(command -v Xvfb || true)}
if [ -n "$xvfb" ]; then
	tests/integration/xvfb -displayfd 3 -screen 0 320x240x24 -nolisten tcp -noreset 3>"$tmp/dpy" >/dev/null 2>&1 &
	xpid=$!
	for _ in $(seq 50); do [ -s "$tmp/dpy" ] && break; sleep 0.1; done
	got=$(DISPLAY=:$(cat "$tmp/dpy") python3 -I - <<'P'
import ctypes, ctypes.util, subprocess, sys, time
x = ctypes.CDLL(ctypes.util.find_library("X11") or sys.exit(1))
x.XOpenDisplay.restype = ctypes.c_void_p
x.XOpenDisplay.argtypes = [ctypes.c_char_p]
d = x.XOpenDisplay(None) or sys.exit(1)
x.XDefaultRootWindow.restype = ctypes.c_ulong
x.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
x.XCreateSimpleWindow.restype = ctypes.c_ulong
x.XCreateSimpleWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong] + [ctypes.c_int] * 2 + [ctypes.c_uint] * 3 + [ctypes.c_ulong] * 2
x.XSelectInput.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_long]
x.XPending.argtypes = [ctypes.c_void_p]
x.XNextEvent.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
x.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
x.XLookupKeysym.restype = ctypes.c_ulong
x.XLookupKeysym.argtypes = [ctypes.c_void_p, ctypes.c_int]
x.XKeysymToString.restype = ctypes.c_char_p
x.XKeysymToString.argtypes = [ctypes.c_ulong]
x.XMapWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
x.XSetInputFocus.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int, ctypes.c_ulong]
# A de cima é de outro cliente e pede teclas, como a moldura do
# Window Maker; a do programa não, como a do GTK 3 (que usa o XInput2).
wm = x.XOpenDisplay(None)
frame = x.XCreateSimpleWindow(wm, x.XDefaultRootWindow(wm), 0, 0, 1, 1, 0, 0, 0)
x.XSelectInput(wm, frame, 3)
x.XSync(wm, 0)
w = x.XCreateSimpleWindow(d, frame, 0, 0, 1, 1, 0, 0, 0)
x.XSync(d, 0)
send = "session/lib/big-wm-send-key"
rc = [subprocess.run([send, "--to", str(w), "XF86Copy"]).returncode]
# A janela enrolada: o foco é da moldura, e a tecla vai à janela ativa.
x.XMapWindow(wm, frame)
x.XSync(wm, 0)
x.XSetInputFocus(wm, frame, 1, 0)
x.XSync(wm, 0)
rc.append(subprocess.run([send, "XF86Copy", str(w)]).returncode)
ev, got, end = (ctypes.c_long * 24)(), [], time.time() + 3
while len(got) < 4 and time.time() < end:
    if not x.XPending(d):
        time.sleep(0.01)
        continue
    x.XNextEvent(d, ev)
    raw = bytes(ev)
    name = x.XKeysymToString(x.XLookupKeysym(ev, 0)) or b"?"
    got.append(f"{raw[0]}:{raw[16]}:{name.decode()}")  # tipo, send_event, tecla
x.XSync(wm, 0)
print(*rc, *got, x.XPending(wm))
P
	)
	kill "$xpid"
	wait "$xpid" 2>/dev/null
	check "big-wm-send-key no X: aperta e solta na janela, nada na moldura" "$got" \
		"0 0 2:1:XF86Copy 3:1:XF86Copy 2:1:XF86Copy 3:1:XF86Copy 0"
fi

# A lua (hwdb) e a Compose do X11 só no Sun vêm no pacote big-wm-sun-type6
# (repositório keyboard-sun-microsystem-model-type-6), com os testes deles.
# Ele é opcional: a sessão o sugere só a quem tem o teclado conectado.
check "PKGBUILD: o big-wm-sun-type6 é opcional, não dependência" \
	"$(grep -c "^		'big-wm-sun-type6'\$" pkgbuild/PKGBUILD)|$(grep -c "^		'big-wm-sun-type6: " pkgbuild/PKGBUILD)" "0|1"
check "regra do udev: só o eventN do 0430:0005, para o systemd --user" \
	"$(grep -v '^#' session/udev/70-big-wm-sun-type6-check.rules | tr -d '\\\n' | tr -s ' ')" \
	'ACTION!="remove", SUBSYSTEM=="input", KERNEL=="event*", ATTRS{idVendor}=="0430", ATTRS{idProduct}=="0005", TAG+="systemd", ENV{SYSTEMD_USER_WANTS}+="big-wm-sun-type6-check.service"'
check "unidade e autostart: big-wm-keyboard suggest" \
	"$(grep -h '^Exec' session/systemd/big-wm-sun-type6-check.service session/autostart/big-wm-sun-type6-check.desktop | tr '\n' '|')" \
	"ExecCondition=/bin/sh -c 'case \":\$\${XDG_CURRENT_DESKTOP}:\" in *:WindowMaker:*|*:wlmaker:*) exit 0 ;; esac; exit 1'|ExecStart=/usr/bin/big-wm-keyboard suggest|Exec=big-wm-keyboard suggest|"
# A condição da unidade (o $$ do systemd vira $): só as sessões Big WindowMaker.
cond=$(sed -n "s/^ExecCondition=\/bin\/sh -c '\(.*\)'$/\1/p" session/systemd/big-wm-sun-type6-check.service | sed 's/\$\$/$/g')
check "unidade: só nas sessões Big WindowMaker" \
	"$(for d in wlmaker WindowMaker:GNUstep KDE XFCE ''; do XDG_CURRENT_DESKTOP=$d sh -c "$cond" && printf 1 || printf 0; done)" "11000"

# big-wm-keyboard suggest: /sys, udevadm, pacman, notify-send e
# pamac-installer de mentira.
sug=$tmp/suggest
mkdir -p "$sug/bin" "$sug/sys/event3/device/id" "$sug/sys/event5/device/id" "$sug/run"
echo 046d >"$sug/sys/event3/device/id/vendor"
echo c31c >"$sug/sys/event3/device/id/product"
# shellcheck disable=SC2016
printf '#!/bin/sh\n[ -n "$MOON" ] && echo "KEYBOARD_KEY_70066=$MOON"\nexit 0\n' >"$sug/bin/udevadm"
# shellcheck disable=SC2016
printf '#!/bin/sh\n[ "$*" = "-Qq big-wm-sun-type6" ] && exit "${PKG_RC:-1}"\nexit 1\n' >"$sug/bin/pacman"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "notify $*" >>"$SUG_LOG"\nprintf "%%s\\n" "$CHOICE"\n' >"$sug/bin/notify-send"
# Demora a sair: o suggest tem de esperar por ele (o systemd encerra com o
# serviço o que ficar para trás).
# shellcheck disable=SC2016
printf '#!/bin/sh\nsleep 0.3\necho "pamac $*" >>"$SUG_LOG"\n' >"$sug/bin/pamac-installer"
chmod +x "$sug"/bin/*
home=$tmp/suggest-home
mkdir -p "$home"
sun() { # conecta (1) ou não (0) o Sun em event5
	if [ "$1" = 1 ]; then printf '0430\n' >"$sug/sys/event5/device/id/vendor"; else printf '0000\n' >"$sug/sys/event5/device/id/vendor"; fi
	echo 0005 >"$sug/sys/event5/device/id/product"
}
suggest() { # [DISPLAY]: o que o big-wm-keyboard suggest fez, e a saída
	: >"$sug/log"
	DISPLAY=${1-:0} SUG_LOG=$sug/log PATH=$sug/bin:$PATH BIGWM_INPUT_DIR=$sug/sys XDG_RUNTIME_DIR=$sug/run \
		BIGWM_LOCALEDIR=$sug/nenhum lang=C kb suggest
	printf '%s|' "$?" "$(cut -c1-60 <"$sug/log" | tr '\n' ';')"
}
export MOON='' PKG_RC=1 CHOICE=''
sun 0
check "suggest: sem o Sun conectado, nada" "$(suggest)" "0||"
sun 1
MOON=coffee
check "suggest: lua já protegida, nada" "$(suggest)" "0||"
MOON=power PKG_RC=0
check "suggest: pacote instalado (falta reconectar), nada" "$(suggest)" "0||"
PKG_RC=1
check "suggest: sem sessão gráfica, nada" "$(suggest '')" "0||"
check "suggest: Sun, lua sem proteção e sem o pacote: o aviso com os botões" "$(suggest)" \
	"0|notify -a Big WindowMaker -i input-keyboard -u critical -A i;|"
check "suggest: os dois botões, o título e o texto" \
	"$(grep -c -F -- "-A install=Install -A ignore=Don't remind me Sun Type 6 USB keyboard connected Its moon key turns the computer off. Install the big-wm-sun-type6 package" "$sug/log")" 1
# Outro aviso na tela (o login e o udev juntos): este fica quieto.
exec 9>"$sug/run/big-wm-sun-type6-suggest.lock"
flock 9
check "suggest: com outro aviso na tela, nada" "$(suggest)" "0||"
exec 9>&-
# A trava não segue link nem trunca o arquivo de outro.
rm "$sug/run/big-wm-sun-type6-suggest.lock"
echo alheio >"$sug/alheio"
ln -s "$sug/alheio" "$sug/run/big-wm-sun-type6-suggest.lock"
check "suggest: trava que é link: nada, e o arquivo apontado fica como está" "$(suggest)|$(cat "$sug/alheio")" "0|||alheio"
rm "$sug/run/big-wm-sun-type6-suggest.lock"
CHOICE=install
check "suggest: Instalar abre o pamac com o pacote e espera por ele" "$(suggest)" \
	"0|notify -a Big WindowMaker -i input-keyboard -u critical -A i;pamac big-wm-sun-type6;|"
CHOICE=ignore
check "suggest: Não avisar mais grava a marca" "$(suggest)|$(cat "$home/.config/big-wm/migrations/special-keys-sun-type6-suggest")" \
	"0|notify -a Big WindowMaker -i input-keyboard -u critical -A i;||ignored"
CHOICE=''
check "suggest: depois de Não avisar mais, nada" "$(suggest)" "0||"
check "status: lua sem proteção e sem o pacote: manda instalar" \
	"$(SUG_LOG=$sug/log PATH=$sug/bin:$PATH BIGWM_INPUT_DIR=$sug/sys BIGWM_LOCALEDIR=$sug/nenhum lang=C kb status | sed -n 2p)" \
	"Moon key: NOT PROTECTED, it may turn the computer off. Install the big-wm-sun-type6 package."
check "status: com o pacote, manda reconectar" \
	"$(PKG_RC=0 SUG_LOG=$sug/log PATH=$sug/bin:$PATH BIGWM_INPUT_DIR=$sug/sys BIGWM_LOCALEDIR=$sug/nenhum lang=C kb status | sed -n 2p)" \
	"Moon key: NOT PROTECTED, it may turn the computer off. Reconnect the keyboard or restart."

# Layout do X11: o global só quando o servidor está com outro.
mkdir -p "$tmp/x"
# shellcheck disable=SC2016
printf '#!/bin/sh\n[ "$1" = -query ] && { printf "rules: evdev\\nmodel: ${NOW_M:-pc105}\\nlayout: $NOW_L\\nvariant: $NOW_V\\n"; [ -n "$NOW_O" ] && printf "options: $NOW_O\\n"; exit; }\necho "$*" >>$LOG\n' >"$tmp/x/setxkbmap"
# shellcheck disable=SC2016
printf '#!/bin/sh\n[ "$1" = list ] && { printf "2\\n9\\n11\\n"; exit; }\n[ "$2" = 11 ] && echo "	Device Product ID (266):	1072, 5" || echo "	Device Product ID (266):	1133, 49948"\n' >"$tmp/x/xinput"
# shellcheck disable=SC2016
printf '#!/bin/sh\nprintf "   X11 Layout: us\\n  X11 Variant: intl\\n$OPTS"\n' >"$tmp/x/localectl"
chmod +x "$tmp"/x/*
# O arquivo do Xorg do big-wm-sun-type6: só a existência conta.
: >"$tmp/xorg-sun.conf"
x11() { # layout variante opções-do-localectl [opções-do-servidor [modelo-do-servidor]]
	: >"$tmp/log"
	NOW_L=$1 NOW_V=$2 OPTS=$3 NOW_O=${4:-} NOW_M=${5:-} LOG=$tmp/log PATH=$tmp/x:$PATH \
		BIGWM_XORG_SUN=${xorg_sun-$tmp/xorg-sun.conf} bash -c '. session/lib/big-wm-keyboard.sh; big_wm_keyboard_x11'
	tr '\n' '|' <"$tmp/log"
}
check "X11: servidor já com o layout: nada muda" "$(x11 us intl '')" ""
check "X11: outro layout: global e só o Sun de novo" "$(x11 br '' '')" \
	"-option  -layout us -model pc105 -variant intl|-device 11 -option compose:menu -option eurosign:4|"
check "X11: opções do localectl: o Sun ganha as dele" "$(x11 us intl '  X11 Options: ctrl:nocaps,grp:alt_shift_toggle\n' grp:alt_shift_toggle,ctrl:nocaps)" \
	"-device 11 -option compose:menu -option eurosign:4|"
check "X11: servidor com outras opções: as do sistema no lugar" "$(x11 us intl '  X11 Options: ctrl:nocaps\n' compose:menu,eurosign:4)" \
	"-option  -layout us -model pc105 -variant intl -option ctrl:nocaps|-device 11 -option compose:menu -option eurosign:4|"
check "X11: outro modelo: o do sistema" "$(x11 us intl '' '' pc104)" \
	"-option  -layout us -model pc105 -variant intl|-device 11 -option compose:menu -option eurosign:4|"
if [ ! -e /etc/X11/xorg.conf.d/61-big-wm-sun-type6.conf ]; then
	check "X11: sem o arquivo do Xorg, o Sun fica como os outros" "$(xorg_sun=$tmp/nada x11 br '' '')" \
		"-option  -layout us -model pc105 -variant intl|"
fi
exit "$status"
