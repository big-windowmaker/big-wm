#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# big-wm-lock com programas de bloqueio de mentira: chamadas quase juntas dão
# um só bloqueio, o bloqueio que caiu é refeito e a falha é avisada. Nenhuma
# tela é bloqueada; os processos são encerrados pelo PID que registraram.
#
#   tests/sun-type6/lock.sh     na raiz do repositório; sai com 1 se falhar

tmp=$(mktemp -d)
# shellcheck disable=SC2329,SC2013 # chamada pelo trap; um PID por linha
cleanup() {
	local p
	for p in $(cat "$tmp/pids" 2>/dev/null); do kill "$p" 2>/dev/null; done
	rm -rf "$tmp"
}
trap cleanup EXIT
mkdir -p "$tmp/bin" "$tmp/run" "$tmp/home" "$tmp/data/lock"
chmod 700 "$tmp/run"
export HOME=$tmp/home XDG_CONFIG_HOME=$tmp/home/.config XDG_RUNTIME_DIR=$tmp/run \
	WAYLAND_DISPLAY=teste-$$ XDG_SESSION_TYPE=wayland BIG_WM_DATADIR=$tmp/data TMP_TEST=$tmp
export PATH=$tmp/bin:$PATH
: >"$tmp/data/lock/gtklock.css"
echo '@USER@' >"$tmp/data/lock/gtklock-layout.ui.in"

# gtklock de mentira: demora a aparecer, como o verdadeiro, e cria o sinal
# de bloqueado (-L "touch ...").
cat >"$tmp/bin/gtklock" <<'S'
#!/bin/bash
[ -e "$TMP_TEST/quebrado" ] && exit 1
echo $$ >>"$TMP_TEST/pids"
while [ $# -gt 0 ]; do [ "$1" = -L ] && signal=$2; shift; done
sleep 0.3
$signal
while :; do sleep 0.2; done
S
# shellcheck disable=SC2016
printf '#!/bin/bash\necho ran >>"$TMP_TEST/swaylock"\nexit 1\n' >"$tmp/bin/swaylock"
printf '#!/bin/bash\nexit 1\n' >"$tmp/bin/grim"
# shellcheck disable=SC2016
printf '#!/bin/bash\nfor a; do last=$a; done\necho "$last" >>"$TMP_TEST/avisos"\n' >"$tmp/bin/notify-send"
chmod +x "$tmp"/bin/*

status=0
check() {
	if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FALHA: $1: esperado $3, obtido $2" >&2; status=1; fi
}
count() { grep -cvx "$other" "$tmp/pids"; }

# O bloqueio de outra sessão com o mesmo nome de display não conta.
mkdir "$tmp/outra"
XDG_RUNTIME_DIR=$tmp/outra "$tmp/bin/gtklock" -L true &
other=$!
sleep 0.3

session/bin/big-wm-lock &
a=$!
session/bin/big-wm-lock &
b=$!
session/bin/big-wm-lock
check "terceira chamada junta" $? 0
wait "$a"; check "primeira chamada" $? 0
wait "$b"; check "segunda chamada" $? 0
check "um só bloqueio para três chamadas" "$(count)" 1
session/bin/big-wm-lock
check "já bloqueada: nada novo" "$(count)" 1

# Um PID por linha: mais de um, se o teste anterior falhou.
grep -vx "$other" "$tmp/pids" | xargs -r kill
sleep 0.4
session/bin/big-wm-lock
check "bloqueio que caiu é refeito" "$(count)" 2
check "sem aviso quando bloqueou" "$(test -e "$tmp/avisos" && echo sim || echo não)" não

kill "$(tail -1 "$tmp/pids")"
sleep 0.4
: >"$tmp/quebrado"
session/bin/big-wm-lock 2>/dev/null
check "falha devolve erro" "$?" 1
check "falha é avisada" "$(wc -l <"$tmp/avisos" 2>/dev/null)" 1

# Um gtklock travado antes de bloquear não atende o TERM: o swaylock entra.
mv "$tmp/bin/gtklock" "$tmp/gtklock"
# shellcheck disable=SC2016
printf '#!/bin/bash\ntrap "" TERM\necho $$ >>"$TMP_TEST/pids"\nfor _ in {1..100}; do sleep 0.2; done\n' \
	>"$tmp/bin/gtklock"
chmod +x "$tmp/bin/gtklock"
rm -f "$tmp/quebrado" "$tmp/swaylock" "$tmp/avisos"
SECONDS=0
session/bin/big-wm-lock 2>/dev/null
check "gtklock travado: o swaylock é chamado" "$(cat "$tmp/swaylock" 2>/dev/null)" ran
check "gtklock travado: em menos de 10 s" "$((SECONDS < 10))" 1
# A suspensão pedida enquanto ele está travado espera o bloqueio de verdade.
mv "$tmp/bin/swaylock" "$tmp/swaylock-falha"
# shellcheck disable=SC2016
printf '#!/bin/bash\n(while :; do sleep 0.2; done) &\necho $! >>"$TMP_TEST/pids"\necho ran >>"$TMP_TEST/swaylock"\n' \
	>"$tmp/bin/swaylock"
chmod +x "$tmp/bin/swaylock"
rm -f "$tmp/swaylock"
pids=$(wc -l <"$tmp/pids")
session/bin/big-wm-lock 2>/dev/null &
a=$!
for _ in $(seq 50); do [ "$(wc -l <"$tmp/pids")" -gt "$pids" ] && break; sleep 0.1; done
check "gtklock travado: o primeiro pedido ainda espera" "$(test -e "$tmp/swaylock" && echo não || echo sim)" sim
session/bin/big-wm-lock --before-sleep 2>/dev/null
check "gtklock travado: a suspensão só segue bloqueada" "$?:$(cat "$tmp/swaylock" 2>/dev/null)" 0:ran
wait "$a"
kill "$(tail -1 "$tmp/pids")"
mv "$tmp/swaylock-falha" "$tmp/bin/swaylock"
mv "$tmp/gtklock" "$tmp/bin/gtklock"
: >"$tmp/quebrado"
echo >"$tmp/avisos"

kill "$other"
sleep 0.4
# Sem XDG_RUNTIME_DIR continua tentando bloquear.
rm -f "$tmp/swaylock"
env -u XDG_RUNTIME_DIR session/bin/big-wm-lock 2>/dev/null
check "sem XDG_RUNTIME_DIR: o swaylock é chamado" "$(cat "$tmp/swaylock" 2>/dev/null)" ran
check "sem XDG_RUNTIME_DIR: tenta e avisa" "$(wc -l <"$tmp/avisos" 2>/dev/null)" 2

# X11: o bloqueador que não abre devolve erro e é avisado, no xsecurelock e no
# i3lock (pelo menu e pelo xss-lock, com a trava de suspensão), e nenhum herda
# a vez do big-wm-lock.
mkdir "$tmp/helpers"
for h in auth_big_wm saver_big_wm; do
	printf '#!/bin/sh\n' >"$tmp/helpers/$h"
	chmod +x "$tmp/helpers/$h"
done
for c in xsecurelock i3lock; do
	# shellcheck disable=SC2016
	printf '#!/bin/bash\nls -l "/proc/$$/fd" >"$TMP_TEST/fds"\nexit 1\n' >"$tmp/bin/$c"
	chmod +x "$tmp/bin/$c"
done
x11_lock() { # diretório dos módulos do xsecurelock, [env...]
	sed "s|^helpers=.*|helpers=$1|" session/bin/big-wm-lock >"$tmp/big-wm-lock"
	: >"$tmp/avisos"
	: >"$tmp/fds"
	env -u WAYLAND_DISPLAY XDG_SESSION_TYPE=x11 DISPLAY=:teste-$$ "${@:2}" bash "$tmp/big-wm-lock" 2>/dev/null
	echo "$? $(wc -l <"$tmp/avisos") $(grep -c / "$tmp/fds") $(grep -c 'big-wm-lock.turn' "$tmp/fds")"
}
exec {sleep_lock}>"$tmp/sleep-lock"
for c in "xsecurelock que falha:$tmp/helpers" "i3lock que falha:$tmp/nenhum" \
	"i3lock que falha ao suspender:$tmp/nenhum:XSS_SLEEP_LOCK_FD=$sleep_lock"; do
	IFS=: read -r what dir var <<<"$c"
	read -r code notices fds turn <<<"$(x11_lock "$dir" ${var:+"$var"})"
	check "$what devolve erro" "$code" 1
	check "$what é avisado" "$notices" 1
	check "$what rodou sem a vez do big-wm-lock" "$((fds > 0)) $turn" "1 0"
done
exec {sleep_lock}>&-
exit "$status"
