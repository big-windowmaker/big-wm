#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# big-wm-media com wpctl, pactl, ddcutil e brightnessctl de mentira: passos de
# 5%, limite de 100%, valor lido de volta, indicador único e aviso único.
# Não toca no áudio nem no brilho do computador.
#
#   tests/sun-type6/media.sh     na raiz do repositório; sai com 1 se falhar

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/run" "$tmp/drm"
chmod 700 "$tmp/run"
export XDG_RUNTIME_DIR=$tmp/run T=$tmp BIGWM_DRM_DIR=$tmp/drm LC_ALL=C.UTF-8 BIGWM_LOCALEDIR=$tmp
unset WAYLAND_DISPLAY DISPLAY
# PATH só com o que o teste precisa: o áudio de verdade fica fora do alcance.
for c in bash cat mv mkdir rm sed grep flock timeout sleep readlink wc tail gettext python3 sort awk od tr; do
	ln -s "$(command -v "$c")" "$tmp/bin/$c"
done
stub() { printf '#!/bin/bash\n%s\n' "$2" >"$tmp/bin/$1" && chmod +x "$tmp/bin/$1"; }
# shellcheck disable=SC2016 # os programas de mentira expandem por conta própria
{
	stub logger ':'
	stub notify-send 'for a; do last=$a; done
case " $* " in *" -p "*) printf "%s\n" "$last" >>$T/osd; [[ "$*" =~ \ -r\ ([0-9]+) ]]; echo "${BASH_REMATCH[1]}" >>$T/ids; echo 7 ;; *) echo "$last" >>$T/avisos ;; esac'
	stub wpctl 'v=$(cat $T/vol) m=$(cat $T/mute)
case "$*" in
"get-volume @DEFAULT_AUDIO_SINK@") printf "Volume: %d.%02d%s\n" $((v / 100)) $((v % 100)) "$([ $m = 1 ] && echo " [MUTED]")" ;;
"set-mute @DEFAULT_AUDIO_SINK@ toggle") echo $((1 - m)) >$T/mute ;;
"set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+") v=$((v + 5)); [ $v -gt 100 ] && v=100; echo $v >$T/vol ;;
"set-volume @DEFAULT_AUDIO_SINK@ 5%-") v=$((v - 5)); [ $v -lt 0 ] && v=0; echo $v >$T/vol ;;
*) echo "wpctl $*" >>$T/estranho ;;
esac'
}
path=$PATH
run() { PATH=$tmp/bin session/bin/big-wm-media "$@"; }

status=0
check() {
	if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FALHA: $1: esperado '$3', obtido '$2'" >&2; status=1; fi
}
last() { tail -n1 "$tmp/$1" 2>/dev/null; }

echo 40 >"$tmp/vol"; echo 0 >"$tmp/mute"
run volume up
check "volume +5%" "$(last vol)" 45
check "indicador com o valor lido" "$(last osd)" "▮▮▮▮▮▯▯▯▯▯  45%"
run volume down; run volume down
check "volume -5% duas vezes" "$(last vol)" 35
check "o indicador é sempre o mesmo" "$(sort -u "$tmp/ids" | tr '\n' ' ')" "0 7 "
echo 97 >"$tmp/vol"; run volume up; run volume up
check "não passa de 100%" "$(last vol)" 100
run mute
check "mudo" "$(last mute) $(last osd)" "1 ▮▮▮▮▮▮▮▮▮▮  Muted (100%)"
run mute
check "som de volta" "$(last mute)" 0
for _ in 1 2 3 4; do run volume down & done; wait
check "quatro toques juntos, quatro passos" "$(last vol)" 80
check "só a saída padrão é tocada" "$(last estranho)" ""

# Só o pactl: o limite de 100% é do big-wm-media.
rm "$tmp/bin/wpctl"
# shellcheck disable=SC2016
stub pactl 'v=$(cat $T/vol) m=$(cat $T/mute)
case "$*" in
"get-sink-volume @DEFAULT_SINK@") echo "Volume: front-left: 1 /  $v% / 0 dB,   front-right: 1 /  $v% / 0 dB" ;;
"get-sink-mute @DEFAULT_SINK@") [ $m = 1 ] && echo "Mute: yes" || echo "Mute: no" ;;
"set-sink-volume @DEFAULT_SINK@ "*) a=${3%\%}; case $a in -*) v=$((v $a)) ;; *) v=$a ;; esac; echo $v >$T/vol ;;
"set-sink-mute @DEFAULT_SINK@ toggle") echo $((1 - m)) >$T/mute ;;
esac'
echo 97 >"$tmp/vol"; run volume up
check "pactl: para em 100%" "$(last vol)" 100
run volume down
check "pactl: -5%" "$(last vol)" 95
# Volume ilegível: Volume + não pula para 100%.
mv "$tmp/bin/pactl" "$tmp/pactl"
# shellcheck disable=SC2016
stub pactl '[ "$1" = get-sink-volume ] && exit 1; exec $T/pactl "$@"'
run volume up
check "pactl: volume ilegível não muda nada" "$(last vol)" 95
rm "$tmp/bin/pactl" "$tmp/pactl"
run volume up; run volume up
check "sem wpctl nem pactl: avisa uma vez" "$(wc -l <"$tmp/avisos")" 1
: >"$tmp/avisos"

# Monitor externo sem ddcutil, depois sem DDC/CI e depois com.
mkdir -p "$tmp/drm/card0-VGA-1/i2c-4" "$tmp/drm/card0-HDMI-A-1"
echo connected >"$tmp/drm/card0-VGA-1/status"; echo disconnected >"$tmp/drm/card0-HDMI-A-1/status"
run brightness up; run brightness down
check "sem ddcutil: avisa uma vez" "$(wc -l <"$tmp/avisos")" 1
stub ddcutil 'exit 1'
run brightness up; run brightness up
check "sem DDC/CI: avisa uma vez" "$(wc -l <"$tmp/avisos")" 2
# shellcheck disable=SC2016
stub ddcutil 'case "$*" in
"--bus 4 --skip-ddc-checks --brief getvcp 10") sleep 0.1; echo "VCP 10 C $(cat $T/ddc) 160" ;;
"--bus 4 --skip-ddc-checks setvcp 10 "*) sleep 0.1; [ -e $T/perde ] && rm $T/perde || echo $6 >$T/ddc; echo set >>$T/sets ;;
esac'
echo 80 >"$tmp/ddc"; : >"$tmp/osd"
run brightness up
check "DDC/CI: 5% do máximo do monitor" "$(last ddc) $(last osd)" "88 ▮▮▮▮▮▮▯▯▯▯  55%"
: >"$tmp/sets"
for _ in 1 2 3 4 5 6; do run brightness down & sleep 0.02; done; wait
check "tecla segurada: nenhum passo se perde" "$(last ddc)" 40
check "tecla segurada: menos ordens que passos" "$([ "$(wc -l <"$tmp/sets")" -lt 6 ] && echo sim)" sim
echo 80 >"$tmp/ddc"; : >"$tmp/perde"; run brightness up
check "gravação perdida pelo monitor é refeita" "$(last ddc)" 88
echo 2 >"$tmp/ddc"; run brightness down
check "não passa de 0" "$(last ddc)" 0
check "o volume não mudou" "$(last vol)" 95

# Dois monitores: o da janela em foco (wmake-zones no Wayland).
mkdir -p "$tmp/drm/card0-HDMI-A-1/i2c-9"; echo connected >"$tmp/drm/card0-HDMI-A-1/status"
stub wmake-zones "echo '{\"outputs\":[{\"name\":\"VGA-1\",\"workspaces\":[{\"shown\":true,\"windows\":[{\"focused\":false}]}]},{\"name\":\"HDMI-A-1\",\"workspaces\":[{\"shown\":true,\"windows\":[{\"focused\":true}]}]}]}'"
# shellcheck disable=SC2016
stub ddcutil 'echo "$2" >>$T/bus; echo "VCP 10 C 80 160"'
XDG_SESSION_TYPE=wayland run brightness up
check "Wayland: o monitor da janela em foco" "$(last bus)" 9
# shellcheck disable=SC2016
stub xdotool 'printf "WINDOW=1\nX=1300\nY=100\nWIDTH=200\nHEIGHT=200\nSCREEN=0\n"'
stub xrandr 'printf "Monitors: 2\n 0: +*VGA-1 1280/376x1024/301+0+0  VGA-1\n 1: +HDMI-1 1920/500x1080/300+1280+0  HDMI-1\n"'
: >"$tmp/bus"; XDG_SESSION_TYPE=x11 run brightness up
check "X11: o monitor da janela em foco" "$(last bus)" 9
stub xdotool 'printf "WINDOW=1\nX=10\nY=100\nWIDTH=200\nHEIGHT=200\nSCREEN=0\n"'
XDG_SESSION_TYPE=x11 run brightness up
check "X11: o outro monitor" "$(last bus)" 4
# Nomes do DDX da Intel (HDMI1) e da AMD (HDMI-A-0): pela EDID. Um terceiro
# monitor (DP-1, o primeiro da lista) mostra que não é por acaso.
mkdir -p "$tmp/drm/card0-DP-1"; echo connected >"$tmp/drm/card0-DP-1/status"
printf '\0\377\377\377\377\377\377\0AB' >"$tmp/drm/card0-VGA-1/edid"
printf '\0\377\377\377\377\377\377\0CD' >"$tmp/drm/card0-HDMI-A-1/edid"
stub xdotool 'printf "WINDOW=1\nX=1300\nY=100\nWIDTH=200\nHEIGHT=200\nSCREEN=0\n"'
# shellcheck disable=SC2016
stub xrandr 'case "$1" in
--listactivemonitors) printf "Monitors: 2\n 0: +*VGA1 1280/376x1024/301+0+0  VGA1\n 1: +HDMI-A-0 1920/500x1080/300+1280+0  HDMI-A-0\n" ;;
--prop) printf "Screen 0: minimum 8 x 8\nVGA1 connected primary 1280x1024+0+0\n\tEDID: \n\t\t00ffffffffffff004142\n\tBorder: 0\nHDMI-A-0 connected 1920x1080+1280+0\n\tEDID: \n\t\t00ffffffffffff00\n\t\t4344\n\tscaling mode: None\n" ;;
esac'
: >"$tmp/bus"; XDG_SESSION_TYPE=x11 run brightness up
check "X11, nome da AMD: pela EDID" "$(last bus)" 9
stub xdotool 'printf "WINDOW=1\nX=10\nY=100\nWIDTH=200\nHEIGHT=200\nSCREEN=0\n"'
: >"$tmp/bus"; XDG_SESSION_TYPE=x11 run brightness up
check "X11, nome da Intel: pela EDID" "$(last bus)" 4
rm -r "$tmp/drm/card0-DP-1"
echo disconnected >"$tmp/drm/card0-HDMI-A-1/status"

# Painel do notebook.
echo disconnected >"$tmp/drm/card0-VGA-1/status"
mkdir -p "$tmp/drm/card0-eDP-1"; echo connected >"$tmp/drm/card0-eDP-1/status"
# shellcheck disable=SC2016
stub brightnessctl 'echo "$*" >>$T/painel; echo "intel_backlight,backlight,600,60%,1000"'
run brightness up
check "painel: brightnessctl" "$(last painel) $(last osd)" "-m -c backlight set +5% ▮▮▮▮▮▮▯▯▯▯  60%"
run brightness down
check "painel: nunca apaga" "$(last painel)" "-m -c backlight -n1% set 5%-"

run volume 2>/dev/null; check "uso errado" $? 2
PATH=$path
exit "$status"
