#!/bin/bash
# Teclado na tela do bloqueio X11 (auth_big_wm do xsecurelock), num Xvfb:
#  1. o botão ⌨ do campo abre o teclado; uma senha errada digitada nele
#     não desbloqueia; a certa ("certa"), com o Enter da tela, desbloqueia;
#  2. Cancelar fecha o diálogo e a tela continua bloqueada;
#  3. com VirtualKeyboard=false no lock.conf o campo fica sem o botão ⌨;
#  4. três monitores (RandR 1.5 no Xvfb): o campo e o botão ⌨ em cada um; a
#     senha digitada aos pedaços (teclado físico, teclas da tela no 3.º e no
#     1.º monitor, Enter no 2.º) é uma só e desbloqueia;
#  5. PasswordMask=none: nada aparece no campo enquanto se digita;
#  6. os dois avisos do pam_faillock com a conta bloqueada, que vêm antes do
#     pedido de senha, ficam no quadro das mensagens, um por linha; um aviso
#     que não é UTF-8 não apaga o resto do diálogo.
# Os cliques vão pelo XTest (xdotool) só para simular o mouse no Xvfb de
# teste; o authproto é falso (aceita "certa") e nunca fala com o PAM. Cada
# passo espera o que a tela ou o authproto mostram, nunca um tempo fixo.
#
# uso: lock-keyboard.sh <auth_big_wm>
set -u
# Um bloqueio do X11, num Xvfb próprio: rodado de dentro de uma sessão
# Wayland, o xsecurelock recusaria ("Wayland detected... Will not lock").
unset WAYLAND_DISPLAY
export XDG_SESSION_TYPE=x11
here=$(cd "${0%/*}" && pwd)
auth=$1
for t in Xvfb xsecurelock xdotool xrandr; do
	command -v "$t" >/dev/null || { echo "lock-keyboard: sem $t, pulado" >&2; exit 77; }
done
[ -x /usr/lib/xsecurelock/saver_blank ] || { echo "lock-keyboard: sem o saver_blank do xsecurelock, pulado" >&2; exit 77; }

dir=$(mktemp -d)
pids=()
cleanup() {
	[ "${#pids[@]}" -gt 0 ] && kill "${pids[@]}" 2>/dev/null
	wait 2>/dev/null
	rm -rf "$dir"
}
trap cleanup EXIT
mkdir -p "$dir/helpers" "$dir/cfg/big-wm"
cp "$auth" "$dir/helpers/auth_big_wm"
# Uma linha no $AUTH_LOG a cada pedido de senha (uma conversa nova).
cat >"$dir/helpers/authproto_pam" <<'EOP'
#!/bin/bash
export LC_ALL=C
echo P >>"$AUTH_LOG"
printf 'P 10\nPassword: \n'
read -r hdr || exit 1
type=${hdr%% *} len=${hdr#* }
IFS= read -r -N "$len" pw
read -r _
[ "$type" = p ] && [ "$pw" = certa ] && exit 0
printf 'e 22\nAuthentication failure\n'
exit 1
EOP
chmod +x "$dir/helpers/authproto_pam"

# -noreset: sem clientes entre um passo e outro, o Xvfb não recomeça.
"$here/xvfb" -displayfd 3 -screen 0 1024x768x24 -nolisten tcp -noreset 3>"$dir/dpy" >/dev/null 2>&1 &
pids+=($!)
for _ in $(seq 50); do [ -s "$dir/dpy" ] && break; sleep 0.1; done
DISPLAY=:$(cat "$dir/dpy")
export DISPLAY XDG_CONFIG_HOME=$dir/cfg LANG=pt_BR.UTF-8 BIG_WM_LOCK_GAMEPAD=0 AUTH_LOG=$dir/auth.log
frames=$here/lock-frames.py
bad=0
fail() {
	echo "FALHOU: $*" >&2
	bad=$((bad + 1))
}
click() { xdotool mousemove "${1%,*}" "${1#*,}" click 1; }
# Repete o comando até ele dar certo, por no máximo 20 s.
within() {
	local end=$((SECONDS + 20))
	until "$@"; do
		[ "$SECONDS" -lt "$end" ] || return 1
		sleep 0.1
	done
}
# O campo branco: o diálogo aberto e o pedido de senha lido (antes dele, ou
# conferindo uma senha, o campo fica cinza e as teclas não valem).
field_ready() { [ "$(python3 "$frames" field "${1-}")" != none ]; }
prompts() { [ "$(grep -c P "$AUTH_LOG")" -ge "$1" ]; }
auth_gone() { ! pgrep -x -P "$xs" auth_big_wm >/dev/null; }
unlocked() { ! kill -0 "$xs" 2>/dev/null; }
# As teclas do texto no teclado na tela (find keys) em k, quando aparecem.
keys_shown() {
	read -ra k <<<"$(python3 "$frames" find keys "$1" "${2-}")"
	[ "${k[0]}" != none ]
}
# O xsecurelock bloqueia e um movimento do ponteiro abre o diálogo.
open_dialog() {
	xdotool mousemove 500 300 mousemove 510 310
	field_ready "${1-}"
}

# Os sinais da senha (pixels 0x1a1a1a à esquerda do ⌨) num monitor.
mask_pixels() {
	local icon y
	icon=$(python3 "$frames" find icon "" "$1")
	[ "$icon" = none ] && { echo none; return; }
	y=${icon#*,}
	python3 "$frames" count 0x1a1a1a "$((${icon%,*} - 300))-$((${icon%,*} - 20))" "$((y - 6))-$((y + 6))"
}
# Cada quadradinho padrão tem uns 40 pixels da cor: 25 por sinal separa n de n - 1.
signs_at_least() {
	local n
	n=$(mask_pixels "$2")
	[ "$n" != none ] && [ "$n" -ge $(($1 * 25)) ]
}
# O LED do Caps Lock (0xf0b030) no quadro das mensagens, abaixo do campo.
caps_shown() {
	local icon y
	icon=$(python3 "$frames" find icon "" "$1")
	[ "$icon" = none ] && return 1
	y=${icon#*,}
	[ "$(python3 "$frames" count 0xf0b030 "$1" "$y-$((y + 200))")" -gt 0 ]
}

# Onde há texto preto no quadro das mensagens, abaixo do campo, em
# três faixas: nas duas de fora são duas linhas, só na do meio é uma.
message_rows() {
	local icon x y band rows=
	icon=$(python3 "$frames" find icon "" "$1")
	[ "$icon" = none ] && { echo none; return; }
	x=${icon%,*} y=${icon#*,}
	for band in "$((y + 40))-$((y + 48))" "$((y + 48))-$((y + 62))" "$((y + 62))-$((y + 72))"; do
		if [ "$(python3 "$frames" count 0x000000 "$((x - 240))-$x" "$band")" = 0 ]; then
			rows+="0"
		else
			rows+="1"
		fi
	done
	echo "$rows"
}

lock() {
	: >"$AUTH_LOG"
	XSECURELOCK_AUTH=$dir/helpers/auth_big_wm XSECURELOCK_SAVER=saver_blank \
		XSECURELOCK_DISCARD_FIRST_KEYPRESS=0 XSECURELOCK_AUTH_TIMEOUT=60 \
		xsecurelock >>"$dir/xsl.log" 2>&1 &
	xs=$!
	within open_dialog "${1-}" || fail "o diálogo de senha não abriu"
}

# 1. ⌨, senha errada, senha certa.
printf '[Lock]\nKeyboardLayout=us\n' >"$dir/cfg/big-wm/lock.conf"
lock
icon=$(python3 "$frames" find icon)
if [ "$icon" = none ]; then
	fail "sem o botão ⌨ no campo de senha"
else
	click "$icon"
	if ! within keys_shown errado || [ "${#k[@]}" -lt 8 ]; then
		fail "o teclado não abriu com o botão ⌨"
	else
		for i in 0 1 2 3 4 5 6; do click "${k[$i]}"; done
		# Recusada, o auth_big_wm começa outra conversa (um 2.º pedido) e
		# o campo volta a ficar branco; aceita, o xsecurelock sairia.
		if ! within prompts 2 || ! within field_ready; then
			fail "a senha errada da tela não voltou ao pedido de senha"
		fi
		kill -0 "$xs" 2>/dev/null || fail "desbloqueou com a senha errada da tela"
		if within keys_shown certa; then
			for i in 0 1 2 3 4 5; do click "${k[$i]}"; done
		else
			fail "o teclado sumiu depois da senha errada"
		fi
	fi
fi
within unlocked
if kill -0 "$xs" 2>/dev/null; then
	fail "a senha certa digitada na tela não desbloqueou"
	kill "$xs"
	wait "$xs" 2>/dev/null
else
	wait "$xs" || fail "xsecurelock saiu com erro depois da senha da tela"
fi

# 2. Cancelar: o diálogo some (o auth sai), a tela continua bloqueada.
lock
icon=$(python3 "$frames" find icon)
click "$icon"
if ! within keys_shown c; then
	fail "teclado não abriu para o teste do Cancelar"
else
	click "${k[0]}"
	click "${k[2]}"
	# O diálogo fecha: o auth_big_wm sai sem desbloquear e um movimento
	# do ponteiro abre outro, no mesmo bloqueio.
	within auth_gone || fail "Cancelar não fechou o diálogo"
	kill -0 "$xs" 2>/dev/null || fail "Cancelar desbloqueou a tela"
	within open_dialog || fail "depois do Cancelar, o diálogo não abriu de novo no mesmo bloqueio"
fi
xdotool type --delay 30 certa
xdotool key Return
within unlocked
kill -0 "$xs" 2>/dev/null && { fail "teclado físico não desbloqueou depois do Cancelar"; kill "$xs"; }
wait "$xs" 2>/dev/null

# 3. VirtualKeyboard=false: sem o botão.
printf '[Lock]\nVirtualKeyboard=false\n' >"$dir/cfg/big-wm/lock.conf"
lock
[ "$(python3 "$frames" find icon)" = none ] || fail "VirtualKeyboard=false e o botão ⌨ continua no campo"
xdotool type --delay 30 certa
xdotool key Return
within unlocked
kill -0 "$xs" 2>/dev/null && { fail "teclado físico não desbloqueou (VirtualKeyboard=false)"; kill "$xs"; }
wait "$xs" 2>/dev/null

# 4. Três monitores lado a lado (1024x768 cada).
kill "${pids[0]}" 2>/dev/null
wait "${pids[0]}" 2>/dev/null
rm -f "$dir/dpy"
"$here/xvfb" -displayfd 3 -screen 0 3072x768x24 -nolisten tcp -noreset 3>"$dir/dpy" >/dev/null 2>&1 &
pids+=($!)
for _ in $(seq 50); do [ -s "$dir/dpy" ] && break; sleep 0.1; done
DISPLAY=:$(cat "$dir/dpy")
if ! { xrandr --setmonitor M0 1024/270x768/203+0+0 screen >/dev/null &&
	xrandr --setmonitor M1 1024/270x768/203+1024+0 none >/dev/null &&
	xrandr --setmonitor M2 1024/270x768/203+2048+0 none >/dev/null; }; then
	fail "xrandr --setmonitor no Xvfb"
fi
printf '[Lock]\nKeyboardLayout=us\n' >"$dir/cfg/big-wm/lock.conf"
mon=(0-1024 1024-2048 2048-3072)
lock "${mon[0]}"
for m in 0 1 2; do
	icons[m]=$(python3 "$frames" find icon "" "${mon[$m]}")
	[ "${icons[$m]}" = none ] && fail "monitor $((m + 1)) sem o campo de senha com o botão ⌨"
done
# As teclas do teclado físico chegam pelo xsecurelock, as da tela direto
# no auth_big_wm: o "ce" tem de estar no campo (dois sinais) antes delas.
xdotool type --delay 30 ce
within signs_at_least 2 "${mon[0]}" || fail "três monitores: o \"ce\" do teclado físico não chegou ao campo"
click "${icons[2]}"
within keys_shown rt "${mon[2]}"
k3=("${k[@]}")
within keys_shown a "${mon[0]}"
k1=("${k[@]}")
within keys_shown a "${mon[1]}"
k2=("${k[@]}")
if [ "${k3[0]}" = none ] || [ "${k1[0]}" = none ] || [ "${k2[0]}" = none ]; then
	fail "o teclado não abriu nos três monitores"
else
	click "${k3[0]}"
	click "${k3[1]}"
	click "${k1[0]}"
	click "${k2[1]}" # Enter do 2.º monitor
fi
within unlocked
if kill -0 "$xs" 2>/dev/null; then
	fail "três monitores: a senha digitada em partes, em monitores diferentes, não desbloqueou"
	kill "$xs"
	wait "$xs" 2>/dev/null
else
	wait "$xs" || fail "xsecurelock saiu com erro (três monitores)"
fi

# 5. Sinais da senha (cor 0x1a1a1a no campo): os quadradinhos padrão
#    aparecem; com PasswordMask=none, nenhum.
sed -i 's/= certa ]/= certA ]/' "$dir/helpers/authproto_pam"
for mask in square none; do
	printf '[Lock]\nKeyboardLayout=us\nPasswordMask=%s\n' "$mask" >"$dir/cfg/big-wm/lock.conf"
	lock "${mon[1]}"
	# Nada no campo mostra a senha com "none": o aviso do Caps Lock, que o
	# auth_big_wm só relê ao ler uma tecla, mostra que o "A" (depois de
	# "cert") chegou, e os sinais são desenhados no mesmo quadro.
	xdotool type --delay 30 cert
	xdotool key Caps_Lock
	xdotool type a
	within caps_shown "${mon[1]}" || fail "PasswordMask=$mask: o aviso do Caps Lock não apareceu"
	n=$(mask_pixels "${mon[1]}")
	case $mask:$n in
	*:none) fail "PasswordMask=$mask: sem o campo de senha" ;;
	square:*) [ "$n" -ge 100 ] || fail "PasswordMask=square: só $n pixels de sinais no campo" ;;
	none:*) [ "$n" = 0 ] || fail "PasswordMask=none: $n pixels de sinais no campo" ;;
	esac
	xdotool key Caps_Lock
	xdotool key Return
	within unlocked
	kill -0 "$xs" 2>/dev/null && { fail "PasswordMask=$mask: não desbloqueou"; kill "$xs"; }
	wait "$xs" 2>/dev/null
done

# 6. Sem aviso, o quadro das mensagens fica vazio depois do pedido de senha.
printf '[Lock]\nKeyboardLayout=us\n' >"$dir/cfg/big-wm/lock.conf"
lock "${mon[1]}"
rows=$(message_rows "${mon[1]}")
[ "$rows" = 000 ] || fail "sem nenhum aviso do PAM, o quadro das mensagens tem texto ($rows)"
kill "$xs"
wait "$xs" 2>/dev/null
cp "$dir/helpers/authproto_pam" "$dir/authproto"
notice() {
	printf '%s\n' '#!/bin/bash' "printf '$1'" >"$dir/helpers/authproto_pam"
	tail -n +2 "$dir/authproto" >>"$dir/helpers/authproto_pam"
	lock "${mon[1]}"
	rows=$(message_rows "${mon[1]}")
	kill "$xs"
	wait "$xs" 2>/dev/null
}
notice 'i 45\nThe account is locked due to 3 failed logins.\ni 27\n(10 minutes left to unlock)\n'
[[ $rows == 1?1 ]] || fail "os dois avisos da conta bloqueada não estão no quadro das mensagens ($rows)"
notice 'i 8\nsenha \351\n\n'
[ "$rows" = 010 ] || fail "um aviso em Latin-1, com quebra de linha, não está no quadro das mensagens ($rows)"

[ "$bad" = 0 ] || { echo "lock-keyboard: $bad falha(s)" >&2; exit 1; }
echo "lock-keyboard: ok"
