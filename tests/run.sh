#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Testes estáticos do Big WindowMaker. Executar da raiz do repositório.

# "teste && pass || fail" é proposital (pass só escreve) e os laços por
# palavra percorrem nomes de ícones e diretórios, sem espaços.
# shellcheck disable=SC2015,SC2013

set -u
cd "$(dirname "$0")/.." || exit 1
# Rodado de dentro de uma sessão Wayland (terminal do wlmaker), as
# ferramentas do X11 (zoom, localizar o ponteiro) se recusavam: os testes
# escolhem a sessão por conta própria.
unset WAYLAND_DISPLAY XDG_SESSION_TYPE
# Tudo o que os testes e os programas testados criam no diretório temporário
# fica num só, apagado na saída.
scratch=$(mktemp -d) || exit 1
export TMPDIR=$scratch
trap 'rm -rf "$scratch"' EXIT

failures=0
fail() {
	echo "FALHOU: $*" >&2
	failures=$((failures + 1))
}
pass() {
	echo "ok: $*"
}

# O catálogo dos dockapps vem do pacote big-wm-dockapp-catalog (repositório
# big-wm-dockapp-center); BIG_WM_DOCKAPP_CATALOG aponta para outro.
[ -r "${BIG_WM_DOCKAPP_CATALOG:-/usr/share/big-wm-dockapps/dockapps.ini}" ] ||
	fail "sem o catálogo dos dockapps (instale o big-wm-dockapp-catalog ou defina BIG_WM_DOCKAPP_CATALOG)"

# 1. Scripts de shell (os de Python ficam com o passo 1b).
shell_bins=() python_bins=()
for f in session/bin/*; do
	case $(head -n1 "$f") in
	*python*) python_bins+=("$f") ;;
	*) shell_bins+=("$f") ;;
	esac
done
if command -v shellcheck >/dev/null; then
	# UTF-8: no locale C o shellcheck aborta ao citar uma linha com acento
	# ("commitBuffer: invalid argument").
	sc() { LC_ALL=C.UTF-8 shellcheck "$@"; }
	if sc -x -P SCRIPTDIR/../.. "${shell_bins[@]}" &&
		sc -s bash session/lib/*.sh session/lib/big-wm-autostart-condition session/lib/wayland-bin/* &&
		sc session/lib/big-wm-pamac-tray session/lib/big-wm-airplay-setup &&
		sc session/zoom/big-wm-picom &&
		sc themes/boot/grub/gerar.sh themes/boot/plymouth/gerar.sh \
			themes/boot/plymouth/libalpm/plymouth-theme-big-wm &&
		sc data/libalpm/big-wm-language-tags &&
		sc -s bash pkgbuild/*.install &&
		sc -x -P SCRIPTDIR tests/run.sh tests/integration/*.sh tests/integration/xvfb tests/perf/*.sh \
			tests/notifications/focus-lab/run.sh tests/sun-type6/*.sh; then
		pass shellcheck
	else
		fail shellcheck
	fi
else
	echo "aviso: shellcheck não instalado, verificação pulada" >&2
fi
for f in "${shell_bins[@]}"; do
	bash -n "$f" || fail "sintaxe: $f"
done

# 1b. Scripts de Python.
for f in "${python_bins[@]}" session/lib/big-wm-plist session/lib/big-wm-wmstyle session/lib/big-wm-dockapps-autolaunch session/lib/big-wm-dock-audio session/lib/big-wm-dock-controller session/lib/big-wm-dock-clock session/lib/big-wm-dock-layout session/lib/big-wm-dock-commands session/lib/big-wm-clip-add session/lib/big-wm-send-key session/lib/big-wm-menu-migrate \
	tests/integration/*.py tests/perf/*.py tests/apps.py; do
	python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1]).read(), sys.argv[1])' "$f" ||
		fail "sintaxe: $f"
done

# 2. Property lists.
python3 -I tests/plistcheck.py --wings data/GNUstep/Defaults/* themes/WindowMaker/Themes/*/style \
	themes/WindowMaker/Styles/*.style && pass "plists do Window Maker" || fail "plists do Window Maker"
python3 -I tests/plistcheck.py data/wlmaker/*.plist data/wlmaker/*.plist.* data/wlmaker/Config.plist.in &&
	pass "plists do wlmaker" || fail "plists do wlmaker"

# 3. Arquivos .desktop. O validador não conhece as convenções dos gerenciadores
#    de login (Type=XSession, DesktopNames) nem nomes de ambiente fora da lista
#    da freedesktop.org (WindowMaker, wlmaker); só essas mensagens são toleradas.
if command -v desktop-file-validate >/dev/null; then
	errors=$(desktop-file-validate session/autostart/*.desktop session/autostart-wayland/*.desktop session/xsessions/*.desktop \
		session/wayland-sessions/*.desktop welcome/data/*.desktop data/applications/*.desktop 2>&1 |
		grep -v -E 'unregistered value "(WindowMaker|wlmaker)"|"XSession" for key "Type"|key "DesktopNames"')
	if [ -z "$errors" ]; then
		pass desktop-file-validate
	else
		echo "$errors" >&2
		fail desktop-file-validate
	fi
fi

# 4. Autostart nunca pode vazar para outros ambientes (Plasma, XFCE, GNOME...)
#    nem usar chaves que o systemd-xdg-autostart-generator ignora.
for f in session/autostart/*.desktop session/autostart-wayland/*.desktop; do
	grep -q '^OnlyShowIn=' "$f" || fail "$f sem OnlyShowIn"
	grep -q '^X-GNOME-Autostart-Phase=' "$f" && fail "$f usa X-GNOME-Autostart-Phase (ignorado pelo systemd)"
	grep '^OnlyShowIn=' "$f" | grep -q -v -E '^OnlyShowIn=((WindowMaker|wlmaker);)+$' &&
		fail "$f: OnlyShowIn deve conter só WindowMaker/wlmaker"
done
pass "autostart restrito às sessões Big WindowMaker"

# 5. Instalação: nada fora dos caminhos permitidos. O Big WindowMaker não
#    pode tocar /etc/skel, binários do Window Maker nem arquivos de outros pacotes.
destdir=$(mktemp -d)
if make -s install-session SESSION_BIN="big-wm-ausente big-wm-open" DESTDIR="$destdir" >/dev/null 2>&1; then
	fail "make install-session: um programa que falta não parou a instalação"
fi
if make -s install DESTDIR="$destdir" >/dev/null; then
	pass "make install"
	# As ferramentas leem as traduções do domínio big-wm daqui (não do
	# sistema): os testes abaixo que esperam textos em pt_BR usam os
	# catálogos deste checkout.
	export BIGWM_LOCALEDIR=$destdir/usr/share/locale
	[ -s "$BIGWM_LOCALEDIR/pt_BR/LC_MESSAGES/big-wm.mo" ] || fail "make install: sem o big-wm.mo do pt_BR"
	allowed='^/(usr/bin/(startbigwm|startbigwm-wayland|big-wm-[a-z-]+|grub-resolucao)$|usr/lib/systemd/system/big-wm-(grub-resolucao|intel-gen4)\.service$|usr/lib/systemd/system/big-first-boot\.service\.d/big-wm\.conf$|usr/lib/big-wm/|usr/lib/qt6/qml/kvantum/qmldir$|usr/lib/udev/rules\.d/70-big-wm-sun-type6-check\.rules$|usr/lib/systemd/user/(big-wm-|(app-[^/]+@autostart|sync-gnome-theme-to-qt|pamac-tray|dunst)\.service\.d/big-wm\.conf$)|etc/xdg/autostart/big-wm-|etc/ufw/applications\.d/big-wm-uxplay$|etc/xdg/(windowmaker|wlmaker)-(mimeapps|xdg-terminals)\.list$|usr/share/(big-wm/|desktop-identity/big-wm\.conf$|xfce4/helpers/big-wm-terminal\.desktop$|backgrounds/big-wm/|icons/hicolor/[a-z0-9]+/apps/big-wm(-tabbed-dock)?\.(png|svg)$|themes/BigWindowMaker/|icons/BigWindowMaker/|slick-greeter/badges/big-wm(-wayland)?\.svg$|xsessions/big-wm|wayland-sessions/big-wm|xdg-desktop-portal/(windowmaker|wlmaker)-portals\.conf|wlmaker/icons/big-wm-|WindowMaker/(Themes|Styles|Icons)/|plymouth/themes/big-wm/|libalpm/(hooks/(80-plymouth-theme-big-wm-(antes|depois)|big-wm-name|big-wm-display-manager|big-wm-language-tags|big-wm-blender-hip)\.hook|scripts/(plymouth-theme-big-wm|big-wm-name|big-wm-display-manager|big-wm-language-tags|big-wm-blender-hip))$|applications/(big-wm-tabbed-dock-preferences|org\.communitybig\.BigWindowMaker\.About|org\.bigwindowmaker\.(Scrcpy|AirPlay|HPDeviceManager|HPScan|Launcher|Clipboard|LockSettings))\.desktop$|locale/[A-Za-z_@]+/LC_MESSAGES/big-wm(-tabbed-dock)?\.mo$)|boot/grub/themes/big-wm/)'
	while IFS= read -r path; do
		rel=${path#"$destdir"}
		[[ $rel =~ $allowed ]] || fail "arquivo instalado fora dos caminhos permitidos: $rel"
	done < <(find "$destdir" \( -type f -o -type l \))
	[ -L "$destdir/usr/share/backgrounds/big-wm/default.jpg" ] &&
		[ -e "$destdir/usr/share/backgrounds/big-wm/default.jpg" ] || fail "default.jpg quebrado"
	# Ícones e wallpapers referenciados pela configuração precisam existir.
	for icon in $(grep -h -o 'big-wm-[a-z0-9-]*\.png' data/GNUstep/Defaults/* data/wlmaker/*); do
		find "$destdir" -name "$icon" | grep -q . || fail "ícone referenciado não instalado: $icon"
	done
	for bg in $(grep -h -o '/usr/share/backgrounds/big-wm/[a-z0-9.-]*' -r data themes); do
		[ -e "$destdir$bg" ] || fail "wallpaper referenciado não instalado: $bg"
	done
	# Tema de ícones BigWindowMaker: links sem destino quebrado, diretórios
	# do index.theme presentes e os PNG do Window Maker (64 px) e do wlmaker
	# (56 px) gerados para cada SVG.
	theme=$destdir/usr/share/icons/BigWindowMaker
	while IFS= read -r link; do
		[ -e "$link" ] || fail "tema de ícones: link quebrado ${link#"$theme"/}"
	done < <(find "$theme" -type l)
	for d in $(sed -n 's/^Directories=//p' "$theme/index.theme" | tr ',' ' '); do
		[ -d "$theme/$d" ] || fail "tema de ícones: falta o diretório $d do index.theme"
	done
	for name in places/folder apps/utilities-terminal apps/big-wm-fileviewer apps/firefox apps/web-browser; do
		[ -e "$theme/scalable/$name.svg" ] || fail "tema de ícones: falta $name"
	done
	for svg in themes/icons/svg/*.svg; do
		i=${svg##*/}
		i=${i%.svg}
		python3 -I -c 'import sys, xml.etree.ElementTree as E; E.parse(sys.argv[1])' "$svg" || fail "SVG inválido: $svg"
		[ -s "$destdir/usr/share/WindowMaker/Icons/big-wm-$i.png" ] || fail "PNG do Window Maker não gerado: big-wm-$i.png"
		[ -s "$destdir/usr/share/wlmaker/icons/big-wm-$i-56x56.png" ] || fail "PNG do wlmaker não gerado: big-wm-$i-56x56.png"
	done
	# Todo programa de session/bin vai para o pacote (o big-wm-clipboard
	# ficou de fora da lista do Makefile uma vez).
	for f in session/bin/*; do
		[ -x "$destdir/usr/bin/${f##*/}" ] || fail "make install não instala ${f##*/} (SESSION_BIN/WAYLAND_BIN)"
	done
	pass "caminhos instalados"

	# Temas de boot: tudo o que o theme.txt e o script do Plymouth pedem existe,
	# e cada fonte pedida pelo tema tem um .pf2 com esse nome.
	check_grub_theme() { # diretório do tema
		local t=$1/theme.txt f nome
		grep -q '@[A-Z_]*@' <(grep -v -e '@KEYMAP_SHORT@' -e '@TIMEOUT_NOTIFICATION_MIDDLE@' "$t") &&
			fail "tema do GRUB: marcador não substituído em $t"
		for f in $(sed -n 's/^[[:space:]]*\(file\|selected_item_pixmap_style\|scrollbar_frame\|scrollbar_thumb\)[[:space:]]*=[[:space:]]*"\(.*\)"/\2/p' "$t"); do
			compgen -G "$1/$f" >/dev/null || fail "tema do GRUB: falta $f"
		done
		while IFS= read -r nome; do
			grep -l -a -F "$nome" "$1"/*.pf2 >/dev/null || fail "tema do GRUB: nenhum .pf2 com a fonte \"$nome\""
		done < <(sed -n 's/.*font[[:space:]]*[:=][[:space:]]*"\([^"]*\)".*/\1/p' "$t" | sort -u)
	}
	check_grub_theme "$destdir/boot/grub/themes/big-wm"
	live=$(mktemp -d)
	if themes/boot/grub/gerar.sh "$live" live; then
		check_grub_theme "$live"
		grep -q 'Big WindowMaker Live' "$live/theme.txt" || fail "tema live sem o título da live"
	else
		fail "tema do GRUB da live"
	fi
	rm -rf "$live"
	ply=$destdir/usr/share/plymouth/themes/big-wm
	for f in $(grep -o 'Image("[^"]*")' "$ply/big-wm.script" | cut -d'"' -f2) \
		$(grep -o -E '(retangulo|relevo)\("[a-z-]+"(, "[a-z-]+")?' "$ply/big-wm.script" | grep -o '"[a-z-]*"' | tr -d '"' | sed 's/.*/cor-&.png/'); do
		[ -s "$ply/$f" ] || fail "tema do Plymouth: falta $f"
	done
	grep -qx 'ScriptFile=/usr/share/plymouth/themes/big-wm/big-wm.script' "$ply/big-wm.plymouth" ||
		fail "tema do Plymouth: ScriptFile"
	pass "temas de boot (GRUB e Plymouth)"
else
	fail "make install"
fi

# 5b. grub-resolucao: EDID e sysfs sintéticos, grub-mkconfig falso que lê o
#     /etc/default/grub e o grub.d como o verdadeiro.
gr=$(mktemp -d)
grtool=themes/boot/grub/grub-resolucao
# big-first-boot roda o grub-mkconfig no mesmo boot: em paralelo o nosso falha
grep -qx 'After=big-first-boot.service' themes/boot/grub/big-wm-grub-resolucao.service ||
	fail "big-wm-grub-resolucao.service sem After=big-first-boot.service"
# monitor <nome> <LxA|""> [modos]: conector conectado com EDID (ou sem)
monitor() {
	local d=$gr/sys/class/drm/card0-$1
	mkdir -p "$d" && echo connected >"$d/status"
	printf '%s\n' "${@:3}" >"$d/modes"
	if [ -n "$2" ]; then
		python3 -I -c 'import sys
w, h = map(int, sys.argv[1].split("x"))
e = bytearray(128)
e[0:8] = b"\x00\xff\xff\xff\xff\xff\xff\x00"
e[54], e[55] = 0x02, 0x3a
e[56], e[58] = w & 0xff, (w >> 8) << 4
e[59], e[61] = h & 0xff, (h >> 8) << 4
sys.stdout.buffer.write(bytes(e))' "$2" >"$d/edid"
	else
		: >"$d/edid"
	fi
}
grreset() { # novo sistema falso; $1 = uefi|bios
	rm -rf "${gr:?}/sys" "${gr:?}/raiz"
	mkdir -p "$gr/sys/class/drm" "$gr/raiz/etc/default/grub.d" "$gr/raiz/boot/grub"
	[ "$1" = uefi ] && mkdir -p "$gr/sys/firmware/efi"
	printf 'GRUB_TIMEOUT=5\n# comentário do usuário\n' >"$gr/raiz/etc/default/grub"
	printf 'GRUB_GFXMODE="1024x768,800x600,auto"\n' >"$gr/raiz/etc/default/grub.d/big-wm-theme.cfg"
	echo quiet >"$gr/cmdline"
}
cat >"$gr/mkconfig" <<'EOF'
#!/bin/bash
echo "chamado LC_ALL=${LC_ALL-nenhum}" >>"$RAIZ/../mkconfig.log"
[ "${FALHAR:-}" = 1 ] && { echo "erro de teste" >&2; exit 1; }
. "$RAIZ/etc/default/grub"
for x in "$RAIZ"/etc/default/grub.d/*.cfg; do [ -e "$x" ] && . "$x"; done
# como o 00_header: o gfxmode só com a saída gfxterm (a padrão)
[ "${FALHAR:-}" = lista ] && GRUB_GFXMODE=auto
case " ${GRUB_TERMINAL:-${GRUB_TERMINAL_OUTPUT:-gfxterm}} " in
*" gfxterm "*) printf 'set gfxmode=%s\n' "$GRUB_GFXMODE" >"$2" ;;
*) : >"$2" ;;
esac
printf 'set gfxpayload=%s\n' "${GRUB_GFXPAYLOAD_LINUX:-}" >>"$2"
EOF
chmod +x "$gr/mkconfig"
grrun() {
	env BIG_WM_GRUB_SYSFS="$gr/sys" BIG_WM_GRUB_CMDLINE="$gr/cmdline" BIG_WM_GRUB_MKCONFIG="$gr/mkconfig" \
		RAIZ="$gr/raiz" bash "$grtool" --raiz "$gr/raiz" "$@" 2>>"$gr/log"
}
grcfg() { cat "$gr/raiz/boot/grub/grub.cfg" 2>/dev/null; }
nbackups() { find "$gr/raiz/var/lib/big-wm/grub-resolucao" -name 'backup-*' 2>/dev/null | wc -l; }
# Um monitor Full HD, UEFI: nativa, dois modos 16:9 menores, reservas, auto, keep.
grreset uefi
monitor HDMI-A-1 1920x1080 1920x1080 3840x2160
grrun --auto
[ "$(grcfg)" = "$(printf 'set gfxmode=1920x1080,1600x900,1366x768,1024x768,800x600,auto\nset gfxpayload=keep')" ] ||
	fail "grub-resolucao: Full HD no UEFI: $(grcfg)"
grep -q '^# comentário do usuário$' "$gr/raiz/etc/default/grub" || fail "grub-resolucao: mexeu no /etc/default/grub"
[ "$(stat -c %a "$gr/raiz/etc/default/grub.d/zz-big-wm-resolucao.cfg")" = 644 ] || fail "grub-resolucao: permissão do arquivo"
# Idempotente: a segunda vez não muda nada nem guarda outro backup.
grrun --auto
[ "$(nbackups)" = 1 ] || fail "grub-resolucao: segunda execução não foi idempotente ($(nbackups) backups)"
# Restaurar: volta ao que era (sem o arquivo) e regenera.
grrun --restaurar
[ ! -e "$gr/raiz/etc/default/grub.d/zz-big-wm-resolucao.cfg" ] &&
	[ "$(grcfg)" = "$(printf 'set gfxmode=1024x768,800x600,auto\nset gfxpayload=')" ] ||
	fail "grub-resolucao --restaurar: $(grcfg)"
grrun --restaurar
[ $? = 6 ] || fail "grub-resolucao --restaurar sem backup deveria sair com 6"
# Três monitores com o painel do notebook: o painel decide.
grreset uefi
monitor DP-1 3440x1440
monitor eDP-1 1920x1200
monitor HDMI-A-1 2560x1080
grrun --auto
grcfg | grep -qx 'set gfxmode=1920x1200,1680x1050,1440x900,1024x768,800x600,auto' ||
	fail "grub-resolucao: painel interno com monitores externos: $(grcfg)"
# Monitores externos (ultrawide e Full HD): o menor decide; BIOS sem keep.
grreset bios
monitor DP-1 3440x1440
monitor DP-2 1920x1080
grrun --auto
[ "$(grcfg)" = "$(printf 'set gfxmode=1920x1080,1600x900,1366x768,1024x768,800x600,auto\nset gfxpayload=')" ] ||
	fail "grub-resolucao: dois externos no BIOS: $(grcfg)"
# Ultrawide sozinho: 21:9 menor e as reservas 4:3.
grreset uefi
monitor DP-1 3440x1440
grrun --auto
grcfg | grep -qx 'set gfxmode=3440x1440,2560x1080,1024x768,800x600,auto' || fail "grub-resolucao: ultrawide: $(grcfg)"
# Sem EDID: o modo preferido do KMS; o GRUB_GFXPAYLOAD_LINUX do administrador fica.
grreset uefi
echo 'GRUB_GFXPAYLOAD_LINUX=text' >>"$gr/raiz/etc/default/grub"
monitor Virtual-1 "" 1280x800 1024x768
grrun --auto
[ "$(grcfg)" = "$(printf 'set gfxmode=1280x800,1024x768,800x600,auto\nset gfxpayload=text')" ] ||
	fail "grub-resolucao: sem EDID / payload do administrador: $(grcfg)"
# Nenhum monitor conhecido (máquina virtual sem EDID nem modos): nada muda.
grreset uefi
grrun --auto
[ ! -e "$gr/raiz/etc/default/grub.d/zz-big-wm-resolucao.cfg" ] || fail "grub-resolucao: gravou sem monitor"
# Falha do grub-mkconfig: a configuração anterior volta e o grub.cfg é refeito.
grreset uefi
monitor HDMI-A-1 1920x1080
printf 'GRUB_GFXMODE="1280x1024,auto"\n' >"$gr/raiz/etc/default/grub.d/zz-big-wm-resolucao.cfg"
FALHAR=1 grrun --auto
[ $? = 4 ] && [ "$(cat "$gr/raiz/etc/default/grub.d/zz-big-wm-resolucao.cfg")" = 'GRUB_GFXMODE="1280x1024,auto"' ] ||
	fail "grub-resolucao: falha do grub-mkconfig não restaurou a configuração anterior"
[ "$(nbackups)" = 1 ] && grrun --restaurar && grcfg | grep -qx 'set gfxmode=1280x1024,auto' ||
	fail "grub-resolucao: o grub.cfg não devolvido ficou sem o --restaurar: $(grcfg)"
FALHAR=lista grrun --auto
[ $? = 4 ] && [ "$(nbackups)" = 0 ] || fail "grub-resolucao: a falha devolvida deixou o backup para o --restaurar"
# O menu sai no idioma do sistema, não no C da leitura deste script.
rm -f "$gr/mkconfig.log"
(unset LC_ALL; grrun --auto)
[ "$(cat "$gr/mkconfig.log")" = 'chamado LC_ALL=nenhum' ] || fail "grub-resolucao: grub-mkconfig com $(cat "$gr/mkconfig.log")"
# Um --raiz vazio não vale como o sistema em execução.
for a in "--raiz" "--raiz="; do
	bash "$grtool" --listar "$a" >/dev/null 2>&1
	[ $? = 1 ] || fail "grub-resolucao: aceitou $a sem o diretório"
done
# Menu do GRUB em texto (o grub-mkconfig não grava o gfxmode): no primeiro
# boot, nada muda, o grub-mkconfig não roda e a marca fica (a unidade não
# volta a cada boot).
for grterm in 'GRUB_TERMINAL_OUTPUT=console' 'GRUB_TERMINAL="serial console"' \
	'GRUB_TERMINAL_OUTPUT="console" # menu em texto'; do
	grreset uefi
	monitor HDMI-A-1 1920x1080
	echo "$grterm" >>"$gr/raiz/etc/default/grub"
	# shellcheck disable=SC2016 # o $ é do arquivo do grub.d
	printf 'GRUB_CMDLINE_LINUX="$GRUB_CMDLINE_LINUX quiet"\n' >"$gr/raiz/etc/default/grub.d/50-outro.cfg"
	rm -f "$gr/mkconfig.log"
	grrun --primeiro-boot && [ -e "$gr/raiz/var/lib/big-wm/grub-resolucao/primeiro-boot" ] &&
		[ ! -e "$gr/raiz/etc/default/grub.d/zz-big-wm-resolucao.cfg" ] && [ ! -e "$gr/mkconfig.log" ] ||
		fail "grub-resolucao: menu em texto ($grterm) no primeiro boot: $(tail -n1 "$gr/log")"
done
# O grub.cfg gerado sem o gfxmode esperado: a configuração anterior volta.
grreset uefi
monitor HDMI-A-1 1920x1080
printf 'GRUB_GFXMODE="1280x1024,auto"\n' >"$gr/raiz/etc/default/grub.d/zz-big-wm-resolucao.cfg"
# shellcheck disable=SC2016 # o $2 é do script gerado
printf '#!/bin/bash\nprintf "set gfxmode=auto\\n" >"$2"\n' >"$gr/mkconfig-errado"
chmod +x "$gr/mkconfig-errado"
env BIG_WM_GRUB_SYSFS="$gr/sys" BIG_WM_GRUB_CMDLINE="$gr/cmdline" BIG_WM_GRUB_MKCONFIG="$gr/mkconfig-errado" \
	bash "$grtool" --raiz "$gr/raiz" --auto 2>>"$gr/log"
[ $? = 4 ] && [ "$(cat "$gr/raiz/etc/default/grub.d/zz-big-wm-resolucao.cfg")" = 'GRUB_GFXMODE="1280x1024,auto"' ] ||
	fail "grub-resolucao: grub.cfg sem o gfxmode gravado não restaurou a configuração anterior"
# Primeiro boot: uma vez só, mesmo que o grub.d mude depois (o usuário apagou
# a configuração).
grreset uefi
monitor HDMI-A-1 1920x1080
grrun --primeiro-boot
rm "$gr/raiz/etc/default/grub.d/zz-big-wm-resolucao.cfg"
grrun --primeiro-boot
[ "$(nbackups)" = 1 ] && [ ! -e "$gr/raiz/etc/default/grub.d/zz-big-wm-resolucao.cfg" ] ||
	fail "grub-resolucao --primeiro-boot gravou de novo depois da marca ($(nbackups) backups)"
# Sem --raiz, só o root grava (saída 2, antes de tocar no sistema).
if [ "$(id -u)" != 0 ]; then
	grout=$(env BIG_WM_GRUB_SYSFS="$gr/sys" BIG_WM_GRUB_CMDLINE="$gr/cmdline" BIG_WM_GRUB_MKCONFIG="$gr/mkconfig" \
		RAIZ="$gr/raiz" bash "$grtool" --auto 2>&1)
	[ $? = 2 ] && [[ $grout == *root* ]] || fail "grub-resolucao sem root: $grout"
else
	echo "aviso: testes rodando como root, recusa do grub-resolucao sem root pulada" >&2
fi
# Sem GRUB: nada muda (saída 3).
grreset uefi
monitor HDMI-A-1 1920x1080
rm -r "$gr/raiz/boot/grub"
grrun --auto
[ $? = 3 ] && [ ! -e "$gr/raiz/etc/default/grub.d/zz-big-wm-resolucao.cfg" ] || fail "grub-resolucao: sem GRUB deveria sair com 3"
# Sistema Live (sem --raiz): recusa antes de qualquer coisa.
echo 'BOOT_IMAGE=/boot/vmlinuz misobasedir=manjaro' >"$gr/cmdline"
env BIG_WM_GRUB_SYSFS="$gr/sys" BIG_WM_GRUB_CMDLINE="$gr/cmdline" bash "$grtool" --auto 2>/dev/null
[ $? = 5 ] || fail "grub-resolucao: no Live deveria sair com 5"
# --listar não grava nada.
grreset uefi
monitor HDMI-A-1 1920x1080
grrun --listar | grep -q 'Sugestão (monitor HDMI-A-1): GRUB_GFXMODE="1920x1080,' &&
	[ ! -e "$gr/raiz/etc/default/grub.d/zz-big-wm-resolucao.cfg" ] || fail "grub-resolucao --listar"
rm -rf "$gr"
pass "grub-resolucao (EDID, vários monitores, ultrawide, BIOS/UEFI, backup, restaurar, falhas, Live)"

# 6. big-wm-firstrun: aplica padrões numa conta vazia e não sobrescreve nada.
home=$(mktemp -d)
fakeroot=$destdir
run_firstrun() {
	sed -e "s|^datadir=.*|datadir=$fakeroot/usr/share/big-wm|" \
		-e "s|^kvantumdir=.*|kvantumdir=$home/kvantum|" \
		-e "s|^ashyterm=.*|ashyterm=$home/ashyterm|" \
		-e "s|^ashyterm_python=.*|ashyterm_python=(env PYTHONPATH=$home/ashyterm-py python3)|" \
		-e "s|^ashyterm_frame=.*|ashyterm_frame=$home/ashyterm-lib/wm_frame.py|" \
		-e "s|^wmicons=.*|wmicons=$fakeroot/usr/share/WindowMaker/Icons|" \
		session/bin/big-wm-firstrun >"$home/firstrun" || return 1
	# Cada chamada é o primeiro login da sessão depois da atualização, menos
	# com KEEP_OFFERS: o que já foi oferecido uma vez continua marcado.
	[ -n "${KEEP_OFFERS:-}" ] ||
		rm -f "$home/.config/big-wm/migrations"/{menu-items,file-manager}-"${*: -1}" \
			"$home/.config/big-wm/migrations/${*: -1}-keys"
	PATH=$center_bin:$PATH HOME=$home XDG_CONFIG_HOME=$home/.config XDG_DATA_HOME=$home/.local/share LANG=$1 \
		BIGWM_LIBDIR=$fakeroot/usr/lib/big-wm bash "$home/firstrun" "${@:2}"
}
# A Central de DockApps instalada: sem ela, o menu volta a ter Dockapps.
center_bin=$home/center-bin
mkdir -p "$center_bin"
printf '#!/bin/sh\n' >"$center_bin/big-wm-dockapp-center"
chmod +x "$center_bin/big-wm-dockapp-center"
mkdir -p "$home/kvantum/QTStepOpenStep"
touch "$home/ashyterm"
mkdir -p "$home/ashyterm-py/ashyterm/settings"
touch "$home/ashyterm-py/ashyterm/__init__.py" "$home/ashyterm-py/ashyterm/settings/__init__.py"
cat >"$home/ashyterm-py/ashyterm/settings/config.py" <<'EOF'
class DefaultSettings:
    @staticmethod
    def get_defaults():
        return {"color_scheme": 1, "font": "Mono 12", "shortcuts": {"copy": "<Control>c"}, "transparency": 16, "x": 0}
EOF
if run_firstrun pt_BR.UTF-8 x11 && run_firstrun pt_BR.UTF-8 wayland; then
	for f in GNUstep/Defaults/WindowMaker GNUstep/Defaults/WMRootMenu GNUstep/Defaults/WMState \
		.config/wlmaker/Config.plist .config/wlmaker/RootMenu.plist \
		.config/picom/picom.conf; do
		[ -e "$home/$f" ] || fail "firstrun não criou $f"
	done
	# Um atalho padrão tirado de uma conta nova não volta no login seguinte.
	wlconfig=$home/.config/wlmaker/Config.plist
	cp "$wlconfig" "$home/Config.plist"
	sed -i '/"Logo+V" = /d' "$wlconfig"
	KEEP_OFFERS=1 run_firstrun pt_BR.UTF-8 wayland
	grep -q '"Logo+V" = ' "$wlconfig" && fail "firstrun: um atalho tirado de uma conta nova voltou"
	mv "$home/Config.plist" "$wlconfig"
	# Desligado logo depois do primeiro login, os arquivos ficam vazios: com o
	# menu assim, o wlmaker não abre.
	lost=(GNUstep/Defaults/WMRootMenu GNUstep/Defaults/WMState .config/picom/picom.conf
		.config/wlmaker/Config.plist .config/wlmaker/RootMenu.plist .config/wlmaker/State.plist)
	mkdir "$home/before"
	for f in "${lost[@]}"; do cp "$home/$f" "$home/before/" && : >"$home/$f"; done
	run_firstrun pt_BR.UTF-8 wayland >/dev/null 2>&1 && run_firstrun pt_BR.UTF-8 x11 >/dev/null 2>&1
	for f in "${lost[@]}"; do
		cmp -s "$home/before/${f##*/}" "$home/$f" ||
			fail "firstrun: $f vazio não voltou ao padrão: $(diff "$home/before/${f##*/}" "$home/$f" | head -5)"
	done
	rm -r "$home/before"
	# O Dock que volta sem o WMState passa de novo pela retirada do que não
	# está instalado.
	mark=$home/.config/big-wm/migrations/dock-layout-2026-12-x11
	mkdir -p "${mark%/*}" && : >"$mark" && rm "$home/GNUstep/Defaults/WMState" &&
		run_firstrun pt_BR.UTF-8 x11 >/dev/null 2>&1 && [ ! -e "$mark" ] ||
		fail "firstrun: o Dock que voltou ao padrão não foi conferido com o que está instalado"
	grep -q 'Aplicativos' "$home/GNUstep/Defaults/WMRootMenu" || fail "menu pt_BR não foi escolhido"
	grep -qx 'theme=QTStepOpenStep' "$home/.config/Kvantum/kvantum.kvconfig" || fail "firstrun não escolheu o QTStep no Kvantum"
	cmp -s "$home/.config/fastfetch/ascii-art" data/fastfetch/ascii-art &&
		python3 -I -c 'import json,sys,re; json.loads(re.sub(r"(?m)^\s*//.*$","",open(sys.argv[1]).read()))' "$home/.config/fastfetch/config.jsonc" ||
		fail "firstrun não instalou o fastfetch do Big WindowMaker"
	# A versão anterior, intocada, é trocada; uma editada pelo usuário fica.
	for antigo in tests/data/fastfetch-config-*.jsonc; do
		cp "$antigo" "$home/.config/fastfetch/config.jsonc"
		run_firstrun pt_BR.UTF-8 x11 >/dev/null 2>&1
		cmp -s "$home/.config/fastfetch/config.jsonc" data/fastfetch/config.jsonc ||
			fail "firstrun não atualizou o fastfetch de fábrica (${antigo##*/})"
	done
	{ cat tests/data/fastfetch-config-2026-11.jsonc; echo "// meu"; } >"$home/.config/fastfetch/config.jsonc"
	run_firstrun pt_BR.UTF-8 x11 >/dev/null 2>&1
	grep -q '^// meu$' "$home/.config/fastfetch/config.jsonc" || fail "firstrun trocou um fastfetch editado pelo usuário"
	# O logo antigo, intocado, é trocado pelo atual; um do usuário fica.
	cp tests/data/fastfetch-ascii-art-2026-11 "$home/.config/fastfetch/ascii-art"
	run_firstrun pt_BR.UTF-8 x11 >/dev/null 2>&1
	cmp -s "$home/.config/fastfetch/ascii-art" data/fastfetch/ascii-art ||
		fail "firstrun não trocou o logo antigo do fastfetch"
	echo meu >"$home/.config/fastfetch/ascii-art"
	run_firstrun pt_BR.UTF-8 x11 >/dev/null 2>&1
	grep -qx meu "$home/.config/fastfetch/ascii-art" || fail "firstrun trocou um logo do fastfetch feito pelo usuário"
	# Conta sem o arquivo; depois, o que só tinha a transparência é refeito.
	for conta in nova antiga; do
		python3 -I -c 'import json, sys; assert json.load(open(sys.argv[1])) == {
			"color_scheme": 1, "font": "Mono 12", "shortcuts": {"copy": "<Control>c"}, "transparency": 22}' \
			"$home/.config/ashyterm/settings.json" ||
			fail "firstrun: AshyTerm sem a transparência ou os padrões dele (conta $conta)"
		echo '{"transparency": 22}' >"$home/.config/ashyterm/settings.json"
		run_firstrun pt_BR.UTF-8 x11 >/dev/null 2>&1
	done
	echo '{"transparency": 5}' >"$home/.config/ashyterm/settings.json"
	run_firstrun pt_BR.UTF-8 x11 >/dev/null 2>&1
	grep -qx '{"transparency": 5}' "$home/.config/ashyterm/settings.json" || fail "firstrun trocou a configuração do AshyTerm do usuário"
	# A pasta de imagens é a do xdg-user-dirs (Imagens com pt_BR instalado,
	# Pictures sem o locale), nunca outra ao lado dela.
	pictures=$(HOME=$home XDG_CONFIG_HOME=$home/.config xdg-user-dir PICTURES 2>/dev/null)
	[ -n "$pictures" ] && [ "$pictures" != "$home" ] || pictures=$home/Pictures
	[ "$(readlink "$home/GNUstep/Library/WindowMaker/Screenshots")" = "$pictures/Capturas de tela" ] &&
		[ -d "$pictures/Capturas de tela" ] || fail "pasta de capturas não foi ligada a Imagens"
	[ -e "$home/GNUstep/Library/WindowMaker/autostart" ] && fail "firstrun não deve criar autostart (o Window Maker chamaria system())"
	# Sem LANG (o script roda com set -u): o menu em inglês e as etapas
	# depois das pastas também rodam.
	nolang=$(mktemp -d)
	mkdir -p "$nolang/kvantum/QTStepOpenStep"
	sed -e "s|^datadir=.*|datadir=$fakeroot/usr/share/big-wm|" -e "s|^kvantumdir=.*|kvantumdir=$nolang/kvantum|" \
		session/bin/big-wm-firstrun >"$nolang/firstrun"
	env -u LANG -u LC_ALL PATH="$center_bin:$PATH" HOME="$nolang" XDG_CONFIG_HOME="$nolang/.config" XDG_DATA_HOME="$nolang/.local/share" \
		BIGWM_LIBDIR="$fakeroot/usr/lib/big-wm" BIGWM_FIREFOX_THEME="$nolang/nada" bash "$nolang/firstrun" x11 2>/dev/null
	cmp -s "$nolang/GNUstep/Defaults/WMRootMenu" data/GNUstep/Defaults/WMRootMenu &&
		grep -qx 'theme=QTStepOpenStep' "$nolang/.config/Kvantum/kvantum.kvconfig" ||
		fail "firstrun sem LANG: sem o menu em inglês ou parou antes do Kvantum"
	rm -rf "$nolang"
	grep -q -e '@XKB_' -e '@ACUTE_' "$home/.config/wlmaker/Config.plist" && fail "Config.plist com marcadores não substituídos"
	python3 -I tests/plistcheck.py "$home/.config/wlmaker/Config.plist" || fail "Config.plist gerado inválido"
	grep -q 'GeneratePlistMenu, "big-wm-appmenu --wlmaker"' "$home/.config/wlmaker/RootMenu.plist" ||
		fail "menu Wayland sem o submenu Aplicativos gerado"
	# Efeitos visuais desligados por uma versão anterior: o login Wayland
	# também passa o picom.desktop marcado ao big-wm-picom.desktop.
	mkdir -p "$home/.config/autostart" "$home/stub"
	printf '#!/bin/sh\nexit 0\n' >"$home/stub/systemctl"
	chmod +x "$home/stub/systemctl"
	printf '[Desktop Entry]\nType=Application\nName=picom\nHidden=true\nX-BigWM-Compositor=off\n' \
		>"$home/.config/autostart/picom.desktop"
	PATH="$home/stub:$PATH" run_firstrun pt_BR.UTF-8 wayland
	[ ! -e "$home/.config/autostart/picom.desktop" ] &&
		grep -qx 'X-BigWM-Compositor=off' "$home/.config/autostart/big-wm-picom.desktop" ||
		fail "firstrun wayland: Efeitos visuais desligados antes não passaram ao big-wm-picom.desktop"
	rm -r "$home/stub" "$home/.config/autostart/big-wm-picom.desktop"
	# Config.plist de uma versão anterior: só as linhas antigas mudam.
	wlconfig=$home/.config/wlmaker/Config.plist
	sed -i -e 's#"big-wm-open apps"#"rofi -show drun"#' \
		-e 's#Command = "/usr/bin/big-wm-lock";#Command = "/usr/bin/swaylock -f -c 202a2e";#' "$wlconfig"
	run_firstrun pt_BR.UTF-8 wayland
	grep -q '"Logo+space" = (ShellExecute, "big-wm-open apps");' "$wlconfig" &&
		grep -q 'Command = "/usr/bin/big-wm-lock";' "$wlconfig" ||
		fail "firstrun não migrou o Config.plist do wlmaker"
	# Atalhos novos (captura de janela, Forçar o fechamento) entram uma vez.
	sed -i -e '/"Alt+Print"/d' -e '/"Ctrl+Alt+Escape"/d' -e '/"Logo+V"/d' \
		-e '/"Logo+R"/d' -e '/"Alt+space"/d' -e '/"Ctrl+Shift+Escape"/d' \
		-e '/"Logo+O"/d' -e '/"Logo+Ctrl+9"/d' "$wlconfig"
	run_firstrun pt_BR.UTF-8 wayland
	run_firstrun pt_BR.UTF-8 wayland
	if grep -qa ForceCloseSelect "$(command -v wlmaker || echo /nao/existe)" 2>/dev/null; then
		fc_key='"Ctrl+Alt+Escape" = ForceCloseSelect;'
	else
		fc_key='"Ctrl+Alt+Escape" = (ShellExecute, "big-wm-kill");'
	fi
	[ "$(grep -cF "$fc_key" "$wlconfig")" = 1 ] &&
		[ "$(grep -c '"Logo+V" = (ShellExecute, "big-wm-open clipboard");' "$wlconfig")" = 1 ] &&
		[ "$(grep -c '"Alt+Print" = (ShellExecute, "big-wm-screenshot window");' "$wlconfig")" = 1 ] &&
		[ "$(grep -c '"Logo+R" = (ShellExecute, "big-wm-open run");' "$wlconfig")" = 1 ] &&
		[ "$(grep -c '"Alt+space" = (ShellExecute, "big-wm-open apps");' "$wlconfig")" = 1 ] &&
		[ "$(grep -c '"Ctrl+Shift+Escape" = (ShellExecute, "big-wm-open taskmanager");' "$wlconfig")" = 1 ] &&
		[ "$(grep -c '"Logo+O" = (Zones, "overview toggle");' "$wlconfig")" = 1 ] &&
		[ "$(grep -c '"Logo+Ctrl+9" = (Zones, "workspace move-column 9");' "$wlconfig")" = 1 ] &&
		python3 -I tests/plistcheck.py "$wlconfig" || fail "firstrun não acrescentou os atalhos novos do wlmaker"
	# O que o usuário tirou do menu ou dos atalhos não volta no login seguinte.
	old_menu=$home/GNUstep/Defaults/WMRootMenu
	sed -i -e '/RESET_DOCK/d' -e '/big-wm-open taskmanager/d' -e '/big-wm-open clipboard/d' "$old_menu"
	sed -i -e '/"Logo+O"/d' -e '/"Alt+Print"/d' "$wlconfig"
	KEEP_OFFERS=1 run_firstrun pt_BR.UTF-8 x11
	KEEP_OFFERS=1 run_firstrun pt_BR.UTF-8 wayland
	! grep -q -e RESET_DOCK -e 'big-wm-open taskmanager' -e 'big-wm-open clipboard' "$old_menu" &&
		! grep -q -e '"Logo+O"' -e '"Alt+Print"' "$wlconfig" ||
		fail "firstrun: um item de menu ou um atalho tirado pelo usuário voltou"
	# Menu de uma versão anterior: só as linhas quebradas mudam.
	cat >"$old_menu" <<'EOF'
(
  "Meu menu",
  (Aplicativos, OPEN_PLMENU, "|| wmmenugen -parser:xdg /usr/share/applications/ /var/lib/flatpak/exports/share/applications/ 2>/dev/null"),
  ("Window Maker", EXEC, "/usr/lib/GNUstep/Applications/WPrefs.app/WPrefs"),
  ("Bloquear tela", SHORTCUT, "Mod4+l", EXEC, "loginctl lock-session"),
  ("Meu item", EXEC, "meu-programa")
)
EOF
	run_firstrun pt_BR.UTF-8 x11
	grep -q '"|| big-wm-appmenu"' "$old_menu" &&
		grep -q 'EXEC, WPrefs)' "$old_menu" &&
		grep -q 'EXEC, "big-wm-lock")' "$old_menu" &&
		grep -q '"Meu item", EXEC, "meu-programa"' "$old_menu" &&
		grep -q '"Meu menu"' "$old_menu" || fail "firstrun não migrou o menu antigo corretamente"
	python3 -I tests/plistcheck.py --wings "$old_menu" || fail "menu migrado inválido"
	grep -q '("Forçar o fechamento", SHORTCUT, "Control+Mod1+Escape", EXEC, "big-wm-kill"),' "$old_menu" ||
		fail "firstrun não acrescentou o Ctrl+Alt+Esc ao menu editado"
	# Monitores: com o Big WM Display Resolution instalado, a linha padrão do
	# ARandR num menu editado passa a abri-lo; sem ele, nada muda.
	sed -i 's/^  ("Meu item", EXEC, "meu-programa")/    (Monitores, EXEC, arandr),\n&/' "$old_menu"
	run_firstrun pt_BR.UTF-8 x11
	# (Só quando a máquina dos testes não tem o programa instalado.)
	command -v big-wm-display-resolution >/dev/null ||
		grep -q '(Monitores, EXEC, arandr),' "$old_menu" || fail "firstrun trocou o ARandR sem o big-wm-display-resolution"
	mkdir -p "$home/bin"
	printf '#!/bin/sh\n' >"$home/bin/big-wm-display-resolution"
	chmod +x "$home/bin/big-wm-display-resolution"
	PATH="$home/bin:$PATH" run_firstrun pt_BR.UTF-8 x11
	grep -q '(Monitores, EXEC, "big-wm-display-resolution"),' "$old_menu" &&
		grep -q '"Meu item", EXEC, "meu-programa"' "$old_menu" &&
		python3 -I tests/plistcheck.py --wings "$old_menu" ||
		fail "firstrun não pôs o big-wm-display-resolution em Monitores no menu editado"
	sed -i '/(Monitores, EXEC, "big-wm-display-resolution"),/d' "$old_menu"
	rm -rf "${home:?}/bin"
	# Programas falsos dos itens novos do Configurações e um big-wm-theme que
	# não faz nada: o da máquina chamaria o big-wm-wprefs-sync instalado,
	# com os padrões instalados (não os destes testes).
	mmbin=$home/mm-bin && mkdir -p "$mmbin"
	for p in big-wm-tabbed-dock big-wm-locate-pointer nm-connection-editor system-config-printer xdg-open blueman-manager \
		big-driver-manager big-wm-display-resolution big-wm-theme; do
		printf '#!/bin/sh\n' >"$mmbin/$p" && chmod +x "$mmbin/$p"
	done
	printf 'ZoomReset ForceCloseSelect GeneratePlistMenuOnOpen' >"$home/wlmaker-zoom"
	printf 'nada' >"$home/wlmaker-old"
	mm_firstrun() {
		PATH=$mmbin:$PATH BIGWM_PROGRAM_PATH=${BIGWM_PROGRAM_PATH:-$mmbin} \
			BIGWM_WLMAKER=${BIGWM_WLMAKER:-$home/wlmaker-zoom} run_firstrun "$@"
	}
	# Menus padrão de versões anteriores, sem alteração (todas as versões do
	# histórico, X11 e Wayland, pt_BR e inglês): dão lugar aos novos.
	wl_menu=$home/.config/wlmaker/RootMenu.plist
	for f in data/GNUstep/Defaults/WMRootMenu data/GNUstep/Defaults/WMRootMenu.pt_BR \
		data/wlmaker/RootMenu.plist data/wlmaker/RootMenu.plist.pt_BR; do
		case $f in *.pt_BR) lang=pt_BR.UTF-8 ;; *) lang=C ;; esac
		case $f in */WMRootMenu*) dst=$old_menu session=x11 ;; *) dst=$wl_menu session=wayland ;; esac
		for c in $(git log --format=%h -- "$f" | tail -n +2); do
			git show "$c:$f" >"$dst" 2>/dev/null || continue
			cmp -s "$dst" "$f" && continue
			mm_firstrun "$lang" "$session" 2>/dev/null
			cmp -s "$dst" "$f" || { fail "firstrun não trocou o menu padrão antigo $c:$f pelo novo"; break; }
		done
	done
	rm -f "$home"/GNUstep/Defaults/WMRootMenu.bak-* "$home"/.config/wlmaker/RootMenu.plist.bak-*
	# Configurações reorganizado (novembro de 2026) num menu editado, nas duas
	# sessões e nos dois idiomas: Organização de janelas, Tela de bloqueio e
	# Dockapps saem de Aparência; rótulos padrão renomeados; rede, impressão,
	# Bluetooth e hardware entram (com o programa instalado); a Lupa é o
	# wmagnify; Ampliar/Reduzir a tela (escala da saída) saem; ordem nova; o
	# item do usuário fica depois do que o precedia; Aumentar/Diminuir Escala
	# em Aparência; os itens com atalho que faltavam (Restaurar a janela,
	# Escolher a zona, Gerenciador de tarefas) entram. Uma vez: tirado pelo usuário depois, não volta.
	for lang in pt_BR.UTF-8 C; do
		case $lang in pt_BR*) sfx=.pt_BR ;; *) sfx= ;; esac
		rm -rf "$home"/.config/big-wm/migrations
		# O padrão de antes (6804286), editado: um item do usuário depois do
		# Volume e outro no fim de Aparência; sem as Preferências do Dock.
		git show "6804286:data/GNUstep/Defaults/WMRootMenu$sfx" |
			sed -e '/big-wm-tabbed-dock --preferences/d' \
				-e 's#^    (\(Volume\), EXEC, pavucontrol),$#&\n    ("Meu mixer", EXEC, "meu-mixer"),#' \
				-e 's#^\(    ("\(Salvar conjunto de ícones\|Save icon set\)\.\.\.".*"\)$#\1,\n    ("Meu tema", EXEC, "meu-tema")#' >"$old_menu"
		mm_firstrun "$lang" x11
		mm_firstrun "$lang" x11
		x11_want=$(sed -e 's#^    ("\(Controle de Volume\|Volume control\)", EXEC, pavucontrol),$#&\n    ("Meu mixer", EXEC, "meu-mixer"),#' \
			-e 's#^\(    ("\(Salvar conjunto de ícones\|Save icon set\)\.\.\.".*"\)$#\1,\n    ("Meu tema", EXEC, "meu-tema")#' \
			"data/GNUstep/Defaults/WMRootMenu$sfx")
		[ "$x11_want" = "$(cat "$old_menu")" ] && python3 -I tests/plistcheck.py --wings "$old_menu" ||
			fail "firstrun ($lang): Configurações do menu X11 editado: $(diff <(echo "$x11_want") "$old_menu")"
		# Wayland: o menu do wlmaker no formato próprio (editado), com o
		# WMRootMenu padrão (nada a converter).
		cp "data/GNUstep/Defaults/WMRootMenu$sfx" "$old_menu"
		git show "6804286:data/wlmaker/RootMenu.plist$sfx" |
			sed -e '/big-wm-tabbed-dock --preferences/d' \
				-e 's#^  ("\(Volume\)", ShellExecute, "pavucontrol"),$#&\n  ("Meu mixer", ShellExecute, "meu-mixer"),#' >"$wl_menu"
		mm_firstrun "$lang" wayland
		mm_firstrun "$lang" wayland
		wl_want=$(sed -e 's#^  ("\(Controle de Volume\|Volume control\)", ShellExecute, "pavucontrol"),$#&\n  ("Meu mixer", ShellExecute, "meu-mixer"),#' \
			"data/wlmaker/RootMenu.plist$sfx")
		[ "$wl_want" = "$(cat "$wl_menu")" ] && python3 -I tests/plistcheck.py "$wl_menu" ||
			fail "firstrun ($lang): Configurações do menu Wayland editado: $(diff <(echo "$wl_want") "$wl_menu")"
		[ -e "$home/.config/big-wm/migrations/settings-menu-2026-11-x11" ] &&
			[ -e "$home/.config/big-wm/migrations/tabbed-dock-menu-x11" ] &&
			[ -e "$home/.config/big-wm/migrations/settings-menu-2026-11-wayland" ] &&
			[ -e "$home/.config/big-wm/migrations/tabbed-dock-menu-wayland" ] &&
			[ -e "$home/.config/big-wm/migrations/shortcut-items-menu-x11" ] &&
			[ -e "$home/.config/big-wm/migrations/shortcut-items-menu-wayland" ] ||
			fail "firstrun ($lang): marcas da migração do Configurações: $(ls "$home/.config/big-wm/migrations")"
	done
	# Tirados pelo usuário depois (Bluetooth, Dock com Abas): não voltam.
	git show "6804286:data/GNUstep/Defaults/WMRootMenu" >"$old_menu"
	mm_firstrun C x11
	sed -i -e '/blueman-manager/d' -e '/big-wm-tabbed-dock --preferences/d' -e '/wmake-zones restore"/d' "$old_menu"
	mm_firstrun C x11
	grep -q -e blueman-manager -e 'big-wm-tabbed-dock --preferences' -e 'wmake-zones restore"' "$old_menu" &&
		fail "firstrun: itens do Configurações tirados pelo usuário voltaram"
	# Configurações > Dockapps passa à Central de DockApps, uma vez; o que o
	# usuário mudou nele fica.
	for m in x11:"$old_menu":data/GNUstep/Defaults/WMRootMenu.pt_BR wayland:"$wl_menu":data/wlmaker/RootMenu.plist.pt_BR; do
		session=${m%%:*} new=${m##*:} dst=${m#*:}
		dst=${dst%:*}
		rm -rf "$home"/.config/big-wm/migrations
		cp "$new" "$dst"
		mm_firstrun pt_BR.UTF-8 "$session" 2>/dev/null
		cmp -s "$dst" "$new" || fail "firstrun ($session): Dockapps não passou à Central de DockApps: $(diff "$new" "$dst")"
		rm -rf "$home"/.config/big-wm/migrations
		mm_firstrun pt_BR.UTF-8 "$session" 2>/dev/null
		[ -e "$home/.config/big-wm/migrations/dockapp-center-menu-$session" ] ||
			fail "firstrun ($session): menu que já tinha a Central ficou sem a marca da migração"
		line=$(grep -n 'big-wm-dockapp-center' "$new" | cut -d: -f1)
		case $session in
		x11) legacy='    ("Dockapps", OPEN_PLMENU, "|| big-wm-appmenu --dockapps"),' ;;
		*) legacy='  ("Dockapps", GeneratePlistMenu, "big-wm-appmenu --wlmaker --dockapps"),' ;;
		esac
		sed "${line}a\\$legacy" "$new" >"$dst"
		cp "$dst" "$home/com-os-dois"
		mm_firstrun pt_BR.UTF-8 "$session" 2>/dev/null
		cmp -s "$dst" "$home/com-os-dois" || fail "firstrun ($session): o Dockapps que o usuário pôs de volta saiu"
		rm -rf "$home"/.config/big-wm/migrations
		mm_firstrun pt_BR.UTF-8 "$session" 2>/dev/null
		cmp -s "$dst" "$new" || fail "firstrun ($session): Dockapps e Central juntos depois da migração"
		sed "${line}s/.*/${legacy/\"Dockapps\"/\"Meus ladrilhos\"}/" "$new" >"$dst"
		rm -rf "$home"/.config/big-wm/migrations
		mm_firstrun pt_BR.UTF-8 "$session" 2>/dev/null
		grep -q '"Meus ladrilhos"' "$dst" && ! grep -q 'big-wm-dockapp-center' "$dst" ||
			fail "firstrun ($session): o submenu com o rótulo do usuário mudou"
	done
	rm -f "$home/com-os-dois"
	# Sem os programas novos instalados, os itens deles não entram.
	rm -rf "$home"/.config/big-wm/migrations
	git show "6804286:data/GNUstep/Defaults/WMRootMenu.pt_BR" >"$old_menu"
	echo '// meu' >>"$old_menu"
	BIGWM_PROGRAM_PATH=$home/nada mm_firstrun pt_BR.UTF-8 x11
	[ -e "$home/.config/big-wm/migrations/settings-menu-2026-11-x11" ] &&
		! grep -q 'blueman-manager' "$old_menu" && grep -q '"Controle de Volume", EXEC, pavucontrol' "$old_menu" &&
		grep -q '^// meu$' "$old_menu" || fail "firstrun: Configurações sem os programas novos instalados"
	# A conta do relato (09/11): WMRootMenu editado (ARandR em Monitores),
	# menu do wlmaker convertido dele, marca do Dock com Abas do Wayland já
	# posta e o item ausente. Um login Wayland migra o WMRootMenu; o
	# big-wm-wprefs-sync que vem logo depois leva tudo ao menu do wlmaker
	# (sem mexer direto no convertido, que seria guardado como editado).
	rm -rf "$home"/.config/big-wm/migrations "$home/.config/wlmaker/.wprefs-sync.json"
	mkdir -p "$home/.config/big-wm/migrations" && : >"$home/.config/big-wm/migrations/tabbed-dock-menu-wayland"
	git show "6804286:data/GNUstep/Defaults/WMRootMenu.pt_BR" |
		sed -e '/big-wm-tabbed-dock --preferences/d' -e 's#(Monitores, EXEC, "big-wm-display-resolution")#(Monitores, EXEC, arandr)#' \
			-e 's#^  (Navegador, EXEC, "big-wm-open browser"),$#&\n  ("Meu item", EXEC, "meu-programa"),#' >"$old_menu"
	ws_env=(HOME="$home" XDG_CONFIG_HOME="$home/.config" LANG=pt_BR.UTF-8 BIGWM_DATADIR="$fakeroot/usr/share/big-wm"
		BIGWM_LIBDIR="$fakeroot/usr/lib/big-wm"
		BIGWM_WLMAKER="$home/wlmaker-zoom" BIGWM_WM_GLOBAL="$home/nada")
	env "${ws_env[@]}" python3 -I session/bin/big-wm-wprefs-sync --no-reload 2>/dev/null
	grep -q 'convertido do menu do Window Maker' "$wl_menu" && ! grep -q 'tabbed-dock --preferences' "$wl_menu" ||
		fail "teste: o menu do wlmaker convertido não ficou como o da conta do relato"
	rm -f "$home"/.config/wlmaker/RootMenu.plist.bak-*
	mm_firstrun pt_BR.UTF-8 wayland
	env "${ws_env[@]}" python3 -I session/bin/big-wm-wprefs-sync --no-reload 2>/dev/null
	grep -q '"Preferências do Dock com Abas", EXEC, "big-wm-tabbed-dock --preferences"' "$old_menu" &&
		grep -q '"Gerenciador de Bluetooth", EXEC, "blueman-manager"' "$old_menu" &&
		[ -e "$home/.config/big-wm/migrations/tabbed-dock-menu-x11" ] ||
		fail "firstrun wayland: o WMRootMenu não foi migrado no login Wayland"
	grep -q 'convertido do menu do Window Maker' "$wl_menu" && grep -q '"Meu item"' "$wl_menu" &&
		grep -q '("Preferências do Dock com Abas", ShellExecute, "big-wm-tabbed-dock --preferences")' "$wl_menu" &&
		grep -q '("Gerenciador de Bluetooth", ShellExecute, "blueman-manager")' "$wl_menu" &&
		grep -q '(Monitores, ShellExecute, "big-wm-display-resolution")' "$wl_menu" &&
		grep -q '(Lupa, ShellExecute, wmagnify)' "$wl_menu" && grep -q '("Aumentar Escala", ZoomIn)' "$wl_menu" &&
		! grep -q 'OutputMagnify' "$wl_menu" ||
		fail "firstrun wayland: Configurações não chegou ao menu do wlmaker convertido: $(sed -n '/Aparência/,/Captura/p' "$wl_menu")"
	ls "$home"/.config/wlmaker/RootMenu.plist.bak-* >/dev/null 2>&1 &&
		fail "firstrun wayland: o menu convertido foi guardado como editado à mão: $(ls "$home"/.config/wlmaker/)"
	# Um wlmaker sem a ampliação não recebe ZoomIn/ZoomOut (recusaria o menu
	# inteiro): nem pela migração, nem no menu padrão novo.
	rm -rf "$home"/.config/big-wm/migrations "$home/.config/wlmaker/.wprefs-sync.json"
	cp data/GNUstep/Defaults/WMRootMenu.pt_BR "$old_menu"
	git show "6804286:data/wlmaker/RootMenu.plist.pt_BR" | sed 's#^ ("Navegador", ShellExecute, "big-wm-open browser"),$#&\n ("Meu item", ShellExecute, "meu-programa"),#' >"$wl_menu"
	BIGWM_WLMAKER=$home/wlmaker-old mm_firstrun pt_BR.UTF-8 wayland
	! grep -q -e 'Zoom' -e 'ForceCloseSelect' "$wl_menu" && grep -q '"Meu item"' "$wl_menu" &&
		grep -q '("Localizar o ponteiro ao sacudir", ShellExecute, "big-wm-locate-pointer --toggle")' "$wl_menu" &&
		python3 -I tests/plistcheck.py "$wl_menu" ||
		fail "firstrun: menu Wayland migrado com ZoomIn/ZoomOut/ForceCloseSelect num wlmaker sem elas"
	sed 's#^ ("Navegador", ShellExecute, "big-wm-open browser"),$#&\n ("Meu item", ShellExecute, "meu-programa"),#' \
		data/wlmaker/RootMenu.plist.pt_BR >"$wl_menu"
	BIGWM_WLMAKER=$home/wlmaker-old mm_firstrun pt_BR.UTF-8 wayland
	! grep -q -e 'Zoom' -e 'ForceCloseSelect' "$wl_menu" && grep -q '"Meu item"' "$wl_menu" && grep -q '"Tema escuro"' "$wl_menu" &&
		grep -q '("Forçar o fechamento", ShellExecute, "big-wm-kill")' "$wl_menu" &&
		python3 -I tests/plistcheck.py "$wl_menu" ||
		fail "firstrun: ações desconhecidas ficaram no menu de um wlmaker sem a ampliação e sem a caveira: $(grep -n -e Zoom -e ForceClose -e big-wm-kill "$wl_menu")"
	# O Window Maker regrava o WMRootMenu (editor do WPrefs) com os acentos
	# em escapes octais dos bytes do UTF-8 ("Sess\303\243o"); o menu do
	# wlmaker convertido dele sai com os acentos certos (27/11: "SessÃ£o").
	rm -rf "$home"/.config/big-wm/migrations "$home/.config/wlmaker/.wprefs-sync.json"
	python3 -I -c 'import sys
t = open(sys.argv[1], encoding="utf-8").read()
open(sys.argv[2], "w", encoding="ascii").write("".join(c if ord(c) < 128 else "".join("\\%03o" % b for b in c.encode()) for c in t))' \
		data/GNUstep/Defaults/WMRootMenu.pt_BR "$old_menu"
	sed -i 's#^  (Navegador, EXEC, "big-wm-open browser"),$#&\n  ("Meu item", EXEC, "meu-programa"),#' "$old_menu"
	grep -q 'Sess\\303\\243o' "$old_menu" && grep -q '"Meu item"' "$old_menu" ||
		fail "teste: o WMRootMenu de teste não ficou com escapes octais e um item próprio"
	env "${ws_env[@]}" python3 -I session/bin/big-wm-wprefs-sync --no-reload 2>/dev/null
	grep -q 'convertido do menu do Window Maker' "$wl_menu" && grep -q '"Sessão"' "$wl_menu" &&
		grep -q '"Organização de janelas"' "$wl_menu" && ! grep -q 'Ã' "$wl_menu" &&
		python3 -I tests/plistcheck.py "$wl_menu" ||
		fail "wprefs-sync: acentos em escapes octais estragados no menu do wlmaker: $(grep -n 'Ã' "$wl_menu" | head -3)"
	# As migrações do X11 também leem os rótulos em escapes octais: o
	# Configurações é reorganizado e os itens novos entram em português.
	rm -rf "$home"/.config/big-wm/migrations
	git show "6804286:data/GNUstep/Defaults/WMRootMenu.pt_BR" | sed '/RESET_DOCK/d' |
		python3 -I -c 'import sys
t = sys.stdin.read()
sys.stdout.write("".join(c if ord(c) < 128 else "".join("\\%03o" % b for b in c.encode()) for c in t))' >"$old_menu"
	mm_firstrun pt_BR.UTF-8 x11 2>/dev/null
	[ -e "$home/.config/big-wm/migrations/settings-menu-2026-11-x11" ] &&
		grep -q '("Restaurar posição do Dock", RESET_DOCK),' "$old_menu" && ! grep -q 'Restore Dock' "$old_menu" &&
		grep -q '"Controle de Volume", EXEC, pavucontrol' "$old_menu" && python3 -I tests/plistcheck.py --wings "$old_menu" ||
		fail "firstrun: WMRootMenu em escapes octais não migrado em português: $(grep -n -e RESET_DOCK -e pavucontrol "$old_menu")"
	# Lançadores do Dock e do Clip do scrcpy, HPLIP e UxPlay originais passam
	# aos do Big WindowMaker, uma vez, só com os .desktop novos instalados.
	# As etapas anteriores rodam com o XDG_DATA_DIRS da máquina: com o
	# big-wm instalado elas já acham os .desktop novos em /usr/share e marcam
	# a migração como feita. Começa daqui sem a marca.
	rm -f "$home"/.config/big-wm/migrations/app-launchers-*
	x11_state=$home/GNUstep/Defaults/WMState wl_state=$home/.config/wlmaker/State.plist
	cp "$x11_state" "$home/WMState.orig" && cp "$wl_state" "$home/State.orig"
	sed -i 's#Command = "big-wm-clock-calendar";#Command = "gtk-launch scrcpy";#' "$x11_state"
	sed -i 's#CommandLine = "/usr/bin/big-wm-open files";#CommandLine = "/usr/bin/uxplay";#' "$wl_state"
	mkdir -p "$home/xdg/applications"
	XDG_DATA_DIRS=$home/xdg mm_firstrun pt_BR.UTF-8 x11
	XDG_DATA_DIRS=$home/xdg mm_firstrun pt_BR.UTF-8 wayland
	grep -q 'Command = "gtk-launch scrcpy";' "$x11_state" && grep -q 'CommandLine = "/usr/bin/uxplay";' "$wl_state" &&
		! ls "$home"/.config/big-wm/migrations/app-launchers-* >/dev/null 2>&1 ||
		fail "firstrun: lançadores trocados sem os .desktop do Big WindowMaker"
	touch "$home/xdg/applications/org.bigwindowmaker.Scrcpy.desktop" "$home/xdg/applications/org.bigwindowmaker.AirPlay.desktop"
	XDG_DATA_DIRS=$home/xdg mm_firstrun pt_BR.UTF-8 x11
	XDG_DATA_DIRS=$home/xdg mm_firstrun pt_BR.UTF-8 wayland
	grep -q 'Command = "gtk-launch org.bigwindowmaker.Scrcpy";' "$x11_state" &&
		grep -q 'CommandLine = "gtk-launch org.bigwindowmaker.AirPlay.desktop";' "$wl_state" &&
		python3 -I tests/plistcheck.py --wings "$x11_state" && python3 -I tests/plistcheck.py "$wl_state" ||
		fail "firstrun: lançadores do scrcpy/UxPlay não passaram aos do Big WindowMaker"
	sed -i 's#Command = "gtk-launch org.bigwindowmaker.Scrcpy";#Command = "gtk-launch scrcpy";#' "$x11_state"
	XDG_DATA_DIRS=$home/xdg mm_firstrun pt_BR.UTF-8 x11
	grep -q 'Command = "gtk-launch scrcpy";' "$x11_state" || fail "firstrun: lançador acoplado de novo pelo usuário trocado outra vez"
	cp "$home/WMState.orig" "$x11_state" && cp "$home/State.orig" "$wl_state"
	rm -rf "${mmbin:?}" "$home/wlmaker-zoom" "$home/wlmaker-old" "$home"/.config/big-wm/migrations "$home/xdg"
	cp data/GNUstep/Defaults/WMRootMenu.pt_BR "$old_menu"
	cp data/wlmaker/RootMenu.plist.pt_BR "$wl_menu"
	# Menu e preferências de antes dos atalhos de novembro de 2026, com um
	# item do usuário: Super+R, Alt+Espaço, Ctrl+Shift+Esc e as teclas Print
	# pelo menu entram uma vez; o item do usuário fica.
	git show 41280d3:data/GNUstep/Defaults/WMRootMenu.pt_BR 2>/dev/null |
		sed 's#^  (Navegador, EXEC, "big-wm-open browser"),$#&\n  ("Meu item", EXEC, "meu-programa"),#' >"$old_menu"
	if [ -s "$old_menu" ]; then
		prefs=$home/GNUstep/Defaults/WindowMaker
		cp "$prefs" "$home/prefs.orig"
		sed -i -e 's/^  ScreenCaptureKey = .*/  ScreenCaptureKey = Print;/' \
			-e 's/^  WindowCaptureKey = .*/  WindowCaptureKey = "Mod1+Print";/' \
			-e 's/^  PartialCaptureKey = .*/  PartialCaptureKey = "Shift+Print";/' "$prefs"
		run_firstrun pt_BR.UTF-8 x11
		run_firstrun pt_BR.UTF-8 x11
		{
			grep -q '"Meu item", EXEC, "meu-programa"' "$old_menu" &&
				[ "$(grep -c '"Mod4+r", EXEC, "big-wm-open run")' "$old_menu")" = 1 ] &&
				[ "$(grep -c '"Mod1+space", EXEC, "big-wm-open apps")' "$old_menu")" = 1 ] &&
				[ "$(grep -c '("Gerenciador de tarefas", SHORTCUT, "Control+Shift+Escape", EXEC, "big-wm-open taskmanager"),' "$old_menu")" = 1 ] &&
				grep -q '("Tela inteira", SHORTCUT, Print, EXEC, "big-wm-screenshot full")' "$old_menu" &&
				grep -q '(Janela, SHORTCUT, "Mod1+Print", EXEC, "big-wm-screenshot window")' "$old_menu" &&
				grep -q '("Área", SHORTCUT, "Shift+Print", EXEC, "big-wm-screenshot area")' "$old_menu" &&
				[ "$(grep -c 'CaptureKey = None;' "$prefs")" = 3 ] &&
				python3 -I tests/plistcheck.py --wings "$old_menu"
		} || fail "firstrun não migrou os atalhos de novembro de 2026 no menu editado"
		# picom.conf padrão de uma versão anterior vira o atual (vsync); um
	# editado fica.
	git show 9befe49:data/picom.conf >"$home/.config/picom/picom.conf" 2>/dev/null &&
		{ run_firstrun pt_BR.UTF-8 x11
		cmp -s "$home/.config/picom/picom.conf" data/picom.conf ||
			fail "firstrun não atualizou o picom.conf padrão antigo"; }
	echo '# meu' >>"$home/.config/picom/picom.conf"
	run_firstrun pt_BR.UTF-8 x11
	tail -n1 "$home/.config/picom/picom.conf" | grep -qx '# meu' || fail "firstrun trocou o picom.conf editado"
	# Regras do bloqueio de tela: num picom.conf editado entram uma vez, com a
	# cópia do original, no lugar da regra do obscurer que o big-wm punha (ou
	# sem ela, na conta que nunca a recebeu); tiradas pelo usuário, não voltam.
	picom_conf=$home/.config/picom/picom.conf
	lock_rules=$(grep '^  {.*unredir = ' data/picom.conf)
	[ "$(wc -l <<<"$lock_rules")" = 3 ] || fail "picom.conf padrão sem as três regras do bloqueio de tela"
	old_rule="  { match = \"class_g = 'xsecurelock' && class_i = 'obscurer'\"; opacity = 0; fade = false; shadow = false; },"
	for old in "" "$old_rule"; do
		rm -f "$home/.config/big-wm/migracao-picom-"* "$picom_conf".bak-*
		[ -z "$old" ] || : >"$home/.config/big-wm/migracao-picom-obscurer"
		{ grep -v '^  {.*unredir = ' data/picom.conf; printf '%s\n' "$old" '# meu'; } >"$picom_conf"
		cp "$picom_conf" "$home/picom-antes"
		run_firstrun pt_BR.UTF-8 x11
		run_firstrun pt_BR.UTF-8 x11
		[ "$(grep -A3 -x 'rules = (' "$picom_conf" | tail -n3)" = "$lock_rules" ] &&
			[ "$(grep -c "class_i = 'obscurer'" "$picom_conf")" = 1 ] &&
			tail -n1 "$picom_conf" | grep -qx '# meu' && cmp -s "$home/picom-antes" "$picom_conf".bak-* ||
			fail "firstrun: regras do bloqueio no picom.conf: $(ls "$picom_conf"*; grep -n 'obscurer\|unredir\|# meu' "$picom_conf")"
		cp "$home/picom-antes" "$picom_conf"
		run_firstrun pt_BR.UTF-8 x11
		cmp -s "$home/picom-antes" "$picom_conf" || fail "firstrun: regras do bloqueio tiradas pelo usuário voltaram"
	done
	# Quem já tinha tirado a regra do obscurer fica sem as novas.
	rm -f "$home/.config/big-wm/migracao-picom-bloqueio"
	{ grep -v '^  {.*unredir = ' data/picom.conf; echo '# meu'; } >"$picom_conf"
	run_firstrun pt_BR.UTF-8 x11
	grep -q "class_i = 'obscurer'" "$picom_conf" && fail "firstrun: regra do obscurer tirada pelo usuário voltou"
	# Conta nova: as regras já vêm no padrão, e tiradas também não voltam.
	rm -f "$home/.config/big-wm/migracao-picom-"* "$picom_conf"
	run_firstrun pt_BR.UTF-8 x11
	cmp -s "$picom_conf" data/picom.conf || fail "firstrun: conta nova sem o picom.conf padrão"
	grep -v '^  {.*unredir = ' data/picom.conf >"$picom_conf"
	run_firstrun pt_BR.UTF-8 x11
	grep -q 'unredir = ' "$picom_conf" && fail "firstrun: regras tiradas pelo usuário voltaram na conta nova"
	# A gravação que falha no meio não toca no original e fica para o próximo
	# login; um atalho para o arquivo continua sendo atalho.
	rm -f "$home/.config/big-wm/migracao-picom-"* "$picom_conf".bak-*
	{ grep -v '^  {.*unredir = ' data/picom.conf; echo '# meu'; } >"$picom_conf"
	cp "$picom_conf" "$home/picom-antes"
	mkdir -p "$home/awk-cheio"
	cat >"$home/awk-cheio/awk" <<EOF
#!/bin/sh
[ -n "\$rules" ] || exec $(command -v awk) "\$@"
echo "# meio"
exit 2
EOF
	chmod +x "$home/awk-cheio/awk"
	mkdir -p "$home/cp-cheio"
	cat >"$home/cp-cheio/cp" <<EOF
#!/bin/sh
case \$* in *picom.conf.bak-*) for f; do :; done; : >"\$f"; exit 1 ;; esac
exec $(command -v cp) "\$@"
EOF
	chmod +x "$home/cp-cheio/cp"
	for full in awk-cheio cp-cheio; do
		PATH=$home/$full:$PATH run_firstrun pt_BR.UTF-8 x11
		cmp -s "$home/picom-antes" "$picom_conf" && [ "$(ls "$home/.config/picom")" = picom.conf ] ||
			fail "firstrun: a gravação que falhou ($full) estragou o picom.conf ou deixou sobras: $(ls "$home/.config/picom")"
	done
	mv "$picom_conf" "$home/picom-real" && ln -s "$home/picom-real" "$picom_conf"
	run_firstrun pt_BR.UTF-8 x11
	[ -L "$picom_conf" ] && [ "$(grep -c '^  {.*unredir = ' "$home/picom-real")" = 3 ] ||
		fail "firstrun: a gravação que falhou não foi refeita, ou trocou o atalho por um arquivo"
	rm -rf "$home/picom-antes" "$home/awk-cheio" "$home/cp-cheio" "$home/picom-real" "$picom_conf"
	rm -f "$home"/.config/picom/picom.conf.bak-*
	cp data/picom.conf "$home/.config/picom/picom.conf"
	# Ícones com margem (windowmaker 10): o NO das contas antigas vira YES
		# uma vez; o NO escolhido depois fica.
		rm -f "$home/.config/big-wm/migracao-margem-dos-icones"
		sed -i 's/^  EnforceIconMargin = .*;$/  EnforceIconMargin = NO;/' "$prefs"
		run_firstrun pt_BR.UTF-8 x11
		grep -qx '  EnforceIconMargin = YES;' "$prefs" || fail "firstrun não ligou a margem dos ícones na conta antiga"
		sed -i 's/^  EnforceIconMargin = .*;$/  EnforceIconMargin = NO;/' "$prefs"
		run_firstrun pt_BR.UTF-8 x11
		grep -qx '  EnforceIconMargin = NO;' "$prefs" || fail "firstrun religou a margem dos ícones que o usuário desligou"
		# Tecla Print escolhida pelo usuário nas preferências: nada muda.
		cp "$home/prefs.orig" "$prefs"
		sed -i 's/^  ScreenCaptureKey = .*/  ScreenCaptureKey = "Mod4+Print";/' "$prefs"
		git show 41280d3:data/GNUstep/Defaults/WMRootMenu.pt_BR | sed 's#^  (Navegador, EXEC, "big-wm-open browser"),$#&\n  ("Meu item", EXEC, "meu-programa"),#' >"$old_menu"
		run_firstrun pt_BR.UTF-8 x11
		grep -q 'SHORTCUT, Print,' "$old_menu" && fail "firstrun pôs Print no menu com a tecla do usuário nas preferências"
		cp "$home/prefs.orig" "$prefs"
	fi
	for m in data/GNUstep/Defaults/WMRootMenu data/GNUstep/Defaults/WMRootMenu.pt_BR; do
		grep -q 'EXEC, "big-wm-screenshot area")' "$m" && grep -q 'EXEC, "big-wm-screenshot window")' "$m" &&
			grep -q '"Control+Mod1+Escape", EXEC, "big-wm-kill")' "$m" && grep -q 'EXEC, "big-wm-open run")' "$m" ||
			fail "$m: falta Captura de tela, Forçar o fechamento ou Executar"
	done
	for m in data/wlmaker/RootMenu.plist data/wlmaker/RootMenu.plist.pt_BR; do
		grep -q 'ShellExecute, "big-wm-screenshot window")' "$m" && grep -q -e 'ShellExecute, "big-wm-kill")' -e ', ForceCloseSelect)' "$m" ||
			fail "$m: falta Captura de janela ou Forçar o fechamento"
	done
	# Ícones: conta nova já vem com o tema Window Maker em SVG.
	attrs=$home/GNUstep/Defaults/WMWindowAttributes
	grep -q '"big-wm-netscape.png"' "$attrs" && grep -q '"big-wm-fileviewer.png"' "$attrs" ||
		fail "firstrun: atributos novos sem os ícones do Netscape e do FileViewer"
	# Atributos de uma versão anterior, como o Window Maker os grava: o
	# Firefox e o "*" ainda com os padrões antigos mudam; o Gimp com um
	# ícone escolhido pelo usuário e o Firefox de outra classe ficam.
	cat >"$attrs" <<'EOF'
{
  Logo.WMClip = {
    Icon = "big-wm-clip.png";
    AlwaysUserIcon = YES;
  };
  Navigator.firefox = {
    Icon = "/usr/share/icons/hicolor/64x64/apps/firefox.png";
  };
  gimp.Gimp = {
    Icon = "/home/usuario/minha-pasta.png";
  };
  "Navigator.Firefox-esr" = {
    Icon = "/usr/share/icons/hicolor/64x64/apps/firefox.png";
    NoTitlebar = YES;
  };
  "*" = {
    Icon = defaultAppIcon.tiff;
  };
}
EOF
	run_firstrun pt_BR.UTF-8 x11
	python3 -I tests/plistcheck.py --wings "$attrs" || fail "atributos migrados inválidos"
	flat=$(tr -s ' \n' ' ' <"$attrs")
	grep -qF 'Navigator.firefox = { Icon = "big-wm-netscape.png"; AlwaysUserIcon = YES; };' <<<"$flat" &&
		grep -qF 'gimp.Gimp = { Icon = "/home/usuario/minha-pasta.png"; };' <<<"$flat" &&
		grep -qF '"Navigator.Firefox-esr" = { Icon = "/usr/share/icons/hicolor/64x64/apps/firefox.png"; NoTitlebar = YES; };' <<<"$flat" &&
		grep -qF '"*" = { Icon = "big-wm-defaultapp.png"; };' <<<"$flat" ||
		fail "firstrun não migrou os ícones X11 corretamente: $flat"
	# Firefox: o líder do grupo das janelas (firefox.Firefox), pelo qual o
	# Window Maker escolhe o ícone do aplicativo e reconhece o lançador do
	# Clip, ganha o ícone escolhido para Navigator.firefox; o lançador
	# "Navigator.firefox" de versões anteriores passa a "firefox.Firefox".
	grep -qF 'firefox.Firefox = { Icon = "big-wm-netscape.png"; AlwaysUserIcon = YES; };' \
		<<<"$(tr -s ' \n' ' ' <"$attrs")" || fail "firstrun: firefox.Firefox sem o ícone escolhido para Navigator.firefox"
	# O FileViewer no lugar do Thunar: só com ele instalado, e uma vez.
	x11_state=$home/GNUstep/Defaults/WMState wl_state=$home/.config/wlmaker/State.plist
	tabs=$home/.config/big-tabbed-dock/dock.conf fv=$home/fileviewer-bin
	old_files() {
		sed -e 's/Name = "big-wm-fileviewer.Big-wm-fileviewer";/Name = thunar.Thunar;/' \
			-e 's/Command = "big-wm-open files";/Command = thunar;/' \
			-e 's/"big-wm-open files %d"/"thunar %d"/' data/GNUstep/Defaults/WMState >"$x11_state"
		sed -e 's/  "big-wm-fileviewer.Big-wm-fileviewer" = {/  thunar.Thunar = {/' \
			-e 's/big-wm-fileviewer.png/big-wm-folder.png/' data/GNUstep/Defaults/WMWindowAttributes >"$attrs"
		sed -e 's/AppID = "big-wm-fileviewer"/AppID = "thunar"/' \
			-e 's/big-wm-fileviewer-56x56/big-wm-folder-56x56/' data/wlmaker/State.plist >"$wl_state"
		mkdir -p "$fv" "${tabs%/*}" "${wl_state%/*}"
		printf '[Item geral 1]\nType=app\nTarget=thunar.desktop\n[Item geral 2]\nType=app\nTarget=thunar.desktop.bak\n' >"$tabs"
	}
	cp "$attrs" "$home/attrs.orig"
	mkdir -p "${wl_state%/*}"
	rm -f "$home/.config/big-wm/migrations"/file-manager-*
	old_files
	if ! command -v big-wm-fileviewer >/dev/null; then
		run_firstrun pt_BR.UTF-8 x11
		grep -q 'Name = thunar\.Thunar;' "$x11_state" || fail "firstrun: tirou o Thunar do Clip sem o FileViewer instalado"
	fi
	printf '#!/bin/sh\n' >"$fv/big-wm-fileviewer" && chmod +x "$fv/big-wm-fileviewer"
	PATH=$fv:$PATH run_firstrun pt_BR.UTF-8 x11
	PATH=$fv:$PATH run_firstrun pt_BR.UTF-8 wayland
	for f in "$x11_state" "$attrs" "$wl_state"; do
		! grep -qi thunar "$f" && grep -q 'big-wm-fileviewer' "$f" || fail "firstrun: o Thunar continua em $f: $(grep -i thunar "$f")"
	done
	python3 -I tests/plistcheck.py --wings "$x11_state" && python3 -I tests/plistcheck.py --wings "$attrs" &&
		python3 -I tests/plistcheck.py "$wl_state" || fail "firstrun: troca do Thunar gravou um arquivo inválido"
	grep -qF '"big-wm-fileviewer.Big-wm-fileviewer" = { Icon = "big-wm-fileviewer.png";' <<<"$(tr -s ' \n' ' ' <"$attrs")" &&
		cmp -s data/GNUstep/Defaults/WMState "$x11_state" &&
		grep -qF 'AppID = "big-wm-fileviewer"; Cell = "0,3"; CommandLine = "/usr/bin/big-wm-open files"; Icon = "big-wm-fileviewer-56x56.png";' \
			<<<"$(tr -s ' \n' ' ' <"$wl_state")" && [ "$(grep -c '^Target=big-wm-fileviewer\.desktop$' "$tabs")" = 1 ] &&
		grep -q '^Target=thunar\.desktop\.bak$' "$tabs" ||
		fail "firstrun: FileViewer sem o ícone ou fora do Dock com Abas"
	# Uma gravação que falha (disco cheio) fica para o login seguinte: sem marca.
	full=$home/full-bin menu=$home/GNUstep/Defaults/WMRootMenu
	mkdir -p "$full"
	cat >"$full/sed" <<-EOF
		#!/bin/bash
		case "\$*" in *-i*', RESET_DOCK)'* | *-i*'big-wm-open files'*) exit 4 ;; esac
		exec $(command -v sed) "\$@"
	EOF
	chmod +x "$full/sed"
	rm -f "$home/.config/big-wm/migrations"/file-manager-*
	old_files
	cp "$menu" "$home/menu.orig"
	sed -i '/RESET_DOCK/d' "$menu"
	PATH=$full:$fv:$PATH run_firstrun pt_BR.UTF-8 x11
	grep -q 'RESET_DOCK' "$menu" && fail "teste: a gravação do menu devia falhar"
	PATH=$fv:$PATH KEEP_OFFERS=1 run_firstrun pt_BR.UTF-8 x11
	grep -q 'RESET_DOCK' "$menu" || fail "firstrun: o item do menu que não pôde ser gravado não é tentado de novo"
	grep -qi thunar "$x11_state" && fail "firstrun: a troca do Thunar que não pôde ser gravada não é tentada de novo"
	mv "$home/menu.orig" "$menu"
	rm -r "$full"
	# O dock.conf é das duas sessões: a segunda não refaz a troca da primeira.
	rm -f "$home/.config/big-wm/migrations"/file-manager-*
	old_files
	PATH=$fv:$PATH run_firstrun pt_BR.UTF-8 x11
	sed -i 's/^Target=big-wm-fileviewer\.desktop$/Target=thunar.desktop/' "$tabs"
	PATH=$fv:$PATH run_firstrun pt_BR.UTF-8 wayland
	grep -q '^Target=thunar\.desktop$' "$tabs" ||
		fail "firstrun: o Thunar posto no Dock com Abas saiu no primeiro login da outra sessão"
	# Um lançador do Thunar posto depois da troca fica nos logins seguintes.
	old_files
	KEEP_OFFERS=1 PATH=$fv:$PATH run_firstrun pt_BR.UTF-8 x11
	KEEP_OFFERS=1 PATH=$fv:$PATH run_firstrun pt_BR.UTF-8 wayland
	grep -q 'Name = thunar\.Thunar;' "$x11_state" && grep -q 'AppID = "thunar"' "$wl_state" ||
		fail "firstrun: trocou de novo um lançador do Thunar posto pelo usuário"
	# Um ícone escolhido e um lançador arrastado pelo usuário, com o ícone do
	# pacote que saiu.
	cat >"$attrs" <<'EOF'
{
  "thunar.Thunar" = {
    Icon = "/home/usuario/minha-pasta.png";
  };
}
EOF
	printf '{\n  Clip = {\n    Launchers = (\n      {\n        AppID = "thunar";\n        CommandLine = "/usr/bin/thunar /dados";\n        Icon = "/usr/share/icons/hicolor/128x128/apps/org.xfce.thunar.png";\n      }\n    );\n  };\n}\n' >"$wl_state"
	PATH=$fv:$PATH run_firstrun pt_BR.UTF-8 x11
	PATH=$fv:$PATH run_firstrun pt_BR.UTF-8 wayland
	grep -qF '"big-wm-fileviewer.Big-wm-fileviewer" = { Icon = "/home/usuario/minha-pasta.png";' <<<"$(tr -s ' \n' ' ' <"$attrs")" ||
		fail "firstrun: perdeu o ícone escolhido para o Thunar: $(cat "$attrs")"
	grep -qF 'AppID = "big-wm-fileviewer"; CommandLine = "big-wm-open files /dados"; Icon = "big-wm-fileviewer-56x56.png";' \
		<<<"$(tr -s ' \n' ' ' <"$wl_state")" || fail "firstrun: lançador do Thunar posto pelo usuário não migrou: $(cat "$wl_state")"
	# Sem "%d", o WINGs grava o comando do arrasto sem aspas; o nome novo,
	# com hífen, precisa delas.
	sed -e 's/"big-wm-fileviewer.Big-wm-fileviewer"/Thunar.Thunar/' -e 's/"big-wm-open files"/"thunar \\"\/meus dados\\""/' \
		-e 's/DropCommand = "[^"]*"/DropCommand = thunar/' data/GNUstep/Defaults/WMState >"$x11_state"
	PATH=$fv:$PATH run_firstrun pt_BR.UTF-8 x11
	python3 -I tests/plistcheck.py --wings "$x11_state" &&
		grep -qF 'Name = "big-wm-fileviewer.Big-wm-fileviewer"; Command = "big-wm-open files \"/meus dados\""; DropCommand = "big-wm-open files";' \
			<<<"$(tr -s ' \n' ' ' <"$x11_state")" || fail "firstrun: lançador do Thunar no Clip migrou errado: $(grep -i -A3 'thunar\|fileviewer' "$x11_state")"
	rm -rf "${fv:?}" "${tabs%/*}" "$wl_state"
	mv "$home/attrs.orig" "$attrs"
	sed 's/Name = firefox\.Firefox;/Name = Navigator.firefox;/' data/GNUstep/Defaults/WMState >"$home/GNUstep/Defaults/WMState"
	run_firstrun pt_BR.UTF-8 x11
	grep -q 'Name = firefox\.Firefox;' "$home/GNUstep/Defaults/WMState" &&
		! grep -q 'Navigator\.firefox' "$home/GNUstep/Defaults/WMState" ||
		fail "firstrun: lançador do Firefox no Clip continua Navigator.firefox"
	# Um ícone do usuário já gravado para firefox.Firefox fica.
	sed -i '/^  firefox\.Firefox = {$/,/};/{/big-wm-netscape/d}; s#^  firefox\.Firefox = {$#&\n    Icon = "/home/usuario/fx.png";#' "$attrs"
	run_firstrun pt_BR.UTF-8 x11
	grep -qF 'firefox.Firefox = { Icon = "/home/usuario/fx.png"; AlwaysUserIcon = YES; };' \
		<<<"$(tr -s ' \n' ' ' <"$attrs")" || fail "firstrun: sobrescreveu o ícone do usuário em firefox.Firefox: $(tr -s ' \n' ' ' <"$attrs")"

	# Salvar sessão: componentes da própria sessão (Dock com abas, launcher,
	# Lupa) marcados DontSaveSession; numa conta anterior, acrescentados
	# uma vez, sem duplicar o que já existe.
	for c in big-wm-tabbed-dock.Big-wm-tabbed-dock big-wm-launcher.BigWMLauncher magnify.Magnify; do
		grep -qE "\"?${c//./\\.}\"? = \{[^}]*DontSaveSession = YES;[^}]*\};" <<<"$(tr -s ' \n' ' ' <data/GNUstep/Defaults/WMWindowAttributes)" ||
			fail "WMWindowAttributes padrão: $c sem DontSaveSession"
	done
	rm -f "$home/.config/big-wm/session-attrs"
	run_firstrun pt_BR.UTF-8 x11
	run_firstrun pt_BR.UTF-8 x11
	python3 -I tests/plistcheck.py --wings "$attrs" || fail "firstrun: atributos inválidos depois de Salvar sessão"
	[ "$(grep -c 'DontSaveSession = YES' "$attrs")" = 3 ] ||
		fail "firstrun: DontSaveSession dos componentes da sessão: $(tr -s ' \n' ' ' <"$attrs")"

	# Dock com Abas, teclado na tela e pedido de senha do polkit sem appicon:
	# no padrão, e numa conta anterior acrescentados uma vez, sem duplicar (o
	# Dock com Abas com a entrada já no arquivo; os outros sem entrada).
	for c in big-wm-tabbed-dock.Big-wm-tabbed-dock big-keyboard.Big-keyboard polkit-gnome-authentication-agent-1.Polkit-gnome-authentication-agent-1; do
		grep -qE "\"?${c//./\\.}\"? = \{[^}]*NoAppIcon = YES;[^}]*\};" <<<"$(tr -s ' \n' ' ' <data/GNUstep/Defaults/WMWindowAttributes)" ||
			fail "WMWindowAttributes padrão: $c com appicon"
	done
	sed -i '/NoAppIcon = YES;/d; /"big-keyboard\.Big-keyboard" = {/,/^  };$/d; /"polkit-gnome-authentication-agent-1\./,/^  };$/d' "$attrs"
	grep -q 'big-keyboard\|polkit' "$attrs" && fail "teste: a entrada do teclado ou do polkit não saiu"
	rm -f "$home/.config/big-wm/migrations/x11-tabbed-noappicon" "$home/.config/big-wm/migrations/x11-keyboard-noappicon" \
		"$home/.config/big-wm/migrations/x11-polkit-noappicon"
	run_firstrun pt_BR.UTF-8 x11
	run_firstrun pt_BR.UTF-8 x11
	python3 -I tests/plistcheck.py --wings "$attrs" || fail "firstrun: atributos inválidos depois do NoAppIcon"
	[ "$(grep -c 'NoAppIcon = YES' "$attrs")" = 3 ] &&
		grep -qE '"big-wm-tabbed-dock\.Big-wm-tabbed-dock" = \{[^}]*NoAppIcon = YES;' <<<"$(tr -s ' \n' ' ' <"$attrs")" &&
		grep -qE '"big-keyboard\.Big-keyboard" = \{ NoAppIcon = YES; \};' <<<"$(tr -s ' \n' ' ' <"$attrs")" &&
		grep -qE '"polkit-gnome-authentication-agent-1\.Polkit-gnome-authentication-agent-1" = \{ NoAppIcon = YES; \};' <<<"$(tr -s ' \n' ' ' <"$attrs")" ||
		fail "firstrun: NoAppIcon do Dock com Abas, do teclado e do polkit: $(tr -s ' \n' ' ' <"$attrs")"

	# AshyTerm com a barra do Window Maker: só quando o AshyTerm instalado
	# esconde os próprios botões de janela (wm_frame.py), uma vez só.
	run_firstrun pt_BR.UTF-8 x11
	grep -q 'org\.communitybig\.ashyterm' "$attrs" && fail "firstrun: AshyTerm sem wm_frame.py ganhou IgnoreDecorationChanges"
	mkdir -p "$home/ashyterm-lib" && touch "$home/ashyterm-lib/wm_frame.py"
	run_firstrun pt_BR.UTF-8 x11
	run_firstrun pt_BR.UTF-8 x11
	python3 -I tests/plistcheck.py --wings "$attrs" || fail "firstrun: atributos inválidos depois do AshyTerm"
	[ "$(grep -c 'org\.communitybig\.ashyterm' "$attrs")" = 1 ] &&
		grep -qF '"org.communitybig.ashyterm" = { IgnoreDecorationChanges = YES; };' <<<"$(tr -s ' \n' ' ' <"$attrs")" ||
		fail "firstrun: AshyTerm sem a barra do Window Maker: $(tr -s ' \n' ' ' <"$attrs")"
	sed -i '/"org\.communitybig\.ashyterm" = {/,/};/d' "$attrs"
	run_firstrun pt_BR.UTF-8 x11
	grep -q 'org\.communitybig\.ashyterm' "$attrs" && fail "firstrun: atributo do AshyTerm apagado pelo usuário voltou"

	# Super+V (histórico da área de transferência): um menu da versão
	# anterior ganha a linha e fica igual ao padrão novo; rodar de novo não
	# duplica; um menu que já usa Mod4+v para outra coisa fica como está.
	menu=$home/GNUstep/Defaults/WMRootMenu
	grep -v 'big-wm-open clipboard' data/GNUstep/Defaults/WMRootMenu.pt_BR >"$menu"
	run_firstrun pt_BR.UTF-8 x11
	run_firstrun pt_BR.UTF-8 x11
	cmp -s "$menu" data/GNUstep/Defaults/WMRootMenu.pt_BR || fail "firstrun: Super+V não entrou no menu anterior como no padrão"
	grep -v 'big-wm-open clipboard' data/GNUstep/Defaults/WMRootMenu.pt_BR |
		sed 's/("Bloquear tela", SHORTCUT, "Mod4+l"/("Bloquear tela", SHORTCUT, "Mod4+v"/' >"$menu"
	cp "$menu" "$home/menu-conflito"
	run_firstrun pt_BR.UTF-8 x11
	cmp -s "$menu" "$home/menu-conflito" || fail "firstrun: Super+V entrou num menu que já usava Mod4+v"
	# Nem quando é um atalho do Window Maker (preferências) que usa Mod4+v.
	grep -v 'big-wm-open clipboard' data/GNUstep/Defaults/WMRootMenu.pt_BR >"$menu"
	cp "$home/GNUstep/Defaults/WindowMaker" "$home/prefs-antes"
	sed -i 's/^}$/  WindowShortcut1Key = "Mod4+v";\n}/' "$home/GNUstep/Defaults/WindowMaker"
	run_firstrun pt_BR.UTF-8 x11
	grep -q 'big-wm-open clipboard' "$menu" && fail "firstrun: Super+V entrou com o Mod4+v nos atalhos do Window Maker"
	cp "$home/prefs-antes" "$home/GNUstep/Defaults/WindowMaker"
	cp data/GNUstep/Defaults/WMRootMenu.pt_BR "$menu"

	# Terminal do Thunar/exo: sem o xfce4-mime-helper o exo só lê o
	# helpers.rc; o firstrun aponta para o big-wm-terminal sem trocar uma
	# escolha existente.
	PATH=$PWD/session/bin:$PATH run_firstrun pt_BR.UTF-8 x11
	grep -qx 'TerminalEmulator=big-wm-terminal' "$home/.config/xfce4/helpers.rc" ||
		fail "firstrun: helpers.rc sem TerminalEmulator=big-wm-terminal"
	printf 'TerminalEmulator=kitty\n' >"$home/.config/xfce4/helpers.rc"
	PATH=$PWD/session/bin:$PATH run_firstrun pt_BR.UTF-8 x11
	[ "$(cat "$home/.config/xfce4/helpers.rc")" = TerminalEmulator=kitty ] ||
		fail "firstrun: trocou o terminal escolhido no helpers.rc"
	# wmcliphist: .wmcliphistrc vazio (o wmcliphist cria um assim) ganha a
	# CLIPBOARD; "persist no" só com um binário que o entende; um arquivo do
	# usuário fica como está.
	wb=$(mktemp -d)
	printf '#!/bin/sh\n# persist\n' >"$wb/wmcliphist"
	chmod +x "$wb/wmcliphist"
	: >"$home/.wmcliphistrc"
	PATH=$wb:$PATH run_firstrun pt_BR.UTF-8 x11
	grep -qx 'clipboard CLIPBOARD' "$home/.wmcliphistrc" && grep -qx 'persist no' "$home/.wmcliphistrc" ||
		fail "firstrun: .wmcliphistrc sem a CLIPBOARD"
	printf '#!/bin/sh\n' >"$wb/wmcliphist"
	: >"$home/.wmcliphistrc"
	PATH=$wb:$PATH run_firstrun pt_BR.UTF-8 x11
	grep -q 'persist' "$home/.wmcliphistrc" && fail "firstrun: persist para um wmcliphist que não o entende"
	echo 'clipboard PRIMARY' >"$home/.wmcliphistrc"
	PATH=$wb:$PATH run_firstrun pt_BR.UTF-8 x11
	[ "$(cat "$home/.wmcliphistrc")" = 'clipboard PRIMARY' ] || fail "firstrun: trocou o .wmcliphistrc do usuário"
	rm -rf "$wb"
	# Teclado do bloqueio: um lock.conf igual ao que a tela de Configurações
	# anterior gravava com os padrões perde o KeyboardTheme=light, uma vez;
	# com outra chave mudada, fica.
	lockconf=$home/.config/big-wm/lock.conf lockmark=$home/.config/big-wm/migrations/lock-keyboard-theme
	oldsave() { # chaves depois do KeyboardTheme
		printf '%s\n' '[Lock]' Background=blur Image= Blur=4 Dim=45 ShowLogo=true ShowUser=true ShowClock=true \
			ShowDate=true ShowCapsLock=true ShowKeyboardLayout=true VirtualKeyboard=true VirtualKeyboardButton=true \
			KeyboardTouch=true KeyboardLayout=auto KeyboardSize=medium KeyboardTheme=light "$@"
	}
	for mask in "" PasswordMask=square PasswordMask=dot; do
		oldsave ${mask:+"$mask"} >"$lockconf" && rm -f "$lockmark"
		run_firstrun pt_BR.UTF-8 x11
		[ "$(cat "$lockconf")" = "$(oldsave ${mask:+"$mask"} | grep -vx KeyboardTheme=light)" ] ||
			fail "firstrun: lock.conf gravado com os padrões ($mask) ficou com o KeyboardTheme=light"
	done
	oldsave PasswordMask=dot >"$lockconf"
	run_firstrun pt_BR.UTF-8 wayland
	grep -qx KeyboardTheme=light "$lockconf" || fail "firstrun: tirou o KeyboardTheme=light de novo depois da marca"
	oldsave PasswordMask=diamond >"$lockconf" && rm -f "$lockmark"
	run_firstrun pt_BR.UTF-8 wayland
	grep -qx KeyboardTheme=light "$lockconf" && [ -e "$lockmark" ] ||
		fail "firstrun: tirou o KeyboardTheme=light de um lock.conf com outra chave mudada"
	rm -f "$lockconf"
	# Restaurar posição do Dock: um menu sem o item o ganha uma vez.
	grep -v RESET_DOCK data/GNUstep/Defaults/WMRootMenu.pt_BR >"$home/GNUstep/Defaults/WMRootMenu"
	run_firstrun pt_BR.UTF-8 x11
	run_firstrun pt_BR.UTF-8 x11
	cmp -s "$home/GNUstep/Defaults/WMRootMenu" data/GNUstep/Defaults/WMRootMenu.pt_BR ||
		fail "firstrun: Restaurar posição do Dock não entrou no menu como no padrão"
	# Fundo suave: NO (gravado pelo menu antigo) passa a YES uma vez; quem
	# volta a NO depois fica com NO.
	prefs=$home/GNUstep/Defaults/WindowMaker
	sed -i 's/^\([[:space:]]*SmoothWorkspaceBack = \)YES;/\1NO;/' "$prefs"
	rm -f "$home/.config/big-wm/migrations/smooth-background"
	run_firstrun pt_BR.UTF-8 x11
	grep -q '^[[:space:]]*SmoothWorkspaceBack = YES;' "$prefs" || fail "firstrun: SmoothWorkspaceBack continua NO"
	sed -i 's/^\([[:space:]]*SmoothWorkspaceBack = \)YES;/\1NO;/' "$prefs"
	run_firstrun pt_BR.UTF-8 x11
	grep -q '^[[:space:]]*SmoothWorkspaceBack = NO;' "$prefs" || fail "firstrun: desfez a escolha SmoothWorkspaceBack = NO do usuário"
	# Borda das janelas: a clara do padrão anterior escurece uma vez, nas duas
	# sessões; a cor escolhida depois, ou outra cor, fica.
	for mask in x11 wayland; do
		rm -f "$home/.config/big-wm/migrations/window-border"
		sed -i 's/^\( *Frame\(Focused\)\?BorderColor = \).*/\1"#b6b6b3";/' "$prefs"
		run_firstrun pt_BR.UTF-8 "$mask"
		[ "$(grep -c '^ *Frame\(Focused\)\?BorderColor = "#20262a";' "$prefs")" = 2 ] ||
			fail "firstrun ($mask): a borda das janelas continua clara"
		sed -i 's/^\( *FrameBorderColor = \).*/\1"#b6b6b3";/' "$prefs"
		run_firstrun pt_BR.UTF-8 "$mask"
		grep -q '^ *FrameBorderColor = "#b6b6b3";' "$prefs" ||
			fail "firstrun ($mask): desfez a cor da borda escolhida pelo usuário"
	done
	sed -i 's/^\( *FrameBorderColor = \).*/\1"#20262a";/' "$prefs"
	# A coluna do Dock fora da área das janelas: entra uma vez no arquivo sem a
	# chave; um valor já gravado fica.
	for mask in x11 wayland; do
		rm -f "$home/.config/big-wm/migrations/window-over-dock"
		sed -i '/^ *NoWindowOverDock = /d' "$prefs"
		# dotfiles: o arquivo de um atalho muda no lugar dele
		mv "$prefs" "$home/dotfiles-WindowMaker" && ln -s "$home/dotfiles-WindowMaker" "$prefs"
		run_firstrun pt_BR.UTF-8 "$mask"
		[ -L "$prefs" ] || fail "firstrun ($mask): o atalho para o WindowMaker virou um arquivo"
		[ "$(grep -c '^  NoWindowOverDock = YES;$' "$home/dotfiles-WindowMaker")" = 1 ] && python3 -I tests/plistcheck.py "$prefs" >/dev/null ||
			fail "firstrun ($mask): as janelas continuam por cima do Dock"
		mv "$home/dotfiles-WindowMaker" "$prefs"
		rm -f "$home/.config/big-wm/migrations/window-over-dock"
		sed -i 's/^\( *NoWindowOverDock = \).*/\1NO;/' "$prefs"
		run_firstrun pt_BR.UTF-8 "$mask"
		grep -q '^  NoWindowOverDock = NO;$' "$prefs" ||
			fail "firstrun ($mask): desfez o NoWindowOverDock = NO escolhido pelo usuário"
	done
	sed -i 's/^\( *NoWindowOverDock = \).*/\1YES;/' "$prefs"
	# Lançadores do wlmaker de uma versão anterior (globo, pasta amarela e o
	# terminal do wlmaker), com um lançador do usuário que também usa o
	# terminal-56x56.png e deve ficar como está.
	wlstate=$home/.config/wlmaker/State.plist
	sed -e 's/"big-wm-netscape-56x56.png"/"big-wm-browser-56x56.png"/' \
		-e 's/"big-wm-fileviewer-56x56.png"/"big-wm-files-56x56.png"/' \
		-e 's/"big-wm-terminal-56x56.png"/"terminal-56x56.png"/' \
		-e '/^    Icon = "big-wm-clip-56x56.png";/d' \
		-e 's#^    Launchers = ($#&\n      {\n        CommandLine = "/usr/bin/xterm";\n        Icon = "terminal-56x56.png";\n      },#' \
		data/wlmaker/State.plist >"$wlstate"
	run_firstrun pt_BR.UTF-8 wayland
	python3 -I tests/plistcheck.py "$wlstate" || fail "State.plist migrado inválido"
	flat=$(tr -s ' \n' ' ' <"$wlstate")
	grep -qF 'CommandLine = "/usr/bin/big-wm-open terminal"; Icon = "big-wm-terminal-56x56.png";' <<<"$flat" &&
		grep -qF 'CommandLine = "/usr/bin/xterm"; Icon = "terminal-56x56.png";' <<<"$flat" &&
		grep -qF 'Icon = "big-wm-netscape-56x56.png";' <<<"$flat" &&
		grep -qF 'Icon = "big-wm-folder-56x56.png";' <<<"$flat" &&
		! grep -q -e 'big-wm-browser' -e 'big-wm-files' "$wlstate" ||
		fail "firstrun não migrou os ícones do wlmaker corretamente: $flat"
	# State.plist de antes da bandeja como dockapp e das gavetas: ganha
	# Dock.Dockapps = ("big-wm-tray") e Dock.DrawerIcon, uma vez só.
	python3 -I -c 'import re, sys
t = open(sys.argv[1], encoding="utf-8").read()
t = re.sub(r"\n    Dockapps = \(\n(?:      [^\n]*\n)*?    \);", "", t, count=1)
sys.stdout.write("\n".join(l for l in t.split("\n") if "DrawerIcon" not in l))' data/wlmaker/State.plist >"$wlstate"
	rm -f "$home/.config/big-wm/dock-dockapps-x11-wayland"
	run_firstrun pt_BR.UTF-8 wayland
	run_firstrun pt_BR.UTF-8 wayland
	python3 -I tests/plistcheck.py "$wlstate" || fail "State.plist migrado (bandeja) inválido"
	[ "$(grep -c 'DrawerIcon = ' "$wlstate")" = 1 ] &&
		[ "$(sed -n '/^  Dock = {$/,/^  };$/p' "$wlstate" | grep -c -e '^    Dockapps = (wmclock, "big-wm-tray", wmix,' -e DrawerIcon)" = 2 ] ||
		fail "firstrun não pôs a bandeja (com os dockapps do X11) e o ícone das gavetas no Dock do wlmaker"
	# Uma lista mudada pelo usuário fica como está.
	sed -i 's/^    Dockapps = (wmclock, .*);$/    Dockapps = ("big-wm-tray", wmcube);/' "$wlstate"
	rm -f "$home/.config/big-wm/dock-dockapps-x11-wayland"
	run_firstrun pt_BR.UTF-8 wayland
	grep -q '^    Dockapps = ("big-wm-tray", wmcube);$' "$wlstate" ||
		fail "firstrun trocou a lista de dockapps do Dock mudada pelo usuário"
	grep -q 'Command = "big-wm-systemtray";' "$home/GNUstep/Defaults/WMState" ||
		fail "WMState padrão sem a bandeja pelo big-wm-systemtray"
	# WMState de uma versão anterior: a bandeja passa ao big-wm-systemtray;
	# um wmsystemtray com opções do usuário fica.
	sed -i 's/Command = "big-wm-systemtray";/Command = wmsystemtray;/' "$home/GNUstep/Defaults/WMState"
	run_firstrun pt_BR.UTF-8 x11
	grep -q 'Command = "big-wm-systemtray";' "$home/GNUstep/Defaults/WMState" ||
		fail "firstrun não migrou a bandeja do Dock para o big-wm-systemtray"
	sed -i 's/Command = "big-wm-systemtray";/Command = "wmsystemtray -s";/' "$home/GNUstep/Defaults/WMState"
	run_firstrun pt_BR.UTF-8 x11
	grep -q 'Command = "wmsystemtray -s";' "$home/GNUstep/Defaults/WMState" ||
		fail "firstrun trocou o wmsystemtray com opções do usuário"
	echo usuario >"$home/GNUstep/Defaults/WindowMaker"
	printf '[General]\ntheme=BigAdwaitaRoundGtk\n' >"$home/.config/Kvantum/kvantum.kvconfig"
	run_firstrun en_US.UTF-8 x11
	grep -qx 'theme=QTStepOpenStep' "$home/.config/Kvantum/kvantum.kvconfig" ||
		fail "firstrun manteve o BigAdwaitaRoundGtk (não é escolha do usuário) no Kvantum"
	printf '[General]\ntheme=KvFlat\n' >"$home/.config/Kvantum/kvantum.kvconfig"
	echo '{"transparency": 0}' >"$home/.config/ashyterm/settings.json"
	run_firstrun en_US.UTF-8 x11
	[ "$(cat "$home/GNUstep/Defaults/WindowMaker")" = usuario ] || fail "firstrun sobrescreveu configuração do usuário"
	grep -qx 'theme=KvFlat' "$home/.config/Kvantum/kvantum.kvconfig" || fail "firstrun trocou o tema do Kvantum escolhido pelo usuário"
	grep -qx '{"transparency": 0}' "$home/.config/ashyterm/settings.json" ||
		fail "firstrun mexeu na configuração do AshyTerm do usuário"
	# Moldura do Window Maker em todas as janelas: Config.plist e
	# WMWindowAttributes novos já têm; anteriores ganham uma vez (sem
	# repetir nem voltar depois de apagado); botões só os do Window Maker;
	# Chrome sem escolha ganha a barra do sistema, com escolha ou aberto não.
	grep -q '^        "\*" = { ServerDecoration = Yes; };$' "$home/.config/wlmaker/Config.plist" ||
		fail "Config.plist novo sem a moldura do Window Maker em todas as janelas"
	sed -n '/^  "\*" = {$/,/^  };$/p' "$fakeroot/usr/share/big-wm/GNUstep/Defaults/WMWindowAttributes" |
		grep -q 'IgnoreDecorationChanges = YES;' ||
		fail "WMWindowAttributes sem a moldura do Window Maker em todas as janelas"
	grep -qx 'gtk-decoration-layout=:' "$home/.config/gtk-3.0/settings.ini" ||
		fail "settings.ini do GTK com os botões de janela do programa"
	printf '{\n    WindowAttributes = {\n        steam = { NoCloseButton = Yes; };\n        XMMS_Player.xmms = { ServerDecoration = No; };\n    };\n}\n' >"$home/.config/wlmaker/Config.plist"
	printf '{\n  xterm.XTerm = {\n    NoTitlebar = YES;\n  };\n  XMMS_Player.xmms = {\n    Omnipresent = YES;\n  };\n  XMMS_Playlist.xmms = {IgnoreDecorationChanges = YES;};\n}\n' >"$home/GNUstep/Defaults/WMWindowAttributes"
	rm -f "$home/.config/big-wm/migrations/wayland-server-decoration-all" \
		"$home/.config/big-wm/migrations/x11-frames-all" \
		"$home/.config/big-wm/migrations/"{wayland-xmms-frames,x11-xmms-frames-{Player,Playlist,Equalizer}}
	mkdir -p "$home/.config/google-chrome/Default" "$home/.config/google-chrome/Profile 1" \
		"$home/.config/chromium/Default"
	echo '{"browser":{"show_home_button":true}}' >"$home/.config/google-chrome/Default/Preferences"
	echo '{"browser":{"custom_chrome_frame":true}}' >"$home/.config/google-chrome/Profile 1/Preferences"
	echo '{}' >"$home/.config/chromium/Default/Preferences"
	ln -s host-1 "$home/.config/chromium/SingletonLock"
	run_firstrun en_US.UTF-8 wayland
	run_firstrun en_US.UTF-8 x11
	run_firstrun en_US.UTF-8 wayland
	run_firstrun en_US.UTF-8 x11
	[ "$(grep -c 'ServerDecoration = Yes' "$home/.config/wlmaker/Config.plist")" = 1 ] &&
		grep -q 'steam = { NoCloseButton = Yes; };' "$home/.config/wlmaker/Config.plist" ||
		fail "firstrun não pôs a moldura do Window Maker no \"*\" do Config.plist (ou mexeu no resto)"
	[ "$(grep -c 'IgnoreDecorationChanges = YES;' "$home/GNUstep/Defaults/WMWindowAttributes")" = 2 ] &&
		grep -q 'NoTitlebar = YES;' "$home/GNUstep/Defaults/WMWindowAttributes" ||
		fail "firstrun não pôs a moldura do Window Maker no \"*\" do WMWindowAttributes (ou mexeu no resto)"
	# As janelas do XMMS sem a moldura, uma vez, nas duas sessões; a moldura
	# que o usuário escolheu e os outros atributos dele ficam.
	[ "$(grep -cE '^        (XMMS_Player\.xmms|"XMMS_(Playlist|Equalizer)\.xmms") = \{ ServerDecoration = No; \};$' "$home/.config/wlmaker/Config.plist")" = 3 ] &&
		python3 -I tests/plistcheck.py "$home/.config/wlmaker/Config.plist" >/dev/null ||
		fail "firstrun não tirou a moldura das três janelas do XMMS no Config.plist"
	[ "$(sed -n '/XMMS_/,/"\*"/{/"\*"/!p}' "$home/GNUstep/Defaults/WMWindowAttributes" | tr -d ' \n')" = \
		'XMMS_Player.xmms={IgnoreDecorationChanges=NO;Omnipresent=YES;};XMMS_Playlist.xmms={IgnoreDecorationChanges=YES;};"XMMS_Equalizer.xmms"={IgnoreDecorationChanges=NO;};}' ] &&
		python3 -I tests/plistcheck.py "$home/GNUstep/Defaults/WMWindowAttributes" >/dev/null ||
		fail "firstrun não tirou a moldura das janelas do XMMS no WMWindowAttributes, ou mexeu no que o usuário escolheu"
	sed -i '/XMMS_/,/};/d' "$home/GNUstep/Defaults/WMWindowAttributes"
	run_firstrun en_US.UTF-8 x11
	grep -q 'XMMS_' "$home/GNUstep/Defaults/WMWindowAttributes" &&
		fail "firstrun devolveu a exceção do XMMS apagada pelo usuário"
	sed -i '/ServerDecoration/d' "$home/.config/wlmaker/Config.plist"
	run_firstrun en_US.UTF-8 wayland
	grep -q 'ServerDecoration' "$home/.config/wlmaker/Config.plist" &&
		fail "firstrun devolveu a moldura apagada pelo usuário"
	# Tempo do bloqueio do Wayland pela aba Inatividade (idle.conf): o
	# ScreenLock de um Config.plist anterior ganha o SettingsFile uma vez.
	printf '{\n    ScreenLock = {\n        IdleSeconds = 300;\n        Command = "/usr/bin/big-wm-lock";\n    };\n}\n' \
		>"$home/.config/wlmaker/Config.plist"
	rm -f "$home/.config/big-wm/migrations/wayland-idle-settings"
	run_firstrun en_US.UTF-8 wayland
	run_firstrun en_US.UTF-8 wayland
	[ "$(grep -c 'SettingsFile = "~/.config/big-wm/idle.conf";' "$home/.config/wlmaker/Config.plist")" = 1 ] &&
		grep -q 'IdleSeconds = 300;' "$home/.config/wlmaker/Config.plist" &&
		python3 -I tests/plistcheck.py "$home/.config/wlmaker/Config.plist" >/dev/null ||
		fail "firstrun não pôs o idle.conf no ScreenLock do Config.plist (ou mexeu no resto): $(cat "$home/.config/wlmaker/Config.plist")"
	sed -i '/SettingsFile/d' "$home/.config/wlmaker/Config.plist"
	run_firstrun en_US.UTF-8 wayland
	grep -q 'SettingsFile' "$home/.config/wlmaker/Config.plist" &&
		fail "firstrun devolveu o SettingsFile do ScreenLock apagado pelo usuário"
	# ScreenLock fechado com outra indentação, antes de outro bloco: o
	# SettingsFile entra no ScreenLock, não no seguinte.
	printf '{\n    ScreenLock = {\n        IdleSeconds = 300;\n        };\n    Outro = {\n        A = 1;\n    };\n}\n' \
		>"$home/.config/wlmaker/Config.plist"
	rm -f "$home/.config/big-wm/migrations/wayland-idle-settings"
	run_firstrun en_US.UTF-8 wayland
	sed -n '/ScreenLock = {/,/^        };/p' "$home/.config/wlmaker/Config.plist" | grep -q 'SettingsFile' &&
		! sed -n '/Outro = {/,/};/p' "$home/.config/wlmaker/Config.plist" | grep -q 'SettingsFile' &&
		python3 -I tests/plistcheck.py "$home/.config/wlmaker/Config.plist" >/dev/null ||
		fail "firstrun: SettingsFile fora do ScreenLock com outra indentação: $(cat "$home/.config/wlmaker/Config.plist")"
	# Um SettingsFile do usuário fica como está.
	printf '{\n    ScreenLock = {\n        SettingsFile = "~/meu.conf";\n    };\n}\n' >"$home/.config/wlmaker/Config.plist"
	rm -f "$home/.config/big-wm/migrations/wayland-idle-settings"
	run_firstrun en_US.UTF-8 wayland
	[ "$(grep -c SettingsFile "$home/.config/wlmaker/Config.plist")" = 1 ] &&
		grep -q 'SettingsFile = "~/meu.conf";' "$home/.config/wlmaker/Config.plist" &&
		[ -e "$home/.config/big-wm/migrations/wayland-idle-settings" ] ||
		fail "firstrun: trocou o SettingsFile do usuário (ou não marcou a migração): $(cat "$home/.config/wlmaker/Config.plist")"
	python3 -c 'import json, sys
a, b, c = (json.load(open(p)) for p in sys.argv[1:])
assert a["browser"] == {"show_home_button": True, "custom_chrome_frame": False}, a
assert b["browser"]["custom_chrome_frame"] is True and c == {}, (b, c)' \
		"$home/.config/google-chrome/Default/Preferences" \
		"$home/.config/google-chrome/Profile 1/Preferences" \
		"$home/.config/chromium/Default/Preferences" ||
		fail "firstrun: barra de título do sistema no Chrome"
	# VS Code e família: a barra do Window Maker uma vez, só sem a chave no
	# settings.json; uma escolha do usuário fica.
	mkdir -p "$home/.config/VSCodium/User" "$home/.config/Code/User"
	printf '{\n    "editor.fontSize": 14\n}\n' >"$home/.config/VSCodium/User/settings.json"
	printf '{\n    "window.titleBarStyle": "custom"\n}\n' >"$home/.config/Code/User/settings.json"
	cp "$home/.config/Code/User/settings.json" "$home/code-antes"
	run_firstrun en_US.UTF-8 x11
	python3 -I -c 'import json, sys; assert json.load(open(sys.argv[1])) == {"window.titleBarStyle": "native", "editor.fontSize": 14}' \
		"$home/.config/VSCodium/User/settings.json" && cmp -s "$home/.config/Code/User/settings.json" "$home/code-antes" ||
		fail "firstrun: barra de título do VS Code (ou trocou a escolha do usuário)"
	# --reset: a configuração atual vai para um .bak e os padrões voltam.
	printf 'meu\n' >"$home/GNUstep/Defaults/meu"
	run_firstrun en_US.UTF-8 --reset x11
	compgen -G "$home/GNUstep.bak-*/Defaults/meu" >/dev/null && [ ! -e "$home/GNUstep/Defaults/meu" ] &&
		[ -e "$home/GNUstep/Defaults/WMRootMenu" ] || fail "firstrun --reset x11: sem a cópia da configuração anterior"
	pass big-wm-firstrun
else
	fail "big-wm-firstrun"
fi
rm -rf "$home"

# 6b. Pastas do usuário nos Locais (favoritos do GTK).
if command -v xdg-user-dir >/dev/null; then
	home=$(mktemp -d)
	bm=$home/.config/gtk-3.0/bookmarks
	mkdir -p "$home/.config/gtk-3.0" "$home/Documentos" "$home/Músicas" "$home/Área de trabalho" "$home/Vídeos"
	cat >"$home/.config/user-dirs.dirs" <<'EOF'
XDG_DESKTOP_DIR="$HOME/Área de trabalho"
XDG_DOCUMENTS_DIR="$HOME/Documentos"
XDG_DOWNLOAD_DIR="$HOME/Downloads"
XDG_MUSIC_DIR="$HOME/Músicas"
XDG_PICTURES_DIR="$HOME/"
XDG_VIDEOS_DIR="$HOME/Vídeos"
EOF
	# Favoritos do usuário (sem quebra de linha no fim), um já com nome próprio.
	printf 'file://%s/V%%C3%%ADdeos Meus vídeos\nsftp://servidor/' "$home" >"$bm"
	run_firstrun pt_BR.UTF-8 x11 >/dev/null 2>&1
	cat >"$home/esperado" <<EOF
file://$home/V%C3%ADdeos Meus vídeos
sftp://servidor/
file://$home/Documentos
file://$home/M%C3%BAsicas
EOF
	cmp -s "$bm" "$home/esperado" || { diff "$home/esperado" "$bm"; fail "firstrun: pastas do usuário nos favoritos do GTK"; }
	# Uma vez só: o favorito apagado não volta, nem com uma pasta nova.
	sed -i '/Documentos/d' "$bm"
	mkdir -p "$home/Downloads"
	run_firstrun pt_BR.UTF-8 x11 >/dev/null 2>&1
	grep -q 'Documentos\|Downloads' "$bm" && fail "firstrun devolveu um favorito apagado pelo usuário"
	rm -rf "$home"
	# Favoritos só no ~/.gtk-bookmarks antigo continuam; duas chaves na mesma
	# pasta (com "+", que o GLib não escapa) dão um favorito só.
	home=$(mktemp -d)
	bm=$home/.config/gtk-3.0/bookmarks
	mkdir -p "$home/.config" "$home/Comum+Pasta"
	cat >"$home/.config/user-dirs.dirs" <<'EOF'
XDG_DOCUMENTS_DIR="$HOME/Comum+Pasta"
XDG_TEMPLATES_DIR="$HOME/Comum+Pasta"
EOF
	echo sftp://servidor/ >"$home/.gtk-bookmarks"
	run_firstrun pt_BR.UTF-8 x11 >/dev/null 2>&1
	printf '%s\n' sftp://servidor/ "file://$home/Comum+Pasta" >"$home/esperado"
	cmp -s "$bm" "$home/esperado" || { diff "$home/esperado" "$bm"; fail "firstrun: favoritos antigos ou pasta repetida"; }
	pass "big-wm-firstrun: pastas do usuário nos Locais"
	rm -rf "$home"
fi

# 6c. big-wm-theme: modo claro/escuro numa conta falsa, ida e volta, sem
#     tocar a sessão de quem roda os testes (gsettings, systemctl, D-Bus,
#     dunstctl e logger são substitutos que só anotam).
th=$(mktemp -d)
th_home=$th/home
mkdir -p "$th/run" "$th/kvantum/QTStepOpenStep" "$th/kvantum/QTStepOpenStepDark" \
	"$th/themes/OneStepBack/gtk-3.0" "$th/themes/OneStepBack-Dark/gtk-3.0" \
	"$th/icons/bigicons-papient" "$th/icons/bigicons-papient-dark"
touch "$th/icons/bigicons-papient/index.theme" "$th/icons/bigicons-papient-dark/index.theme"
echo default >"$th/color-scheme"
echo OneStepBack >"$th/gtk-theme"
# Substitutos como funções exportadas (o /tmp pode ser noexec), chamados só
# pelos scripts testados (SC2317, SC2329). As aspas simples dos "bash -c" abaixo são
# código para o bash filho (SC2016).
export BIGWM_TEST_TH=$th
# shellcheck disable=SC2317,SC2329
{
	# Uma chave por arquivo ($th/color-scheme, $th/icon-theme); sem o
	# arquivo, o padrão do esquema (icon-theme: Adwaita).
	gsettings() {
		echo "gsettings $*" >>"$BIGWM_TEST_TH/calls"
		# gtk-theme do gsettings separado do GTK_THEME do systemctl abaixo
		local key=$3
		[ "$key" = gtk-theme ] && key=gs-gtk-theme
		case $1 in
		get) if [ -e "$BIGWM_TEST_TH/$key" ]; then echo "'$(cat "$BIGWM_TEST_TH/$key")'"; else echo "'Adwaita'"; fi ;;
		set) echo "$4" >"$BIGWM_TEST_TH/$key" ;;
		esac
	}
	# dconf read: só o que foi gravado ($th/dconf-<chave>).
	dconf() { [ "$1" = read ] && cat "$BIGWM_TEST_TH/dconf-${2##*/}" 2>/dev/null; return 0; }
	systemctl() {
		echo "systemctl $*" >>"$BIGWM_TEST_TH/calls"
		[ "$2" = show-environment ] && echo "GTK_THEME=$(cat "$BIGWM_TEST_TH/gtk-theme")"
		return 0
	}
	dbus-update-activation-environment() {
		echo "dbus-update-activation-environment $*" >>"$BIGWM_TEST_TH/calls"
		echo "${2#GTK_THEME=}" >"$BIGWM_TEST_TH/gtk-theme"
	}
	dunstctl() { echo "dunstctl $*" >>"$BIGWM_TEST_TH/calls"; }
	# Um dunst desta sessão: o big-wm-theme confere o DISPLAY no environ.
	pgrep() { [ "${*: -1}" = dunst ] && echo "$BIGWM_TEST_DUNST_PID"; }
	logger() { :; }
	big-wm-theme() { bash "$BIGWM_TEST_PWD/session/bin/big-wm-theme" "$@"; }
	# O instalado no sistema (quando há) reescreveria o Config.plist do teste.
	big-wm-wprefs-sync() { :; }
}
export BIGWM_TEST_PWD=$PWD
export -f gsettings dconf systemctl dbus-update-activation-environment dunstctl pgrep logger big-wm-theme big-wm-wprefs-sync
env -i DISPLAY=:bigwm-test sleep 600 </dev/null >/dev/null 2>&1 &
export BIGWM_TEST_DUNST_PID=$!
# shellcheck disable=SC2064 # $scratch e o PID valem já.
trap "kill $BIGWM_TEST_DUNST_PID 2>/dev/null; rm -rf '$scratch'" EXIT
theme_env=(DISPLAY=:bigwm-test HOME="$th_home" XDG_CONFIG_HOME="$th_home/.config" XDG_DATA_HOME="$th_home/.local/share" XDG_RUNTIME_DIR="$th/run"
	BIGWM_LIBDIR="$PWD/session/lib" BIGWM_DATADIR="$destdir/usr/share/big-wm"
	BIGWM_WMSTYLES="$destdir/usr/share/WindowMaker/Styles" BIGWM_KVANTUMDIR="$th/kvantum"
	BIGWM_THEMESDIR="$th/themes" BIGWM_ICONSDIR="$th/icons" BIGWM_WM_GLOBAL="$th/etc-wm" DBUS_SESSION_BUS_ADDRESS=disabled: GSETTINGS_BACKEND=memory)
run_theme() { env "${theme_env[@]}" bash session/bin/big-wm-theme "$@" 2>>"$th/stderr"; }
wm_state() {
	BIGWM_WM_GLOBAL="$th/etc-wm" python3 -I session/lib/big-wm-wmstyle state "$th_home/GNUstep/Defaults/WindowMaker" \
		themes/WindowMaker/Styles/BigWindowMaker.style themes/WindowMaker/Styles/BigWindowMaker-Dark.style
}
env_gtk_theme() {
	# shellcheck disable=SC2016
	env -i "${theme_env[@]}" bash -c '. session/lib/big-wm-env.sh; echo "$GTK_THEME"'
}
mkdir -p "$th_home/GNUstep/Defaults" "$th_home/.config/wlmaker"
cp data/GNUstep/Defaults/WindowMaker "$th_home/GNUstep/Defaults/WindowMaker"
cp data/wlmaker/Config.plist.in "$th_home/.config/wlmaker/Config.plist"
wlconf=$th_home/.config/wlmaker/Config.plist
kvconf=$th_home/.config/Kvantum/kvantum.kvconfig
# O estilo claro é exatamente a aparência padrão do Window Maker.
[ "$(wm_state)" = light ] || fail "big-wm-theme: BigWindowMaker.style difere do WindowMaker padrão"
# O WPrefs, ao salvar, tira do arquivo do usuário o que é igual ao global
# (/etc/WindowMaker/WindowMaker, aqui $th/etc-wm): sem o IconBack o estilo
# continua o claro, e o modo escuro tem de valer (2026-11-10: "custom", o
# Window Maker ficava claro no modo escuro).
mkdir -p "$th/etc-wm" "$th/wprefs/GNUstep/Defaults"
printf '{\n  IconBack = (dgradient, "rgb:a6/a6/b6", "rgb:51/55/61");\n  IconSize = 64;\n}\n' >"$th/etc-wm/WindowMaker"
grep -v '^ *IconBack = ' data/GNUstep/Defaults/WindowMaker >"$th/wprefs/GNUstep/Defaults/WindowMaker"
wp_state() {
	BIGWM_WM_GLOBAL="$th/etc-wm" python3 -I session/lib/big-wm-wmstyle state "$th/wprefs/GNUstep/Defaults/WindowMaker" \
		themes/WindowMaker/Styles/BigWindowMaker.style themes/WindowMaker/Styles/BigWindowMaker-Dark.style
}
[ "$(wp_state)" = light ] || fail "big-wm-wmstyle: sem o IconBack (tirado pelo WPrefs, igual ao global) deve ser light: $(wp_state)"
env "${theme_env[@]}" HOME="$th/wprefs" XDG_CONFIG_HOME="$th/wprefs/.config" bash session/bin/big-wm-theme dark 2>>"$th/stderr" ||
	fail "big-wm-theme dark (arquivo salvo pelo WPrefs) saiu com erro"
[ "$(wp_state)" = dark ] || fail "big-wm-theme dark: arquivo salvo pelo WPrefs não passou ao BigWindowMaker-Dark: $(wp_state)"
[ "$(run_theme get)" = light ] || fail "big-wm-theme: o padrão deve ser light"
th_link=$th_home/.local/share/themes/BigWindowMaker
[ "$(env_gtk_theme)" = BigWindowMaker ] && [ "$(readlink "$th_link")" = "$th/themes/OneStepBack" ] ||
	fail "big-wm-env.sh: modo claro sem o BigWindowMaker -> OneStepBack: $(env_gtk_theme) $(readlink "$th_link")"
run_theme dark || fail "big-wm-theme dark saiu com erro"
[ "$(cat "$th_home/.config/big-wm/theme")" = dark ] && [ "$(run_theme get)" = dark ] ||
	fail "big-wm-theme: escolha dark não guardada"
[ "$(wm_state)" = dark ] || fail "big-wm-theme: Window Maker não passou ao BigWindowMaker-Dark"
python3 -I tests/plistcheck.py --wings "$th_home/GNUstep/Defaults/WindowMaker" ||
	fail "big-wm-theme: WindowMaker gravado inválido"
grep -q 'WorkspaceBack = (fpixmap, "/usr/share/backgrounds/big-wm/default.jpg"' "$th_home/GNUstep/Defaults/WindowMaker" ||
	fail "big-wm-theme: perdeu chaves que não são do estilo (WorkspaceBack)"
grep -qF 'ThemeFile = "/usr/share/big-wm/wlmaker/Theme-Dark.plist";' "$wlconf" ||
	fail "big-wm-theme: wlmaker sem o Theme-Dark.plist"
grep -qx 'theme=QTStepOpenStepDark' "$kvconf" || fail "big-wm-theme: Kvantum sem o QTStepOpenStepDark"
# Ícones iguais nas duas sessões: gsettings (Wayland) e settings.ini (X11).
[ "$(cat "$th/icon-theme")" = bigicons-papient-dark ] &&
	grep -qx 'gtk-icon-theme-name=bigicons-papient-dark' "$th_home/.config/gtk-3.0/settings.ini" &&
	grep -qx 'gtk-icon-theme-name=bigicons-papient-dark' "$th_home/.config/gtk-4.0/settings.ini" ||
	fail "big-wm-theme: ícones do modo escuro não foram para o gsettings e o settings.ini"
[ "$(cat "$th/color-scheme")" = prefer-dark ] || fail "big-wm-theme: color-scheme não ficou prefer-dark"
# Sessão aberta antes do nome estável (GTK_THEME=OneStepBack exportado no
# login): passa ao BigWindowMaker; o link já aponta para o escuro.
[ "$(cat "$th/gtk-theme")" = BigWindowMaker ] || fail "big-wm-theme: GTK_THEME da sessão não passou ao nome estável"
[ "$(readlink "$th_link")" = "$th/themes/OneStepBack-Dark" ] || fail "big-wm-theme: link do tema GTK sem o escuro"
# GTK 3 no Wayland: gtk-theme do gsettings (do padrão do esquema ao par)
[ "$(cat "$th/gs-gtk-theme" 2>/dev/null)" = OneStepBack-Dark ] || fail "big-wm-theme: gtk-theme do gsettings não acompanhou o modo"
grep -qF "dunstctl reload $destdir/usr/share/big-wm/dunstrc-dark" "$th/calls" ||
	fail "big-wm-theme: dunst não recarregou o tema escuro"
[ "$(env_gtk_theme)" = BigWindowMaker ] || fail "big-wm-env.sh: modo escuro sem o BigWindowMaker"
# shellcheck disable=SC2016
[ "$(env -i "${theme_env[@]}" GTK_THEME=OneStepBack-Dark GTK2_RC_FILES=/usr/share/themes/OneStepBack-Dark/gtk-2.0/gtkrc:/x bash -c '. session/lib/big-wm-env.sh; echo "$GTK_THEME ${GTK2_RC_FILES:-}"')" = "BigWindowMaker " ] ||
	fail "big-wm-env.sh: GTK_THEME/GTK2_RC_FILES herdados de uma sessão anterior não foram refeitos"
# shellcheck disable=SC2016
[ "$(env "${theme_env[@]}" GTK_THEME=OneStepBack bash -c '. session/lib/big-wm-theme.sh; big_wm_theme_refresh_env; echo "$GTK_THEME"')" = BigWindowMaker ] &&
	[ "$(env "${theme_env[@]}" GTK_THEME=Adwaita bash -c '. session/lib/big-wm-theme.sh; big_wm_theme_refresh_env; echo "$GTK_THEME"')" = Adwaita ] ||
	fail "big-wm-theme.sh: GTK_THEME dos aplicativos abertos depois da troca"
# Idempotente: de novo no mesmo modo, nada muda nem é regravado.
cp -p "$th_home/GNUstep/Defaults/WindowMaker" "$th/wm-dark"
cp -p "$wlconf" "$th/wl-dark"
: >"$th/calls"
run_theme dark
cmp -s "$th/wm-dark" "$th_home/GNUstep/Defaults/WindowMaker" &&
	[ ! "$th_home/GNUstep/Defaults/WindowMaker" -nt "$th/wm-dark" ] && cmp -s "$th/wl-dark" "$wlconf" &&
	! grep -q -e 'gsettings set' -e dbus-update "$th/calls" || fail "big-wm-theme dark duas vezes não é idempotente"
# Volta ao claro: tudo como era.
run_theme light || fail "big-wm-theme light saiu com erro"
[ "$(run_theme get)" = light ] && [ "$(wm_state)" = light ] || fail "big-wm-theme: Window Maker não voltou ao claro"
cmp -s data/wlmaker/Config.plist.in "$wlconf" || fail "big-wm-theme: Config.plist do wlmaker não voltou ao original"
grep -qx 'theme=QTStepOpenStep' "$kvconf" || fail "big-wm-theme: Kvantum não voltou ao QTStepOpenStep"
[ "$(cat "$th/color-scheme")" = default ] && [ "$(cat "$th/gtk-theme")" = BigWindowMaker ] &&
	[ "$(readlink "$th_link")" = "$th/themes/OneStepBack" ] ||
	fail "big-wm-theme: color-scheme, GTK_THEME ou o link do tema GTK não voltaram"
grep -qF "dunstctl reload $destdir/usr/share/big-wm/dunstrc" "$th/calls" || fail "big-wm-theme: dunst não voltou ao claro"
[ "$(cat "$th/icon-theme")" = bigicons-papient ] &&
	grep -qx 'gtk-icon-theme-name=bigicons-papient' "$th_home/.config/gtk-3.0/settings.ini" ||
	fail "big-wm-theme: ícones não voltaram ao bigicons-papient"
[ "$(env_gtk_theme)" = BigWindowMaker ] || fail "big-wm-env.sh: não voltou ao BigWindowMaker"
# Um diretório do usuário com o nome do tema fica: GTK_THEME com o par.
mv "$th_link" "$th/link-guardado" && mkdir "$th_link"
[ "$(env_gtk_theme)" = OneStepBack ] && [ -d "$th_link" ] && [ ! -L "$th_link" ] ||
	fail "big-wm-env.sh: trocou o diretório BigWindowMaker do usuário"
# INPUTRC da sessão; o do usuário fica.
# shellcheck disable=SC2016 # código para o bash filho
[ "$(env -i "${theme_env[@]}" bash -c '. session/lib/big-wm-env.sh; echo "$INPUTRC"')" = "$destdir/usr/share/big-wm/inputrc" ] &&
	[ "$(env -i "${theme_env[@]}" INPUTRC=/meu bash -c '. session/lib/big-wm-env.sh; echo "$INPUTRC"')" = /meu ] ||
	fail "big-wm-env.sh: INPUTRC"
rmdir "$th_link" && mv "$th/link-guardado" "$th_link"
# Kvantum gravado pelo assistente do BigLinux ou pela sincronização com o
# tema do GNOME (BigAdwaitaRoundGtk*) ou sem tema: não é escolha do usuário.
printf '[General]\n    theme=BigAdwaitaRoundGtkDark\n' >"$kvconf"
run_theme dark
grep -qx 'theme=QTStepOpenStepDark' "$kvconf" || fail "big-wm-theme: BigAdwaitaRoundGtk não deu lugar ao QTStep"
printf '[General]\n[Applications]\nx=1\n' >"$kvconf"
run_theme light
[ "$(sed -n 2p "$kvconf")" = theme=QTStepOpenStep ] || fail "big-wm-theme: kvantum.kvconfig sem tema não recebeu o QTStep"
# Escolhas do usuário fora do par claro/escuro ficam como estão.
python3 -I session/lib/big-wm-wmstyle apply "$th_home/GNUstep/Defaults/WindowMaker" \
	themes/WindowMaker/Styles/BigLinux.style
cp -p "$th_home/GNUstep/Defaults/WindowMaker" "$th/wm-user"
printf '[General]\ntheme=KvFlat\n' >"$kvconf"
sed -i 's#ThemeFile = "[^"]*";#ThemeFile = "/home/usuario/MeuTema.plist";#' "$wlconf"
echo Adwaita >"$th/gtk-theme"
echo Arc >"$th/gs-gtk-theme"
echo prefer-light >"$th/color-scheme"
echo Papirus >"$th/icon-theme"
sed -i 's/^gtk-icon-theme-name=.*/gtk-icon-theme-name=Papirus/' "$th_home/.config/gtk-3.0/settings.ini"
run_theme dark
[ "$(cat "$th/icon-theme")" = Papirus ] && grep -qx 'gtk-icon-theme-name=Papirus' "$th_home/.config/gtk-3.0/settings.ini" ||
	fail "big-wm-theme trocou o tema de ícones do usuário"
# Adwaita gravado no dconf é escolha do usuário; o padrão do esquema, não.
rm -f "$th/icon-theme"
echo "'Adwaita'" >"$th/dconf-icon-theme"
run_theme light
[ ! -e "$th/icon-theme" ] || fail "big-wm-theme trocou o Adwaita escolhido pelo usuário"
rm -f "$th/dconf-icon-theme"
run_theme dark
cmp -s "$th/wm-user" "$th_home/GNUstep/Defaults/WindowMaker" || fail "big-wm-theme trocou um estilo do Window Maker do usuário"
grep -qx 'theme=KvFlat' "$kvconf" || fail "big-wm-theme trocou o tema do Kvantum do usuário"
grep -q 'ThemeFile = "/home/usuario/MeuTema.plist";' "$wlconf" || fail "big-wm-theme trocou o tema do wlmaker do usuário"
[ "$(cat "$th/gtk-theme")" = Adwaita ] || fail "big-wm-theme trocou o GTK_THEME do usuário"
[ "$(cat "$th/gs-gtk-theme")" = Arc ] || fail "big-wm-theme trocou o gtk-theme do gsettings escolhido pelo usuário"
[ "$(cat "$th/color-scheme")" = prefer-dark ] || fail "big-wm-theme dark (explícito) não gravou o color-scheme"
run_theme sépia
[ $? = 2 ] || fail "big-wm-theme: modo inválido deve sair com 2"
[ "$(cat "$th_home/.config/big-wm/theme")" = dark ] || fail "big-wm-theme: modo inválido mudou a escolha"
# Assistente da live: modo escuro escolhido antes do primeiro login. O
# big-wm-firstrun instala os padrões e o "apply" os passa ao escuro.
rm -rf "$th_home" && mkdir -p "$th_home"
echo default >"$th/color-scheme"
run_theme dark
[ ! -e "$th_home/GNUstep" ] || fail "big-wm-theme criou ~/GNUstep antes do primeiro login"
for session in x11 wayland; do
	env "${theme_env[@]}" LANG=pt_BR.UTF-8 BIGWM_LIBDIR="$destdir/usr/lib/big-wm" \
		bash -c "sed -e 's|^datadir=.*|datadir=$destdir/usr/share/big-wm|' \\
			-e 's|^kvantumdir=.*|kvantumdir=$th/kvantum|' -e 's|^ashyterm=.*|ashyterm=$th/sem-ashyterm|' \\
			-e 's|^wmicons=.*|wmicons=$destdir/usr/share/WindowMaker/Icons|' \\
			-e 's|^\\(\\x9\\)*setup_firefox &|true|' \\
			session/bin/big-wm-firstrun >'$th/firstrun' && bash '$th/firstrun' $session" ||
		fail "big-wm-firstrun $session com o modo escuro"
done
[ "$(wm_state)" = dark ] || fail "big-wm-firstrun: conta nova no modo escuro sem o estilo escuro do Window Maker"
grep -qF 'ThemeFile = "/usr/share/big-wm/wlmaker/Theme-Dark.plist";' "$wlconf" ||
	fail "big-wm-firstrun: wlmaker sem o tema escuro"
grep -qx 'theme=QTStepOpenStepDark' "$kvconf" || fail "big-wm-firstrun: Kvantum sem o QTStepOpenStepDark"
[ "$(cat "$th/color-scheme")" = prefer-dark ] || fail "big-wm-firstrun: color-scheme sem o modo escuro"
# Arquivos do modo escuro instalados e consistentes com os do claro.
for f in usr/share/big-wm/wlmaker/Theme-Dark.plist usr/share/big-wm/rofi/big-wm-dark.rasi \
	usr/share/big-wm/dunstrc-dark usr/share/WindowMaker/Styles/BigWindowMaker.style \
	usr/share/WindowMaker/Styles/BigWindowMaker-Dark.style usr/lib/big-wm/big-wm-theme.sh \
	usr/lib/big-wm/big-wm-wmstyle usr/bin/big-wm-theme; do
	[ -e "$destdir/$f" ] || fail "modo escuro: /$f não instalado"
done
cmp -s "$destdir/usr/share/big-wm/dunstrc" "$destdir/usr/share/big-wm/dunstrc-dark" && fail "dunstrc-dark igual ao claro"
python3 -I - themes/WindowMaker/Styles/BigWindowMaker.style themes/WindowMaker/Styles/BigWindowMaker-Dark.style <<'EOF' ||
import re, sys
keys = [set(re.findall(r'^  (\w+) =', open(f).read(), re.M)) for f in sys.argv[1:]]
sys.exit(keys[0] != keys[1] or "WorkspaceBack" in keys[0])
EOF
	fail "estilos claro e escuro do Window Maker com chaves diferentes (ou com WorkspaceBack)"
diff <(grep -o '^ *[A-Za-z]* =' data/wlmaker/Theme.plist) <(grep -o '^ *[A-Za-z]* =' data/wlmaker/Theme-Dark.plist) >/dev/null ||
	fail "Theme-Dark.plist com estrutura diferente do Theme.plist"
for m in data/GNUstep/Defaults/WMRootMenu data/GNUstep/Defaults/WMRootMenu.pt_BR data/wlmaker/RootMenu.plist data/wlmaker/RootMenu.plist.pt_BR; do
	grep -q '"big-wm-theme light")' "$m" && grep -q '"big-wm-theme dark")' "$m" || fail "$m: falta Tema claro/escuro"
done
unset -f gsettings systemctl dbus-update-activation-environment dunstctl pgrep logger big-wm-theme
kill "$BIGWM_TEST_DUNST_PID" 2>/dev/null
rm -rf "$th"
pass big-wm-theme

# 6a. Dockapps acoplados: AutoLaunch ligado uma vez; a escolha posterior do
#     usuário (desligar) fica.
dock=$(mktemp -d)
cat >"$dock/WMState" <<'PLIST'
{
  Dock = {
    Applications = (
      {
        Name = Logo.WMDock;
        AutoLaunch = No;
      },
      {
        Name = wmusic.DockApp;
        Command = "/usr/bin/wmusic";
        AutoLaunch = No;
      },
      {
        AutoLaunch = No;
        Name = "wmclock.DockApp";
      },
      {
        Name = wmglobe.wmglobe;
        Command = "wmglobe";
        DropCommand = "wmglobe %d";
        AutoLaunch = No;
      },
      {
        Name = thunar.Thunar;
        Command = "thunar";
        AutoLaunch = No;
      }
    );
  };
}
PLIST
autolaunch() {
	BIG_WM_APPMENU=session/bin/big-wm-appmenu python3 -I session/lib/big-wm-dockapps-autolaunch \
		"$dock/WMState" "$dock/seen" 2>/dev/null
}
autolaunch
# wmglobe tem classe própria (não .DockApp) e vem do catálogo do menu; o
# Thunar acoplado é um aplicativo comum e continua sem AutoLaunch.
if [ "$(grep -c 'AutoLaunch = Yes;' "$dock/WMState")" = 3 ] && grep -q 'Logo.WMDock;' "$dock/WMState" &&
	grep -A2 'thunar.Thunar' "$dock/WMState" | grep -q 'AutoLaunch = No;' &&
	python3 -I tests/plistcheck.py --wings "$dock/WMState"; then
	sed -i '/wmusic/,/AutoLaunch/s/AutoLaunch = Yes;/AutoLaunch = No;/' "$dock/WMState"
	autolaunch
	if grep -A2 wmusic "$dock/WMState" | grep -q 'AutoLaunch = No;'; then
		pass "dockapps acoplados iniciam com a sessão"
	else
		fail "big-wm-dockapps-autolaunch religou um dockapp desligado pelo usuário"
	fi
else
	fail "big-wm-dockapps-autolaunch: $(tr -d '\n' <"$dock/WMState")"
fi
rm -rf "$dock"

# 6a1a. big-wm-dock-commands: comandos quebrados de ícones acoplados (a linha
# de comando de um script que mudou de nome, um script relativo) viram o
# gtk-launch do .desktop correspondente, uma vez; os que rodam, os dockapps
# e os sem .desktop ficam; o PasteCommand escolhido pelo usuário fica.
dock=$(mktemp -d)
mkdir -p "$dock/data/applications" "$dock/bin"
printf '[Desktop Entry]\nType=Application\nName=TTS\nExec=python3 /usr/share/tts/main.py\nStartupWMClass=biglinux-tts\n' \
	>"$dock/data/applications/br.com.biglinux.tts.desktop"
printf '[Desktop Entry]\nType=Application\nName=Telegram\nExec=Telegram\nStartupWMClass=TelegramDesktop\n' \
	>"$dock/data/applications/org.telegram.desktop.desktop"
# Atalho do Steam: o nome do .desktop tem espaços. O Window Maker passa o
# comando pelo ExpandOptions ("\" escapa, "%" abre uma opção) e pelo
# wtokensplit (dock.c), não pelo sh -c.
printf '[Desktop Entry]\nType=Application\nName=SoR4\nExec=steam steam://rungameid/985890\nStartupWMClass=steam_app_985890\n' \
	>"$dock/data/applications/Streets of Rage 4.desktop"
printf '[Desktop Entry]\nType=Application\nName=Cem\nExec=cem\nStartupWMClass=cem100\n' \
	>"$dock/data/applications/Cem 100%s.desktop"
# Um dockapp com .desktop: fica de fora mesmo assim.
printf '[Desktop Entry]\nType=Application\nName=Foo\nExec=wmfoo\nStartupWMClass=wmfoo\n' \
	>"$dock/data/applications/wmfoo.desktop"
printf '#!/bin/sh\n' >"$dock/bin/gtk-launch"
chmod +x "$dock/bin/gtk-launch"
cat >"$dock/WMState" <<'PLIST'
{
  Dock = {
    Applications = (
      {
        Name = "biglinux-tts.Biglinux-tts";
        Command = "biglinux-tts main.py";
        PasteCommand = "biglinux-tts main.py %s";
        DropCommand = "meu-comando %d";
        AutoLaunch = No;
      },
      {
        Name = "Telegram.TelegramDesktop";
        Command = "Telegram-que-nao-existe";
      },
      {
        Name = steam_app_985890.steam_app_985890;
        Command = "steam-que-nao-existe";
      },
      {
        Name = cem100.Cem;
        Command = "cem-que-nao-existe";
      },
      {
        Name = "sem\\.desktop.Sem";
        Command = "programa-que-nao-existe";
      },
      {
        Name = "thunar.Thunar";
        Command = "sh";
      },
      {
        Name = "wmfoo.DockApp";
        Command = "wmfoo-que-nao-existe";
      }
    );
  };
}
PLIST
dockcmd() {
	PATH="$dock/bin:/usr/bin:/bin" XDG_DATA_HOME="$dock/data" XDG_DATA_DIRS=/nonexistent \
		python3 -I session/lib/big-wm-dock-commands "$dock/WMState" "$dock/mark" 2>/dev/null
}
dockcmd
if grep -q 'Command = "gtk-launch br.com.biglinux.tts.desktop";' "$dock/WMState" &&
	grep -q 'PasteCommand = "gtk-launch br.com.biglinux.tts.desktop %s";' "$dock/WMState" &&
	grep -q 'DropCommand = "meu-comando %d";' "$dock/WMState" &&
	grep -q 'Command = "gtk-launch org.telegram.desktop.desktop";' "$dock/WMState" &&
	grep -qF 'Command = "gtk-launch \"Streets of Rage 4.desktop\"";' "$dock/WMState" &&
	grep -qF 'Command = "gtk-launch \"Cem 100\\%s.desktop\"";' "$dock/WMState" &&
	grep -q 'Command = "programa-que-nao-existe";' "$dock/WMState" &&
	grep -q 'Command = "sh";' "$dock/WMState" &&
	grep -q 'Command = "wmfoo-que-nao-existe";' "$dock/WMState" &&
	[ -f "$dock/WMState.bak-dock-commands" ] && [ -f "$dock/mark" ] &&
	python3 -I tests/plistcheck.py --wings "$dock/WMState"; then
	# Uma vez: um comando quebrado depois da marca fica, mesmo com o
	# .desktop que o consertaria.
	sed -i 's/ Command = "gtk-launch br.com.biglinux.tts.desktop";/ Command = "biglinux-tts main.py";/' "$dock/WMState"
	dockcmd
	if grep -q ' Command = "biglinux-tts main.py";' "$dock/WMState"; then
		pass "comandos quebrados do Dock trocados pelo .desktop, uma vez"
	else
		fail "big-wm-dock-commands rodou de novo depois da marca"
	fi
else
	fail "big-wm-dock-commands: $(tr -d '\n' <"$dock/WMState")"
fi
rm -rf "$dock"
# Aspas e "\" como no appcommand_test do Window Maker (o mesmo literal em C).
python3 -I -B - <<'PY' || fail "big-wm-dock-commands: argumento fora da regra do appcommand.c"
import sys
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
loader = SourceFileLoader("dock_commands", "session/lib/big-wm-dock-commands")
dock_commands = module_from_spec(spec_from_loader("dock_commands", loader))
loader.exec_module(dock_commands)
got = dock_commands.dock_arg("echo \"50%\" \\")
sys.exit(0 if got == "\"echo \\\\\"50\\%\\\\\" \\\\\\\\\"" else f"dock_arg: {got}")
PY

# 6a1a. big-wm-dock-reset: o ResetDock só vai a um Window Maker em execução,
#       pela janela de verificação dele (_NET_SUPPORTING_WM_CHECK com o nome,
#       como no wmspec.c). Saído o Window Maker, a raiz guarda a propriedade e
#       os átomos dele (servidor sem reinício): o comando avisa e sai com 1.
dr_xvfb=${BIG_WM_TEST_XVFB:-$(command -v Xvfb || true)}
if [ -n "$dr_xvfb" ]; then
	dr=$(mktemp -d)
	tests/integration/xvfb -displayfd 3 -noreset -screen 0 640x480x24 -nolisten tcp 3>"$dr/dpy" >/dev/null 2>&1 &
	dr_x=$!
	for _ in $(seq 50); do [ -s "$dr/dpy" ] && break; sleep 0.1; done
	dr_d=":$(cat "$dr/dpy")"
	DISPLAY=$dr_d python3 -I - "$dr/pronto" <<'PY' &
import ctypes, ctypes.util, sys, time
x = ctypes.cdll.LoadLibrary(ctypes.util.find_library("X11"))
x.XOpenDisplay.restype = ctypes.c_void_p
x.XOpenDisplay.argtypes = [ctypes.c_char_p]
x.XDefaultRootWindow.restype = ctypes.c_ulong
x.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
x.XCreateSimpleWindow.restype = ctypes.c_ulong
x.XCreateSimpleWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong] + [ctypes.c_int] * 4 + [ctypes.c_uint, ctypes.c_ulong, ctypes.c_ulong]
x.XInternAtom.restype = ctypes.c_ulong
x.XInternAtom.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int]
x.XChangeProperty.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_int,
                              ctypes.c_int, ctypes.c_void_p, ctypes.c_int]
x.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
dpy = x.XOpenDisplay(None)
root = x.XDefaultRootWindow(dpy)
win = ctypes.c_ulong(x.XCreateSimpleWindow(dpy, root, 0, 0, 1, 1, 0, 0, 0))
check = x.XInternAtom(dpy, b"_NET_SUPPORTING_WM_CHECK", 0)
for target in (root, win.value):
    x.XChangeProperty(dpy, target, check, 33, 32, 0, ctypes.byref(win), 1)   # XA_WINDOW, PropModeReplace
name = b"WindowMaker 0.96.0"
x.XChangeProperty(dpy, win.value, x.XInternAtom(dpy, b"_NET_WM_NAME", 0),
                  x.XInternAtom(dpy, b"UTF8_STRING", 0), 8, 0, name, len(name))
x.XInternAtom(dpy, b"_WINDOWMAKER_WM_PROTOCOLS", 0)
x.XSync(dpy, 0)
open(sys.argv[1], "w").close()
time.sleep(60)
PY
	dr_wm=$!
	for _ in $(seq 50); do [ -e "$dr/pronto" ] && break; sleep 0.1; done
	DISPLAY=$dr_d python3 -I session/bin/big-wm-dock-reset 2>"$dr/err-up"
	dr_up=$?
	kill "$dr_wm"
	wait "$dr_wm" 2>/dev/null
	DISPLAY=$dr_d python3 -I session/bin/big-wm-dock-reset 2>"$dr/err-gone"
	dr_gone=$?
	kill "$dr_x"
	wait "$dr_x" 2>/dev/null
	if [ "$dr_up" = 0 ] && [ "$dr_gone" = 1 ] && grep -q 'não está em execução' "$dr/err-gone"; then
		pass "big-wm-dock-reset: só com o Window Maker em execução; saído ele, avisa"
	else
		fail "big-wm-dock-reset: com o Window Maker $dr_up ($(cat "$dr/err-up")), sem ele $dr_gone ($(cat "$dr/err-gone"))"
	fi
	rm -rf "$dr"
else
	echo "aviso: big-wm-dock-reset não testado (sem Xvfb)" >&2
fi

# 6a1a. big-wm-exit (Wayland): "Salvar a sessão" guarda os aplicativos das
#       janelas abertas (app_id ou WM_CLASS -> .desktop; os da própria
#       sessão ficam de fora) e o login os abre de novo; desmarcado, esquece.
#       Lista de janelas falsa (big-wm-kill --list), sem executar nada.
bx=$(mktemp -d)
mkdir -p "$bx/bin" "$bx/share/applications" "$bx/state" "$bx/gnustep/Defaults"
cat >"$bx/bin/big-wm-kill" <<'KILL'
#!/bin/sh
printf '1\t*\torg.gnome.Calculator\tCalculadora\t100\n'
printf '2\t \tfirefox\tNavegador\t101\n'
printf '3\t \tFirefox\tOutra janela\t101\n'
printf '4\t \tAshyterm\tTerminal\t102\n'
printf '5\t \twmclock\twmclock\t103\n'
printf '6\t \tdesconhecido\tSem .desktop\t104\n'
KILL
chmod +x "$bx/bin/big-wm-kill"
for d in org.gnome.Calculator firefox wmclock; do
	printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\n' "$d" "$d" >"$bx/share/applications/$d.desktop"
done
printf '[Desktop Entry]\nType=Application\nName=AshyTerm\nExec=ashyterm\nStartupWMClass=ashyterm\n' \
	>"$bx/share/applications/com.fsmarques.ashyterm.desktop"
bexit() {
	env PATH="$bx/bin:$PATH" XDG_DATA_HOME="$bx/none" XDG_DATA_DIRS="$bx/share" XDG_STATE_HOME="$bx/state" \
		WMAKER_USER_ROOT="$bx/gnustep" BIG_WM_EXIT_DRYRUN=1 python3 -I session/bin/big-wm-exit "$@"
}
saved=$(bexit --save | tr '\n' ,)
want="org.gnome.Calculator.desktop,firefox.desktop,com.fsmarques.ashyterm.desktop,"
if [ "$saved" = "$want" ]; then
	pass "big-wm-exit: salva os aplicativos abertos (sem repetir, sem os da sessão, StartupWMClass)"
else
	fail "big-wm-exit --save: '$saved', esperado '$want'"
fi
restored=$(bexit --restore | tr '\n' ,)
if [ "$restored" = "gtk-launch org.gnome.Calculator,gtk-launch firefox,gtk-launch com.fsmarques.ashyterm," ]; then
	pass "big-wm-exit: o login abre de novo os aplicativos salvos"
else
	fail "big-wm-exit --restore: '$restored'"
fi
bexit --clear
if [ -z "$(bexit --restore)" ] && [ ! -e "$bx/state/big-wm/wayland-session" ]; then
	pass "big-wm-exit: sem \"Salvar a sessão\", a sessão salva é esquecida"
else
	fail "big-wm-exit --clear não esqueceu a sessão salva"
fi
# A caixa começa como o SaveSessionOnExit do Window Maker (X11).
# shellcheck disable=SC2016 # o código Python entre aspas simples
default_of() { env WMAKER_USER_ROOT="$bx/gnustep" python3 -I -c '
import importlib.machinery, importlib.util, sys
sys.dont_write_bytecode = True
loader = importlib.machinery.SourceFileLoader("bwe", "session/bin/big-wm-exit")
mod = importlib.util.module_from_spec(importlib.util.spec_from_loader("bwe", loader))
loader.exec_module(mod)
print(mod.save_session_default())'; }
printf '{\n  SaveSessionOnExit = YES;\n}\n' >"$bx/gnustep/Defaults/WindowMaker"
d1=$(default_of)
printf '{\n  SaveSessionOnExit = NO;\n}\n' >"$bx/gnustep/Defaults/WindowMaker"
d2=$(default_of)
if [ "$d1,$d2" = "True,False" ]; then
	pass "big-wm-exit: \"Salvar a sessão\" começa como o SaveSessionOnExit do Window Maker"
else
	fail "big-wm-exit: SaveSessionOnExit YES/NO deu $d1/$d2"
fi
# big-wm-kill --list (usado pelo big-wm-exit) fora da sessão Wayland não
# abre a caveira do X11, que esperaria um clique para sempre.
printf '#!/bin/sh\ntouch "%s/abriu-caveira"\n' "$bx" >"$bx/bin/big-wm-xkill"
chmod +x "$bx/bin/big-wm-xkill"
env -u WAYLAND_DISPLAY -u XDG_SESSION_TYPE DISPLAY=:99 XDG_RUNTIME_DIR="$bx/state" PATH="$bx/bin:$PATH" \
	timeout 10 python3 -I session/bin/big-wm-kill --list >/dev/null 2>&1
if [ ! -e "$bx/abriu-caveira" ]; then
	pass "big-wm-kill --list fora da sessão Wayland não abre a caveira do X11"
else
	fail "big-wm-kill --list abriu a caveira do X11 (big-wm-xkill)"
fi
# Arquivo da sessão estragado (não UTF-8): o login segue sem abrir nada.
mkdir -p "$bx/state/big-wm" && printf '\377\376lixo\n' >"$bx/state/big-wm/wayland-session"
if bexit --restore >/dev/null 2>&1; then
	pass "big-wm-exit: sessão salva estragada não quebra o login"
else
	fail "big-wm-exit --restore falhou com o arquivo da sessão estragado"
fi
# Migração do menu do wlmaker com itens em submenus aninhados (as edições
# não se sobrepõem): Sair/Desligar e Forçar o fechamento.
cat >"$bx/menu.plist" <<'MENU'
("Raiz",
  ("Sair", Quit),
  ("Sessão",
    ("Desligar", ShellExecute, "systemctl poweroff"),
    ("Forçar o fechamento", ShellExecute, "big-wm-kill"),
    ("Mais", ("Reiniciar", ShellExecute, "systemctl reboot"))))
MENU
BIGWM_WLMAKER="$bx/caps" python3 -I session/lib/big-wm-menu-migrate exit-confirm-2026-11 "$bx/menu.plist" 2>/dev/null
printf 'ForceCloseSelect' >"$bx/caps"
BIGWM_WLMAKER="$bx/caps" python3 -I session/lib/big-wm-menu-migrate force-close-2026-11 "$bx/menu.plist" 2>/dev/null
if python3 -I tests/plistcheck.py "$bx/menu.plist" >/dev/null 2>&1 &&
	grep -q '("Sair", ShellExecute, "big-wm-exit logout")' "$bx/menu.plist" &&
	grep -q '("Desligar", ShellExecute, "big-wm-exit poweroff")' "$bx/menu.plist" &&
	grep -q '("Reiniciar", ShellExecute, "big-wm-exit reboot")' "$bx/menu.plist" &&
	grep -q '("Forçar o fechamento", ForceCloseSelect)' "$bx/menu.plist"; then
	pass "big-wm-menu-migrate: itens em submenus aninhados trocados, menu válido"
else
	fail "big-wm-menu-migrate com submenus aninhados: $(tr '\n' ' ' <"$bx/menu.plist")"
fi
# wlmaker-compat num wlmaker sem a ampliação e sem a caveira, com itens a
# tirar ou trocar num submenu e no submenu dentro dele.
cat >"$bx/menu.plist" <<'MENU'
("Raiz",
  ("Aparência",
    ("Aumentar Escala", ZoomIn),
    ("Mais",
      ("Forçar o fechamento", ForceCloseSelect),
      ("Diminuir Escala", ZoomOut)),
    ("Outro", ShellExecute, "x")),
  ("Recentes", GeneratePlistMenuOnOpen, "big-wm-appmenu --wlmaker --recent"),
  ("Sair", Quit))
MENU
: >"$bx/caps"
BIGWM_WLMAKER="$bx/caps" python3 -I session/lib/big-wm-menu-migrate wlmaker-compat "$bx/menu.plist" 2>/dev/null
if python3 -I tests/plistcheck.py "$bx/menu.plist" >/dev/null 2>&1 && ! grep -q -e Zoom -e ForceCloseSelect "$bx/menu.plist" &&
	grep -q '("Forçar o fechamento", ShellExecute, "big-wm-kill")' "$bx/menu.plist" &&
	grep -q '("Outro", ShellExecute, "x")),' "$bx/menu.plist" && grep -q '("Sair", Quit))' "$bx/menu.plist" &&
	grep -q '("Recentes", GeneratePlistMenu, "big-wm-appmenu --wlmaker --recent"),' "$bx/menu.plist"; then
	pass "big-wm-menu-migrate wlmaker-compat: edições num submenu e no submenu dentro dele"
else
	fail "big-wm-menu-migrate wlmaker-compat com submenus aninhados: $(tr '\n' ' ' <"$bx/menu.plist")"
fi
# Dois vizinhos do mesmo item novo num submenu: ele entra uma vez.
cat >"$bx/menu.plist" <<'MENU'
("Raiz",
  ("Sessão",
    ("Fechar um programa", ForceCloseSelect),
    ("Forçar o fechamento", ShellExecute, "big-wm-kill")),
  ("Sair", Quit))
MENU
python3 -I session/lib/big-wm-menu-migrate shortcut-items-2026-12 "$bx/menu.plist" wlmaker 2>/dev/null
if [ "$(grep -c 'big-wm-open taskmanager' "$bx/menu.plist")" = 1 ] && python3 -I tests/plistcheck.py "$bx/menu.plist" >/dev/null; then
	pass "big-wm-menu-migrate: um item novo entra uma vez em cada submenu"
else
	fail "big-wm-menu-migrate: item novo repetido: $(tr '\n' ' ' <"$bx/menu.plist")"
fi
# Comentários entre os itens do Configurações reorganizado vão junto com o
# item que vem depois deles.
cat >"$bx/menu.plist" <<'MENU'
("Raiz",
  ("Configurações",
    // o volume
    ("Volume", ShellExecute, "pavucontrol"),
    /* do usuário */
    ("Meu item", ShellExecute, "meu"),
    ("Window Maker", ShellExecute, "WPrefs")))
MENU
BIGWM_WLMAKER="$bx/caps" BIGWM_PROGRAM_PATH="$bx/nada" \
	python3 -I session/lib/big-wm-menu-migrate settings-2026-11 "$bx/menu.plist" wlmaker 2>/dev/null
# Dois itens do mesmo tipo: o do usuário entre eles sai uma vez só.
printf '("Raiz",\n  ("Configurações",\n    ("Monitores", ShellExecute, "big-wm-display-resolution"),\n    ("Arandr", ShellExecute, "arandr"),\n    ("Meu item", ShellExecute, "meu"),\n    ("Volume", ShellExecute, "pavucontrol")))\n' >"$bx/dois.plist"
BIGWM_WLMAKER="$bx/caps" BIGWM_PROGRAM_PATH="$bx/nada" \
	python3 -I session/lib/big-wm-menu-migrate settings-2026-11 "$bx/dois.plist" wlmaker 2>/dev/null
[ "$(grep -c '"Meu item"' "$bx/dois.plist")" = 1 ] && [ "$(grep -c 'big-wm-display-resolution\|arandr' "$bx/dois.plist")" = 2 ] ||
	fail "big-wm-menu-migrate: item do usuário repetido ou perdido: $(tr '\n' ' ' <"$bx/dois.plist")"
if python3 -I tests/plistcheck.py "$bx/menu.plist" >/dev/null 2>&1 &&
	grep -A1 '^    // o volume$' "$bx/menu.plist" | grep -q '("Controle de Volume", ShellExecute, "pavucontrol"),' &&
	grep -A1 '^    /\* do usuário \*/$' "$bx/menu.plist" | grep -q '("Meu item", ShellExecute, "meu"),' &&
	grep -A1 '("WindowMaker (WPrefs)", ShellExecute, "WPrefs"),' "$bx/menu.plist" |
	grep -q '("Lupa", ShellExecute, "wmagnify")))'; then
	pass "big-wm-menu-migrate: comentários do usuário ficam no Configurações reorganizado"
else
	fail "big-wm-menu-migrate: comentários do Configurações reorganizado: $(tr '\n' ' ' <"$bx/menu.plist")"
fi
# Os comentários de um item que sai ficam, e um /* */ de várias linhas
# guarda o recuo de dentro.
cat >"$bx/menu.plist" <<'MENU'
("Raiz",
  ("Configurações",
    /* do usuário
       em duas linhas */
    ("Meu item", ShellExecute, "meu"),
    // a lupa antiga
    ("Ampliar a tela", OutputMagnify),
    ("Window Maker", ShellExecute, "WPrefs")))
MENU
BIGWM_WLMAKER="$bx/caps" BIGWM_PROGRAM_PATH="$bx/nada" \
	python3 -I session/lib/big-wm-menu-migrate settings-2026-11 "$bx/menu.plist" wlmaker 2>/dev/null
if out=$(diff - "$bx/menu.plist" <<'MENU'
("Raiz",
  ("Configurações",
    /* do usuário
       em duas linhas */
    ("Meu item", ShellExecute, "meu"),
    // a lupa antiga
    ("WindowMaker (WPrefs)", ShellExecute, "WPrefs"),
    ("Lupa", ShellExecute, "wmagnify")))
MENU
); then
	pass "big-wm-menu-migrate: comentários de um item tirado do Configurações ficam"
else
	fail "big-wm-menu-migrate: comentários de um item tirado do Configurações: $out"
fi
cat >"$bx/menu.plist" <<'MENU'
("Raiz",
  ("Aparência",
    ("Outro", ShellExecute, "x"),
    // ampliar
    ("Aumentar Escala", ZoomIn),
    ("Diminuir Escala", ZoomOut),
    ("Fim", ShellExecute, "y"),
    // por último
    ("Restaurar", ZoomReset)),
  ("Sair", Quit))
MENU
BIGWM_WLMAKER="$bx/caps" python3 -I session/lib/big-wm-menu-migrate wlmaker-compat "$bx/menu.plist" 2>/dev/null
if out=$(diff - "$bx/menu.plist" <<'MENU'
("Raiz",
  ("Aparência",
    ("Outro", ShellExecute, "x"),
    // ampliar
    ("Fim", ShellExecute, "y")
    // por último
),
  ("Sair", Quit))
MENU
); then
	pass "big-wm-menu-migrate wlmaker-compat: comentários dos itens tirados ficam"
else
	fail "big-wm-menu-migrate wlmaker-compat: comentários dos itens tirados: $out"
fi
# Recentes nos menus padrão de antes dele: o resultado é o menu padrão de
# agora (no wlmaker, com a Área de transferência), e a segunda vez não muda
# nada.
recent_ok=1
for m in "GNUstep/Defaults/WMRootMenu x11" "GNUstep/Defaults/WMRootMenu.pt_BR x11" \
	"wlmaker/RootMenu.plist wlmaker" "wlmaker/RootMenu.plist.pt_BR wlmaker"; do
	read -r recent_menu flavor <<<"$m"
	drop='OPEN_PLMENU, "|| big-wm-appmenu --recent"'
	[ "$flavor" = wlmaker ] && drop='big-wm-appmenu --wlmaker --recent\|"big-wm-open clipboard"'
	grep -v -e "$drop" -e '^//' "data/$recent_menu" >"$bx/menu.plist"
	python3 -I session/lib/big-wm-menu-migrate recent-2026-12 "$bx/menu.plist" "$flavor" 2>/dev/null &&
		cp "$bx/menu.plist" "$bx/once.plist" &&
		python3 -I session/lib/big-wm-menu-migrate recent-2026-12 "$bx/menu.plist" "$flavor" 2>/dev/null &&
		cmp -s "$bx/menu.plist" "$bx/once.plist" &&
		diff -q <(grep -v '^//' "data/$recent_menu") "$bx/menu.plist" >/dev/null || {
		recent_ok=0
		echo "recent-2026-12 $recent_menu: $(diff <(grep -v '^//' "data/$recent_menu") "$bx/menu.plist" | tr '\n' ' ')"
	}
done
[ "$recent_ok" = 1 ] && pass "big-wm-menu-migrate recent-2026-12: menus de antes ficam iguais aos padrões, uma vez" ||
	fail "big-wm-menu-migrate recent-2026-12"
rm -rf "$bx"

# 6a1b. big-wm-dockapps (Wayland): o padrão, mais os dockapps do catálogo que
#       o usuário deixou acoplados (Order/Dock do Dockapps.plist), menos os
#       tirados (Removed). Sem o XWayland (sem DISPLAY), os nativos; com ele,
#       os do Dock do X11 (os de GTK com o backend X11), e um nativo acoplado
#       antes não roda ao lado do dockapp do X11 de mesma função. Dockapps
#       falsos como funções exportadas: /tmp pode ser noexec.
wld=$(mktemp -d)
mkdir -p "$wld/cfg/wlmaker"
cat >"$wld/cfg/wlmaker/Dockapps.plist" <<'PLIST'
{
  Order = (wlmclock, wlmbattery, "big-wm-tray", wlmcpugraph, wmglobe);
  Dock = ("wmake-zones-wl", outro-programa);
  Removed = (wlmnetgraph, wmnet);
}
PLIST
run_dockapps() { # DISPLAY ou vazio, argumentos do big-wm-dockapps
	local display=$1
	shift
	rm -f "$wld/log"
	# shellcheck disable=SC2016 # o script entre aspas simples roda no bash -c
	env -u WAYLAND_DISPLAY DISPLAY="$display" XDG_CONFIG_HOME="$wld/cfg" LOG="$wld/log" BIG_WM_APPMENU=session/bin/big-wm-appmenu BIGWM_LIBDIR="$PWD/session/lib" \
		BIG_WM_POWER_SUPPLY="$wld/power" bash -c '
		[ -n "$DISPLAY" ] || unset DISPLAY
		for f in wlmcalclock wlmclock wlmmixer wlmcpugraph wlmmemgraph wlmnetgraph wlmbattery wlmeyes big-wm-tray wmake-zones-wl outro-programa \
			big-wm-tabbed-dock-dockapp big-wm-clock-calendar big-wm-clock wmclock big-wm-mixer wmix wmpulsemixer wmusic wmcpuload wmmemload wmnet wmcliphist wmshutdown wmglobe wmcube; do
			eval "$f() { echo \"$f\${GDK_BACKEND:+:\$GDK_BACKEND}\${1:+ \$*}\" >>\"\$LOG\"; }"
			export -f "$f"
		done
		exec bash session/bin/big-wm-dockapps "$@"' dockapps "$@"
	sort "$wld/log" 2>/dev/null | tr '\n' ','
}
mkdir -p "$wld/power/BAT0"
started=$(run_dockapps "")
want="wlmbattery,wlmcalclock,wlmclock,wlmcpugraph,wlmeyes --dockapp,wlmmemgraph,wlmmixer,wmake-zones-wl,"
if [ "$started" = "$want" ]; then
	pass "big-wm-dockapps sem XWayland: os nativos; acoplados iniciam, tirados não"
else
	fail "big-wm-dockapps sem XWayland: iniciou '$started', esperado '$want'"
fi
started=$(run_dockapps ":99")
want="big-wm-clock-calendar,big-wm-tabbed-dock-dockapp,wlmbattery,wlmeyes --dockapp,wmake-zones-wl,wmcliphist:x11,wmcpuload,wmglobe,wmmemload,wmpulsemixer -w,wmshutdown:x11,wmusic -c big-wm-open music,"
if [ "$started" = "$want" ]; then
	pass "big-wm-dockapps com XWayland: os do Dock do X11 (wmnet tirado), volume pelo wmpulsemixer (sem wmix nem wlmmixer), música pelo wmusic"
else
	fail "big-wm-dockapps com XWayland: iniciou '$started', esperado '$want'"
fi
# Sem bateria (um desktop), o wlmbattery acoplado não inicia ("? pwr ?").
rmdir "$wld/power/BAT0"
started=$(run_dockapps ":99")
if [ "$started" = "${want/wlmbattery,/}" ]; then
	pass "big-wm-dockapps sem bateria: o medidor de bateria acoplado não inicia"
else
	fail "big-wm-dockapps sem bateria: iniciou '$started', esperado '${want/wlmbattery,/}'"
fi
# O Relógio e Calendário tirado e o wmclock posto (a volta, ou a escolha
# pelo menu): o tirado não impede o posto de mesma função.
cp "$wld/cfg/wlmaker/Dockapps.plist" "$wld/Dockapps.plist"
printf '{\n  Dock = (wmclock);\n  Removed = ("big-wm-clock-calendar");\n}\n' >"$wld/cfg/wlmaker/Dockapps.plist"
started=$(run_dockapps ":99")
case $started in
big-wm-clock,*big-wm-clock-calendar*) fail "big-wm-dockapps: iniciou o Relógio e Calendário tirado: '$started'" ;;
big-wm-clock,*) pass "big-wm-dockapps: um dockapp tirado não impede o de mesma função posto pelo usuário" ;;
*) fail "big-wm-dockapps: com o Relógio e Calendário tirado e o wmclock posto, iniciou '$started'" ;;
esac
mv "$wld/Dockapps.plist" "$wld/cfg/wlmaker/Dockapps.plist"
# A lista do usuário: linhas de comentário saem; um "#" entre aspas fica.
mkdir -p "$wld/cfg/big-wm"
printf '# volume e música\nwmusic -c "big-wm-open music #2" # música\n  # recuado\nwlmclock\n' >"$wld/cfg/big-wm/dockapps"
started=$(run_dockapps ":99")
case $started in
*"wlmclock,"*"wmusic -c big-wm-open music #2,"*) pass "big-wm-dockapps: lista do usuário com # entre aspas e comentários" ;;
*) fail "big-wm-dockapps: lista do usuário com #: iniciou '$started'" ;;
esac
rm "$wld/cfg/big-wm/dockapps"
# A Central de DockApps (~/.config/big-wm/dockapps.ini): comando mudado,
# "Iniciar com a sessão" desligado, um nativo escolhido ao lado do dockapp do
# X11 de mesma função, dockapps próprios (só depois de liberados) e nada disso
# interpretado pelo shell.
cat >"$wld/cfg/big-wm/dockapps.ini" <<'INI'
[wmusic]
Command=wmusic;-c;$(touch intruso)\; echo;
[wmcpuload]
Autostart=true
[wlmcpugraph]
Autostart=true
[wmshutdown]
Autostart=false
[local-wmCalClock]
Name=Meu
Command=wmcube;á b;
Sessions=x11;xwayland;
Class=meu.app.Dock
Instance=meu.app
Trusted=true
[local-novo]
Name=Novo
Command=outro-programa;
Sessions=wayland;
INI
printf '{\n  Order = ("meu.app", "local-novo", outro-programa);\n  Removed = (wmcliphist);\n}\n' >"$wld/center.plist"
cp "$wld/cfg/wlmaker/Dockapps.plist" "$wld/Dockapps.plist"
cp "$wld/center.plist" "$wld/cfg/wlmaker/Dockapps.plist"
started=$(run_dockapps ":99")
# shellcheck disable=SC2016
want='big-wm-clock-calendar,big-wm-tabbed-dock-dockapp,wlmcpugraph,wlmeyes --dockapp,wmake-zones-wl,wmcpuload,wmcube á b,wmmemload,wmnet -w,wmpulsemixer -w,wmusic -c $(touch intruso); echo,'
if [ "$started" = "$want" ] && [ ! -e intruso ]; then
	pass "big-wm-dockapps: o que o usuário mudou na Central de DockApps"
else
	fail "big-wm-dockapps: com o dockapps.ini, iniciou '$started', esperado '$want'"
	rm -f intruso
fi
# --start: só o pedido, mesmo tirado antes.
started=$(run_dockapps ":99" --start wmcliphist)$(run_dockapps ":99" --start local-wmCalClock)$(run_dockapps ":99" --start local-novo)$(run_dockapps "" --start wmcube)
if [ "$started" = "wmcliphist:x11,wmcube á b," ]; then
	pass "big-wm-dockapps --start: só o dockapp pedido, se pode rodar nesta sessão"
else
	fail "big-wm-dockapps --start: iniciou '$started'"
fi
rm "$wld/cfg/big-wm/dockapps.ini"
# As cópias que o wlmaker chama de "wmcube:2" e "wmcube:3" voltam no login,
# menos a tirada; a primeira pode ter sido tirada, e as outras não. A que
# nunca foi movida só tem a célula.
printf '{\n  Order = (wmglobe, "wmglobe:2");\n  Dock = ("wmcube:2", "wmcube:3");\n  Removed = (wmcube, "wmcube:3");\n  Cells = { Order = { "wmglobe:2" = "0,2"; "wmglobe:4" = "0,4"; "wmcube:3" = "0,5"; wlmnetgraph = "0,6"; }; };\n}\n' >"$wld/cfg/wlmaker/Dockapps.plist"
started=$(run_dockapps ":99")
if [ "$(grep -c '^wmglobe$' "$wld/log")" = 3 ] && ! grep -q '^wlmnetgraph$' "$wld/log" && [ "$(grep -c '^wmcube$' "$wld/log")" = 1 ]; then
	pass "big-wm-dockapps: cada cópia de um dockapp volta com a sessão, menos as tiradas"
else
	fail "big-wm-dockapps: com cópias, iniciou '$started'"
fi
printf '{\n  Order = (wlmbattery, "wlmbattery:2");\n}\n' >"$wld/cfg/wlmaker/Dockapps.plist"
case $(run_dockapps ":99") in
*wlmbattery*) fail "big-wm-dockapps sem bateria: iniciou a cópia do medidor de bateria" ;;
*) pass "big-wm-dockapps sem bateria: a cópia do medidor também não inicia" ;;
esac
# Com só uma das cópias rodando, as outras são abertas, em qualquer ordem.
printf '{\n  Order = (wmglobe, "wmglobe:4", "wmglobe:2", "wmglobe:3");\n}\n' >"$wld/cfg/wlmaker/Dockapps.plist"
(export DISPLAY=:99 BIG_WM_DOCKAPP_COPY=2; exec -a wmglobe python3 -c 'import ctypes,time; ctypes.CDLL(None).prctl(15, b"wmglobe"); time.sleep(30)') &
globe=$!
sleep 0.5
run_dockapps ":99" >/dev/null
missing=$(grep -c '^wmglobe$' "$wld/log")
run_dockapps ":99" --start wmglobe 2 >/dev/null
first=$(grep -c '^wmglobe$' "$wld/log")
kill "$globe" 2>/dev/null
wait "$globe" 2>/dev/null
if [ "$missing" = 3 ] && [ "$first" = 1 ]; then
	pass "big-wm-dockapps: com uma cópia rodando, abre só as que faltam"
else
	fail "big-wm-dockapps: com a cópia 2 rodando, abriu $missing das 3 que faltavam, e --start, $first"
fi
mv "$wld/Dockapps.plist" "$wld/cfg/wlmaker/Dockapps.plist"
# A barra do Dock com Abas (comm "big-wm-tabbed-d", os 15 primeiros
# caracteres) rodando no mesmo DISPLAY não é o controlador: ele inicia. Um
# controlador de verdade rodando, sim (não abre um segundo).
DISPLAY=:99 python3 -c 'import ctypes,time; ctypes.CDLL(None).prctl(15, b"big-wm-tabbed-dock"); time.sleep(30)' &
bar=$!
sleep 0.5
started=$(run_dockapps ":99")
case $started in
*big-wm-tabbed-dock-dockapp,*) pass "big-wm-dockapps: a barra do Dock com Abas rodando não impede o controlador (comm de 15 caracteres)" ;;
*) fail "big-wm-dockapps: com a barra rodando, o controlador não iniciou: '$started'" ;;
esac
(export DISPLAY=:99; exec -a big-wm-tabbed-dock-dockapp python3 -c 'import ctypes,time; ctypes.CDLL(None).prctl(15, b"big-wm-tabbed-dock-dockapp"); time.sleep(30)') &
ctl=$!
sleep 0.5
started=$(run_dockapps ":99")
case $started in
*big-wm-tabbed-dock-dockapp,*) fail "big-wm-dockapps: abriu um segundo controlador do Dock com Abas" ;;
*) pass "big-wm-dockapps: um controlador do Dock com Abas já aberto não é aberto de novo" ;;
esac
kill "$bar" "$ctl" 2>/dev/null; wait "$bar" "$ctl" 2>/dev/null
# Um dockapp do X11 que caiu junto com o XWayland é aberto de novo (o
# XWayland morto fica zumbi até ser recolhido: conta como morto); fechado
# com o XWayland de pé, fica fechado. XWayland falso: comm "Xwayland" e o
# DISPLAY nos argumentos.
fake_xwayland() { # um pai que não recolhe: o filho morto fica zumbi
	python3 -c '
import ctypes, os, sys, time
pid = os.fork()
if pid == 0:
    os.execvp(sys.executable, ["Xwayland", "-c",
        "import ctypes, time; ctypes.CDLL(None).prctl(15, b\"Xwayland\"); time.sleep(120)",
        ":97", "-rootless"])
open(sys.argv[1], "w").write(str(pid))
time.sleep(120)' "$wld/xpid" &
	xparents+=("$!")
	for _ in $(seq 50); do [ -s "$wld/xpid" ] && break; sleep 0.1; done
}
xparents=()
zombie() { local st; st=$(cat "/proc/$1/stat" 2>/dev/null) || return 1; st=${st##*) }; [ "${st%% *}" = Z ]; }
mkdir -p "$wld/run" "$wld/cfg/big-wm"
chmod 700 "$wld/run"
python3 -c 'import socket,sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$wld/run/wayland-t"
echo wmclock >"$wld/cfg/big-wm/dockapps"
echo '{}' >"$wld/cfg/wlmaker/Dockapps.plist" # só o wmclock falso, nenhum instalado
rm -f "$wld/log" "$wld/fechar"
fake_xwayland
x1=$(cat "$wld/xpid")
dockapps_97() { # abre o wmclock falso e espera o XWayland dele ser visto
	# shellcheck disable=SC2016 # o script entre aspas simples roda no bash -c
	setsid env DISPLAY=:97 WAYLAND_DISPLAY=wayland-t XDG_RUNTIME_DIR="$wld/run" XDG_CONFIG_HOME="$wld/cfg" LOG="$wld/log" W="$wld" \
		BIGWM_LIBDIR="$PWD/session/lib" BIG_WM_APPMENU=session/bin/big-wm-appmenu BIG_WM_POWER_SUPPLY="$wld/power" bash -c '
		wmclock() {
			echo wmclock >>"$LOG"
			local x
			x=$(cat "$W/xpid")
			while [ ! -e "$W/fechar" ]; do
				s=$(cat "/proc/$x/stat" 2>/dev/null) || return 1
				s=${s##*) }
				[ "${s%% *}" = Z ] && return 1
				sleep 0.2
			done
		}
		export -f wmclock
		exec bash session/bin/big-wm-dockapps' &
	da=$!
	for _ in $(seq 50); do [ -s "$wld/log" ] && break; sleep 0.1; done
	sleep 1.5
}
dockapps_97
kill -9 "$x1"
sleep 0.3
zombie "$x1" || fail "big-wm-dockapps: o XWayland falso morto não ficou zumbi"
rm -f "$wld/xpid"
fake_xwayland
for _ in $(seq 60); do [ "$(wc -l <"$wld/log")" -ge 2 ] && break; sleep 0.1; done
if [ "$(wc -l <"$wld/log")" = 2 ]; then
	pass "big-wm-dockapps: o dockapp do X11 que caiu com o XWayland (zumbi) é aberto de novo"
else
	fail "big-wm-dockapps: depois da queda do XWayland, aberturas: $(wc -l <"$wld/log") (esperado 2)"
fi
sleep 1.5
touch "$wld/fechar"
sleep 4
if [ "$(wc -l <"$wld/log")" = 2 ]; then
	pass "big-wm-dockapps: o dockapp fechado com o XWayland de pé fica fechado"
else
	fail "big-wm-dockapps: um dockapp fechado com o XWayland de pé foi aberto de novo"
fi
# Sair e entrar logo: o XWayland caiu, e o socket já é o da sessão nova.
kill -- "-$da" 2>/dev/null
wait "$da" 2>/dev/null
rm -f "$wld/log" "$wld/fechar"
dockapps_97
python3 -c 'import os,socket,sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1] + "n"); os.replace(sys.argv[1] + "n", sys.argv[1])' "$wld/run/wayland-t"
kill -9 "$(cat "$wld/xpid")"
rm -f "$wld/xpid"
fake_xwayland
sleep 4
if [ "$(wc -l <"$wld/log")" = 1 ]; then
	pass "big-wm-dockapps: o laço de reabertura não passa para a sessão seguinte"
else
	fail "big-wm-dockapps: a sessão seguinte recebeu o dockapp da anterior"
fi
# O grupo inteiro: os laços de reabertura rodam em subshells.
kill -- "-$da" 2>/dev/null
kill "$(cat "$wld/xpid")" "${xparents[@]}" 2>/dev/null
wait "$da" "${xparents[@]}" 2>/dev/null
rm -f "$wld/cfg/big-wm/dockapps"
rm -rf "$wld"

# Um WMState que não é UTF-8 fica como está, com uma linha de aviso em vez de
# um erro do Python, e sem marca: o próximo login tenta de novo.
bad=$(mktemp -d)
printf '{\n  Dock = {\n    Nome = "\xe7";\n  };\n}\n' >"$bad/WMState"
cp "$bad/WMState" "$bad/antes"
for c in "lib/big-wm-dockapps-autolaunch $bad/WMState" "lib/big-wm-dock-commands $bad/WMState" \
	"lib/big-wm-dock-controller x11 $bad/WMState" "lib/big-wm-clip-add --remove a.B a"; do
	read -ra c <<<"$c"
	out=$(HOME=$bad XDG_CONFIG_HOME=$bad/cfg XDG_STATE_HOME=$bad/state BIGWM_WMSTATE=$bad/WMState \
		python3 -I "session/${c[0]}" "${c[@]:1}" 2>&1) && [ "$(wc -l <<<"$out")" = 1 ] &&
		[[ $out == *"$bad/WMState"* ]] && cmp -s "$bad/WMState" "$bad/antes" && [ -z "$(find "$bad" -type f -newer "$bad/antes" ! -name WMState)" ] ||
		fail "${c[0]}: WMState que não é UTF-8: $out"
done
rm -rf "$bad"

# 6a1b2. big-wm-dock-audio: volume e música logo abaixo da bandeja nas contas
#        existentes (X11 e Wayland) e a disposição recomendada pedida no menu.
if out=$(python3 -I tests/dockapps/test_dock_audio.py 2>&1); then
	pass "big-wm-dock-audio: wmix trocado no lugar, wmusic abaixo, escolhas do usuário respeitadas, restaurar"
else
	fail "big-wm-dock-audio: $out"
fi
if out=$(python3 -I tests/dockapps/test_dock_controller.py 2>&1); then
	pass "big-wm-dock-controller: controlador do Dock com Abas logo acima da bandeja (X11 e Wayland), uma vez"
else
	fail "big-wm-dock-controller: $out"
fi
if out=$(python3 -I tests/dockapps/test_dock_clock.py 2>&1); then
	pass "big-wm-dock-clock: Relógio e Calendário no lugar do wmclock (X11 e Wayland), uma vez, e a volta"
else
	fail "big-wm-dock-clock: $out"
fi
if out=$(python3 -I tests/dockapps/test_dock_layout.py 2>&1); then
	pass "big-wm-dock-layout: Dock e Clip do X11 nas posições da sessão Wayland, escolhas do usuário respeitadas"
else
	fail "big-wm-dock-layout: $out"
fi
if out=$(python3 -I tests/dockapps/test_dock_settings.py 2>&1); then
	pass "big-wm-dock-settings: grava o lançador editado, nunca o vizinho"
else
	fail "big-wm-dock-settings: $out"
fi
if out=$(python3 -I tests/doctor/test_doctor.py 2>&1); then
	pass "big-wm-doctor: acha os problemas da auditoria (IconSize, estilo, autostart, temporários, binário antigo, dockapp em dobro); --repair só move"
else
	fail "big-wm-doctor: $out"
fi
# O Spectacle no wlmaker (org.kde.KWin.ScreenShot2): a saída em cada tela,
# "Tela atual" é uma tela só, o pipe fechado ao fim (dbus-daemon próprio).
if out=$(env -u DBUS_SESSION_BUS_ADDRESS timeout -k 5 60 python3 -I tests/screenshot/test_kwin_screenshot.py 2>&1 </dev/null); then
	pass "big-wm-kwin-screenshot: Todas as telas com a saída de cada uma, Tela atual do ponteiro, geometrias negativas, pipe fechado"
else
	fail "big-wm-kwin-screenshot: $(tail -n 20 <<<"$out")"
fi

# 6a1c. big-wm-clipboard: histórico da área de transferência (SQLite).
cbt=$(mktemp -d)
cb() { XDG_DATA_HOME="$cbt/data" XDG_CONFIG_HOME="$cbt/cfg" XDG_RUNTIME_DIR="$cbt/rt" \
	python3 -I session/bin/big-wm-clipboard "$@"; }
cbdump() { cb --dump 500 | tr '\0' '\n'; }
mkdir -p "$cbt/rt" "$cbt/cfg/big-wm"
for i in 1 2 3; do printf 'item %s ação' "$i" | cb --store; done
printf 'item 1 ação' | cb --store
printf 'senha' | CLIPBOARD_STATE=sensitive cb --store
printf '  \n ' | cb --store
printf 'a\0b' | cb --store
head -c 300000 /dev/zero | tr '\0' x | cb --store
printf 'favorito' | cb --store && printf 'favorito' | cb --favorite on
[ "$(cbdump | tr '\n' '|')" = "Ffavorito|Hitem 1 ação|Hitem 3 ação|Hitem 2 ação|" ] ||
	fail "big-wm-clipboard: gravação, repetido no topo, sensível/binário/vazio/grande fora: $(cbdump | tr '\n' '|')"
[ "$(stat -c %a "$cbt/data/big-wm/clipboard.db")" = 600 ] && [ "$(stat -c %a "$cbt/data/big-wm")" = 700 ] ||
	fail "big-wm-clipboard: banco e pasta só do usuário"
printf 'limit=10\n' >"$cbt/cfg/big-wm/clipboard.conf"
for i in $(seq 20); do printf 'n%s' "$i" | cb --store; done
[ "$(cbdump | wc -l)" = 11 ] || fail "big-wm-clipboard: limite de itens (favoritos fora da conta)"
cb --clear history
[ "$(cbdump)" = Ffavorito ] || fail "big-wm-clipboard: limpar mantendo os favoritos"
cb --clear all
[ -z "$(cbdump)" ] || fail "big-wm-clipboard: limpar tudo"
# Dois bancos estragados no mesmo segundo: cada um guardado com seu nome.
for i in 1 2; do
	printf 'lixo' >"$cbt/data/big-wm/clipboard.db" && rm -f "$cbt/data/big-wm/clipboard.db-"*
	printf 'depois' | cb --store
done
[ "$(cbdump)" = Hdepois ] && [ "$(compgen -G "$cbt/data/big-wm/clipboard.db.corrompido-*" | wc -l)" = 2 ] ||
	fail "big-wm-clipboard: banco corrompido guardado ao lado e um novo criado"
# Um erro que não é de corrupção (aqui, o banco sem permissão de leitura;
# também disco cheio ou banco travado) deixa o banco no lugar.
if [ "$(id -u)" != 0 ]; then
	chmod 000 "$cbt/data/big-wm/clipboard.db"
	printf 'agora não' | cb --store 2>/dev/null
	chmod 600 "$cbt/data/big-wm/clipboard.db"
	[ "$(cbdump)" = Hdepois ] && [ "$(compgen -G "$cbt/data/big-wm/clipboard.db.corrompido-*" | wc -l)" = 2 ] ||
		fail "big-wm-clipboard: banco ilegível por um momento foi trocado por um vazio"
fi
# Um SQLite de outro programa (versão 1, sem a tabela items) vai para o lado.
python3 -I -c 'import sqlite3, sys; sqlite3.connect(sys.argv[1]).executescript("DROP TABLE items; PRAGMA user_version=1")' \
	"$cbt/data/big-wm/clipboard.db"
printf 'depois' | cb --store
[ "$(cbdump)" = Hdepois ] && [ "$(compgen -G "$cbt/data/big-wm/clipboard.db.corrompido-*" | wc -l)" = 3 ] ||
	fail "big-wm-clipboard: banco de outro programa guardado ao lado e um novo criado"
python3 -I -c 'import sqlite3, sys; d = sqlite3.connect(sys.argv[1]); d.execute("PRAGMA user_version=9"); d.commit()' \
	"$cbt/data/big-wm/clipboard.db"
printf 'x' | cb --store 2>/dev/null
[ "$(python3 -I -c 'import sqlite3, sys
d = sqlite3.connect(sys.argv[1])
print(d.execute("PRAGMA user_version").fetchone()[0], d.execute("SELECT count(*) FROM items WHERE text = ?", ("x",)).fetchone()[0])' \
	"$cbt/data/big-wm/clipboard.db")" = "9 0" ] || fail "big-wm-clipboard: banco de versão mais nova ficou intocado"
printf 'persist=false\n' >"$cbt/cfg/big-wm/clipboard.conf"
printf 'só na memória' | cb --store
[ -s "$cbt/rt/big-wm/clipboard.db" ] && ! cbdump | grep -q x ||
	fail "big-wm-clipboard: sem persistência o banco fica em XDG_RUNTIME_DIR"
printf 'capture=false\n' >"$cbt/cfg/big-wm/clipboard.conf"
printf 'não' | cb --store
cbdump | grep -q 'não' && fail "big-wm-clipboard: com a gravação desligada nada entra"
rm -rf "$cbt"
# "Manter o histórico depois de reiniciar" leva os itens para o outro banco
# e só então apaga o antigo; sem o banco novo (aqui, sem XDG_RUNTIME_DIR)
# o histórico fica onde está e a preferência não muda.
cbpersist() { # XDG_RUNTIME_DIR (vazio: sem ele), persist novo
	local env=(env -u XDG_RUNTIME_DIR)
	[ -n "$1" ] && env=(env XDG_RUNTIME_DIR="$1")
	"${env[@]}" XDG_DATA_HOME="$cbt/data" XDG_CONFIG_HOME="$cbt/cfg" python3 -I -c 'import sys
sys.dont_write_bytecode = True
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
loader = SourceFileLoader("clipboard", "session/bin/big-wm-clipboard")
cb = module_from_spec(spec_from_loader("clipboard", loader))
loader.exec_module(cb)
cb.save_preferences(cb.load_conf(), {"persist": sys.argv[1]})' "$2"
}
mkdir -p "$cbt/rt" "$cbt/cfg/big-wm"
printf 'favorito' | cb --store && printf 'favorito' | cb --favorite on
cbpersist "" false 2>/dev/null
[ "$(cbdump)" = Ffavorito ] && [ ! -e "$cbt/rt/big-wm/clipboard.db" ] &&
	grep -qx 'persist=true' "$cbt/cfg/big-wm/clipboard.conf" ||
	fail "big-wm-clipboard: sem o banco da memória, o histórico do disco foi apagado"
cbpersist "$cbt/rt" false
[ "$(cbdump)" = Ffavorito ] && [ -s "$cbt/rt/big-wm/clipboard.db" ] && [ ! -e "$cbt/data/big-wm/clipboard.db" ] &&
	grep -qx 'persist=false' "$cbt/cfg/big-wm/clipboard.conf" ||
	fail "big-wm-clipboard: histórico não foi do disco para a memória"
cbpersist "$cbt/rt" true
[ "$(cbdump)" = Ffavorito ] && [ ! -e "$cbt/rt/big-wm/clipboard.db" ] && grep -qx 'persist=true' "$cbt/cfg/big-wm/clipboard.conf" ||
	fail "big-wm-clipboard: histórico não voltou da memória para o disco"
rm -rf "$cbt"
# --copy: no Wayland, o texto vai para o wl-copy pela entrada padrão (o
# wmcliphist do XWayland usa ao escolher um item); nunca na linha de comando.
mkdir -p "$cbt/bin"
printf '#!/bin/sh\necho "$*" >"%s/args"; cat >"%s/copied"\n' "$cbt" "$cbt" >"$cbt/bin/wl-copy"
chmod +x "$cbt/bin/wl-copy"
if "$cbt/bin/wl-copy" </dev/null 2>/dev/null; then
	rm -f "$cbt/args" "$cbt/copied"
	printf 'escolhido ação' | PATH="$cbt/bin:$PATH" WAYLAND_DISPLAY=wayland-9 cb --copy
	[ "$(cat "$cbt/copied" 2>/dev/null)" = 'escolhido ação' ] && [ -z "$(cat "$cbt/args")" ] ||
		fail "big-wm-clipboard --copy: texto não foi ao wl-copy pela entrada padrão"
fi
rm -rf "$cbt"
# A última cópia é a que volta, nunca um favorito nem um item mais antigo:
# --dump na ordem das cópias (o wmcliphist publica de novo o que foi
# copiado por último, não o primeiro da lista), e no Wayland, quando o
# aplicativo que copiou fecha (wl-paste --watch: CLIPBOARD_STATE=nil), o
# --store devolve a última cópia só se ela era texto, ainda está no
# histórico e ninguém copiou outra coisa.
mkdir -p "$cbt/rt" "$cbt/cfg/big-wm" "$cbt/bin"
printf '#!/bin/sh\ncat >"%s/copied"\n' "$cbt" >"$cbt/bin/wl-copy"
printf '#!/bin/sh\n[ -e "%s/full" ]\n' "$cbt" >"$cbt/bin/wl-paste"
chmod +x "$cbt/bin/wl-copy" "$cbt/bin/wl-paste"
wcb() { PATH="$cbt/bin:$PATH" WAYLAND_DISPLAY=wayland-9 CLIPBOARD_STATE=$1 cb --store; }
gone() { rm -f "$cbt/copied"; wcb nil </dev/null; cat "$cbt/copied" 2>/dev/null; }
printf 'PRIMEIRO' | cb --store && printf 'PRIMEIRO' | cb --favorite on
printf 'SEGUNDO' | wcb data
printf 'TERCEIRO' | wcb data
[ "$(cbdump | tr '\n' '|')" = "HTERCEIRO|HSEGUNDO|FPRIMEIRO|" ] ||
	fail "big-wm-clipboard --dump: fora da ordem das cópias: $(cbdump | tr '\n' '|')"
[ "$(gone)" = TERCEIRO ] || fail "big-wm-clipboard: aplicativo fechou e não voltou a última cópia (TERCEIRO)"
: >"$cbt/full"
[ -z "$(gone)" ] || fail "big-wm-clipboard: devolveu um texto por cima de uma cópia nova"
rm -f "$cbt/full"
head -c 4000 /dev/urandom | wcb data
[ -z "$(gone)" ] || fail "big-wm-clipboard: depois de copiar uma imagem voltou um texto antigo"
printf 'senha' | wcb sensitive
[ -z "$(gone)" ] || fail "big-wm-clipboard: depois de uma senha voltou um texto antigo"
printf 'QUARTO' | wcb data
printf 'QUARTO' | cb --delete
[ -z "$(gone)" ] || fail "big-wm-clipboard: voltou uma cópia apagada no Super+V"
for i in $(seq 100); do printf 'c%03d' "$i" | wcb data; done
[ "$(gone)" = c100 ] || fail "big-wm-clipboard: 100 cópias seguidas, não voltou a última"
[ "$(stat -c %a "$cbt/rt/big-wm")" = 700 ] && ! grep -q c100 "$cbt/rt/big-wm/clipboard-last-wayland-9" ||
	fail "big-wm-clipboard: a marca da última cópia guarda só o hash, só do usuário"
# Outro compositor do mesmo usuário (mesmo XDG_RUNTIME_DIR) não devolve a
# cópia deste; um watcher que (re)começa não devolve a de antes.
rm -f "$cbt/copied"
PATH="$cbt/bin:$PATH" WAYLAND_DISPLAY=wayland-8 CLIPBOARD_STATE=nil cb --store </dev/null
[ -e "$cbt/copied" ] && fail "big-wm-clipboard: um compositor devolveu a cópia de outro"
PATH="$cbt/bin:$PATH" WAYLAND_DISPLAY=wayland-9 XDG_SESSION_TYPE=wayland cb --watch </dev/null || :
[ -z "$(gone)" ] || fail "big-wm-clipboard: o watcher novo devolveu a cópia de um watcher anterior"
pass "big-wm-clipboard (histórico, favoritos, limites, privacidade, banco corrompido, --copy, última cópia)"
# Imagem, arquivos e HTML no Wayland: os tipos vêm do wl-paste --list-types
# e cada formato do wl-paste --type; a imagem copiada volta quando o
# aplicativo fecha, como o texto. Nada com a marca de senha, nada no modo
# privado; favoritos e fixados fora dos limites de itens e de espaço.
rm -rf "$cbt"
mkdir -p "$cbt/rt" "$cbt/cfg/big-wm" "$cbt/bin" "$cbt/fmt"
cat >"$cbt/bin/wl-paste" <<EOF
#!/bin/sh
case "\$1" in
--list-types) [ -s "$cbt/types" ] && cat "$cbt/types" ;;
--no-newline) f="$cbt/fmt/\$(printf %s "\$3" | tr / _)"; [ -e "\$f" ] && cat "\$f" ;;
*) exit 1 ;;
esac
EOF
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >"%s/args"; cat >"%s/copied"\n' "$cbt" "$cbt" >"$cbt/bin/wl-copy"
chmod +x "$cbt/bin/wl-paste" "$cbt/bin/wl-copy"
cbsql() { python3 -I -c 'import sqlite3, sys
for row in sqlite3.connect(sys.argv[1]).execute(sys.argv[2]):
    print("|".join(map(str, row)))' "$cbt/data/big-wm/clipboard.db" "$1"; }
python3 -I -c 'import struct, sys, zlib
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
rows = b"".join(b"\0" + b"\xff\x00\x00" * 3 for _ in range(2))
sys.stdout.buffer.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 3, 2, 8, 2, 0, 0, 0))
                        + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))' >"$cbt/fmt/image_png"
printf 'image/png\n' >"$cbt/types"
wcb data <"$cbt/fmt/image_png"
[ "$(cbsql "SELECT kind, detail, text FROM items")" = "image|3×2|" ] &&
	[ "$(cbsql "SELECT group_concat(mime, ' ') FROM (SELECT mime FROM formats ORDER BY mime)")" = "image/png x-big-wm/thumbnail" ] &&
	[ -z "$(cbdump)" ] || fail "big-wm-clipboard: imagem copiada no Wayland (tipo, tamanho, miniatura, fora do --dump)"
: >"$cbt/types"
[ "$(gone | cmp - "$cbt/fmt/image_png" && cat "$cbt/args")" = "--type image/png" ] ||
	fail "big-wm-clipboard: aplicativo fechou e a imagem copiada não voltou (wl-copy --type image/png)"
printf 'not an image' >"$cbt/fmt/image_png"
printf 'image/png\n' >"$cbt/types"
wcb data <"$cbt/fmt/image_png"
[ "$(cbsql "SELECT count(*) FROM items")" = 1 ] || fail "big-wm-clipboard: gravou uma imagem que não abre"
printf 'x-special/gnome-copied-files\ntext/uri-list\ntext/plain;charset=utf-8\n' >"$cbt/types"
printf 'copy\nfile:///tmp/a%%20b.txt' >"$cbt/fmt/x-special_gnome-copied-files"
printf 'file:///tmp/a%%20b.txt\r\n' >"$cbt/fmt/text_uri-list"
printf '/tmp/a b.txt' | wcb data
[ "$(cbsql "SELECT kind, detail, (SELECT count(*) FROM formats WHERE item = items.id) FROM items WHERE text = '/tmp/a b.txt'")" = "files|1|2" ] ||
	fail "big-wm-clipboard: arquivos copiados no Wayland (tipo e os dois formatos de arquivos)"
rm -f "$cbt/fmt/"*
printf 'text/html\ntext/plain;charset=utf-8\n' >"$cbt/types"
printf '<b>Olá</b>' >"$cbt/fmt/text_html"
printf 'Olá' >"$cbt/fmt/text_plain;charset=utf-8"
# O wl-paste --watch passa o primeiro tipo text/* oferecido: o HTML.
wcb data <"$cbt/fmt/text_html"
[ "$(cbsql "SELECT kind, (SELECT CAST(data AS TEXT) FROM formats WHERE item = items.id AND mime = 'text/html') FROM items WHERE text = 'Olá'")" = "text|<b>Olá</b>" ] ||
	fail "big-wm-clipboard: o HTML de uma cópia formatada não foi guardado"
printf 'text/plain;charset=utf-8\nx-kde-passwordManagerHint\n' >"$cbt/types"
printf 'segredo' | wcb data
cbsql "SELECT text FROM items" | grep -q segredo && fail "big-wm-clipboard: gravou um texto com a marca de senha"
: >"$cbt/types"
printf 'copiado antes' | wcb data
cb --private on && [ "$(cb --private status)" = on ] && [ -e "$cbt/rt/big-wm/clipboard-private" ] ||
	fail "big-wm-clipboard --private on"
[ -z "$(gone)" ] || fail "big-wm-clipboard: com o modo privado ligado devolveu a cópia de antes"
printf 'privado' | wcb data
printf 'privado' | cb --store
cbsql "SELECT text FROM items" | grep -q privado && fail "big-wm-clipboard: gravou no modo privado"
[ -z "$(gone)" ] || fail "big-wm-clipboard: no modo privado devolveu uma cópia anterior por cima da privada"
cb --private toggle && [ "$(cb --private status)" = off ] || fail "big-wm-clipboard --private toggle"
python3 -I -c 'import sqlite3, sys; d = sqlite3.connect(sys.argv[1]); d.execute("UPDATE items SET pinned = 1 WHERE text = ?", ("Olá",)); d.commit()' \
	"$cbt/data/big-wm/clipboard.db"
printf 'limit=10\nmax_kib=1024\nstorage_mib=1\n' >"$cbt/cfg/big-wm/clipboard.conf"
for i in $(seq 20); do printf 'n%s' "$i" | cb --store; done
cbdump | grep -qx FOlá && [ "$(cbsql "SELECT count(*) FROM items WHERE pinned = 0 AND favorite = 0")" = 10 ] ||
	fail "big-wm-clipboard: limite de itens apagou um fixado ou deixou demais"
for i in 1 2 3; do head -c 400000 /dev/zero | tr '\0' "$i" | cb --store; done
[ "$(cbsql "SELECT count(*) FROM items WHERE size > 300000")" = 2 ] && cbdump | grep -q '^FOlá$' ||
	fail "big-wm-clipboard: limite de espaço (os mais antigos saem, o fixado fica)"
# Uma cópia maior que o espaço todo não entra e não leva os outros junto.
before=$(cbsql "SELECT count(*) FROM items")
printf 'limit=10\nmax_kib=2048\nstorage_mib=1\n' >"$cbt/cfg/big-wm/clipboard.conf"
head -c 1300000 /dev/zero | tr '\0' z | cb --store
[ "$(cbsql "SELECT count(*) FROM items")" = "$before" ] && [ "$(cbsql "SELECT count(*) FROM items WHERE size > 1048576")" = 0 ] ||
	fail "big-wm-clipboard: cópia maior que o espaço apagou o histórico ou ficou"
# Pelo módulo: menu aberto num item apagado (o SQLite reusa o id), edição que
# não cabe, links e JSON que o parser recusa, cor sem fechar, troca de banco
# com a chave já no destino, uma entrega do wl-paste ou da entrada que para no
# meio, URIs de arquivo, item que não cabe mais, cópia lida pela metade e
# outra cópia no meio das leituras.
mkdir -p "$cbt/bin"
printf '#!/bin/sh\nprintf parte\n: >"%s/stalled"\nexec sleep 30\n' "$cbt" >"$cbt/bin/wl-paste"
chmod +x "$cbt/bin/wl-paste"
if ! out=$(XDG_DATA_HOME="$cbt/data" XDG_CONFIG_HOME="$cbt/cfg" XDG_RUNTIME_DIR="$cbt/rt" PATH="$cbt/bin:$PATH" \
	timeout 120 python3 -I -B - "$PWD/session/bin/big-wm-clipboard" 2>&1 <<'PY'
import os, sqlite3, struct, sys, threading, time, zlib
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
loader = SourceFileLoader("cb", sys.argv[1])
cb = module_from_spec(spec_from_loader("cb", loader))
loader.exec_module(cb)
conf = cb.load_conf()
cb.store(conf, "velho")
stale = cb.items(conf)[0]
cb.delete_item(conf, stale)
cb.store(conf, "novo")
fresh = cb.items(conf)[0]
assert fresh.id == stale.id, "o SQLite não reusou o id: o caso não foi exercitado"
cb.delete_item(conf, stale)
cb.update_item(conf, stale, favorite=1)
assert [(i.text, i.favorite) for i in cb.items(conf) if i.id == fresh.id] == [("novo", 0)], "menu velho mexeu no item novo"
try:
    cb.replace_text(conf, fresh, "z" * 1300000, as_new=False)
    raise AssertionError("edição maior que o espaço foi aceita")
except cb.NoRoom:
    pass
assert any(i.text == "novo" for i in cb.items(conf)), "edição que não coube apagou o original"
# Favoritos não saem para abrir espaço: a edição de um favorito precisa
# caber ao lado dos outros favoritos, ou o prune esvaziaria o histórico.
cb.store(conf, "x" * 300000)
big = next(i for i in cb.items(conf) if i.text == "x" * 300000)
cb.update_item(conf, big, favorite=1)
cb.update_item(conf, fresh, favorite=1)
fav = next(i for i in cb.items(conf) if i.id == fresh.id)
before = sorted((i.text[:8], i.favorite) for i in cb.items(conf))
try:
    cb.replace_text(conf, fav, "y" * 900000, as_new=False)
    raise AssertionError("favorito editado além do espaço foi aceito")
except cb.NoRoom:
    pass
assert sorted((i.text[:8], i.favorite) for i in cb.items(conf)) == before, "favorito que não coube mexeu no histórico"
cb.replace_text(conf, fav, "y" * 500000, as_new=False)
assert [i.favorite for i in cb.items(conf) if i.text == "y" * 500000] == [1], "favorito editado perdeu a estrela"
assert cb.classify("http://[example.com") == ("text", ""), "link que o urlsplit recusa"
assert cb.classify("[" * 200000 + "]" * 200000) == ("text", ""), "JSON fundo demais"
start = time.monotonic()
cb.classify("rgb(" + " " * 100000 + "x")
cb.classify("mailto:" + "@" * 100000 + "<")
cb.classify("def f(" + ")->" * 30000 + "\nimport os\n")
assert time.monotonic() - start < 2, "cor, mailto ou linha de código sem fechar demora"
stalled = os.path.join(os.path.dirname(os.environ["XDG_RUNTIME_DIR"]), "stalled")
start = time.monotonic()
assert cb.wl_paste("text/plain", 1024, start + cb.TRANSFER_SECONDS) is None, "entrega parada no meio virou item"
took = time.monotonic() - start
assert os.path.exists(stalled), "o wl-paste falso não começou a entregar: o caso não foi exercitado"
assert cb.TRANSFER_SECONDS - 0.5 < took < 8, f"entrega parada no meio: {took:.1f} s"
# A entrada do --watch (o pipe da cópia) também tem prazo.
r, w = os.pipe()
os.write(w, b"parte")
start = time.monotonic()
assert cb.read_pipe(r, 1024, start + 0.5, drain=True) is None, "entrada parada no meio virou texto"
assert time.monotonic() - start < 2, "entrada parada no meio segurou o --store"
os.close(r)
os.close(w)
assert cb.path_of("file:///tmp/a%20b") == "/tmp/a b" and cb.path_of("file://localhost/x") == "/x", "file:// local"
assert cb.path_of("file://outra/share/a%20b") == "file://outra/share/a%20b", "file:// de outra máquina virou caminho daqui"
assert cb.path_of("file://[ruim/x") is None, "URI malformado"
start = time.monotonic()
assert cb.code_language("a\n" + "\n" * 30000 + "b") is None
assert time.monotonic() - start < 1, "linhas vazias seguidas: busca das marcas fortes quadrática"
assert cb.code_language("  - [x] feito\n  - [ ] falta") == "Markdown", "lista de tarefas recuada"
dst_conf = dict(conf, persist="false")
for c in (conf, dst_conf):
    db = cb.connect(c)
    db.execute("DELETE FROM items")
    db.commit()
    db.close()
cb.store_item(conf, "<b>x</b>", {"text/html": b"<b>x</b>" * 10})
cb.store_item(dst_conf, "<b>x</b>")
assert cb.copy_history(cb.db_path(conf), dst_conf)
d = cb.connect(dst_conf)
size, mimes = d.execute("""SELECT size, (SELECT group_concat(mime) FROM formats WHERE item = items.id)
                           FROM items""").fetchone()
d.close()
assert (size, mimes) == (len("<b>x</b>") + 80, "text/html"), f"troca de banco: {size} {mimes}"
# Um item guardado que não cabe mais depois de o espaço diminuir: copiado de
# novo, não devolve uma chave que o prune apagaria.
small = dict(conf, storage_mib="2", max_kib="2048")
assert cb.store_item(small, "w" * 1300000) is not None
small["storage_mib"] = "1"
assert cb.store_item(small, "w" * 1300000) is None, "devolveu a chave de um item que não cabe mais"
d = cb.connect(conf)
d.execute("DELETE FROM items")
d.commit()
d.close()
# Edição que se junta a um item com HTML grande: conta o tamanho que fica.
small["storage_mib"] = "2"
cb.store_item(small, "t", {"text/html": b"h" * 800000})
cb.store(small, "p" * 400000)
cb.update_item(small, next(i for i in cb.items(small) if i.text.startswith("p")), favorite=1)
cb.store(small, "a")
a = next(i for i in cb.items(small) if i.text == "a")
small["storage_mib"] = "1"
try:
    cb.replace_text(small, a, "t", as_new=False)
    raise AssertionError("edição juntada a um item grande foi aceita sem caber")
except cb.NoRoom:
    pass
assert sorted(i.text[:1] for i in cb.items(small)) == ["a", "p", "t"], "edição que não coube mexeu no histórico"
# O item editado sumiu em outro lugar: nada é criado no lugar dele.
cb.delete_item(small, a)
assert cb.replace_text(small, a, "a 2", as_new=False) is None, "edição de um item apagado criou outro"
assert cb.replace_text(small, a, "a 2", as_new=True) is not None, "salvar como novo"
# Uma cópia lida pela metade (um formato oferecido não veio) não tira os
# formatos completos do item que já existe.
cb.store_item(conf, "k", {"text/html": b"<i>k</i>", "text/uri-list": b"file:///k"})
cb.store_item(conf, "k", {"text/html": b"<i>k</i>"}, complete=False)
d = cb.connect(conf)
assert sorted(r[0] for r in d.execute("SELECT mime FROM formats JOIN items ON items.id = item WHERE text = 'k'")) == \
    ["text/html", "text/uri-list"], "leitura pela metade trocou os formatos guardados"
d.close()
# Modo privado ligado durante a leitura de uma cópia: ela não entra.
assert cb.set_private(True)
assert cb.store_item(conf, "lido antes do modo privado") is None, "gravou depois do modo privado ligado"
assert cb.set_private(False)
# Outra cópia com os mesmos tipos no meio das leituras: nada é gravado; a
# mesma cópia do começo ao fim grava o texto com o HTML.
fake = os.path.join(os.environ["XDG_RUNTIME_DIR"], "fake")
os.makedirs(fake)
with open(fake + "/wl-paste", "w", encoding="utf-8") as f:
    f.write(f"""#!/bin/sh
case "$1" in
--list-types) printf 'text/html\\ntext/plain;charset=utf-8\\n' ;;
*) [ -e {fake}/read ] && [ -e {fake}/changes ] && {{ [ "$3" = text/html ] && printf '<b>B</b>' || printf B; exit; }}
   [ "$3" = text/html ] && {{ printf '<b>A</b>'; exit; }}
   : >{fake}/read; printf A ;;
esac
""")
os.chmod(fake + "/wl-paste", 0o755)
os.environ.update(PATH=fake + ":" + os.environ["PATH"], CLIPBOARD_STATE="data", WAYLAND_DISPLAY="wayland-9")
for changes, want in ((True, []), (False, ["A"])):
    for name in ("read", "changes"):
        if os.path.exists(f"{fake}/{name}"):
            os.unlink(f"{fake}/{name}")
    if changes:
        open(f"{fake}/changes", "w").close()
    r, w = os.pipe()
    os.close(w)
    sys.stdin = os.fdopen(r, "rb")
    cb.cmd_store(conf)
    got = [(i.text, cb.format_data(conf, i)) for i in cb.items(conf) if i.text in ("A", "B")]
    assert got == [(text, {"text/html": b"<b>A</b>"}) for text in want], \
        f"cópia que mudou no meio das leituras ({changes}): {got}"
# Um aplicativo que entrega a entrada e para em cada formato: o prazo é um
# só para a cópia toda, não um novo por formato.
with open(fake + "/wl-paste", "w", encoding="utf-8") as f:
    f.write(f"""#!/bin/sh
case "$1" in
--list-types) printf 'text/html\\ntext/plain;charset=utf-8\\ntext/uri-list\\n' ;;
*) : >{fake}/asked; printf p; exec sleep 30 ;;
esac
""")
r, w = os.pipe()
os.write(w, b"p")
threading.Timer(0.5, os.close, (w,)).start()
sys.stdin = os.fdopen(r, "rb")
cb.TRANSFER_SECONDS = 2
start = time.monotonic()
cb.cmd_store(conf)
took = time.monotonic() - start
assert os.path.exists(fake + "/asked"), "nenhum formato foi pedido: o caso não foi exercitado"
assert 1.8 < took < 3.5, f"cópia parada em cada formato segurou o --store por {took:.1f} s"
# A consulta dos tipos que não responde também fica no prazo, e a cópia sai.
with open(fake + "/wl-paste", "w", encoding="utf-8") as f:
    f.write("#!/bin/sh\nexec sleep 30\n")
cb.set_last_copy("anterior")
r, w = os.pipe()
os.close(w)
sys.stdin = os.fdopen(r, "rb")
before = len(cb.items(conf))
start = time.monotonic()
cb.cmd_store(conf)
took = time.monotonic() - start
assert took < 3.5 and len(cb.items(conf)) == before and cb.get_last_copy() is None, \
    f"consulta de tipos parada: {took:.1f} s, marca {cb.get_last_copy()}"
# Um link de navegador (texto e text/uri-list) continua link; um arquivo
# copiado continua arquivo.
cb.store_item(conf, "https://example.com/", {"text/uri-list": b"https://example.com/\r\n"})
cb.store_item(conf, None, {"text/uri-list": b"file:///tmp/f\r\n"})
cb.store_item(conf, None, {"text/uri-list": b"smb://nas/a.pdf\r\n"})
kinds = {i.text: i.kind for i in cb.items(conf)}
assert (kinds.get("https://example.com/"), kinds.get("/tmp/f"), kinds.get("smb://nas/a.pdf")) == \
    ("link", "files", "files"), f"link e arquivos: {kinds}"
# O texto simples oferecido que não veio deixa a cópia incompleta: o item
# do mesmo arquivo guardado antes fica com os dois formatos.
cb.store_item(conf, None, {"text/uri-list": b"file:///tmp/g\r\n", "x-special/gnome-copied-files": b"cut\nfile:///tmp/g"})
with open(fake + "/wl-paste", "w", encoding="utf-8") as f:
    f.write("""#!/bin/sh
case "$1" in
--list-types) printf 'text/uri-list\\ntext/plain;charset=utf-8\\n' ;;
*) case "$3" in text/uri-list) printf 'file:///tmp/g\\r\\n' ;; *) exit 1 ;; esac ;;
esac
""")
cb.TRANSFER_SECONDS = 5
r, w = os.pipe()
os.close(w)
sys.stdin = os.fdopen(r, "rb")
cb.cmd_store(conf)
g = next(i for i in cb.items(conf) if i.text == "/tmp/g")
assert sorted(cb.format_data(conf, g)) == ["text/uri-list", "x-special/gnome-copied-files"], \
    f"leitura do texto que falhou trocou os formatos: {sorted(cb.format_data(conf, g))}"
# O modo privado ligado enquanto a devolução confere se a área está vazia:
# a última cópia não volta.
private = os.path.join(os.environ["XDG_RUNTIME_DIR"], "big-wm", "clipboard-private")
with open(fake + "/wl-paste", "w", encoding="utf-8") as f:
    f.write(f"#!/bin/sh\n: >{private}\nexit 1\n")
with open(fake + "/wl-copy", "w", encoding="utf-8") as f:
    f.write(f"#!/bin/sh\ncat >{fake}/copied\n")
os.chmod(fake + "/wl-copy", 0o755)
cb.set_last_copy(cb.digest("/tmp/g"))
cb.give_back_last(conf)
assert cb.private_on() and not os.path.exists(fake + "/copied"), "devolveu a última cópia com o modo privado ligado"
cb.set_private(False)
# Uma senha copiada no meio das leituras: os tipos mudam, e nada é gravado.
with open(fake + "/wl-paste", "w", encoding="utf-8") as f:
    f.write(f"""#!/bin/sh
case "$1" in
--list-types) [ -e {fake}/listed ] && echo x-kde-passwordManagerHint; : >{fake}/listed; echo text/uri-list ;;
*) printf 'file:///tmp/senha\\r\\n' ;;
esac
""")
r, w = os.pipe()
os.close(w)
sys.stdin = os.fdopen(r, "rb")
before = len(cb.items(conf))
cb.cmd_store(conf)
assert os.path.exists(fake + "/listed") and len(cb.items(conf)) == before, "gravou uma cópia que virou senha no meio"
# Uma imagem acima do limite de MiB ou de pixels não entra.
def png(width, height, filler=b""):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    rows = zlib.compress((b"\0" + b"\0" * ((width + 7) // 8)) * height)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 1, 0, 0, 0, 0))
            + chunk(b"teXt", filler) + chunk(b"IDAT", rows) + chunk(b"IEND", b""))
space = dict(conf, storage_mib="8", image_mib="1")
assert cb.store_item(space, None, {"image/png": png(8, 8)}) is not None, "imagem pequena recusada"
assert cb.store_item(space, None, {"image/png": png(8, 9, b"x" * 1100000)}) is None, "imagem acima do limite de MiB"
cb.MAX_PIXELS = 64
assert cb.store_item(space, None, {"image/png": png(8, 10)}) is None, "imagem com pixels demais"
# Limpar o histórico mantém os favoritos e os fixados.
cb.clear(space, False)
for text in ("solto", "favorito", "fixado"):
    cb.store(space, text)
cb.update_item(space, next(i for i in cb.items(space) if i.text == "favorito"), favorite=1)
cb.update_item(space, next(i for i in cb.items(space) if i.text == "fixado"), pinned=1)
cb.clear(space, True)
assert sorted(i.text for i in cb.items(space)) == ["favorito", "fixado"], "limpar apagou um favorito ou um fixado"
PY
); then
	fail "big-wm-clipboard (módulo): $out"
fi
# O wl-paste --watch tira o tipo da extensão quando a saída é um arquivo
# (o log da sessão) e então não vê as imagens copiadas.
mkdir -p "$cbt/bin2"
printf '#!/bin/sh\nreadlink /proc/$$/fd/1 >"%s/watch-out"\n' "$cbt" >"$cbt/bin2/wl-paste"
chmod +x "$cbt/bin2/wl-paste"
PATH="$cbt/bin2:$PATH" WAYLAND_DISPLAY=wayland-9 XDG_SESSION_TYPE=wayland cb --watch >"$cbt/session.log"
[ "$(cat "$cbt/watch-out")" = /dev/null ] ||
	fail "big-wm-clipboard --watch: o wl-paste escreve no log da sessão e deixa de ver as imagens"
rm -rf "$cbt"
# Banco da versão 1 (só texto): os itens e favoritos continuam, com o tipo de
# cada um, e o banco passa à versão 2.
mkdir -p "$cbt/rt" "$cbt/data/big-wm"
python3 -I -c 'import hashlib, sqlite3, sys
d = sqlite3.connect(sys.argv[1])
d.executescript("""CREATE TABLE items (id INTEGER PRIMARY KEY, hash TEXT NOT NULL UNIQUE, text TEXT NOT NULL,
    created REAL NOT NULL, used REAL NOT NULL, favorite INTEGER NOT NULL DEFAULT 0);
    CREATE INDEX items_used ON items (favorite, used); PRAGMA user_version = 1;""")
for i, (text, fav) in enumerate((("https://example.com/a", 1), ("def f(x):\n    return x\nimport os", 0), ("texto", 0))):
    d.execute("INSERT INTO items (hash, text, created, used, favorite) VALUES (?, ?, ?, ?, ?)",
              (hashlib.sha256(text.encode()).hexdigest(), text, i, i, fav))
d.commit()' "$cbt/data/big-wm/clipboard.db"
printf 'novo' | cb --store
[ "$(cbsql "PRAGMA user_version")" = 2 ] &&
	[ "$(cbsql "SELECT kind, detail, favorite FROM items ORDER BY id" | tr '\n' ' ')" = "link|example.com|1 code|Python|0 text||0 text||0 " ] ||
	fail "big-wm-clipboard: migração do banco da versão 1 ($(cbsql "SELECT kind, detail, favorite FROM items ORDER BY id" | tr '\n' ' '))"
rm -rf "$cbt"
pass "big-wm-clipboard (imagem, arquivos, HTML, senha, modo privado, fixados, limite de espaço, migração)"
# Colar no terminal depois de um Ctrl+V ou de um Insert sem querer.
if python3 -I tests/inputrc.py >&2; then
	pass "inputrc (colagem no bash)"
else
	fail "inputrc (tests/inputrc.py)"
fi
# A janela (Super+V) num Xvfb: menu do botão direito (Copiar, Adicionar aos
# favoritos/Remover dos favoritos, Excluir), a estrela e a janela que
# acompanha o banco (o wmcliphist o muda com ela aberta).
cbw_xvfb=${BIG_WM_TEST_XVFB:-$(command -v Xvfb || true)}
if [ -n "$cbw_xvfb" ] && python3 -c 'import gi; gi.require_version("Gtk", "3.0")' 2>/dev/null; then
	cbw=$(mktemp -d)
	tests/integration/xvfb -displayfd 3 -screen 0 1024x768x24 -nolisten tcp -noreset 3>"$cbw/dpy" >/dev/null 2>&1 &
	cbw_x=$!
	for _ in $(seq 50); do [ -s "$cbw/dpy" ] && break; sleep 0.1; done
	if DISPLAY=:$(cat "$cbw/dpy") timeout 60 python3 tests/clipboard/test_window.py \
		"$PWD/session/bin/big-wm-clipboard" >"$cbw/log" 2>&1; then
		pass "big-wm-clipboard: janela (menu do botão direito, estrela, acompanha o banco)"
	else
		grep -E '^(FAIL|Traceback)|Error' "$cbw/log" >&2
		fail "big-wm-clipboard: janela (tests/clipboard/test_window.py)"
	fi
	if DISPLAY=:$(cat "$cbw/dpy") timeout 60 python3 tests/clipboard/test_capture.py \
		"$PWD/session/bin/big-wm-clipboard" >"$cbw/log" 2>&1; then
		pass "big-wm-clipboard --capture: texto formatado entra, cópia com a marca de senha não"
	else
		fail "big-wm-clipboard --capture (tests/clipboard/test_capture.py): $(cat "$cbw/log")"
	fi
	kill "$cbw_x" 2>/dev/null
	wait "$cbw_x" 2>/dev/null
	rm -rf "$cbw"
fi

# 6a2. big-wm-clip-add --remove: o ícone do Dock com Abas que a sessão punha
#      no Clip da área 1 sai uma vez (o controlador no Dock já abre e oculta
#      o dock), e o de baixo sobe; posto de volta pelo usuário, fica.
clipt=$(mktemp -d)
# Ícone da janela do Dock com Abas: o padrão o traz (sem ele, o cubo).
grep -A3 '"big-wm-tabbed-dock.Big-wm-tabbed-dock" = {' data/GNUstep/Defaults/WMWindowAttributes |
	grep -q 'Icon = "big-wm-tabbed-dock.png";' || fail "WMWindowAttributes: o dock com abas sem ícone (cubo)"
cat >"$clipt/WMState.posto" <<'PLIST'
{
  Workspaces = (
    {
      Name = "1";
      Clip = {
        Applications = (
          {
            Name = thunar.Thunar;
            Command = thunar;
            Position = "0,2";
          },
          {
            Name = "big-wm-tabbed-dock.Big-wm-tabbed-dock";
            Command = "big-wm-tabbed-dock";
            Position = "0,3";
          },
          {
            Name = "outro.Outro";
            Command = outro;
            Position = "0,4";
          }
        );
      };
    }
  );
}
PLIST
cp "$clipt/WMState.posto" "$clipt/WMState"
clipdel() { BIGWM_WMSTATE="$clipt/WMState" BIGWM_CLIP_REMOVED="$clipt/removed" \
	python3 -I session/lib/big-wm-clip-add --remove big-wm-tabbed-dock.Big-wm-tabbed-dock big-wm-tabbed-dock; }
clipdel
if ! grep -q 'big-wm-tabbed-dock.Big-wm-tabbed-dock' "$clipt/WMState" &&
	grep -A3 'Name = "outro.Outro";' "$clipt/WMState" | grep -q 'Position = "0,3";' &&
	grep -q 'thunar.Thunar' "$clipt/WMState" && python3 -I tests/plistcheck.py --wings "$clipt/WMState"; then
	cp "$clipt/WMState.posto" "$clipt/WMState"
	clipdel
	grep -q 'big-wm-tabbed-dock.Big-wm-tabbed-dock' "$clipt/WMState" &&
		pass "Dock com Abas fora do Clip (uma vez; posto de volta pelo usuário, fica)" ||
		fail "big-wm-clip-add --remove tirou de novo um ícone posto pelo usuário"
else
	fail "big-wm-clip-add --remove: $(grep -n -A9 'Applications' "$clipt/WMState" | tr -d '\n' | head -c 600)"
fi
cp "$clipt/WMState" "$clipt/WMState.antes"
for args in "--remove so-o-nome" "outro.Outro outro"; do
	# shellcheck disable=SC2086 # as palavras de cada caso
	! BIGWM_WMSTATE="$clipt/WMState" BIGWM_CLIP_REMOVED="$clipt/removed" python3 -I session/lib/big-wm-clip-add \
		$args 2>/dev/null && cmp -s "$clipt/WMState" "$clipt/WMState.antes" ||
		fail "big-wm-clip-add $args não recusou (ou mexeu no WMState)"
done
grep -q 'big-wm-clip-add --remove big-wm-tabbed-dock' session/bin/startbigwm &&
	! grep -q 'big-wm-clip-add big-wm-tabbed-dock' session/bin/startbigwm ||
	fail "startbigwm ainda põe o Dock com Abas no Clip"
rm -rf "$clipt"

# 6b. big-wm-appmenu: menu Aplicativos a partir de .desktop falsos.
apps=$(mktemp -d)
mkdir -p "$apps/home/applications" "$apps/sys/applications"
desktop() { # diretório, id, conteúdo
	printf '[Desktop Entry]\nType=Application\n%b\n' "$3" >"$apps/$1/applications/$2.desktop"
}
desktop sys calc 'Name=Calculator\nName[pt_BR]=Calculadora\nExec=calc\nCategories=Utility;'
desktop sys hidden 'Name=Oculto\nExec=x\nNoDisplay=true\nCategories=Utility;'
desktop sys xfce 'Name=Sobre o Xfce\nExec=x\nOnlyShowIn=XFCE;\nCategories=Utility;'
desktop sys missing 'Name=Sem programa\nExec=x\nTryExec=/nao/existe\nCategories=Game;'
desktop sys web 'Name=WhatsApp\nExec=x\nCategories=Webapps;'
desktop sys conf 'Name=Ajustes\nExec=x\nCategories=System;Settings;'
desktop sys loose 'Name=Solto\nExec=x'
desktop sys over 'Name=Do sistema\nExec=x\nCategories=Office;'
desktop home over 'Name=Do usuário\nExec=x\nCategories=Office;'
# Marca da base fora do nome e o "Sistema e Distribuição" da BigCommunity fora do menu.
desktop sys tts 'Name=BigLinux Text to Speech\nName[pt_BR]=BigLinux Narrador de Texto\nExec=x\nCategories=Utility;'
desktop sys snap 'Name=Restauração de Snapshot BigLinux\nExec=x\nCategories=System;'
desktop sys org.bigcommunity.CommRelease 'Name=BigCommunity - Sistema e Distribuição\nExec=x\nCategories=System;'
# Um ID que termina em ".desktop" (o do Telegram) vai como nome de arquivo:
# "gtk-launch org.telegram.desktop" não acha o aplicativo.
desktop sys org.telegram.desktop 'Name=Telegram\nExec=x\nCategories=Network;'
# Já no menu raiz (Configurações > Preferências do Dock com Abas): não se repete
# em Aplicativos; o Buscar aplicativos continua mostrando.
desktop sys btdprefs 'Name=Preferências do Dock com Abas\nExec=x\nCategories=Settings;\nX-BigWM-RootMenu=true'
# IDs com espaço (atalhos do Steam), aspas, ";", "%" e "\": os dois
# gerenciadores rodam o comando do menu pelo sh -c, o Window Maker depois do
# ExpandOptions (misc.c: "\" escapa, "%" abre uma opção).
desktop home 'Streets of Rage 4' 'Name=Streets of Rage 4\nExec=x\nCategories=Game;'
desktop home "Tom's;touch x" 'Name=Aspas\nExec=x\nCategories=Game;'
desktop home 'Cem 100%s\n' 'Name=Cem\nExec=x\nCategories=Game;'
menu=$(HOME=$apps LANG=pt_BR.UTF-8 XDG_CURRENT_DESKTOP=WindowMaker XDG_DATA_HOME=$apps/home \
	XDG_DATA_DIRS=$apps/sys python3 -I session/bin/big-wm-appmenu --no-cache)
printf '%s\n' "$menu" >"$apps/menu.plist"
python3 -I tests/plistcheck.py --wings "$apps/menu.plist" || fail "big-wm-appmenu: plist inválido"
python3 -I -B - "$apps/menu.plist" <<'PY' || fail "big-wm-appmenu: ID do .desktop sem as aspas do sh e do ExpandOptions no gtk-launch"
import shlex, sys
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
loader = SourceFileLoader("plist", "session/lib/big-wm-plist")
plist = module_from_spec(spec_from_loader("plist", loader))
loader.exec_module(plist)
def expand_options(text):
    out, i = "", 0
    while i < len(text):
        if text[i] == "%":
            sys.exit(f"opção do ExpandOptions no comando: {text}")
        if text[i] == "\\":
            i += 1
            out += {"n": "\n", "r": "\r", "t": "\t"}.get(text[i], text[i])
        else:
            out += text[i]
        i += 1
    return out
commands = []
def walk(node):
    if isinstance(node, list):
        if len(node) == 3 and node[1] == "EXEC":
            commands.append(shlex.split(expand_options(node[2])))
        for n in node:
            walk(n)
walk(plist.loads(open(sys.argv[1], encoding="utf-8").read()))
want = [["big-wm-launch", "Streets of Rage 4"], ["big-wm-launch", "Tom's;touch x"], ["big-wm-launch", "Cem 100%s\\n"]]
sys.exit(0 if all(w in commands for w in want) else f"comandos: {commands}")
PY
expect() { grep -qF -- "$1" <<<"$menu" || fail "big-wm-appmenu: falta $1"; }
reject() { grep -qF -- "$1" <<<"$menu" && fail "big-wm-appmenu: não devia ter $1"; }
expect '"Aplicativos",'
expect '("Calculadora", EXEC, "big-wm-launch calc")'
expect '"Acessórios",'
expect '"Aplicativos web",'
expect '("Ajustes", EXEC, "big-wm-launch conf")'
expect '"Configurações",'
expect '"Outros",'
expect '"Do usuário"'
reject 'Oculto'
reject 'Xfce'
reject 'Sem programa'
reject 'Do sistema'
expect '("Narrador de Texto", EXEC, "big-wm-launch tts")'
expect '("Restauração de Snapshot", EXEC, "big-wm-launch snap")'
expect '("Telegram", EXEC, "big-wm-launch org.telegram.desktop.desktop")'
reject 'BigLinux'
reject 'BigCommunity'
reject 'Sistema e Distribuição'
reject 'Preferências do Dock com Abas'
[ "$(grep -n '"Outros"' <<<"$menu" | cut -d: -f1)" -gt "$(grep -n '"Escritório"' <<<"$menu" | cut -d: -f1)" ] ||
	fail "big-wm-appmenu: Outros deve ser a última categoria"
# Ajustes por ID só nas sessões Big WindowMaker (data/desktop-overrides, os do
# pacote, e ~/.config/big-wm/desktop-overrides, do usuário, que vencem):
# mpv, guvcview, rofi, scrcpy (console), HPLIP e UxPlay escondidos; ARandR só
# no X11 e wdisplays só no Wayland; "Ajustes gerais" com o nome do menu raiz
# e fora de Aplicativos (já está em Configurações), mas no Buscar
# aplicativos; um aplicativo escondido que o usuário traz de volta.
for id in mpv guvcview rofi rofi-theme-selector scrcpy scrcpy-console hplip hp-uiscan uxplay; do
	desktop sys "$id" "Name=App $id\nExec=x\nCategories=AudioVideo;"
done
desktop sys arandr 'Name=ARandR\nExec=x\nCategories=Settings;'
desktop sys network.cycles.wdisplays 'Name=Displays\nExec=x\nCategories=Settings;'
desktop sys br.com.biglinux-settings 'Name=General Adjustments\nName[pt_BR]=Ajustes gerais\nExec=x\nCategories=Settings;'
desktop sys br.com.biglinux.VideoPlayer 'Name=Big Video Player\nExec=x\nCategories=AudioVideo;'
desktop sys br.com.biglinux.bigcam 'Name=BigCam\nExec=x\nCategories=AudioVideo;'
mkdir -p "$apps/cfg/big-wm/desktop-overrides"
printf '[Desktop Entry]\nNoDisplay=false\n' >"$apps/cfg/big-wm/desktop-overrides/rofi.desktop"
ov_menu() { # sessão [opções]
	HOME=$apps LANG=pt_BR.UTF-8 XDG_CURRENT_DESKTOP=$1 XDG_DATA_HOME=$apps/home XDG_DATA_DIRS=$apps/sys \
		XDG_CONFIG_HOME=$apps/cfg BIGWM_DATADIR="$PWD/data" python3 -I session/bin/big-wm-appmenu --no-cache "${@:2}"
}
ov_x11=$(ov_menu WindowMaker)
ov_wl=$(ov_menu wlmaker --wlmaker)
for id in mpv guvcview rofi-theme-selector scrcpy scrcpy-console hplip hp-uiscan uxplay; do
	grep -qF "\"App $id\"" <<<"$ov_x11$ov_wl" && fail "big-wm-appmenu: $id devia estar escondido nas sessões"
done
grep -qF '"App rofi"' <<<"$ov_x11" || fail "big-wm-appmenu: o ajuste do usuário (NoDisplay=false) não trouxe o rofi de volta"
grep -qF '"Big Video Player"' <<<"$ov_x11" && grep -qF '"BigCam"' <<<"$ov_x11" ||
	fail "big-wm-appmenu: Big Video Player ou BigCam fora do menu"
grep -qF '"ARandR"' <<<"$ov_x11" && ! grep -qF '"ARandR"' <<<"$ov_wl" &&
	grep -qF '"Displays"' <<<"$ov_wl" && ! grep -qF '"Displays"' <<<"$ov_x11" ||
	fail "big-wm-appmenu: ARandR só no X11 e wdisplays só no Wayland"
grep -qF 'Ajustes gerais' <<<"$ov_x11$ov_wl" && fail "big-wm-appmenu: Ajustes gerais repetido em Aplicativos"
ov_launch=$(HOME=$apps LANG=pt_BR.UTF-8 XDG_CURRENT_DESKTOP=WindowMaker XDG_DATA_HOME=$apps/home \
	XDG_DATA_DIRS=$apps/sys XDG_CONFIG_HOME=$apps/cfg BIGWM_DATADIR="$PWD/data" \
	python3 -I session/bin/big-wm-launcher --print apps 2>/dev/null)
grep -qF 'Configurações do BigLinux' <<<"$ov_launch" && ! grep -qF 'App mpv' <<<"$ov_launch" ||
	fail "big-wm-launcher: sem Configurações do BigLinux ou com o mpv escondido"
# Ícones de reserva: a entrada que o usuário já tem para a classe (a do
# AshyTerm, com IgnoreDecorationChanges) ganha o Icon dentro dela; a que já
# tem Icon fica como está; uma classe sem entrada ganha uma nova.
python3 -I -B - <<'PY' || fail "big-wm-appmenu: Icon de reserva fora da entrada do usuário"
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
loader = SourceFileLoader("menu", "session/bin/big-wm-appmenu")
menu = module_from_spec(spec_from_loader("menu", loader))
loader.exec_module(menu)
text = '{\n  "*" = {Icon = "default.png";};\n  "org.communitybig.ashyterm" = {\n    IgnoreDecorationChanges = YES;\n  };\n  Thunar = {Icon = "user.png";};\n}\n'
entries = menu.user_attribute_entries(text)
assert entries["org.communitybig.ashyterm"][1] is None and entries["thunar"][1] == "user.png", entries
chosen = menu.user_attribute_entries('{Thunar = {Icon = "user.png"; AlwaysUserIcon = YES;}; xterm = {AlwaysUserIcon = NO;};}')
assert chosen["thunar"][1] == "" and chosen["xterm"][1] is None, chosen
out = menu.add_icon_attributes(text, entries, [("org.communitybig.ashyterm", "a.png"), ("calc", "c.png")])
assert out == '{\n  "*" = {Icon = "default.png";};\n  "org.communitybig.ashyterm" = { Icon = "a.png";\n    IgnoreDecorationChanges = YES;\n  };\n  Thunar = {Icon = "user.png";};\n  "calc" = {Icon = "c.png";};\n}\n', out
PY
# A cópia do ícone em ~/.cache/big-wm/icons segue o do pacote: um ícone trocado
# numa atualização a renova; sem mudança, ela não é refeita.
xvfb=${BIG_WM_TEST_XVFB:-$(command -v Xvfb || true)}
if [ -n "$xvfb" ] && python3 -I -c 'import gi; gi.require_version("Gtk", "3.0"); from gi.repository import Gtk' 2>/dev/null; then
	ic=$(mktemp -d)
	mkdir -p "$ic/home/GNUstep/Defaults" "$ic/share/applications"
	# Os decodificadores de imagem e os schemas do sistema, sem os aplicativos.
	ln -s /usr/share/{glycin-loaders,mime,glib-2.0,icons} "$ic/share/"
	printf '[Desktop Entry]\nType=Application\nName=Calc\nExec=true\nIcon=%s\nStartupWMClass=calc\nCategories=Utility;\n' \
		"$ic/calc.svg" >"$ic/share/applications/calc.desktop"
	tests/integration/xvfb -displayfd 3 -screen 0 320x240x24 -nolisten tcp -noreset 3>"$ic/display" >/dev/null 2>&1 &
	ic_x=$!
	for _ in $(seq 50); do [ -s "$ic/display" ] && break; sleep 0.1; done
	ic_icon() { # cor: troca o ícone, gera e diz a cor da cópia e a data dela
		[ -z "$1" ] || printf '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect width="64" height="64" fill="%s"/></svg>\n' "$1" >"$ic/calc.svg"
		env -u WAYLAND_DISPLAY -u XDG_CACHE_HOME -u XDG_CONFIG_HOME -u WMAKER_USER_ROOT GDK_BACKEND=x11 DISPLAY=":$(<"$ic/display")" \
			DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent GIO_USE_VFS=local HOME="$ic/home" XDG_CURRENT_DESKTOP=WindowMaker XDG_DATA_HOME="$ic/home/share" XDG_DATA_DIRS="$ic/share" \
			python3 -I session/bin/big-wm-appmenu --icons
		python3 -I - "$ic/home/.cache/big-wm/icons/$(printf %s "$ic/calc.svg" | sha1sum | cut -c1-16).png" <<'EOF'
import os, sys
import gi
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf
print(GdkPixbuf.Pixbuf.new_from_file(sys.argv[1]).get_pixels()[:3].hex(), os.stat(sys.argv[1]).st_ctime_ns)
EOF
	}
	# Uma conta de verdade: o arquivo fica entre os logins, e um nome em Latin-1
	# dele também.
	printf '{\n  "caf\xe9" = {NoTitlebar = YES;};\n}\n' >"$ic/home/GNUstep/Defaults/WMWindowAttributes"
	ic_old=$(ic_icon '#ff0000')
	ic_same=$(ic_icon '')
	ic_new=$(ic_icon '#0000ff')
	[ "${ic_old%% *}:${ic_new%% *}" = ff0000:0000ff ] ||
		fail "big-wm-appmenu --icons: o ícone trocado pelo pacote não chegou à cópia ($ic_old; $ic_new)"
	LC_ALL=C grep -qa $'"caf\xe9" = {NoTitlebar = YES;};' "$ic/home/GNUstep/Defaults/WMWindowAttributes" &&
		[ "$(LC_ALL=C grep -ca 'Icon = ' "$ic/home/GNUstep/Defaults/WMWindowAttributes")" -ge 1 ] ||
		fail "big-wm-appmenu --icons: WMWindowAttributes com um nome em Latin-1"
	[ "$ic_old" = "$ic_same" ] || fail "big-wm-appmenu --icons: refez a cópia de um ícone que não mudou"
	# O pacote muda o nome do ícone, e depois o ~/.cache é apagado: o
	# WMWindowAttributes continua com a cópia de antes, que segue o de agora.
	sed -i 's/calc\.svg/calc-2.svg/' "$ic/share/applications/calc.desktop"
	sed 's/#0000ff/#00ff00/' "$ic/calc.svg" >"$ic/calc-2.svg"
	ic_renamed=$(ic_icon '')
	rm -rf "$ic/home/.cache"
	ic_cleared=$(ic_icon '')
	[ "${ic_renamed%% *}:${ic_cleared%% *}" = 00ff00:00ff00 ] ||
		fail "big-wm-appmenu --icons: ícone de nome novo ou ~/.cache apagado ($ic_renamed; $ic_cleared)"
	kill "$ic_x" 2>/dev/null
	wait "$ic_x" 2>/dev/null
	rm -rf "$ic"
fi
# Os arquivos de ajuste: parciais, por ID, nunca com Exec (o .desktop
# original vale) e fora do XDG_DATA_DIRS.
for f in data/desktop-overrides/*.desktop; do
	head -n1 "$f" | grep -qx '\[Desktop Entry\]' && ! grep -q '^\(Exec\|TryExec\|Type\)=' "$f" ||
		fail "$f: ajuste deve ter só [Desktop Entry] e as chaves que mudam"
done
rm -f "$apps"/sys/applications/{mpv,guvcview,rofi,rofi-theme-selector,scrcpy,scrcpy-console,hplip,hp-uiscan,uxplay,arandr,network.cycles.wdisplays,br.com.biglinux-settings,br.com.biglinux.VideoPlayer,br.com.biglinux.bigcam}.desktop
# Mesmo menu no formato do wlmaker (GeneratePlistMenu do menu Wayland).
wlmenu=$(HOME=$apps LANG=pt_BR.UTF-8 XDG_CURRENT_DESKTOP=wlmaker XDG_DATA_HOME=$apps/home \
	XDG_DATA_DIRS=$apps/sys python3 -I session/bin/big-wm-appmenu --wlmaker --no-cache)
printf '%s\n' "$wlmenu" >"$apps/wlmenu.plist"
python3 -I tests/plistcheck.py "$apps/wlmenu.plist" || fail "big-wm-appmenu --wlmaker: plist inválido"
grep -qF '("Calculadora", ShellExecute, "big-wm-launch calc")' "$apps/wlmenu.plist" ||
	fail "big-wm-appmenu --wlmaker: item sem ShellExecute"
mkdir -p "$apps/home/GNUstep/Library/WindowMaker/Backgrounds"
: >"$apps/home/GNUstep/Library/WindowMaker/Backgrounds/praia.jpg"
HOME=$apps/home LANG=pt_BR.UTF-8 python3 -I session/bin/big-wm-appmenu --wlmaker --wallpapers >"$apps/wall.plist"
python3 -I tests/plistcheck.py "$apps/wall.plist" && grep -q '"praia", ShellExecute, "big-wm-wallpaper ' "$apps/wall.plist" ||
	fail "big-wm-appmenu --wallpapers"
# Dockapp X11 com .desktop sem NotShowIn (pacote antigo): fora de Aplicativos
# nas duas sessões (já está em Configurações > Dockapps); no Buscar
# aplicativos do X11, sim.
desktop sys wmusic 'Name=wmusic\nExec=wmusic\nCategories=AudioVideo;Audio;'
for d in WindowMaker wlmaker; do
	HOME=$apps LANG=pt_BR.UTF-8 XDG_CURRENT_DESKTOP=$d XDG_DATA_HOME=$apps/home XDG_DATA_DIRS=$apps/sys \
		python3 -I session/bin/big-wm-appmenu --no-cache --wlmaker >"$apps/menu-$d.plist"
done
grep -q 'wmusic' "$apps/menu-WindowMaker.plist" && fail "big-wm-appmenu: dockapp X11 (wmusic) repetido em Aplicativos"
HOME=$apps LANG=pt_BR.UTF-8 XDG_CURRENT_DESKTOP=WindowMaker XDG_DATA_HOME=$apps/home XDG_DATA_DIRS=$apps/sys \
	python3 -I session/bin/big-wm-launcher --print apps | grep -q '^wmusic' || fail "big-wm-launcher: wmusic sumiu do Buscar aplicativos do X11"
grep -q 'wmusic' "$apps/menu-wlmaker.plist" && fail "big-wm-appmenu: dockapp X11 (wmusic) no menu Wayland"
# big-wm-launcher: mesmos aplicativos e categorias do menu.
launcher() { HOME=$apps XDG_CACHE_HOME=$apps/cache XDG_CONFIG_HOME=$apps/config LANG=pt_BR.UTF-8 \
	XDG_CURRENT_DESKTOP=${2:-WindowMaker} XDG_DATA_HOME=$apps/home XDG_DATA_DIRS=$apps/sys \
	python3 -I session/bin/big-wm-launcher --print "$1"; }
launcher apps | grep -qx $'calc\tCalculadora\tUtility' || fail "big-wm-launcher: falta a Calculadora em Acessórios"
launcher apps | grep -q 'Oculto' && fail "big-wm-launcher: mostrou um NoDisplay"
launcher apps wlmaker | grep -q wmusic && fail "big-wm-launcher: dockapp X11 no Wayland"
# (Os .desktop do flatpak do sistema também entram: só as categorias dos falsos são certas.)
cats=$(launcher categories | cut -f2 | tr '\n' '|')
for c in Acessórios "Aplicativos web" Configurações Escritório; do
	[[ $cats == *"|$c|"* || $cats == "$c|"* ]] || fail "big-wm-launcher: falta a categoria $c ($cats)"
done
[[ $cats == *"|Outros|" ]] || fail "big-wm-launcher: Outros deve ser a última categoria ($cats)"
launcher Settings | grep -qx $'conf\tAjustes' || fail "big-wm-launcher: Ajustes fora de Configurações"
launcher Settings | grep -q '^btdprefs' || fail "big-wm-launcher: sem as Preferências do Dock com Abas"
# Busca: nome, descrição/palavras-chave e categoria, sem acento, em
# qualquer ordem; mais relevantes primeiro. Executar: sem shell, a não ser
# no modo shell explícito.
lsearch() { HOME=$apps XDG_CACHE_HOME=$apps/cache XDG_CONFIG_HOME=$apps/config LANG=pt_BR.UTF-8 \
	XDG_CURRENT_DESKTOP=WindowMaker XDG_DATA_HOME=$apps/home XDG_DATA_DIRS=$apps/sys \
	python3 -I session/bin/big-wm-launcher --search "$@" | cut -f1 | tr '\n' ' '; }
[[ "$(lsearch calc)" == "calc "* ]] || fail "big-wm-launcher --search calc: $(lsearch calc)"
[[ "$(lsearch CALCULADÓRA)" == "calc "* ]] || fail "big-wm-launcher --search sem acento/maiúsculas: $(lsearch CALCULADÓRA)"
[[ " $(lsearch acessorios) " == *" calc "* ]] || fail "big-wm-launcher --search pela categoria: $(lsearch acessorios)"
[ -z "$(lsearch calc zzzinexistente)" ] || fail "big-wm-launcher --search: todas as palavras devem aparecer"
lparse() { python3 -I session/bin/big-wm-launcher --parse "$1" "$2" | tr '\n' '|'; }
# shellcheck disable=SC2016 # $HOME literal de propósito: não pode ser expandido
lline='echo "a b" $HOME; rm x' lwant='echo|a b|$HOME;|rm|x|' lshell='echo $HOME' lwshell='/bin/sh|-c|echo $HOME|' 
[ "$(lparse direct "$lline")" = "$lwant" ] ||
	fail "big-wm-launcher --parse: interpretou como shell: $(lparse direct "$lline")"
[ "$(lparse direct 'echo "aberto')" = '<inválido>|' ] || fail "big-wm-launcher --parse: aspas abertas aceitas"
[ "$(lparse shell "$lshell")" = "$lwshell" ] || fail "big-wm-launcher --parse shell"
grep -q '"kb-cancel"' data/rofi/big-wm.rasi && grep -q 'button-close' data/rofi/big-wm.rasi ||
	fail "rofi: tema sem o botão de fechar"
# O rofi junta duas strings na mesma linha do tema: uma propriedade por linha.
grep -n '"[^"]*";[^"]*"' data/rofi/big-wm.rasi && fail "rofi: duas strings numa linha do tema"
# Recentes: os aplicativos abertos pelo big-wm-launch (o mais novo primeiro,
# sem repetir, só os ainda instalados), os arquivos e pastas recentes do GTK
# (só os locais que existem, sem os privados de um aplicativo) e os abertos
# mais de uma vez, do mais aberto ao menos; desligado, o
# big-wm-launch não guarda nada e o menu só oferece religar.
rec=$apps/recent
mkdir -p "$rec/bin" "$rec/data" "$rec/files/a" "$rec/files/b"
printf '#!/bin/sh\n' >"$rec/bin/gtk-launch"
chmod +x "$rec/bin/gtk-launch"
recenv() {
	env HOME="$rec" XDG_CONFIG_HOME="$rec/cfg" XDG_STATE_HOME="$rec/state" XDG_DATA_HOME="$rec/data" \
		XDG_DATA_DIRS="$apps/sys" LANG=pt_BR.UTF-8 PATH="$rec/bin:$PATH" "$@"
}
for id in calc removido org.telegram.desktop.desktop calc; do recenv session/bin/big-wm-launch "$id"; done
touch "$rec/files/a/nota.txt" "$rec/files/b/nota.txt" "$rec/files/a/com espaço.txt"
cat >"$rec/data/recently-used.xbel" <<XBEL
<?xml version="1.0" encoding="UTF-8"?>
<xbel version="1.0" xmlns:bookmark="http://www.freedesktop.org/standards/desktop-bookmarks">
<bookmark href="file://$rec/files/b/nota.txt" added="2026-12-01T10:00:00Z" modified="2026-12-01T10:00:00Z" visited="2026-12-01T10:00:00Z"/>
<bookmark href="file://$rec/files/a/com%20espa%C3%A7o.txt" added="2026-12-02T10:00:00Z" modified="2026-12-02T10:00:00Z" visited="2026-12-02T10:00:00Z"/>
<bookmark href="file://$rec/files/a/nota.txt" added="2026-12-01T09:00:00Z" modified="2026-12-01T09:00:00Z" visited="2026-12-03T10:00:00Z"/>
<bookmark href="file://$rec/files/sumiu.txt" added="2026-12-04T10:00:00Z" modified="2026-12-04T10:00:00Z" visited="2026-12-04T10:00:00Z"/>
<bookmark href="sftp://servidor/remoto.txt" added="2026-12-04T10:00:00Z" modified="2026-12-04T10:00:00Z" visited="2026-12-04T10:00:00Z"/>
<bookmark href="file://$rec/files/a" added="2026-12-04T10:00:00Z" modified="2026-12-04T10:00:00Z" visited="2026-12-04T10:00:00Z"><info><metadata owner="http://freedesktop.org"><bookmark:private/></metadata></info></bookmark>
</xbel>
XBEL
recenv python3 -I session/bin/big-wm-appmenu --recent >"$apps/recent.plist"
# Uma lista de recentes que não se lê (aqui, um diretório no lugar dela) não
# leva junto os aplicativos recentes.
mkdir -p "$rec/ilegivel/recently-used.xbel"
recenv XDG_DATA_HOME="$rec/ilegivel" python3 -I session/bin/big-wm-appmenu --recent 2>/dev/null |
	grep -q '"Aplicativos recentes"' || fail "big-wm-appmenu --recent: recently-used.xbel ilegível tirou o submenu"
python3 -I tests/plistcheck.py --wings "$apps/recent.plist" || fail "big-wm-appmenu --recent: plist inválido"
python3 -I -B - "$apps/recent.plist" "$rec" <<'PY' || fail "big-wm-appmenu --recent"
import sys
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
loader = SourceFileLoader("plist", "session/lib/big-wm-plist")
plist = module_from_spec(spec_from_loader("plist", loader))
loader.exec_module(plist)
rec = sys.argv[2]
got = plist.loads(open(sys.argv[1], encoding="utf-8").read())
want = ["Recentes",
        ["Aplicativos recentes",
         ["Calculadora", "EXEC", "big-wm-launch calc"],
         ["Telegram", "EXEC", "big-wm-launch org.telegram.desktop.desktop"]],
        ["Arquivos e pastas",
         ["nota.txt (a)", "EXEC", f"gio open file://{rec}/files/a/nota.txt"],
         ["com espaço.txt", "EXEC", f"gio open file://{rec}/files/a/com\\%20espa\\%C3\\%A7o.txt"],
         ["nota.txt (b)", "EXEC", f"gio open file://{rec}/files/b/nota.txt"]],
        ["Mais usados",
         ["Calculadora", "EXEC", "big-wm-launch calc"]],
        ["Limpar aplicativos recentes", "EXEC", "big-wm-appmenu --recent-clear"],
        ["Parar de lembrar itens recentes", "EXEC", "big-wm-appmenu --recent-remember off"]]
sys.exit(0 if got == want else f"{got}")
PY
# Mais usados: mais aberturas primeiro; no empate, o aberto por último; o
# desinstalado fica de fora mesmo aberto mais vezes.
printf '%s\n' calc web web calc conf conf conf removido removido >"$rec/state/big-wm/recent-apps"
recenv python3 -I session/bin/big-wm-appmenu --recent >"$apps/recent.plist"
python3 -I -B - "$apps/recent.plist" <<'PY' || fail "big-wm-appmenu --recent: ordem dos Mais usados"
import sys
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
loader = SourceFileLoader("plist", "session/lib/big-wm-plist")
plist = module_from_spec(spec_from_loader("plist", loader))
loader.exec_module(plist)
got = plist.loads(open(sys.argv[1], encoding="utf-8").read())
used = next(m for m in got[1:] if m[0] == "Mais usados")
names = [entry[0] for entry in used[1:]]
sys.exit(0 if names == ["Ajustes", "Calculadora", "WhatsApp"] else f"{names}")
PY
# Passadas 400 aberturas, o arquivo fica com as 200 últimas, a conta dos Mais usados.
for i in $(seq 401); do echo "app$i"; done >"$rec/state/big-wm/recent-apps"
recenv python3 -I session/bin/big-wm-appmenu --recent >/dev/null
[ "$(wc -l <"$rec/state/big-wm/recent-apps")" = 200 ] &&
	[ "$(head -n1 "$rec/state/big-wm/recent-apps")" = app202 ] &&
	[ "$(tail -n1 "$rec/state/big-wm/recent-apps")" = app401 ] ||
	fail "big-wm-appmenu --recent: recent-apps não ficou com as 200 últimas aberturas"
recenv python3 -I session/bin/big-wm-appmenu --recent-remember off
recenv session/bin/big-wm-launch outro
[ "$(stat -c %a "$rec/cfg/big-wm/recent.conf" "$rec/state/big-wm/recent-apps" | tr '\n' ' ')" = "600 600 " ] ||
	fail "big-wm-launch e --recent-remember: arquivos legíveis por outros usuários"
grep -q outro "$rec/state/big-wm/recent-apps" && fail "big-wm-launch guardou um aplicativo com os recentes desligados"
recent_off=$(recenv python3 -I session/bin/big-wm-appmenu --wlmaker --recent)
grep -qF '("Lembrar itens recentes", ShellExecute, "big-wm-appmenu --recent-remember on")' <<<"$recent_off" &&
	! grep -q -e big-wm-launch -e 'gio open' <<<"$recent_off" ||
	fail "big-wm-appmenu --recent desligado: $recent_off"
recenv python3 -I session/bin/big-wm-appmenu --recent-remember on
recenv python3 -I session/bin/big-wm-appmenu --recent-clear
recenv python3 -I session/bin/big-wm-appmenu --recent | grep -qF '("—", EXEC, "true")' ||
	fail "big-wm-appmenu --recent-clear: aplicativos recentes ficaram"
LANG=pt_BR.UTF-8 python3 -I session/bin/big-wm-appmenu --dockapps >"$apps/dockapps.plist"
python3 -I tests/plistcheck.py --wings "$apps/dockapps.plist" || fail "big-wm-appmenu --dockapps: plist inválido"
# Menu Dockapps do Wayland: os dockapps do X11 conferidos no XWayland só com
# ele (DISPLAY), com o backend X11 do GTK e o wmnet com -w; os olhos são o
# wlmeyes --dockapp (o wmeyes no XWayland não vê o ponteiro).
env -u DISPLAY LANG=pt_BR.UTF-8 python3 -I session/bin/big-wm-appmenu --wlmaker --dockapps >"$apps/wl-dockapps.plist"
env DISPLAY=:99 LANG=pt_BR.UTF-8 python3 -I session/bin/big-wm-appmenu --wlmaker --dockapps >"$apps/xwl-dockapps.plist"
python3 -I tests/plistcheck.py "$apps/wl-dockapps.plist" && python3 -I tests/plistcheck.py "$apps/xwl-dockapps.plist" ||
	fail "big-wm-appmenu --wlmaker --dockapps: plist inválido"
grep -q 'GDK_BACKEND=x11' "$apps/wl-dockapps.plist" &&
	fail "big-wm-appmenu --wlmaker --dockapps: dockapp do X11 sem o XWayland"
for x in wmcliphist wmshutdown; do
	if command -v "$x" >/dev/null; then
		grep -qF "\"env GDK_BACKEND=x11 BIG_WM_DOCKAPP_X11=1 $x\")" "$apps/xwl-dockapps.plist" ||
			fail "big-wm-appmenu --wlmaker --dockapps: sem $x pelo XWayland"
	fi
done
if command -v wmnet >/dev/null; then
	grep -qF '"wmnet -w")' "$apps/xwl-dockapps.plist" ||
		fail "big-wm-appmenu --wlmaker --dockapps: wmnet sem -w"
fi
grep -q 'wmeyes' "$apps/xwl-dockapps.plist" && fail "big-wm-appmenu --wlmaker --dockapps: wmeyes do X11 no Wayland"
# Paridade com o X11: todo dockapp do catálogo do X11 instalado está no menu
# do Wayland, ele ou o equivalente (bandeja, zonas, olhos); só o wmpager não.
python3 -I - "$apps/xwl-dockapps.plist" <<'PY' || fail "big-wm-appmenu --wlmaker --dockapps: falta dockapp do X11 no Wayland"
import os, shutil, sys
sys.dont_write_bytecode = True
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
os.environ["DISPLAY"] = ":99"
loader = SourceFileLoader("m", "session/bin/big-wm-appmenu")
m = module_from_spec(spec_from_loader("m", loader))
loader.exec_module(m)
menu = open(sys.argv[1], encoding="utf-8").read()
same = {"wmsystemtray": "big-wm-tray", "wmake-zones": "wmake-zones-wl", "wmeyes": "wlmeyes"}
missing = [d[1] for d in m.DOCKAPPS
           if d[1] != "wmpager" and m.dockapp_available(d[1], True) and shutil.which(same.get(d[1], d[1]))
           and d[1] not in m.BATTERY_DOCKAPPS and f"({same.get(d[1], d[1])})" not in menu]
print(*missing, file=sys.stderr)
sys.exit(1 if missing else 0)
PY
grep -F 'GDK_BACKEND=x11' "$apps/xwl-dockapps.plist" | grep -vqE '(wmcliphist|wmshutdown|minidock|minicontrol|wmudmount)"\)' &&
	fail "big-wm-appmenu --wlmaker --dockapps: GDK_BACKEND=x11 num dockapp que não é de GTK"
rm -rf "$apps"
pass big-wm-appmenu

# Painel de informações do Wayland (duplo clique no ladrilho principal do
# Dock, como o Info Panel do X11): a edição, os avisos de copyright e os
# créditos do Big WindowMaker Custom.
about=$(LANG=pt_BR.UTF-8 python3 -I session/bin/big-wm-about --text)
for want in "Big WindowMaker" "Baseado no BigLinux" "Window Maker Developers Team" "Philipp Kaeser" \
	"Copyleft 🄯 Rafael Ruscher" "Copyleft 🄯 Barnabé Di Kartola"; do
	grep -qF "$want" <<<"$about" || fail "big-wm-about: sem \"$want\""
done
grep -q 'InfoCommand = "/usr/bin/big-wm-about";' data/wlmaker/State.plist ||
	fail "State.plist: o duplo clique no ladrilho principal do Dock não abre o painel de informações"
grep -q '"big-wm-about")' data/wlmaker/RootMenu.plist.pt_BR || fail "menu Wayland sem o item Sobre"

# 6a9. Sun Type 6 USB e teclas multimídia: bloqueio único, volume e brilho
#      com programas de mentira, perfil novo e existente (tests/sun-type6).
for t in lock media profile; do
	if tests/sun-type6/$t.sh >"$TMPDIR/sun-$t.log" 2>&1; then
		pass "teclas especiais: $t ($(grep -c '^ok' "$TMPDIR/sun-$t.log") verificações)"
	else
		grep -v '^ok' "$TMPDIR/sun-$t.log" >&2
		fail "teclas especiais: $t (tests/sun-type6/$t.sh)"
	fi
done

# 6b0. big-wm-welcome: sessão, atalhos reais, preferências, primeiro login,
#      páginas e todas as cenas da ilustração (tests/welcome).
if python3 -I -m unittest discover -s tests/welcome -t tests/welcome >"${TMPDIR:-/tmp}/welcome-tests.log" 2>&1; then
	pass "big-wm-welcome ($(grep -o 'Ran [0-9]* tests' "${TMPDIR:-/tmp}/welcome-tests.log"))"
else
	cat "${TMPDIR:-/tmp}/welcome-tests.log" >&2
	fail "big-wm-welcome (tests/welcome)"
fi
if command -v msgfmt >/dev/null; then
	msgfmt -c --check-format -o /dev/null welcome/po/pt_BR.po 2>/dev/null ||
		fail "big-wm-welcome: tradução pt_BR inválida"
fi

# 6b1. big-wm-wprefs-sync: analisador de property lists, conversão do WPrefs
#      (inclusive arquivos gravados pelo próprio WPrefs) e mesclagem com a
#      configuração do wlmaker (tests/wprefs).
if python3 -I -m unittest discover -s tests/wprefs -t tests/wprefs >"${TMPDIR:-/tmp}/wprefs-tests.log" 2>&1; then
	pass "big-wm-wprefs-sync ($(grep -o 'Ran [0-9]* tests' "${TMPDIR:-/tmp}/wprefs-tests.log"))"
else
	cat "${TMPDIR:-/tmp}/wprefs-tests.log" >&2
	fail "big-wm-wprefs-sync (tests/wprefs)"
fi
rm -f "${TMPDIR:-/tmp}/wprefs-tests.log"
# O menu Wayland padrão chama o WPrefs e os estilos do Window Maker.
for m in data/wlmaker/RootMenu.plist data/wlmaker/RootMenu.plist.pt_BR; do
	grep -q 'ShellExecute, "WPrefs")' "$m" && grep -q 'big-wm-wprefs-sync --open-menu' "$m" ||
		fail "$m: falta o WPrefs ou Temas/Estilos"
done

# 6b2. big-wm-screenshot: grava em Capturas de tela nas duas sessões e, no
#      Wayland, o slurp não herda a entrada padrão (pelo menu do wlmaker ela
#      nunca termina e o slurp esperava para sempre).
shots=$(mktemp -d)
mkdir -p "$shots/GNUstep/Library/WindowMaker/Screenshots"
shot() { # sessão, modo
	# Funções exportadas: /tmp pode ser noexec, nada de programa falso no PATH.
	# shellcheck disable=SC2016 # o script entre aspas simples roda no bash -c
	# A ferramenta própria: com o Spectacle instalado, o padrão seria ele.
	env HOME="$shots" LANG=pt_BR.UTF-8 XDG_SESSION_TYPE="$1" BIG_WM_SCREENSHOT_TOOL=builtin bash -c '
		scrot() { printf png >"${!#}"; }
		grim() { printf png >"${!#}"; }
		slurp() { read -r -t 2 _; [ $? -gt 128 ] && { echo "slurp: entrada sem fim" >&2; return 1; }; echo "1,1 9x9"; }
		notify-send() { :; }
		sleep() { :; }
		export -f scrot grim slurp notify-send sleep
		exec bash session/bin/big-wm-screenshot "$1"' _ "$2" < <(command sleep 4)
}
for s in x11:full x11:window x11:area wayland:full wayland:window wayland:area; do
	rm -f "$shots"/GNUstep/Library/WindowMaker/Screenshots/*
	shot "${s%%:*}" "${s#*:}" && compgen -G "$shots/GNUstep/Library/WindowMaker/Screenshots/screenshot_*.png" >/dev/null ||
		fail "big-wm-screenshot $s: nenhuma captura gravada"
done
rm -rf "$shots"
bash session/bin/big-wm-screenshot >/dev/null 2>&1; [ $? = 2 ] || fail "big-wm-screenshot sem modo deve sair com 2"
pass "big-wm-screenshot (tela, janela e área nas duas sessões)"

# 6b3. big-wm-tray: segue a borda e os lançadores do Dock do wlmaker e
# repete o ladrilho do wmsystemtray (paginação, áreas de clique, balão).
# O script carrega sem GTK (o gi só é importado ao iniciar a bandeja).
tray=$(mktemp -d)
traypy() { python3 -I - "$@" <<'PY'
import sys
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
sys.dont_write_bytecode = True
loader = SourceFileLoader("big_wm_tray", "session/bin/big-wm-tray")
t = module_from_spec(spec_from_loader("big_wm_tray", loader))
loader.exec_module(t)
exec(sys.argv[1], {"t": t, "argv": sys.argv[2:]})
PY
}
traylayout() { traypy 'print(*t.dock_layout(argv[0]))' "$1"; }
[ "$(traylayout data/wlmaker/State.plist)" = "RIGHT TOP 0" ] || fail "big-wm-tray: Dock padrão lido errado: $(traylayout data/wlmaker/State.plist)"
sed -e 's/Edge = RIGHT;/Edge = LEFT;/' -e 's/Anchor = TOP;/Anchor = BOTTOM;/' data/wlmaker/State.plist >"$tray/s.plist"
[ "$(traylayout "$tray/s.plist")" = "LEFT BOTTOM 0" ] || fail "big-wm-tray: Dock arrastado lido errado: $(traylayout "$tray/s.plist")"
[ "$(traylayout "$tray/nao-existe")" = "RIGHT TOP 0" ] || fail "big-wm-tray: sem State.plist deve usar o padrão"
# Dockapps acoplados ao Dock (DockappTiles, gravado pelo wlmaker) contam
# como ladrilhos antes da bandeja; o nível do Dock (Lowered, AutoRaiseLower).
sed -e 's/^\(  Dock = {\)$/\1\n    DockappTiles = "2";\n    Lowered = Yes;/' data/wlmaker/State.plist >"$tray/d.plist"
[ "$(traylayout "$tray/d.plist")" = "RIGHT TOP 2" ] || fail "big-wm-tray: DockappTiles não somado: $(traylayout "$tray/d.plist")"
[ "$(traypy 'print(t.dock_level(argv[0]), t.dock_level(argv[1]))' "$tray/d.plist" data/wlmaker/State.plist)" = "normal top" ] ||
	fail "big-wm-tray: nível do Dock (Lowered)"
sed -i 's/Lowered = Yes;/AutoRaiseLower = YES;/' "$tray/d.plist"
[ "$(traypy 'print(t.dock_level(argv[0]))' "$tray/d.plist")" = auto ] || fail "big-wm-tray: nível do Dock (AutoRaiseLower)"
pass "big-wm-tray junto dos lançadores do Dock"

# A bandeja como dockapp adotado pelo wlmaker: a região de entrada (só os
# ícones e as setas: o resto do ladrilho arrasta e abre o menu do wlmaker),
# onde o wlmaker a pôs (Dockapps.plist), "Removed" (o autostart não a
# inicia) e "Ícones pequenos" das Configurações... do wlmaker. Uma gaveta
# no Dock conta como um lançador (os lançadores de dentro dela, não).
cat >"$tray/Dockapps.plist" <<'EOF2'
{
  Dock = (wlmcpugraph, "big-wm-tray");
  Order = (wlmcalclock);
  Removed = ("big-wm-tray", wlmclock);
}
EOF2
printf '{\n  SmallIcons = Yes;\n}\n' >"$tray/big-wm-tray.plist"
sed -e 's/^    Launchers = ();$/    Launchers = (\n      {Drawer = Yes; Id = 1; CommandLine = ""; Icon = "big-wm-drawer-56x56.png";\n        Launchers = ({CommandLine = a; Icon = b;}, {CommandLine = c; Icon = d;});});/' \
	data/wlmaker/State.plist >"$tray/g.plist"
traypy '
assert t.input_rects(2, 0, False) == [(8, 4, 24, 24), (32, 4, 24, 24), (4, 52, 15, 10), (45, 52, 15, 10)]
assert t.input_rects(0, 0, True) == [(4, 52, 15, 10), (45, 52, 15, 10)]
text = t.read_plist(argv[0])
assert t.dockapp_slot(text) == ("Dock", 1), t.dockapp_slot(text)
assert t.dockapp_slot("{ Order = (\"big-wm-tray\"); }") == ("Clip", 0)
assert t.dockapp_slot("{ Drawer.3 = (x, \"big-wm-tray\"); }") == ("Drawer.3", 1)
assert t.dockapp_slot(None) == ("Dock", 0)
# Lançadores e dockapps numa ordem só: a posição publicada pelo wlmaker
# (wlmaker-docks-<display>.plist); a ordem dos Dockapps.plist não basta.
layout = "{ Clip = { Gaps = (0); Positions = { wlmeyes = 1; }; }; Dock = { Gaps = (0, 2); Positions = { \"big-wm-tray\" = 3; wmclock = 2; }; }; }"
assert t.layout_slot(layout) == ("Dock", 3), t.layout_slot(layout)
assert t.layout_slot(layout, "wlmeyes") == ("Clip", 1)
assert t.layout_slot(layout, "outro") is None and t.layout_slot(None) is None
assert t.layout_main("{ Dock = { Main = \"1216,300\"; }; }", "Dock") == (1216, 300)
assert t.layout_main(layout, "Dock") is None and t.layout_main(None, "Clip") is None
# A chave AfterLaunchers (dicionários) não confunde as listas de ordem.
assert t.dockapp_slot("{ AfterLaunchers = { Dock = { \"big-wm-tray\" = 0; }; }; Dock = (wmclock, \"big-wm-tray\"); }") == ("Dock", 1)
assert t.removed(argv[0]) and not t.removed(argv[1] + "-nao-existe")
assert t.dock_layout(argv[2])[2] == 1, t.dock_layout(argv[2])
' "$tray/Dockapps.plist" "$tray/x" "$tray/g.plist" || fail "big-wm-tray: dockapp adotado (entrada, lugar, Removed, gaveta)"
mkdir -p "$tray/cfg/wlmaker" && cp "$tray/big-wm-tray.plist" "$tray/cfg/wlmaker/"
[ "$(XDG_CONFIG_HOME="$tray/cfg" traypy 'print(t.read_prefs()["small"])')" = True ] ||
	fail "big-wm-tray: Ícones pequenos das Configurações... do wlmaker"
if python3 -I -c 'from gi.repository import GLib' 2>/dev/null; then
	mkdir -p "$tray/cfg/big-wm"
	starts() { XDG_CONFIG_HOME="$tray/cfg" traypy 'print(t.starts_with_session())'; }
	[ "$(starts)" = True ] || fail "big-wm-tray: sem escolha gravada, inicia com a sessão"
	printf '[big-wm-tray]\nAutostart=false\n' >"$tray/cfg/big-wm/dockapps.ini"
	[ "$(starts)" = False ] || fail "big-wm-tray: \"Iniciar com a sessão\" desligado na Central de DockApps"
fi
# Ícones da bandeja: um símbolo rasterizado (preto sobre transparente) é
# recolorido pela máscara alfa na cor do modo; um ícone colorido ou cheio
# fica como veio (no automático); o estilo vem das preferências. Precisa do
# PyGObject com os typelibs da bandeja; sem eles, a verificação é pulada.
if ! python3 -I -c 'import gi
for ns, v in (("Gtk", "3.0"), ("GtkLayerShell", "0.1"), ("DbusmenuGtk3", "0.4")):
    gi.require_version(ns, v)' 2>/dev/null; then
	echo "aviso: PyGObject, gtk-layer-shell ou libdbusmenu-gtk3 ausente, cores da bandeja não verificadas" >&2
elif ! traypy '
t.load_gi()
from gi.repository import GdkPixbuf, GLib, Gdk
def pb(w, h, fn):
    data = bytearray()
    for y in range(h):
        for x in range(w):
            data += bytes(fn(x, y))
    return GdkPixbuf.Pixbuf.new_from_bytes(GLib.Bytes.new(bytes(data)), GdkPixbuf.Colorspace.RGB, True, 8, w, h, w * 4)
glyph = pb(16, 16, lambda x, y: (10, 10, 10, 255) if 4 <= x < 12 and 6 <= y < 10 else (0, 0, 0, 0))
color = pb(16, 16, lambda x, y: (220, 40, 40, 255) if 2 <= x < 14 and 2 <= y < 14 else (0, 0, 0, 0))
full = pb(16, 16, lambda x, y: (90, 90, 90, 255))
assert t.glyph_like(glyph), "símbolo rasterizado"
assert not t.glyph_like(color), "ícone colorido"
assert not t.glyph_like(full), "ícone cheio"
fg = Gdk.RGBA(); fg.parse("#e6e6e6")
out = t.recolor(glyph, fg)
px = out.get_pixels()
assert px[(8 * 16 + 6) * 4:(8 * 16 + 6) * 4 + 4] == bytes([230, 230, 230, 255]), "cor do modo escuro"
assert px[3] == 0, "transparência preservada"
'; then
	fail "big-wm-tray: normalização dos ícones (símbolo rasterizado, colorido, cheio)"
fi
mkdir -p "$tray/cfg2/big-wm"
printf 'icons=monochrome\nsmall=false\n' >"$tray/cfg2/big-wm/tray.conf"
[ "$(XDG_CONFIG_HOME="$tray/cfg2" traypy 'print(t.read_prefs(argv[0])["icons"])' "$tray/cfg2/big-wm/tray.conf")" = monochrome ] ||
	fail "big-wm-tray: estilo dos ícones nas preferências"
grep -q '^Exec=.*big-wm-tray --autostart$' session/autostart-wayland/big-wm-wayland-tray.desktop ||
	fail "big-wm-tray: o autostart deve passar --autostart (respeita Removed)"
sed -n '/^  Dock = {$/,/^  };$/p' data/wlmaker/State.plist | tr -d ' \n' |
	grep -qF 'Dockapps=("big-wm-clock-calendar",wmcpuload,wmmemload,wmnet,wmusic,wmpulsemixer,wmshutdown,"big-wm-tray");Launchers=();' ||
	fail "State.plist: Dock com Relógio e Calendário, CPU, memória, rede, música, volume, desligar e a bandeja, sem lançadores"
# Clip: os olhos na primeira célula livre (0,1), os lançadores logo abaixo
# (0,2 a 0,5) e os outros dockapps depois deles.
sed -n '/^  Clip = {$/,/^  };$/p' data/wlmaker/State.plist | tr -d ' \n' | grep -v '^//' |
	grep -qF 'Dockapps=(wlmeyes,wmcliphist,"wmake-zones-wl","big-wm-tabbed-dock-dockapp",' ||
	fail "State.plist: ordem dos dockapps do Clip"
[ "$(sed -n '/^  Clip = {$/,/^  };$/p' data/wlmaker/State.plist | sed -n 's/^ *\(AppID\|Cell\) = "\(.*\)";$/\2/p' | paste -sd' ')" = \
	"firefox 0,2 big-wm-fileviewer 0,3 org.communitybig.ashyterm 0,4 rofi 0,5" ] ||
	fail "State.plist: lançadores do Clip (navegador, arquivos, terminal, aplicativos) nas células 0,2 a 0,5"
grep -q 'Name = "wmake-zones.DockApp";' data/GNUstep/Defaults/WMState ||
	fail "WMState: o ladrilho do wmake-zones no Clip do X11"

# Dockapps padrão (wmcliphist, wmshutdown, wmeyes) numa conta com o Dock
# anterior, que não os tinha: entram no Dock uma vez,
# na primeira posição livre, com o WM_CLASS que o Window Maker casa com o
# programa; sem cópia de quem já está no Clip; quem o usuário tirou não
# volta; Dock cheio (a coluna passa da tela) fica de fora, sem marca.
dk=$(mktemp -d)
mkdir -p "$dk/bin" "$dk/d" "$dk/cfg"
for c in wmcliphist wmshutdown wmeyes wmake-zones; do printf '#!/bin/sh\n' >"$dk/bin/$c"; done
# shellcheck disable=SC2016 # o $DK_HEIGHT é do xwininfo falso, não daqui
printf '#!/bin/sh\necho "  Height: ${DK_HEIGHT:-1080}"\n' >"$dk/bin/xwininfo"
chmod +x "$dk"/bin/*
git show b274d12:data/GNUstep/Defaults/WMState >"$dk/WMState.antes"
dock_run() {
	# shellcheck disable=SC2016
	PATH=$dk/bin:$PATH config_home=$dk/cfg bash -c '
		log() { :; }
		eval "$(sed -n "/^dock_add_once()/,/^}/p; /^migrate_wmake_zones_dock()/,/^}/p; /^migrate_default_dockapps()/,/^}/p" session/bin/big-wm-firstrun)"
		migrate_wmake_zones_dock "$1"; migrate_default_dockapps "$1"' _ "$dk/d"
}
cp "$dk/WMState.antes" "$dk/d/WMState"
dock_run
dock_run
for n in wmcliphist.Wmcliphist wmshutdown.Wmshutdown wmeyes.WMeyes; do
	[ "$(grep -c "Name = \"$n\";" "$dk/d/WMState")" = 1 ] || fail "Dock padrão: $n deve entrar uma vez"
done
grep -A1 'Name = "wmeyes.WMeyes";' "$dk/d/WMState" | grep -q 'Command = "wmeyes -w";' ||
	fail "Dock padrão: wmeyes no modo dockapp (-w)"
[ "$(awk '/^  Dock = \{$/ { d = 1 } /^  \};$/ { d = 0 } d' "$dk/d/WMState" | grep -o 'Position = "0,[0-9]*";' | sort | uniq -d)" = "" ] ||
	fail "Dock padrão: duas peças na mesma posição"
python3 tests/plistcheck.py --wings "$dk/d/WMState" >/dev/null 2>&1 || fail "Dock padrão: WMState inválido"
# O usuário tira o wmeyes: não volta.
python3 -I - "$dk/d/WMState" <<-'EOP'
	import re, sys
	p = sys.argv[1]; t = open(p).read()
	t = re.sub(r',\n      \{\n        Name = "wmeyes\.WMeyes";.*?\n      \}', '', t, flags=re.S)
	open(p, "w").write(t)
EOP
dock_run
grep -q 'wmeyes' "$dk/d/WMState" && fail "Dock padrão: o wmeyes tirado pelo usuário voltou"
# Conta antiga com o wmcliphist no Clip: o Dock não ganha outro.
rm -f "$dk"/cfg/big-wm/dock-*
cp "$dk/WMState.antes" "$dk/d/WMState"
sed -i 's|            Name = "big-wm-fileviewer.Big-wm-fileviewer";|            Name = wmcliphist.Wmcliphist;|' "$dk/d/WMState"
dock_run
[ "$(grep -c 'wmcliphist.Wmcliphist' "$dk/d/WMState")" = 1 ] || fail "Dock padrão: wmcliphist duplicado (já estava no Clip)"
# Tela de 720 linhas: a coluna já vai até a posição 9 (controlador do Dock
# com Abas acima da bandeja, volume e música abaixo); cabe só a 10.
rm -f "$dk"/cfg/big-wm/dock-*
cp "$dk/WMState.antes" "$dk/d/WMState"
DK_HEIGHT=720 dock_run
grep -q 'wmcliphist.Wmcliphist' "$dk/d/WMState" && ! grep -q 'wmshutdown\|wmeyes' "$dk/d/WMState" &&
	[ ! -e "$dk/cfg/big-wm/dock-wmshutdown" ] ||
	fail "Dock padrão: numa tela de 720 linhas só o primeiro cabe (e os outros ficam sem marca)"
rm -rf "$dk"
python3 tests/plistcheck.py --wings data/GNUstep/Defaults/WMState >/dev/null 2>&1 ||
	fail "WMState: proplist válido (um nome com hífen sem aspas quebra o Dock inteiro)"
pass "big-wm-tray: dockapp adotado pelo wlmaker (arrastar, Removed, Configurações...)"

traypy '
# Paginação do wmsystemtray: 4 ícones de 24 (ou 9 de 16) por página, "1/1"
# mesmo sem ícones, número em x=24 (19 a partir da página 10).
assert [t.page_count(n, 4) for n in (0, 1, 4, 5, 8, 9)] == [1, 1, 1, 2, 2, 3]
assert t.page_count(10, 9) == 2
assert t.page_slots(5, 0, False) == [(0, 8, 4), (1, 32, 4), (2, 8, 28), (3, 32, 28)]
assert t.page_slots(5, 1, False) == [(4, 8, 4)]
assert [s[1:] for s in t.page_slots(9, 0, True)][-1] == (40, 36)
assert t.page_label(0, 1) == ("1/1", 24) and t.page_label(9, 12) == ("10/12", 19)
# Áreas de clique: setas (ButtonPress do wmsystemtray), barra, ícones, borda.
assert t.hit_test(10, 56, 5, 0, False) == ("left",) and t.hit_test(50, 56, 5, 0, False) == ("right",)
assert t.hit_test(30, 56, 5, 0, False) == ("bar",) and t.hit_test(1, 30, 5, 0, False) == ("frame",)
assert t.hit_test(9, 5, 5, 1, False) == ("icon", 4) and t.hit_test(40, 40, 5, 1, False) == ("frame",)
# Setas e fonte iguais às do wmsystemtray: XPM 30x30, glifos 5x8.
assert len(t.ARROWS_XPM) == 30 and {len(r) for r in t.ARROWS_XPM} == {30}
assert set("".join(t.ARROWS_XPM)) <= set(t.ARROWS_XPM_COLORS)
assert all(len(g.split("|")) == 8 and {len(r) for r in g.split("|")} == {5} for g in t.FONT_5X8.values())
# Ladrilho no lugar certo e balão do Window Maker para dentro da tela.
# Um ladrilho do Dock a cada 64 px mais a margem do tema (1 px): depois do
# quadrado principal e de dois lançadores, a bandeja começa em 3 × 65.
assert t.tile_origin("RIGHT", "TOP", 2, 1280, 800) == (1216, 195)
assert t.tile_origin("BOTTOM", "LEFT", 2, 1280, 800) == (195, 736)
assert t.tile_origin("RIGHT", "TOP", 3, 1280, 800, 0) == (1216, 256)
# Um Dock arrastado: a partir de onde o quadrado principal está.
assert t.tile_origin("RIGHT", "TOP", 2, 1280, 800, 1, (1216, 300)) == (1216, 495)
assert t.tile_origin("BOTTOM", "RIGHT", 0, 1280, 800, 1, (900, 736)) == (835, 736)
assert t.tile_style("data/wlmaker/Theme.plist")["margin"] == 1
w, h, right, below, bx, by = t.balloon_geometry(100, 2, 15, (1216, 192, 64, 64), (1280, 800))
assert right and not below and bx + w == 1216 + 32 and by + h + t.BALLOON_SPACE == 192
w, h, right, below, bx, by = t.balloon_geometry(50, 1, 15, (0, 0, 64, 64), (1280, 800))
assert not right and below and bx == 32 and by == 63
# Texto do balão: ToolTip, senão Title, senão Id.
assert t.item_label({"ToolTip": ("i", [], "Pamac", "<b>4</b> atualizações"), "Title": "x"}) == "Pamac\n4 atualizações"
assert t.item_label({"Title": "Rede", "Id": "nm-applet"}) == "Rede" and t.item_label({"Id": "a"}) == "a"
# Fundo dos ladrilhos do Dock nos dois modos (Theme.plist e Theme-Dark.plist).
light = t.tile_style("data/wlmaker/Theme.plist")
dark = t.tile_style("data/wlmaker/Theme-Dark.plist", "dark")
assert (light["type"], light["from"], light["to"], light["bezel"]) == ("DGRADIENT", (0xa6, 0xa6, 0xb6, 255), (0x51, 0x55, 0x61, 255), 2)
assert (dark["from"], dark["to"]) == ((0x5c, 0x5c, 0x64, 255), (0x1c, 0x1c, 0x22, 255))
assert t.PALETTE["dark"]["from"] == dark["from"] and t.PALETTE["light"]["from"] == light["from"]
assert t.tile_style(None, "dark")["from"] == dark["from"]
' || fail "big-wm-tray: paginação, áreas de clique ou aparência do ladrilho"

# Modo claro/escuro e o tema do Dock: o par do Big WindowMaker segue o modo;
# um ThemeFile do usuário vale nos dois.
mkdir -p "$tray/cfg/big-wm" "$tray/cfg/wlmaker" "$tray/data/wlmaker"
cp data/wlmaker/Theme.plist data/wlmaker/Theme-Dark.plist "$tray/data/wlmaker/"
echo "{ ThemeFile = \"$tray/data/wlmaker/Theme.plist\"; }" >"$tray/cfg/wlmaker/Config.plist"
trayenv() { XDG_CONFIG_HOME=$tray/cfg BIGWM_DATADIR=$tray/data traypy "$@"; }
[ "$(trayenv 'print(t.theme_mode())')" = light ] || fail "big-wm-tray: sem ~/.config/big-wm/theme deve ser claro"
echo dark >"$tray/cfg/big-wm/theme"
[ "$(trayenv 'print(t.theme_mode(), t.theme_path(t.theme_mode()))')" = "dark $tray/data/wlmaker/Theme-Dark.plist" ] ||
	fail "big-wm-tray: modo escuro deve usar o Theme-Dark.plist"
cp data/wlmaker/Theme.plist "$tray/meu.plist"
echo "{ ThemeFile = \"$tray/meu.plist\"; }" >"$tray/cfg/wlmaker/Config.plist"
[ "$(trayenv 'print(t.theme_path("dark"))')" = "$tray/meu.plist" ] || fail "big-wm-tray: ThemeFile do usuário deve valer"
# Theme.plist gerado pelo big-wm-wprefs-sync (aparência do WPrefs sobre o
# tema do modo): é o que o Dock usa, regerado a cada troca de modo.
sed '1i // Tema do wlmaker. Gerado pelo big-wm-wprefs-sync a partir do tema padrão' data/wlmaker/Theme-Dark.plist >"$tray/cfg/wlmaker/Theme.plist"
echo "{ ThemeFile = \"$tray/cfg/wlmaker/Theme.plist\"; }" >"$tray/cfg/wlmaker/Config.plist"
[ "$(trayenv 'p = t.theme_path("dark"); print(p, "#%02x%02x%02x" % t.tile_style(p, "dark")["from"][:3])')" = "$tray/cfg/wlmaker/Theme.plist #5c5c64" ] ||
	fail "big-wm-tray: tema gerado pelo big-wm-wprefs-sync"
printf 'small=true\nfgcolor=#ffffff\n' >"$tray/cfg/big-wm/tray"
[ "$(trayenv 'p = t.read_prefs(); print(p["small"], p["fgcolor"])')" = "True #ffffff" ] || fail "big-wm-tray: preferências"
rm -rf "$tray"
pass "big-wm-tray: ladrilho do wmsystemtray (paginação, setas, balão, modo escuro)"

# Bandeja do Dock no X11: número da página claro no modo escuro, a cor do
# usuário (-c) sempre vale.
st=$(mktemp -d)
mkdir -p "$st/cfg/big-wm"
stray() { BIGWM_DRY_RUN=1 XDG_CONFIG_HOME=$st/cfg BIGWM_LIBDIR=session/lib bash session/bin/big-wm-systemtray "$@"; }
[ "$(stray)" = wmsystemtray ] || fail "big-wm-systemtray: modo claro deve usar a cor padrão"
echo dark >"$st/cfg/big-wm/theme"
[ "$(stray -v)" = "wmsystemtray -c #e6e6e6 -v" ] || fail "big-wm-systemtray: modo escuro sem o texto claro: $(stray -v)"
[ "$(stray -c red)" = "wmsystemtray -c red" ] || fail "big-wm-systemtray: cor do usuário deve valer"
[ "$(stray --command dark)" = "wmsystemtray -c #e6e6e6" ] && [ "$(stray --command light)" = wmsystemtray ] ||
	fail "big-wm-systemtray --command"
rm -rf "$st"
pass "big-wm-systemtray (bandeja do X11 legível no modo escuro)"

# 6b4. Aplicativos de terceiros que falhavam calados (HPLIP sem PyQt5, scrcpy
#      sem aparelho, UxPlay sem Avahi/firewall): leitura do adb, do ufw e das
#      conexões do uxplay (tests/apps.py, sem tela).
if python3 -c 'import gi; gi.require_version("Gtk", "3.0")' 2>/dev/null; then
	if env -u DISPLAY -u WAYLAND_DISPLAY python3 -I tests/apps.py; then
		pass "wrappers de aplicativos (scrcpy, AirPlay, HP)"
	else
		fail "wrappers de aplicativos (scrcpy, AirPlay, HP)"
	fi
else
	echo "aviso: sem GTK 3 (gi), tests/apps.py pulado" >&2
fi
# Configurar rede... e Fechar as portas do AirPlay (big-wm-airplay-setup,
# pelo pkexec): sem root recusa; como root (uid 0 num namespace de usuário),
# recusa a palavra desconhecida antes de agir, libera o perfil UxPlay só para
# as redes privadas das interfaces Ethernet e Wi-Fi com rota padrão, trocando as
# regras do UxPlay que já havia (a ponte do
# Docker, a VPN com a rota padrão e uma rede pública não) e apaga só as
# regras do UxPlay, também as das portas com o comentário UxPlay (versões
# anteriores). O systemctl, o ufw e o ip falsos anotam cada chamada.
as=$(mktemp -d)
mkdir "$as/bin"
printf '#!/bin/sh\necho "systemctl $*" >>"%s/chamadas"\n' "$as" >"$as/bin/systemctl"
cat >"$as/bin/ufw" <<EOF
#!/bin/sh
echo "ufw \$*" >>"$as/chamadas"
[ "\$*" = "show added" ] && printf '%s\n' "Added user rules (see 'ufw status' for running firewall):" \
	'ufw allow 22/tcp' 'ufw allow UxPlay' 'ufw allow from 192.168.0.0/24 to any app UxPlay' \
	"ufw allow 7000:7001/tcp comment 'UxPlay'" "ufw allow 7011/udp comment 'UxPlay'" "ufw allow 8080/tcp comment 'web'"
exit 0
EOF
cat >"$as/bin/ip" <<'EOF'
#!/bin/sh
case "$*" in
"-o route show default") printf '%s\n' 'default via 192.168.0.1 dev enp1s0 proto dhcp src 192.168.0.5 metric 100' \
	'default dev tun0 scope link metric 50' 'default via 200.150.1.1 dev wlan0 proto dhcp metric 600' ;;
"-o -4 route show proto kernel scope link dev enp1s0") echo '192.168.0.0/24 proto kernel scope link src 192.168.0.5' ;;
"-o -4 route show proto kernel scope link dev docker0") echo '172.17.0.0/16 proto kernel scope link src 172.17.0.1' ;;
"-o -4 route show proto kernel scope link dev tun0") echo '10.8.0.0/24 proto kernel scope link src 10.8.0.6' ;;
"-o -4 route show proto kernel scope link dev wlan0") echo '200.150.1.0/24 proto kernel scope link src 200.150.1.7' ;;
"-o -6 route show proto kernel dev enp1s0") printf '%s\n' 'fe80::/64 metric 1024 pref medium' '2804:14c:5b81:1::/64 metric 100' \
	'fd12:3456:789a:1::/64 metric 100' ;;
esac
EOF
for dev_tipo in enp1s0:1 docker0:1 wlan0:1 tun0:65534; do
	mkdir -p "$as/net/${dev_tipo%:*}"
	echo "${dev_tipo#*:}" >"$as/net/${dev_tipo%:*}/type"
done
chmod +x "$as/bin/systemctl" "$as/bin/ufw" "$as/bin/ip"
echo IPV6=yes >"$as/ufw-default"
setup() { PATH="$as/bin:$PATH" BIG_WM_UFW_DEFAULT="$as/ufw-default" BIG_WM_SYS_NET="$as/net" "$@" bash session/lib/big-wm-airplay-setup "${words[@]}"; }
words=(avahi firewall)
setup env 2>/dev/null
[ $? = 1 ] && [ ! -e "$as/chamadas" ] || fail "big-wm-airplay-setup: agiu sem root"
if unshare -r true 2>/dev/null; then
	words=(avahi qualquer)
	setup unshare -r 2>/dev/null
	[ $? = 2 ] && [ ! -e "$as/chamadas" ] || fail "big-wm-airplay-setup: agiu antes de recusar uma palavra desconhecida"
	words=(avahi)
	setup unshare -r
	[ "$(cat "$as/chamadas")" = "systemctl enable --now avahi-daemon.service" ] ||
		fail "big-wm-airplay-setup avahi: $(cat "$as/chamadas")"
	rm "$as/chamadas"
	words=(firewall)
	setup unshare -r
	[ "$(grep -v -e '^ufw app info' -e '^ufw show added' "$as/chamadas")" = "$(printf '%s\n' \
		'ufw --force delete allow UxPlay' \
		'ufw --force delete allow from 192.168.0.0/24 to any app UxPlay' \
		'ufw --force delete allow 7000:7001/tcp' \
		'ufw --force delete allow 7011/udp' \
		'ufw allow from 192.168.0.0/24 to any app UxPlay' \
		'ufw allow from fd12:3456:789a:1::/64 to any app UxPlay' \
		'ufw allow from fe80::/64 to any app UxPlay')" ] ||
		fail "big-wm-airplay-setup firewall: $(cat "$as/chamadas")"
	rm "$as/chamadas"
	words=(firewall-off)
	setup unshare -r
	[ "$(grep -v '^ufw show added' "$as/chamadas")" = "$(printf '%s\n' \
		'ufw --force delete allow UxPlay' \
		'ufw --force delete allow from 192.168.0.0/24 to any app UxPlay' \
		'ufw --force delete allow 7000:7001/tcp' \
		'ufw --force delete allow 7011/udp')" ] ||
		fail "big-wm-airplay-setup firewall-off: $(cat "$as/chamadas")"
else
	echo "aviso: sem namespace de usuário (unshare -r), big-wm-airplay-setup como root pulado" >&2
fi
rm -rf "$as"
pass "big-wm-airplay-setup: recusa sem root e palavras desconhecidas; portas só para a rede local privada, e fechadas"
# O microfone na bandeja (big-wm-mic-tray, em C, do make install acima) com
# CLI, wpctl e pactl falsos num dbus-daemon próprio: estado, item, menu.
if out=$(env -u DBUS_SESSION_BUS_ADDRESS -u DISPLAY -u WAYLAND_DISPLAY timeout -k 5 120 \
	python3 -I -W ignore tests/mic-tray/test_mic_tray.py 2>&1 </dev/null); then
	pass "big-wm-mic-tray: status do biglinux-microphone-cli e do wpctl, item, menu, pactl subscribe, uma instância"
else
	fail "big-wm-mic-tray: $(tail -n 20 <<<"$out")"
fi
for f in data/applications/org.bigwindowmaker.*.desktop session/autostart/big-wm-mic-tray.desktop; do
	grep -qx 'OnlyShowIn=WindowMaker;wlmaker;' "$f" || fail "$f: só nas sessões Big WindowMaker"
done

# 6c. Autostarts cortados só nas sessões Big WindowMaker. Sem sessão do
# logind: a de quem roda os testes não entra na conta.
# shellcheck disable=SC2016 # expandido pelo bash -c
cond() { env -i PATH="$PATH" XDG_CURRENT_DESKTOP="$1" XDG_SESSION_TYPE="${3:-x11}" bash -c \
	'loginctl() { :; }; . session/lib/big-wm-autostart-condition "$1"' _ "$2"; }
cond KDE plasma || fail "autostart: outro ambiente não pode ser afetado"
cond XFCE bluetooth || fail "autostart: outro ambiente não pode ser afetado (bluetooth)"
cond WindowMaker plasma && fail "autostart: big-preload-user deve ser pulado"
# O Sound Switcher Indicator fica na bandeja das duas sessões: sem drop-in.
compgen -G 'session/systemd/autostart-conditions/*sound*' >/dev/null &&
	fail "autostart: indicator-sound-switcher não pode ser cortado"
# picom.desktop: nas sessões Big WindowMaker o picom é o big-wm-picom.desktop
# (OnlyShowIn=WindowMaker); nos outros desktops, o do pacote, com os
# argumentos dele (nenhum drop-in troca o ExecStart da unidade).
cond WindowMaker picom && fail "autostart: picom.desktop em dobro na sessão X11"
cond wlmaker picom wayland && fail "autostart: picom não pode subir na sessão Wayland"
cond KDE picom || fail "autostart: o picom.desktop do Plasma não pode ser cortado"
grep -qx 'OnlyShowIn=WindowMaker;' session/autostart/big-wm-picom.desktop &&
	grep -qx 'Exec=/usr/lib/big-wm/big-wm-picom' session/autostart/big-wm-picom.desktop ||
	fail "autostart: big-wm-picom.desktop fora da sessão X11 do Window Maker"
grep -q '^ExecStart' session/autostart/app-picom-condition.conf &&
	fail "autostart: o drop-in do picom.desktop troca o ExecStart dos outros desktops"
cond WindowMaker qt-theme-sync && fail "autostart: sync-gnome-theme-to-qt trocaria o QTStep"
cond wlmaker qt-theme-sync wayland && fail "autostart: sync-gnome-theme-to-qt trocaria o QTStep (Wayland)"
# Antes da sessão (default.target): vale o Desktop da sessão do logind.
# shellcheck disable=SC2016 # expandido pelo bash -c
logind_cond() { env -i PATH="$PATH" FAKE_DESKTOP="$1" FAKE_STATE="${2:-active}" bash -c \
	'loginctl() { case $1 in show-user) echo 7 ;; show-session) printf "Desktop=%s\nState=%s\n" "$FAKE_DESKTOP" "$FAKE_STATE" ;; esac; }
	. session/lib/big-wm-autostart-condition qt-theme-sync'; }
logind_cond big-wm && fail "autostart: sync-gnome-theme-to-qt no login do big-wm"
logind_cond big-wm-wayland && fail "autostart: sync-gnome-theme-to-qt no login do big-wm-wayland"
# O wdm (o gerenciador da ISO) grava o primeiro DesktopNames da sessão.
logind_cond WindowMaker && fail "autostart: sync-gnome-theme-to-qt no login do X11 pelo wdm"
logind_cond wlmaker && fail "autostart: sync-gnome-theme-to-qt no login do Wayland pelo wdm"
logind_cond plasma || fail "autostart: sync-gnome-theme-to-qt deve rodar no Plasma"
# Uma sessão Big WindowMaker encerrando (KillUserProcesses=no) não vale para
# o login seguinte no Plasma; uma aberta em outro terminal (online) vale, e
# a deste login ainda abrindo (opening, o job do scope pendente) também.
logind_cond big-wm closing || fail "autostart: sessão Big WindowMaker encerrando cortou o sync-gnome-theme-to-qt"
logind_cond WindowMaker online && fail "autostart: sync-gnome-theme-to-qt com uma sessão Big WindowMaker aberta"
logind_cond WindowMaker opening && fail "autostart: sync-gnome-theme-to-qt no login do Big WindowMaker ainda abrindo"
cond GNOME qt-theme-sync || fail "autostart: sync-gnome-theme-to-qt deve rodar no GNOME"
# pamac: só o pamac-tray.service (com o atraso), nenhum autostart a mais.
cond WindowMaker pamac-servico && fail "autostart: pamac-tray em dobro no X11"
cond wlmaker pamac-servico wayland && fail "autostart: pamac-tray em dobro no Wayland"
cond XFCE pamac-servico || fail "autostart: pamac-tray deve subir no XFCE"
grep -q '^ExecStart=/usr/lib/big-wm/big-wm-pamac-tray$' session/systemd/user-dropins/pamac-tray.service &&
	grep -q '^Type=exec$' session/systemd/user-dropins/pamac-tray.service ||
	fail "pamac-tray.service: drop-in sem o atraso fora da fila de jobs"
grep -q 'WindowMaker:\* | \*:wlmaker:\*) sleep' session/lib/big-wm-pamac-tray ||
	fail "big-wm-pamac-tray: o atraso só vale nas sessões Big WindowMaker"
for f in session/systemd/autostart-conditions/*.service session/autostart/app-picom-condition.conf; do
	arg=$(sed -n 's|^ExecCondition=/usr/lib/big-wm/big-wm-autostart-condition ||p' "$f")
	grep -q "^${arg})" session/lib/big-wm-autostart-condition || fail "$f: condição desconhecida '$arg'"
done
pass "condições de autostart"

# 6b. Firefox: o tema Netscape fica em chrome/netscape4 e só vale com o tema
#     padrão do Firefox (outro tema de about:addons vale sozinho). Perfil
#     novo ganha o tema; a cópia antiga, sem alteração, passa para a nova;
#     um chrome/ apagado pelo usuário não volta; o chrome/ do usuário fica.
fx=$(mktemp -d)
mkdir -p "$fx/theme/image" "$fx/home/.mozilla/firefox"
printf '@import "colors.css";\n' >"$fx/theme/userChrome.css"
printf 'slider {}\n' >"$fx/theme/userContent.css"
printf ':root {}\n' >"$fx/theme/colors.css"
printf 'png' >"$fx/theme/image/a.png"
printf '#!/bin/sh\n' >"$fx/firefox" && chmod +x "$fx/firefox"
printf '[Profile0]\nPath=novo\n[Profile1]\nPath=antigo\n[Profile2]\nPath=apagado\n[Profile3]\nPath=%s\n' \
	"$fx/home/.mozilla/firefox/meu" >"$fx/home/.mozilla/firefox/profiles.ini"
for p in novo antigo apagado meu; do mkdir -p "$fx/home/.mozilla/firefox/$p"; done
cp -R "$fx/theme" "$fx/home/.mozilla/firefox/antigo/chrome"
(cd "$fx/home/.mozilla/firefox/antigo/chrome" && find . -type f ! -name .big-wm-theme -print0 | LC_ALL=C sort -z | xargs -0 sha256sum) |
	sha256sum | cut -d' ' -f1 >"$fx/home/.mozilla/firefox/antigo/chrome/.big-wm-theme"
: >"$fx/home/.mozilla/firefox/apagado/.big-wm-firefox"
mkdir -p "$fx/home/.mozilla/firefox/meu/chrome" && printf '/* meu */\n' >"$fx/home/.mozilla/firefox/meu/chrome/userChrome.css"
sed -n '/^firefox_theme=/,/^# Ícone fixo de um atalho do Clip/p' session/bin/big-wm-firstrun |
	sed "s#/usr/bin/firefox#$fx/firefox#g" >"$fx/lib.sh"
# Com o Firefox aberto nada muda: ele regravaria o prefs.js ao sair.
(
	# shellcheck disable=SC2329,SC2034 # usados pelo setup_firefox carregado abaixo
	log() { :; }
	# shellcheck disable=SC2329
	pgrep() { return 0; }
	# shellcheck disable=SC2034
	config_home=$fx/home/.config HOME=$fx/home BIGWM_FIREFOX_THEME=$fx/theme
	# shellcheck source=/dev/null
	. "$fx/lib.sh"
	setup_firefox
)
[ -e "$fx/home/.mozilla/firefox/novo/prefs.js" ] || [ -e "$fx/home/.mozilla/firefox/novo/chrome" ] &&
	fail "Firefox: perfil mudado com o Firefox aberto"
(
	# shellcheck disable=SC2329,SC2034 # usados pelo setup_firefox carregado abaixo
	log() { :; }
	# shellcheck disable=SC2329
	pgrep() { return 1; }
	# shellcheck disable=SC2034
	config_home=$fx/home/.config HOME=$fx/home BIGWM_FIREFOX_THEME=$fx/theme
	# shellcheck source=/dev/null
	. "$fx/lib.sh"
	setup_firefox
	setup_firefox
)
fxp=$fx/home/.mozilla/firefox
for p in novo antigo; do
	cond='(-moz-pref("extensions.activeThemeID", "default-theme@mozilla.org"));'
	grep -qF "@import url(\"netscape4/userChrome.css\") $cond" "$fxp/$p/chrome/userChrome.css" &&
		grep -qF "@import url(\"netscape4/userContent.css\") $cond" "$fxp/$p/chrome/userContent.css" &&
		cmp -s "$fx/theme/colors.css" "$fxp/$p/chrome/netscape4/colors.css" &&
		[ -e "$fxp/$p/chrome/netscape4/image/a.png" ] && [ ! -e "$fxp/$p/chrome/colors.css" ] &&
		[ -e "$fxp/$p/.big-wm-firefox" ] || fail "Firefox ($p): tema condicionado ao tema padrão"
done
[ "$(grep -c 'legacyUserProfileCustomizations.stylesheets", true' "$fxp/novo/prefs.js")" = 1 ] ||
	fail "Firefox: preferências do tema no perfil novo"
[ -e "$fxp/antigo/prefs.js" ] && fail "Firefox: perfil com tema antigo não precisa de preferências novas"
[ -e "$fxp/apagado/chrome" ] && fail "Firefox: chrome/ apagado pelo usuário voltou"
[ "$(cat "$fxp/meu/chrome/userChrome.css")" = "/* meu */" ] && [ ! -e "$fxp/meu/chrome/netscape4" ] &&
	[ ! -e "$fxp/meu/.big-wm-firefox" ] || fail "Firefox: chrome/ do usuário foi alterado"
rm -rf "$fx"
pass "Firefox: tema Netscape só com o tema padrão; perfis do usuário respeitados"

# 6c. WebApps do /etc/skel que chamam o Brave: sem o Brave, viram WebApps do
#     Firefox no formato do próprio WebApps; um editado pelo usuário fica.
wa=$(mktemp -d)
mkdir -p "$wa/skel" "$wa/home/.local/share/applications" "$wa/home/.local/share/biglinux-webapps"
for site in web.whatsapp.com__ discord.com__ www.youtube.com__; do
	cat >"$wa/skel/brave-$site-Default.desktop" <<-EOF
		[Desktop Entry]
		Version=1.0
		Terminal=false
		Type=Application
		Name=Site
		Exec=big-webapps-exec filename="brave-$site-Default.desktop" brave --class="${site%__}" --profile-directory=Browser --app="https://${site%__}"
		Icon=webapp-site
		StartupWMClass=${site%__}
		Categories=Webapps;
		StartupNotify=false
		Actions=SoftwareRender;

		[Desktop Action SoftwareRender]
		Name=Software Render
		Exec=SoftwareRender big-webapps-exec filename="brave-$site-Default.desktop" brave --class="${site%__}" --profile-directory=Browser --app="https://${site%__}"
	EOF
	cp "$wa/skel/brave-$site-Default.desktop" "$wa/home/.local/share/applications/"
done
sed -i 's/^Name=Site$/Name=Meu Discord/' "$wa/home/.local/share/applications/brave-discord.com__-Default.desktop"
# Um WebApp do Firefox já com o nome do novo fica como está.
printf '[Desktop Entry]\nName=Meu YouTube\n' >"$wa/home/.local/share/applications/firefox-www.youtube.com__-Browser.desktop"
printf '[{"browser": "brave", "app_file": "brave-web.whatsapp.com__-Default.desktop", "app_profile": "Default"}]\n' \
	>"$wa/home/.local/share/biglinux-webapps/webapps.json"
printf '#!/bin/sh\n' >"$wa/firefox" && chmod +x "$wa/firefox"
sed -n '/^webapps_skel=/,/^# Ícone fixo de um atalho do Clip/p' session/bin/big-wm-firstrun >"$wa/lib.sh"
# Com o Brave instalado, nada muda.
cp -R "$wa/home" "$wa/home-antes"
(
	# shellcheck disable=SC2329
	log() { :; }
	# shellcheck disable=SC2034
	data_home=$wa/home/.local/share BIGWM_WEBAPPS_SKEL=$wa/skel BIGWM_FIREFOX_BIN=$wa/firefox
	# shellcheck source=/dev/null
	. "$wa/lib.sh"
	# shellcheck disable=SC2329
	brave_installed() { return 0; }
	setup_webapps
)
diff -r "$wa/home-antes" "$wa/home" >/dev/null || fail "WebApps: mudados com o Brave instalado"
(
	# shellcheck disable=SC2329
	log() { :; }
	# shellcheck disable=SC2034
	data_home=$wa/home/.local/share BIGWM_WEBAPPS_SKEL=$wa/skel BIGWM_FIREFOX_BIN=$wa/firefox
	# shellcheck source=/dev/null
	. "$wa/lib.sh"
	# shellcheck disable=SC2329
	brave_installed() { return 1; }
	setup_webapps
	setup_webapps
)
wapps=$wa/home/.local/share/applications
new=firefox-web.whatsapp.com__-Browser
{
	[ ! -e "$wapps/brave-web.whatsapp.com__-Default.desktop" ] &&
		[ "$(grep -c "big-webapps-exec filename=\"$new.desktop\" firefox --class=\"$new\" --profile-directory=\"Browser\" --app=\"https://web.whatsapp.com\"" "$wapps/$new.desktop")" = 2 ] &&
		grep -qx "StartupWMClass=$new" "$wapps/$new.desktop" &&
		! grep -q brave "$wapps/$new.desktop"
} || fail "WebApps: WhatsApp do /etc/skel não passou para o Firefox"
python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1]))[0]; assert d == {"browser": "firefox", "app_file": sys.argv[2], "app_profile": "Browser"}, d' \
	"$wa/home/.local/share/biglinux-webapps/webapps.json" "$new.desktop" || fail "WebApps: webapps.json não acompanhou"
grep -q '^Name=Meu Discord$' "$wapps/brave-discord.com__-Default.desktop" && [ ! -e "$wapps/firefox-discord.com__-Browser.desktop" ] ||
	fail "WebApps: WebApp editado pelo usuário foi trocado"
[ -e "$wapps/brave-www.youtube.com__-Default.desktop" ] &&
	[ "$(cat "$wapps/firefox-www.youtube.com__-Browser.desktop")" = "$(printf '[Desktop Entry]\nName=Meu YouTube')" ] ||
	fail "WebApps: um WebApp do Firefox que já existia foi trocado"
rm -rf "$wa"
pass "WebApps do /etc/skel no Firefox (sem o Brave); os do usuário ficam"
# O Brave do Clip (contas antigas) só passa ao Firefox depois que o Brave
# sai do sistema.
br=$(mktemp -d)
printf '{\n  Clip = { Applications = ({ Name = "brave-browser.Brave-browser"; }); };\n}\n' >"$br/WMState"
cp "$br/WMState" "$br/WMState.antes"
sed -n -e '/^browser_moved() {/,/^}/p' -e '/^migrate_browser_x11() {/,/^}/p' session/bin/big-wm-firstrun >"$br/lib.sh"
(
	# shellcheck disable=SC2329
	log() { :; }
	# shellcheck disable=SC2329
	clip_icon() { :; }
	# shellcheck source=/dev/null
	. "$br/lib.sh"
	# shellcheck disable=SC2329
	browser_moved() { return 1; }
	migrate_browser_x11 "$br"
	cmp -s "$br/WMState" "$br/WMState.antes" || exit 1
	# shellcheck disable=SC2329
	browser_moved() { return 0; }
	migrate_browser_x11 "$br"
	grep -q 'Name = Navigator.firefox;' "$br/WMState"
) || fail "Clip: o Brave passou ao Firefox com o Brave instalado (ou não passou sem ele)"
rm -rf "$br"

# 7. Layout de teclado (big-wm-keyboard.sh) com localectl falso.
kbd=$(mktemp -d)
printf 'br-abnt2\t\tbr\tabnt2\t\t-\t\tterminate:ctrl_alt_bksp\npt-latin1\t\tpt\tpc105\t\t-\t\tterminate:ctrl_alt_bksp\n' >"$kbd/map"
keyboard() { # saída do localectl falso, conteúdo do vconsole.conf
	# Função exportada: /tmp pode ser noexec, então nada de script falso no PATH.
	printf '%s\n' "$2" >"$kbd/vconsole"
	FAKE_LOCALECTL=$1 BIGWM_VCONSOLE=$kbd/vconsole BIGWM_KBD_MAP=$kbd/map bash -c \
		'localectl() { printf "%b" "$FAKE_LOCALECTL"; }
		. session/lib/big-wm-keyboard.sh; big_wm_keyboard; echo "$XKB_LAYOUT|$XKB_MODEL|$XKB_VARIANT|$XKB_OPTIONS"'
}
got=$(keyboard '   X11 Layout: (unset)\n' 'KEYMAP=br-abnt2')
[ "$got" = "br|abnt2||terminate:ctrl_alt_bksp" ] || fail "teclado: X11 sem layout deve seguir o console (obtido: $got)"
got=$(keyboard '' "KEYMAP='br-abnt2'")
[ "$got" = "br|abnt2||terminate:ctrl_alt_bksp" ] || fail "teclado: KEYMAP entre aspas simples (obtido: $got)"
got=$(keyboard '   X11 Layout: de\n   X11 Variant: nodeadkeys\n' 'KEYMAP=br-abnt2')
[ "$got" = "de|pc105|nodeadkeys|" ] || fail "teclado: layout X11 do localectl deve prevalecer (obtido: $got)"
got=$(keyboard '' '')
[ "$got" = "us|pc105||" ] || fail "teclado: sem configuração deve cair em us (obtido: $got)"
rm -rf "$kbd"
pass "layout de teclado (localectl, console, padrão)"

# 8. Dock com abas: repositório próprio desde novembro de 2026
#    (big-windowmaker/tabbed-dock, pacote big-wm-tabbed-dock), com os testes
#    dele (compilação, unitários, API de controle, autostart, sem shell).

# Gerenciador de arquivos padrão: com o mimeapps.list da BigLinux (pastas
# no Dolphin) e Kate, VSCodium, Catfish, Dolphin e Nautilus instalados
# (todos se registram para inode/directory), a sessão abre pastas no
# Big FilesViewer;
# a escolha do usuário (~/.config/mimeapps.list) vale mais.
if command -v gio >/dev/null && command -v update-desktop-database >/dev/null; then
	fm=$(mktemp -d)
	mkdir -p "$fm/data/applications" "$fm/etc" "$fm/home/.config" "$fm/bin"
	fmapp() { # id, categorias
		printf '[Desktop Entry]\nType=Application\nName=%s\nExec=sh -c true %%U\nMimeType=inode/directory;\nCategories=%s\n' \
			"$1" "$2" >"$fm/data/applications/$1.desktop"
	}
	fmapp org.kde.kate 'Qt;KDE;TextEditor;'
	fmapp vscodium 'Development;IDE;'
	fmapp org.xfce.Catfish 'GTK;Utility;'
	fmapp org.kde.dolphin 'Qt;KDE;System;FileTools;FileManager;'
	fmapp org.gnome.Nautilus 'GNOME;GTK;Utility;Core;FileManager;'
	fmapp big-wm-fileviewer 'System;Core;GTK;FileTools;FileManager;'
	update-desktop-database -q "$fm/data/applications" 2>/dev/null
	printf '[Default Applications]\ninode/directory=org.kde.dolphin.desktop;\n' >"$fm/etc/mimeapps.list"
	cp data/xdg/windowmaker-mimeapps.list data/xdg/wlmaker-mimeapps.list "$fm/etc/"
	fmenv=(HOME="$fm/home" XDG_CONFIG_HOME="$fm/home/.config" XDG_DATA_HOME="$fm/home/.local/share"
		XDG_CONFIG_DIRS="$fm/etc" XDG_DATA_DIRS="$fm/data")
	for desk in WindowMaker wlmaker; do
		got=$(env "${fmenv[@]}" XDG_CURRENT_DESKTOP=$desk gio mime inode/directory 2>/dev/null | head -n1)
		case $got in *big-wm-fileviewer.desktop*) ;; *) fail "pastas ($desk): esperado FileViewer, gio diz: $got" ;; esac
		got=$(env "${fmenv[@]}" XDG_CURRENT_DESKTOP=$desk xdg-mime query default inode/directory 2>/dev/null)
		[ "$got" = big-wm-fileviewer.desktop ] || fail "pastas ($desk): esperado FileViewer, xdg-mime diz: $got"
	done
	# Quem tinha escolhido o Thunar, que saiu da edição, fica com o padrão da
	# sessão, e não com outro programa associado a pastas.
	printf '[Added Associations]\ninode/directory=vscodium.desktop;\n[Default Applications]\ninode/directory=thunar.desktop\n' >"$fm/home/.config/mimeapps.list"
	for desk in WindowMaker wlmaker; do
		case $(env "${fmenv[@]}" XDG_CURRENT_DESKTOP=$desk gio mime inode/directory 2>/dev/null | head -n1) in
		*big-wm-fileviewer.desktop*) ;; *) fail "pastas ($desk): com o Thunar removido, o gio não voltou ao FileViewer" ;; esac
		[ "$(env "${fmenv[@]}" XDG_CURRENT_DESKTOP=$desk xdg-mime query default inode/directory 2>/dev/null)" = big-wm-fileviewer.desktop ] ||
			fail "pastas ($desk): com o Thunar removido, o xdg-mime não voltou ao FileViewer"
	done
	rm "$fm/home/.config/mimeapps.list"
	# big-wm-open files: o padrão da sessão; um padrão que não é gerenciador
	# de arquivos (Kate) cai no FileViewer; a escolha do usuário (Nautilus) vale.
	printf '#!/bin/sh\nprintf "gtk-launch"; printf " <%%s>" "$@"; echo\n' >"$fm/bin/gtk-launch"
	printf '#!/bin/sh\necho "big-wm-fileviewer $*"\n' >"$fm/bin/big-wm-fileviewer"
	chmod +x "$fm/bin/gtk-launch" "$fm/bin/big-wm-fileviewer"
	openfiles() { env "${fmenv[@]}" XDG_CURRENT_DESKTOP=WindowMaker PATH="$fm/bin:$PATH" \
		BIGWM_LIBDIR=session/lib bash session/bin/big-wm-open files "$@" 2>/dev/null; }
	[ "$(openfiles)" = "gtk-launch <big-wm-fileviewer.desktop> <$fm/home>" ] || fail "big-wm-open files não abriu o FileViewer: $(openfiles)"
	printf '[Default Applications]\ninode/directory=org.kde.kate.desktop;\n' >"$fm/home/.config/mimeapps.list"
	[ "$(openfiles)" = "big-wm-fileviewer $fm/home" ] || fail "big-wm-open files abriu um editor como gerenciador: $(openfiles)"
	printf '[Default Applications]\ninode/directory=org.gnome.Nautilus.desktop;\n' >"$fm/home/.config/mimeapps.list"
	[ "$(openfiles)" = "gtk-launch <org.gnome.Nautilus.desktop> <$fm/home>" ] || fail "big-wm-open files ignorou a escolha do usuário: $(openfiles)"
	[ "$(openfiles /a "/b c")" = "gtk-launch <org.gnome.Nautilus.desktop> </a> </b c>" ] || fail "big-wm-open files perdeu os caminhos soltos no Clip: $(openfiles /a "/b c")"
	# big-wm-open printers: a página do CUPS, ou o system-config-printer com
	# ela desligada ou sem resposta.
	for f in lpstat xdg-open system-config-printer; do printf '#!/bin/sh\necho "%s $*" >&3\n' "$f" >"$fm/bin/$f"; done
	printf '#!/bin/sh\nprintenv PAGE\n' >"$fm/bin/curl"
	chmod +x "$fm"/bin/{lpstat,xdg-open,system-config-printer,curl}
	openprinters() { env "${fmenv[@]}" PAGE="$1" PATH="$fm/bin:$PATH" BIGWM_LIBDIR=session/lib \
		bash session/bin/big-wm-open printers 3>&1 | paste -sd ' '; }
	[ "$(openprinters '<TITLE>Printers - CUPS</TITLE>')" = "lpstat -r xdg-open http://localhost:631/" ] &&
		[ "$(openprinters '<H1>Web Interface is Disabled</H1>')" = "lpstat -r system-config-printer " ] &&
		[ "$(openprinters '')" = "lpstat -r system-config-printer " ] || fail "big-wm-open printers: $(openprinters '')"
	rm "$fm"/bin/{lpstat,xdg-open,system-config-printer,curl}
	# Vídeos: o Big Video Player, com o mimeapps.list da BigLinux (SMPlayer e
	# VLC) e o mpv instalado; a escolha do usuário (mpv) vale mais.
	vidapp() { # id
		printf '[Desktop Entry]\nType=Application\nName=%s\nExec=sh -c true %%U\nMimeType=video/mp4;video/x-matroska;\n' \
			"$1" >"$fm/data/applications/$1.desktop"
	}
	vidapp mpv && vidapp br.com.biglinux.VideoPlayer && vidapp vlc
	update-desktop-database -q "$fm/data/applications" 2>/dev/null
	printf '[Default Applications]\nvideo/mp4=smplayer.desktop;vlc.desktop;\nvideo/x-matroska=smplayer.desktop;vlc.desktop;\n' >"$fm/etc/mimeapps.list"
	rm -f "$fm/home/.config/mimeapps.list"
	for desk in WindowMaker wlmaker; do
		for m in video/mp4 video/x-matroska; do
			got=$(env "${fmenv[@]}" XDG_CURRENT_DESKTOP=$desk xdg-mime query default "$m" 2>/dev/null)
			[ "$got" = br.com.biglinux.VideoPlayer.desktop ] || fail "vídeos ($desk, $m): esperado Big Video Player, xdg-mime diz: $got"
		done
	done
	printf '[Default Applications]\nvideo/mp4=mpv.desktop;\n' >"$fm/home/.config/mimeapps.list"
	got=$(env "${fmenv[@]}" XDG_CURRENT_DESKTOP=WindowMaker xdg-mime query default video/mp4 2>/dev/null)
	[ "$got" = mpv.desktop ] || fail "vídeos: a escolha do usuário (mpv) não valeu: $got"
	# Áudio: o Big Audio Player com o mpv, o conversor e o XMMS instalados; sem
	# ele, o XMMS.
	audioapp() { # id
		printf '[Desktop Entry]\nType=Application\nName=%s\nExec=sh -c true %%U\nMimeType=audio/mpeg;audio/mp3;application/ogg;\n' \
			"$1" >"$fm/data/applications/$1.desktop"
	}
	for app in br.com.biglinux.AudioPlayer br.com.biglinux.audio.converter mpv xmms; do audioapp "$app"; done
	update-desktop-database -q "$fm/data/applications" 2>/dev/null
	printf '[Default Applications]\naudio/mpeg=clementine.desktop;vlc.desktop;\n' >"$fm/etc/mimeapps.list"
	audiodefaults() { # esperado
		local desk m got
		for desk in WindowMaker wlmaker; do
			for m in audio/mpeg audio/mp3 application/ogg; do
				got=$(env "${fmenv[@]}" XDG_CURRENT_DESKTOP=$desk gio mime "$m" 2>/dev/null | head -n1)
				[[ $got == *"$1"* ]] || fail "áudio ($desk, $m): esperado $1, gio diz: $got"
			done
		done
	}
	audiodefaults br.com.biglinux.AudioPlayer.desktop
	rm "$fm/data/applications/br.com.biglinux.AudioPlayer.desktop"
	update-desktop-database -q "$fm/data/applications" 2>/dev/null
	audiodefaults xmms.desktop
	# Programas e pacotes baixados: o Big Trust Alt antes dos instaladores
	# que o mimeapps.list da BigLinux aponta; sem ele, o instalador de antes.
	pkgapp() { # id, tipos
		printf '[Desktop Entry]\nType=Application\nName=%s\nExec=sh -c true %%F\nMimeType=%s\n' \
			"$1" "$2" >"$fm/data/applications/$1.desktop"
	}
	pkgapp big-pkg-installer 'application/vnd.debian.binary-package;application/x-rpm;'
	pkgapp rpmtoarch-gui 'application/x-rpm;'
	pkgapp big-executable 'application/vnd.appimage;application/x-shellscript;'
	pkgapp io.github.big_windowmaker.BigTrustAlt 'application/x-msdownload;application/x-msi;'
	update-desktop-database -q "$fm/data/applications" 2>/dev/null
	printf '[Default Applications]\napplication/vnd.debian.binary-package=biglinux-deb-installer.desktop;\napplication/x-rpm=rpmtoarch-gui.desktop;\napplication/vnd.appimage=big-executable.desktop;\napplication/x-shellscript=big-executable.desktop;\n' >"$fm/etc/mimeapps.list"
	rm -f "$fm/home/.config/mimeapps.list"
	trusted='application/x-msdownload application/x-msi application/vnd.debian.binary-package application/x-rpm application/vnd.appimage application/x-shellscript application/java-archive application/vnd.flatpak.ref'
	for desk in WindowMaker wlmaker; do
		for m in $trusted; do
			got=$(env "${fmenv[@]}" XDG_CURRENT_DESKTOP=$desk gio mime "$m" 2>/dev/null | head -n1)
			case $got in *io.github.big_windowmaker.BigTrustAlt.desktop*) ;; *) fail "$m ($desk): esperado Big Trust Alt, gio diz: $got" ;; esac
		done
	done
	rm "$fm/data/applications/io.github.big_windowmaker.BigTrustAlt.desktop"
	update-desktop-database -q "$fm/data/applications" 2>/dev/null
	for pair in application/vnd.debian.binary-package=big-pkg-installer.desktop application/x-rpm=big-pkg-installer.desktop \
		application/vnd.appimage=big-executable.desktop; do
		got=$(env "${fmenv[@]}" XDG_CURRENT_DESKTOP=wlmaker xdg-mime query default "${pair%%=*}" 2>/dev/null)
		[ "$got" = "${pair#*=}" ] || fail "${pair%%=*} sem o Big Trust Alt: esperado ${pair#*=}, xdg-mime diz: $got"
	done
	cmp -s data/xdg/windowmaker-mimeapps.list data/xdg/wlmaker-mimeapps.list ||
		fail "aplicativos padrão diferentes nas sessões X11 e Wayland"
	rm -rf "$fm"
	pass "pastas no Big FilesViewer; músicas no Big Audio Player (sem ele, no XMMS); vídeos no Big Video Player; programas e pacotes baixados no Big Trust Alt (sem ele, no instalador de antes); escolha do usuário respeitada"
else
	echo "aviso: gio/update-desktop-database ausentes, padrão de pastas não verificado" >&2
fi

# Papel de parede: no X11 sempre com escala suave e sem deformar por padrão
# (o "wmsetbg -u -s" do menu esticava com o vizinho mais próximo e gravava
# SmoothWorkspaceBack = NO); --mode troca o ajuste e fica guardado; trocar
# de imagem mantém o ajuste.
wp=$(mktemp -d)
mkdir -p "$wp/bin" "$wp/cfg"
printf '#!/bin/sh\necho "$*" >>"%s/calls"\n' "$wp" >"$wp/bin/wmsetbg"
chmod +x "$wp/bin/wmsetbg"
touch "$wp/a b.png" "$wp/c.jpg"
wall() { env -u WAYLAND_DISPLAY PATH="$wp/bin:$PATH" XDG_CONFIG_HOME="$wp/cfg" bash session/bin/big-wm-wallpaper "$@"; }
wall "$wp/a b.png" && wall --mode span && wall "$wp/c.jpg" && wall --restore && wall --mode fit &&
	wall --mode nada 2>/dev/null; true
expected="-u -S -f $wp/a b.png
-u -S -X -f $wp/a b.png
-u -S -X -f $wp/c.jpg
-u -S -X -f $wp/c.jpg
-u -S -a $wp/c.jpg"
[ "$(cat "$wp/calls")" = "$expected" ] || fail "big-wm-wallpaper (X11): $(cat "$wp/calls")"
[ "$(cat "$wp/cfg/big-wm/wallpaper")" = "$wp/c.jpg
fit" ] || fail "big-wm-wallpaper: escolha guardada errada: $(cat "$wp/cfg/big-wm/wallpaper")"
# Wayland: uma imagem que o swaybg não abre (arquivo corrompido) é recusada
# antes de trocar o papel de parede e de ser guardada, com uma notificação
# (o menu não mostra o stderr).
mkdir -p "$wp/run"
printf '#!/bin/sh\necho "$*" >>"%s/units"\n' "$wp" >"$wp/bin/systemd-run"
printf '#!/bin/sh\necho "$*" >>"%s/notified"\n' "$wp" >"$wp/bin/notify-send"
printf '#!/bin/sh\nexit 0\n' >"$wp/bin/systemctl"
cp "$wp/bin/systemctl" "$wp/bin/pgrep"
chmod +x "$wp/bin/systemd-run" "$wp/bin/notify-send" "$wp/bin/systemctl" "$wp/bin/pgrep"
printf 'não é uma imagem' >"$wp/ruim.png"
python3 -I -c 'import sys, gi; gi.require_version("GdkPixbuf", "2.0"); from gi.repository import GdkPixbuf
GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, False, 8, 1, 1).savev(sys.argv[1], "png", [], [])' "$wp/boa.png"
wwall() { PATH="$wp/bin:$PATH" XDG_CONFIG_HOME="$wp/cfg" XDG_RUNTIME_DIR="$wp/run" WAYLAND_DISPLAY=wayland-teste \
	bash session/bin/big-wm-wallpaper "$@"; }
wwall "$wp/ruim.png" 2>/dev/null && fail "big-wm-wallpaper (Wayland) aceitou uma imagem que não abre"
[ ! -e "$wp/units" ] && [ "$(head -n1 "$wp/cfg/big-wm/wallpaper")" = "$wp/c.jpg" ] ||
	fail "big-wm-wallpaper (Wayland): imagem que não abre trocou o fundo: $(cat "$wp/units" "$wp/cfg/big-wm/wallpaper")"
notified=$(cat "$wp/notified" 2>/dev/null)
[[ $notified == "-a Big WindowMaker "*" $wp/ruim.png" ]] || fail "big-wm-wallpaper (Wayland): imagem recusada sem notificação"
wwall "$wp/boa.png" && [[ $(<"$wp/units") == *"swaybg -m fit -i $wp/boa.png" ]] ||
	fail "big-wm-wallpaper (Wayland): $(cat "$wp/units")"
[ "$(cat "$wp/notified" 2>/dev/null)" = "$notified" ] || fail "big-wm-wallpaper (Wayland): imagem aceita notificou"
rm -rf "$wp"
pass "papel de parede: escala suave, modos de ajuste guardados, imagem que não abre recusada"

# big-wm-monitors: o layout salvo no ARandR é aplicado no início da sessão
# só com todas as saídas dele conectadas; se o xrandr falhar, automático.
mon=$(mktemp -d)
mkdir -p "$mon/bin" "$mon/home/.screenlayout"
cat >"$mon/bin/xrandr" <<'EOF2'
#!/bin/sh
if [ "$1" = --query ]; then for o in $CONNECTED; do echo "$o connected 100x100+0+0"; done; exit 0; fi
echo "$*" >>"$LOGF"; [ -n "$FAILX" ] && exit 1; exit 0
EOF2
chmod +x "$mon/bin/xrandr"
printf '#!/bin/sh\nxrandr --output DP-1 --primary --mode 3440x1440 --pos 0x0 --output HDMI-1 --mode 1920x1080 --pos 3440x0 --output VGA-1 --off\n' \
	>"$mon/home/.screenlayout/tres.sh"
monrun() { rm -f "$mon/log"; env HOME="$mon/home" XDG_CONFIG_HOME="$mon/home/.config" DISPLAY=:0 \
	PATH="$mon/bin:$PATH" LOGF="$mon/log" BIGWM_MONITORS_LEGACY=1 "$@" bash session/bin/big-wm-monitors --restore; cat "$mon/log" 2>/dev/null; }
case $(monrun CONNECTED="DP-1 HDMI-1") in *"--output DP-1 --primary"*) ;; *) fail "big-wm-monitors não aplicou o layout com as saídas conectadas" ;; esac
[ -z "$(monrun CONNECTED="DP-1")" ] || fail "big-wm-monitors aplicou um layout com uma saída desconectada"
case $(monrun CONNECTED="DP-1 HDMI-1" FAILX=1) in *"--output HDMI-1 --auto"*) ;; *) fail "big-wm-monitors sem o automático quando o xrandr falha" ;; esac
# Com o Big WM Display Resolution instalado, a restauração é dele (os
# scripts do ARandR viram perfis, sem serem executados).
cat >"$mon/bin/big-wm-display-resolution" <<'EOF2'
#!/bin/sh
echo "bwmdr $*" >>"$LOGF"
EOF2
chmod +x "$mon/bin/big-wm-display-resolution"
out=$(rm -f "$mon/log"; env HOME="$mon/home" XDG_CONFIG_HOME="$mon/home/.config" DISPLAY=:0 PATH="$mon/bin:$PATH" \
	LOGF="$mon/log" CONNECTED="DP-1 HDMI-1" bash session/bin/big-wm-monitors --restore; cat "$mon/log")
[ "$out" = "bwmdr --restore" ] || fail "big-wm-monitors não passou a restauração ao big-wm-display-resolution: $out"
rm -rf "$mon"
pass "big-wm-monitors (layout do ARandR, saídas conferidas, automático na falha; delega ao Display Resolution)"

# Conjuntos de ícones: os temas de ícones do XDG instalados (sistema e
# usuário), sem ocultos, sem temas só de cursor, sem duplicatas (o do
# usuário vale mais), com o nome traduzido; um tema instalado depois aparece
# (cache invalidado pela data do diretório); big-wm-theme icons aplica.
it=$(mktemp -d)
ith() { mkdir -p "$1"; printf '[Icon Theme]\n%s\n' "$2" >"$1/index.theme"; }
ith "$it/sys/icons/Papirus" $'Name=Papirus\nDirectories=48x48/apps'
ith "$it/sys/icons/Oculto" $'Name=Oculto\nHidden=true\nDirectories=a'
ith "$it/sys/icons/SoCursor" $'Name=Só cursor'
ith "$it/sys/icons/Breeze" $'Name=Breeze\nName[pt_BR]=Brisa\nDirectories=a'
ith "$it/home/icons/Papirus" $'Name=Papirus do usuário\nDirectories=a'
mkdir -p "$it/bin"
cat >"$it/bin/gsettings" <<'EOF2'
#!/bin/sh
[ "$1" = get ] && echo "'Breeze'"
exit 0
EOF2
chmod +x "$it/bin/gsettings"
itm() { env PATH="$it/bin:$PATH" HOME="$it/h" XDG_DATA_HOME="$it/home" XDG_DATA_DIRS="$it/sys" XDG_CACHE_HOME="$it/cache" \
	XDG_CONFIG_HOME="$it/cfg" LANG=pt_BR.UTF-8 LC_ALL= python3 -I session/bin/big-wm-appmenu --icon-themes; }
menu=$(itm)
grep -q '"✓ Brisa", EXEC, "big-wm-theme icons Breeze"' <<<"$menu" &&
	grep -q '"    Papirus do usuário", EXEC, "big-wm-theme icons Papirus"' <<<"$menu" &&
	[ "$(grep -c 'icons Papirus' <<<"$menu")" = 1 ] &&
	! grep -q -e Oculto -e 'cursor' <<<"$menu" || fail "big-wm-appmenu --icon-themes: $menu"
sleep 1; ith "$it/sys/icons/Novo" $'Name=Novo\nDirectories=a'; touch "$it/sys/icons"
grep -q 'icons Novo' <<<"$(itm)" || fail "big-wm-appmenu --icon-themes: tema instalado depois não apareceu"
env PATH="$it/bin:$PATH" HOME="$it/h" XDG_DATA_HOME="$it/home" XDG_DATA_DIRS="$it/sys" XDG_CONFIG_HOME="$it/cfg" \
	BIGWM_ICONSDIR="$it/none" BIGWM_LIBDIR="$PWD/session/lib" bash session/bin/big-wm-theme icons Papirus 2>/dev/null &&
	grep -qx 'gtk-icon-theme-name=Papirus' "$it/cfg/gtk-3.0/settings.ini" &&
	grep -qx 'gtk-icon-theme-name=Papirus' "$it/cfg/gtk-4.0/settings.ini" ||
	fail "big-wm-theme icons não gravou o tema nos settings.ini"
# Nome com & e \ (especiais na substituição do sed), inserido num
# settings.ini sem a chave e depois trocado no lugar.
ith "$it/sys/icons/A&B\\c" $'Name=AB\nDirectories=a'
printf '[Settings]\n' >"$it/cfg/gtk-4.0/settings.ini"
for _ in 1 2; do
	env PATH="$it/bin:$PATH" HOME="$it/h" XDG_DATA_HOME="$it/home" XDG_DATA_DIRS="$it/sys" XDG_CONFIG_HOME="$it/cfg" \
		BIGWM_ICONSDIR="$it/none" BIGWM_LIBDIR="$PWD/session/lib" bash session/bin/big-wm-theme icons 'A&B\c' 2>/dev/null
	grep -qxF 'gtk-icon-theme-name=A&B\c' "$it/cfg/gtk-4.0/settings.ini" ||
		fail "big-wm-theme icons 'A&B\\c': $(cat "$it/cfg/gtk-4.0/settings.ini")"
done
env PATH="$it/bin:$PATH" HOME="$it/h" XDG_DATA_HOME="$it/home" XDG_DATA_DIRS="$it/sys" XDG_CONFIG_HOME="$it/cfg" \
	BIGWM_ICONSDIR="$it/none" BIGWM_LIBDIR="$PWD/session/lib" bash session/bin/big-wm-theme icons Papirus 2>/dev/null
# XSETTINGS (sessão X11 com xsettingsd): tema GTK do modo e ícones em uso.
grep -qx 'Net/IconThemeName "Papirus"' "$it/cfg/big-wm/xsettingsd.conf" &&
	grep -qx 'Net/ThemeName "OneStepBack"' "$it/cfg/big-wm/xsettingsd.conf" ||
	fail "big-wm-theme icons: xsettingsd.conf: $(cat "$it/cfg/big-wm/xsettingsd.conf" 2>&1)"
mkdir -p "$it/themes/OneStepBack/gtk-3.0" "$it/themes/OneStepBack-Dark/gtk-3.0" && echo dark >"$it/cfg/big-wm/theme"
env PATH="$it/bin:$PATH" HOME="$it/h" XDG_CONFIG_HOME="$it/cfg" BIGWM_THEMESDIR="$it/themes" \
	BIGWM_LIBDIR="$PWD/session/lib" bash session/bin/big-wm-theme xsettings &&
	grep -qx 'Net/ThemeName "OneStepBack-Dark"' "$it/cfg/big-wm/xsettingsd.conf" &&
	grep -qx 'Net/IconThemeName "Papirus"' "$it/cfg/big-wm/xsettingsd.conf" ||
	fail "big-wm-theme xsettings (escuro): $(cat "$it/cfg/big-wm/xsettingsd.conf" 2>&1)"
# Wayland: GTK_THEME com o nome estável; BIGWM_GTK_THEME=0 desliga; um
# GTK_THEME do usuário fica.
mkdir -p "$it/xsbin" && printf '#!/bin/sh\n' >"$it/xsbin/xsettingsd" && chmod +x "$it/xsbin/xsettingsd"
# shellcheck disable=SC2016 # código para o bash filho
envgtk() { env -u GTK_THEME PATH="$it/xsbin:$PATH" HOME="$it/h" XDG_CONFIG_HOME="$it/cfg" XDG_DATA_HOME="$it/h/.local/share" BIGWM_THEMESDIR="$it/themes" \
	BIGWM_LIBDIR="$PWD/session/lib" XDG_CURRENT_DESKTOP="$1" BIGWM_GTK_THEME="$2" ${3:+GTK_THEME=$3} \
	bash -c '. session/lib/big-wm-env.sh; echo "${GTK_THEME:-}"'; }
# X11 com xsettingsd: sem GTK_THEME (as janelas abertas seguem o XSETTINGS;
# com o GTK_THEME o gtk-nocsd fixaria o tema), mas com o link para o GTK 2;
# BIGWM_GTK_THEME=1 volta ao GTK_THEME.
[ -z "$(envgtk WindowMaker '')" ] || fail "big-wm-env.sh: GTK_THEME com xsettingsd na sessão X11: $(envgtk WindowMaker '')"
[ "$(readlink "$it/h/.local/share/themes/BigWindowMaker")" = "$it/themes/OneStepBack-Dark" ] ||
	fail "big-wm-env.sh: link do tema GTK sem o modo escuro"
[ "$(envgtk WindowMaker 1)" = BigWindowMaker ] || fail "big-wm-env.sh: BIGWM_GTK_THEME=1 não voltou ao GTK_THEME"
[ "$(envgtk wlmaker '')" = BigWindowMaker ] || fail "big-wm-env.sh: Wayland sem o BigWindowMaker: $(envgtk wlmaker '')"
[ -z "$(envgtk wlmaker 0)" ] || fail "big-wm-env.sh: BIGWM_GTK_THEME=0 não desligou o GTK_THEME"
[ "$(envgtk wlmaker '' Adwaita:dark)" = Adwaita:dark ] || fail "big-wm-env.sh: trocou o GTK_THEME do usuário"
env PATH="$it/bin:$PATH" HOME="$it/h" XDG_DATA_HOME="$it/home" XDG_DATA_DIRS="$it/sys" XDG_CONFIG_HOME="$it/cfg" \
	BIGWM_ICONSDIR="$it/none" BIGWM_LIBDIR="$PWD/session/lib" bash session/bin/big-wm-theme icons ../etc 2>/dev/null &&
	fail "big-wm-theme icons aceitou um nome com /"
rm -rf "$it"
pass "conjuntos de ícones: temas do XDG descobertos, cache, aplicação"

# big-wm-terminal: terminal preferido na pasta pedida, sem shell no meio
# (pasta com espaço, aspas e $), linha de comando do exo num sh -c.
tt=$(mktemp -d)
for t in ashyterm xdg-terminal-exec; do
	# shellcheck disable=SC2016 # o script falso expande na hora de rodar
	printf '#!/bin/sh\n[ "$1" = --print-id ] && { echo "$FAKE_ID"; exit 0; }\nprintf "%%s|" "${0##*/}" "$PWD" "$@"\n' >"$tt/$t"
	chmod +x "$tt/$t"
done
tdir="$tt/uma pasta \$HOME 'x'"
mkdir -p "$tdir"
term() { (cd "$tdir" && PATH="$tt:$PATH" FAKE_ID=$1 bash "$OLDPWD/session/bin/big-wm-terminal" "${@:2}" 2>/dev/null); }
[ "$(term org.communitybig.ashyterm.desktop)" = "ashyterm|$tdir|--working-directory|$tdir|" ] ||
	fail "big-wm-terminal (AshyTerm): $(term org.communitybig.ashyterm.desktop)"
[ "$(term org.communitybig.ashyterm.desktop 'ls -l "a b"')" = "ashyterm|$tdir|--working-directory|$tdir|-e|sh|-c|ls -l \"a b\"|" ] ||
	fail "big-wm-terminal (linha de comando do exo): $(term org.communitybig.ashyterm.desktop 'ls -l "a b"')"
[ "$(term kitty.desktop -- echo 'a b')" = "xdg-terminal-exec|$tdir|--dir=$tdir|--|echo|a b|" ] ||
	fail "big-wm-terminal (xdg-terminal-exec): $(term kitty.desktop -- echo 'a b')"
# Sem xdg-terminal-exec nem AshyTerm (PATH só com o xfce4-terminal falso): o
# comando vai pelo -x, que recebe o resto dos argumentos.
mkdir "$tt/xfce"
cp "$tt/ashyterm" "$tt/xfce/xfce4-terminal"
got=$(cd "$tdir" && PATH="$tt/xfce" /usr/bin/bash "$OLDPWD/session/bin/big-wm-terminal" -- echo 'a b' 2>/dev/null)
[ "$got" = "xfce4-terminal|$tdir|-x|echo|a b|" ] || fail "big-wm-terminal (xfce4-terminal -x): $got"
(cd / && PATH="$tt:$PATH" bash "$OLDPWD/session/bin/big-wm-terminal" --dir=/nao/existe >/dev/null 2>&1) &&
	fail "big-wm-terminal aceitou uma pasta que não existe"
rm -rf "$tt"
pass "big-wm-terminal (pasta, AshyTerm, xdg-terminal-exec, xfce4-terminal, linha de comando do exo)"

# Localizar o ponteiro ao sacudir: o detector (movimentos sintéticos, sem
# X), o liga/desliga na configuração e a entrada nos dois menus X11.
lp=$(mktemp -d)
lp_full=0
if command -v cc >/dev/null && pkg-config --exists x11 xi xfixes xext xcursor xrandr 2>/dev/null; then
	read -ra lp_cflags <<<"$(pkg-config --cflags x11 xi xfixes xext xcursor xrandr)"
	read -ra lp_libs <<<"$(pkg-config --libs x11 xi xfixes xext xcursor xrandr)"
	cc -std=c11 -D_GNU_SOURCE -O2 -Wall -Wextra -Werror "${lp_cflags[@]}" \
		-o "$lp/lp" session/locate-pointer/big-wm-locate-pointer.c \
		"${lp_libs[@]}" -lm && lp_full=1 || fail "big-wm-locate-pointer não compila sem avisos"
else
	cc -std=c11 -D_GNU_SOURCE -DSELFTEST_ONLY -O2 -o "$lp/lp" session/locate-pointer/big-wm-locate-pointer.c -lm ||
		fail "big-wm-locate-pointer (só o detector) não compila"
fi
if [ -x "$lp/lp" ]; then
	"$lp/lp" --selftest >"$lp/out" || fail "big-wm-locate-pointer --selftest: $(grep FALHOU "$lp/out")"
	if [ "$lp_full" = 1 ]; then
		printf '# meu comentário\nsensitivity=high\nenabled = true\n' >"$lp/conf"
		mkdir -p "$lp/xdg/big-wm" && cp "$lp/conf" "$lp/xdg/big-wm/locate-pointer.conf"
		XDG_CONFIG_HOME=$lp/xdg DISPLAY='' "$lp/lp" --disable >/dev/null
		[ "$(cat "$lp/xdg/big-wm/locate-pointer.conf")" = "$(printf '# meu comentário\nsensitivity=high\nenabled=false')" ] ||
			fail "big-wm-locate-pointer --disable: $(cat "$lp/xdg/big-wm/locate-pointer.conf")"
		XDG_CONFIG_HOME=$lp/xdg DISPLAY='' "$lp/lp" --toggle >/dev/null
		grep -qx 'enabled=true' "$lp/xdg/big-wm/locate-pointer.conf" || fail "big-wm-locate-pointer --toggle não religou"
		# Wayland: o wlmaker amplia o ponteiro (lê o mesmo arquivo); aqui só
		# a configuração muda, e nenhum daemon roda pelo XWayland.
		XDG_CONFIG_HOME=$lp/xdg DISPLAY=:99 WAYLAND_DISPLAY=wayland-99 timeout 5 "$lp/lp" ||
			fail "big-wm-locate-pointer: no Wayland o daemon não saiu"
		XDG_CONFIG_HOME=$lp/xdg DISPLAY='' WAYLAND_DISPLAY=wayland-99 timeout 5 "$lp/lp" --disable >/dev/null
		grep -qx 'enabled=false' "$lp/xdg/big-wm/locate-pointer.conf" || fail "big-wm-locate-pointer --disable no Wayland"
		XDG_CONFIG_HOME=$lp/xdg DISPLAY='' WAYLAND_DISPLAY=wayland-99 timeout 5 "$lp/lp" --show 2>/dev/null &&
			fail "big-wm-locate-pointer --show no Wayland não avisou"
		XDG_CONFIG_HOME=$lp/xdg DISPLAY='' "$lp/lp" --enable >/dev/null
	fi
	# Com Xvfb: o daemon amplia o cursor que o servidor mostra e o devolve
	# ao tamanho normal (também com SIGTERM no meio); um daemon novo assume
	# os cursores deixados por um que morreu (SIGKILL); --show sem daemon
	# não troca cursor nenhum (o dono de um cursor trocado é quem o criou).
	xvfb=${BIG_WM_TEST_XVFB:-$(command -v Xvfb || true)}
	if [ "$lp_full" = 1 ] && [ -n "$xvfb" ] && [ -e /usr/share/icons/Adwaita/cursors/left_ptr ] &&
		cc -std=c11 -D_GNU_SOURCE -O2 -Wall -Werror "${lp_cflags[@]}" -o "$lp/probe" tests/locate-pointer-probe.c "${lp_libs[@]}"; then
		tests/integration/xvfb -displayfd 3 -screen 0 800x600x24 -nolisten tcp 3>"$lp/dpy" >/dev/null 2>&1 &
		lp_x=$!
		for _ in $(seq 50); do [ -s "$lp/dpy" ] && break; sleep 0.1; done
		mkdir -m 700 "$lp/rt" "$lp/cfg"
		(
			lp_bad=0
			fail() {
				echo "FALHOU: $*" >&2
				lp_bad=1
			}
			# shellcheck disable=SC2030
			DISPLAY=":$(cat "$lp/dpy")"
			# shellcheck disable=SC2030
			export DISPLAY XCURSOR_THEME=Adwaita XCURSOR_SIZE=24 \
				XDG_RUNTIME_DIR=$lp/rt XDG_CONFIG_HOME=$lp/cfg BIG_WM_LOCATE_POINTER_DEBUG=1
			daemon() {
				"$lp/lp" 2>>"$lp/log" &
				lp_d=$!
				# Pronto para o SIGUSR1 do --show (o .pid pode ser o do daemon
				# anterior).
				for _ in $(seq 100); do
					awk '/^Name:/ { n = $2 } /^SigCgt:/ { c = $2 }
						END { exit !(n == "lp" && c ~ /[2367abef]..$/) }' "/proc/$lp_d/status" && break
					sleep 0.05
				done
			}
			normal() { # o cursor volta ao tamanho normal em até 5 s
				local _
				for _ in $(seq 100); do
					[ "$("$lp/probe" now 2>/dev/null)" = "24x24 left_ptr" ] && return
					sleep 0.05
				done
				return 1
			}
			grow() { # $1: ms até matar com o sinal $2 (vazio: animação inteira)
				"$lp/probe" max "${1:-1500}" >"$lp/max" &
				sleep 0.05
				"$lp/lp" --show
				if [ -n "${2:-}" ]; then
					sleep "$(printf '0.%03d' "$1")"
					kill "-$2" "$lp_d"
					wait "$lp_d" 2>/dev/null
				fi
				wait $!
			}
			"$lp/probe" hold 20000 2>/dev/null &
			sleep 0.3
			[ "$("$lp/probe" now)" = "24x24 left_ptr" ] || fail "locate-pointer: cursor inicial $("$lp/probe" now)"
			daemon
			grow
			[ "$(cat "$lp/max")" = "72x72" ] || fail "locate-pointer: o cursor não cresceu para 72x72 ($(cat "$lp/max"))"
			[ "$("$lp/probe" now)" = "24x24 left_ptr" ] || fail "locate-pointer: depois da animação: $("$lp/probe" now 2>&1)"
			[ "$(cat "$lp/rt/big-wm-locate-pointer$DISPLAY.names")" = left_ptr ] || fail "locate-pointer: nome trocado não anotado"
			"$lp/lp" 2>/dev/null
			[ "$(wc -l <"$lp/rt/big-wm-locate-pointer$DISPLAY.pid")" = 1 ] && kill -0 "$lp_d" ||
				fail "locate-pointer: segundo daemon no mesmo display"
			grow 450 TERM
			[ "$("$lp/probe" now)" = "24x24 left_ptr" ] || fail "locate-pointer: depois de SIGTERM: $("$lp/probe" now 2>&1)"
			daemon
			grow 450 KILL
			: >"$lp/log"
			daemon
			normal || fail "locate-pointer: depois de SIGKILL e de outro daemon: $("$lp/probe" now 2>&1)"
			grep -q 'assumindo o cursor "left_ptr"' "$lp/log" || fail "locate-pointer: o daemon novo não assumiu os cursores"
			kill "$lp_d"
			wait "$lp_d"
			# sem daemon: janela por cima, o cursor do servidor não muda de dono
			"$lp/probe" max 1500 >"$lp/max" &
			sleep 0.05
			"$lp/lp" --show 2>>"$lp/log"
			wait $!
			[ "$(cat "$lp/max")" = "24x24" ] || fail "locate-pointer: --show sem daemon trocou o cursor ($(cat "$lp/max"))"
			[ "$("$lp/probe" now)" = "24x24 left_ptr" ] || fail "locate-pointer: --show sem daemon: $("$lp/probe" now 2>&1)"
			exit "$lp_bad"
		) || failures=$((failures + 1))
		kill "$lp_x" 2>/dev/null
		wait "$lp_x" 2>/dev/null
	fi
fi
rm -rf "$lp"
for m in data/GNUstep/Defaults/WMRootMenu data/GNUstep/Defaults/WMRootMenu.pt_BR; do
	grep -q 'EXEC, "big-wm-locate-pointer --toggle"),\?$' "$m" || fail "$m: falta Localizar o ponteiro ao sacudir"
done
pass "big-wm-locate-pointer (detector, liga/desliga, menu; com Xvfb: cursor do servidor, SIGTERM, SIGKILL)"

# Efeitos visuais (big-wm-compositor): desligar grava o big-wm-picom.desktop
# do usuário com Hidden=true e a marca, e para o picom; ligar apaga só o
# arquivo marcado; um big-wm-picom.desktop do usuário nunca é tocado, nem o
# picom.desktop (o picom dos outros desktops); no Wayland só avisa.
# systemctl e notify-send falsos (anotam as chamadas). Os dois menus têm o
# item, e a migração o põe uma vez num menu antigo.
cp=$(mktemp -d)
mkdir -p "$cp/bin" "$cp/home"
printf '#!/bin/sh\necho "$*" >>"%s/systemctl.log"\n' "$cp" >"$cp/bin/systemctl"
printf '#!/bin/sh\nexit 0\n' >"$cp/bin/notify-send"
chmod +x "$cp/bin/systemctl" "$cp/bin/notify-send"
cp_run() { env -u WAYLAND_DISPLAY HOME="$cp/home" XDG_CONFIG_HOME="$cp/home/.config" XDG_SESSION_TYPE=x11 \
	PATH="$cp/bin:$PATH" session/bin/big-wm-compositor "$@" >/dev/null 2>&1; }
cp_file=$cp/home/.config/autostart/big-wm-picom.desktop
cp_unit='app-big\x2dwm\x2dpicom@autostart.service'
cp_run --disable && grep -qx 'Hidden=true' "$cp_file" && grep -qx 'X-BigWM-Compositor=off' "$cp_file" &&
	[ ! -e "$cp/home/.config/autostart/picom.desktop" ] &&
	grep -qxF -- "--user stop $cp_unit" "$cp/systemctl.log" ||
	fail "big-wm-compositor --disable: $(cat "$cp_file" "$cp/systemctl.log" 2>&1)"
[ "$(env -u WAYLAND_DISPLAY HOME="$cp/home" XDG_CONFIG_HOME="$cp/home/.config" XDG_SESSION_TYPE=x11 PATH="$cp/bin:$PATH" session/bin/big-wm-compositor --status 2>/dev/null)" = off ] ||
	fail "big-wm-compositor --status não disse off"
cp_run --toggle && [ ! -e "$cp_file" ] && grep -qxF -- "--user start $cp_unit" "$cp/systemctl.log" ||
	fail "big-wm-compositor --toggle não religou: $(cat "$cp/systemctl.log")"
printf '[Desktop Entry]\nType=Application\nName=meu picom\nExec=picom --backend glx\n' >"$cp_file"
cp_run --disable && fail "big-wm-compositor --disable aceitou um big-wm-picom.desktop do usuário"
grep -q 'meu picom' "$cp_file" || fail "big-wm-compositor sobrescreveu o big-wm-picom.desktop do usuário"
rm -f "$cp_file"
ln -s "$cp/nao-existe" "$cp_file"
cp_run --disable && fail "big-wm-compositor --disable aceitou um link simbólico do usuário"
[ -L "$cp_file" ] && [ ! -e "$cp/nao-existe" ] || fail "big-wm-compositor escreveu através do link simbólico do usuário"
rm -f "$cp_file"
cp_run --disable || fail "big-wm-compositor --disable (de novo)"
printf '#!/bin/sh\necho "$*" >>"%s/systemctl.log"\ncase "$*" in *start*) exit 1;; esac\n' "$cp" >"$cp/bin/systemctl"
cp_run --enable && fail "big-wm-compositor --enable disse que religou com o systemctl start falhando"
rm -f "$cp_file"
env WAYLAND_DISPLAY=wayland-0 HOME="$cp/home" XDG_CONFIG_HOME="$cp/home/.config" PATH="$cp/bin:$PATH" \
	session/bin/big-wm-compositor --disable >/dev/null 2>&1 && fail "big-wm-compositor agiu no Wayland"
[ ! -e "$cp_file" ] || fail "big-wm-compositor gravou o big-wm-picom.desktop no Wayland"
for m in data/GNUstep/Defaults/WMRootMenu data/GNUstep/Defaults/WMRootMenu.pt_BR; do
	grep -q 'EXEC, "big-wm-compositor --toggle"),\?$' "$m" || fail "$m: falta Efeitos visuais (compositor)"
done
# Migração: um menu antigo (sem o item) recebe a linha logo abaixo do
# "Localizar o ponteiro", uma vez, e continua uma property list válida.
sed '/big-wm-compositor --toggle/d; /big-wm-screen-reader/d; /big-wm-narrator/d; s/^\(    ("Localizar o ponteiro ao sacudir", EXEC, "big-wm-locate-pointer --toggle")\),$/\1/' \
	data/GNUstep/Defaults/WMRootMenu.pt_BR >"$cp/menu"
grep -q 'big-wm-compositor' "$cp/menu" && fail "teste: o menu antigo já tem o item"
bash -c 'log() { :; }; eval "$(sed -n "/^migrate_compositor_menu()/,/^}/p" session/bin/big-wm-firstrun)"; migrate_compositor_menu "$1"; migrate_compositor_menu "$1"' _ "$cp/menu"
[ "$(grep -c 'EXEC, "big-wm-compositor --toggle")$' "$cp/menu")" = 1 ] &&
	grep -q '^    ("Efeitos visuais (compositor)", EXEC, "big-wm-compositor --toggle")$' "$cp/menu" &&
	python3 -I tests/plistcheck.py --wings "$cp/menu" ||
	fail "firstrun: migração de Efeitos visuais no menu antigo: $(grep -n -A1 'locate-pointer' "$cp/menu")"
# Desligado por uma versão anterior (o picom.desktop marcado escondia o
# picom de todos os desktops): o firstrun o passa ao big-wm-picom.desktop e
# refaz as unidades; um picom.desktop do usuário fica.
cp_old=$cp/home/.config/autostart/picom.desktop
# shellcheck disable=SC2016 # expandido pelo bash -c
cp_migrate() { env HOME="$cp/home" XDG_CONFIG_HOME="$cp/home/.config" PATH="$cp/bin:$PATH" bash -c \
	'log() { :; }; config_home=$XDG_CONFIG_HOME; eval "$(sed -n "/^migrate_compositor_off()/,/^}/p" session/bin/big-wm-firstrun)"; migrate_compositor_off'; }
printf '#!/bin/sh\necho "$*" >>"%s/systemctl.log"\n' "$cp" >"$cp/bin/systemctl"
printf '[Desktop Entry]\nType=Application\nName=picom\nHidden=true\nX-BigWM-Compositor=off\n' >"$cp_old"
: >"$cp/systemctl.log"
cp_migrate
[ ! -e "$cp_old" ] && grep -qx 'Hidden=true' "$cp_file" && grep -qx 'X-BigWM-Compositor=off' "$cp_file" &&
	grep -qx -- '--user daemon-reload' "$cp/systemctl.log" ||
	fail "firstrun: Efeitos visuais desligados antes não passaram ao big-wm-picom.desktop"
printf '[Desktop Entry]\nType=Application\nName=meu picom\nExec=picom --config x.conf\n' >"$cp_old"
cp_migrate
grep -q 'meu picom' "$cp_old" || fail "firstrun: mexeu no picom.desktop do usuário"
rm -rf "$cp"
pass "big-wm-compositor (desliga, liga, status, arquivo do usuário intocado, Wayland, menus, migrações)"

# Forçar o fechamento no X11 (big-wm-xkill, Ctrl+Alt+Esc): compila sem
# avisos; recusa a sessão (gerenciador, serviços, componentes, dockapps) e
# aceita aplicativos; o cursor da caveira é um Xcursor com os tamanhos
# usados pelo wlmaker (escala 1 a 4) e o ponto ativo no centro.
xk=$(mktemp -d)
if command -v cc >/dev/null && pkg-config --exists x11 xcursor xres 2>/dev/null; then
	read -ra xk_flags <<<"$(pkg-config --cflags --libs x11 xcursor xres)"
	if cc -std=c11 -D_GNU_SOURCE -O2 -Wall -Wextra -Werror -o "$xk/xk" session/kill/big-wm-xkill.c "${xk_flags[@]}"; then
		[ "$("$xk/xk" --protected wmaker wmclock big-wm-tray wlmdock Xwayland systemd dbus-daemon pipewire firefox xterm python3 | tr '\n' ' ')" = \
			"wmaker protegido wmclock protegido big-wm-tray protegido wlmdock protegido Xwayland protegido systemd protegido dbus-daemon protegido pipewire protegido firefox livre xterm livre python3 livre " ] ||
			fail "big-wm-xkill: nomes protegidos"
		# A mesma recusa por PID, que a lista do Wayland (big-wm-kill) usa: o
		# PID 1, um ancestral, um serviço da sessão (comm cortado em 15 bytes,
		# como o do diálogo do portal), outro usuário; um aplicativo passa. O
		# big-wm-kill não adivinha entre duas instâncias nem aceita o PID que o
		# D-Bus der de outro usuário ou de um proxy do Flatpak.
		# O nome da instância é só deste teste: outra execução dos testes ao
		# mesmo tempo teria outra instância com o mesmo nome.
		xk_single=bwkill$$
		for xk_name in xdg-desktop-portal-gtk firefox "$xk_single" xdg-dbus-proxy bwrap; do
			ln -s "$(command -v sleep)" "$xk/$xk_name"
		done
		ln -s xk "$xk/big-wm-xkill"
		"$xk/xdg-desktop-portal-gtk" 30 &
		xk_portal=$!
		"$xk/firefox" 30 &
		xk_app=$!
		# Um arquivo aberto com nome de programa da sessão não protege o
		# aplicativo; o script de um interpretador, sim.
		ln -s "$(command -v tail)" "$xk/mpv"
		: >"$xk/big-wm-shot.png"
		"$xk/mpv" -f "$xk/big-wm-shot.png" &
		xk_data=$!
		printf 'sleep 30\n' >"$xk/big-wm-tray"
		bash "$xk/big-wm-tray" &
		xk_script=$!
		for _ in {1..50}; do
			[ "$(<"/proc/$xk_portal/comm")" = xdg-desktop-por ] && [ "$(<"/proc/$xk_app/comm")" = firefox ] &&
				[ "$(tr '\0' ' ' <"/proc/$xk_data/cmdline")" = "$xk/mpv -f $xk/big-wm-shot.png " ] &&
				[ "$(tr '\0' ' ' <"/proc/$xk_script/cmdline")" = "bash $xk/big-wm-tray " ] && break
			sleep 0.1
		done
		[ "$("$xk/xk" --protected-pid 1 $$ "$xk_portal" "$xk_app" "$xk_data" "$xk_script" 0 abc | tr '\n' ' ')" = \
			"1 protegido $$ protegido $xk_portal protegido $xk_app livre $xk_data livre $xk_script protegido 0 protegido abc protegido " ] ||
			fail "big-wm-xkill: recusa por PID (PID 1, ancestral, portal, firefox, arquivo com nome da sessão, script, inválidos)"
		kill "$xk_data" "$xk_script" 2>/dev/null
		xk_root=$(python3 -I -c '
import os
up, p = set(), os.getpid()
while p > 1:
    up.add(p)
    with open(f"/proc/{p}/stat") as f:
        p = int(f.read().rpartition(")")[2].split()[1])
for e in os.listdir("/proc"):
    try:
        if e.isdigit() and int(e) > 1 and int(e) not in up and os.stat(f"/proc/{e}").st_uid != os.getuid():
            print(e)
            break
    except FileNotFoundError:
        pass
')
		if [ -n "$xk_root" ]; then
			[ "$("$xk/xk" --protected-pid "$xk_root")" = "$xk_root protegido" ] ||
				fail "big-wm-xkill: aceitou o processo $xk_root de outro usuário"
		else
			echo "aviso: nenhum processo de outro usuário, recusa por usuário do big-wm-xkill pulada" >&2
		fi
		# A resposta do gdbus(1) traz o tipo antes do número.
		printf '#!/bin/sh\necho "(uint32 12345,)"\n' >"$xk/gdbus"
		chmod +x "$xk/gdbus"
		env -u DISPLAY PATH="$xk:$PATH" python3 -I -B - session/bin/big-wm-kill "$xk_portal" "$xk_app" "$xk/$xk_single" <<'PY' ||
import importlib.machinery, importlib.util, io, os, subprocess, sys
loader = importlib.machinery.SourceFileLoader("big_wm_kill", sys.argv[1])
kill = importlib.util.module_from_spec(importlib.util.spec_from_loader("big_wm_kill", loader))
loader.exec_module(kill)
portal, app = int(sys.argv[2]), int(sys.argv[3])
single = os.path.basename(sys.argv[4])
assert kill.protected(portal) and not kill.protected(app), "recusa do portal ou do firefox"
assert kill.pid_from_dbus("org.example.App") == 12345, "PID lido da resposta do gdbus"
kill.pid_from_dbus = lambda _app_id: 1
assert kill.find_pid("org.example.BwKillProbe") is None, "PID do D-Bus de outro usuário aceito"
kill.pid_from_dbus = lambda _app_id: app
assert kill.find_pid("org.mozilla.firefox") == app, "PID do D-Bus do próprio aplicativo recusado"
# O servidor de um aplicativo pode ter outro nome (org.gnome.Terminal é o
# gnome-terminal-server): o PID do D-Bus vale.
assert kill.find_pid("org.example.BwKillProbe") == app, "PID do D-Bus de outro executável recusado"
# Num Flatpak o dono do nome é um proxy: ele não vale e a busca pelo nome
# acha o aplicativo.
one = subprocess.Popen([sys.argv[4], "30"])
bin_dir = os.path.dirname(sys.argv[4])
for proxy_name in ("xdg-dbus-proxy", "bwrap"):
    proxy = subprocess.Popen([os.path.join(bin_dir, proxy_name), "30"])
    kill.pid_from_dbus = lambda _app_id, pid=proxy.pid: pid
    assert kill.find_pid(f"org.example.{single}") == one.pid, f"PID do D-Bus do {proxy_name} aceito"
    proxy.kill()
    proxy.wait()
real_open = open
def flatpak_open(path, *args, **kwargs):
    if path == f"/proc/{app}/cgroup":
        return io.StringIO("0::/user.slice/user-1000.slice/user@1000.service/app.slice/"
                           f"app-flatpak-org.example.{single}-12345.scope\n")
    return real_open(path, *args, **kwargs)
kill.open = flatpak_open
kill.pid_from_dbus = lambda _app_id: app
assert kill.find_pid(f"org.example.{single}") == one.pid, "PID do D-Bus no cgroup app-flatpak-* aceito"
del kill.open
kill.pid_from_dbus = lambda _app_id: None
two = subprocess.Popen([sys.argv[4], "30"])
assert kill.find_pid(single) is None, "escolheu uma de duas instâncias"
two.kill()
two.wait()
assert kill.find_pid(single) == one.pid, "instância única não encontrada"
one.kill()
one.wait()
# Encerrar pelo pidfd: SIGTERM, e SIGKILL para quem o ignora; um pidfd de
# processo que já saiu não sinaliza ninguém (o PID pode ter outro dono).
term = subprocess.Popen([sys.argv[4], "30"])
fd = os.pidfd_open(term.pid)
kill.terminate(fd)
os.close(fd)
assert term.wait(timeout=1) == -15, "SIGTERM não encerrou"
stubborn = subprocess.Popen([sys.executable, "-c", "import signal, time; signal.signal(signal.SIGTERM, "
                             "signal.SIG_IGN); print(flush=True); time.sleep(30)"], stdout=subprocess.PIPE)
stubborn.stdout.readline()
fd = os.pidfd_open(stubborn.pid)
kill.terminate(fd)
os.close(fd)
assert stubborn.wait(timeout=1) == -9, "quem ignora o SIGTERM não levou o SIGKILL"
gone = subprocess.Popen(["true"])
fd = os.pidfd_open(gone.pid)
gone.wait()
kill.terminate(fd)
os.close(fd)
os.environ["PATH"] = "/nonexistent"
assert kill.protected(app), "sem o big-wm-xkill, encerrou mesmo assim"
PY
			fail "big-wm-kill: recusa e escolha do processo (Wayland)"
		kill "$xk_portal" "$xk_app"
		wait "$xk_portal" "$xk_app" 2>/dev/null
	else
		fail "big-wm-xkill não compila sem avisos"
	fi
fi
python3 -I - data/icons/big-wm-skull/cursors/pirate <<'PY' || fail "big-wm-skull: cursor pirate inválido"
import struct, sys
d = open(sys.argv[1], "rb").read()
magic, hsize, ver, ntoc = struct.unpack_from("<4sIII", d)
assert magic == b"Xcur" and ntoc > 0
sizes = set()
for i in range(ntoc):
    typ, sub, pos = struct.unpack_from("<III", d, 16 + 12 * i)
    _, _, nom, _, w, h, xh, yh, _ = struct.unpack_from("<9I", d, pos)
    assert typ == 0xFFFD0002 and w == h == nom and xh == yh == round(w / 2), (w, xh)
    sizes.add(w)
assert {24, 48, 72, 96} <= sizes, sizes
PY
rm -rf "$xk"
pass "big-wm-xkill (compila, nomes protegidos) e o cursor da caveira (big-wm-skull)"

# Ampliação da tela no X11 (plugin do picom): as contas e a configuração (sem
# X); com Xvfb, picom e xdotool, a tela de verdade: Ctrl+Alt+rolagem amplia
# mantendo sob o ponteiro o que estava sob ele, a rolagem sem os
# modificadores não amplia, Ctrl+Alt+0 volta ao quadro original e, parado,
# o plugin não pede quadros.
zt=$(mktemp -d)
cc -std=c11 -D_GNU_SOURCE -DZOOM_SELFTEST -O2 -Wall -Wextra -Werror -o "$zt/selftest" \
	session/zoom/big-wm-picom-zoom.c -lm || fail "big-wm-picom-zoom (contas) não compila sem avisos"
if [ -x "$zt/selftest" ]; then
	"$zt/selftest" >"$zt/out" || fail "big-wm-picom-zoom: $(grep FALHOU "$zt/out")"
fi
zoom_libs="xcb xcb-xinput xcb-randr xcb-keysyms pixman-1"
zt_full=0
# shellcheck disable=SC2086 # lista de pacotes do pkg-config
if pkg-config --exists $zoom_libs 2>/dev/null && [ -e /usr/include/ev.h ]; then
	read -ra zt_cflags <<<"$(pkg-config --cflags $zoom_libs)"
	read -ra zt_libs <<<"$(pkg-config --libs $zoom_libs)"
	cc -std=c11 -D_GNU_SOURCE -O2 -Wall -Wextra -Werror -fPIC -shared "${zt_cflags[@]}" \
		-o "$zt/zoom.so" session/zoom/big-wm-picom-zoom.c "${zt_libs[@]}" -lev -lm &&
		zt_full=1 || fail "big-wm-picom-zoom.so não compila sem avisos"
fi
xvfb=${BIG_WM_TEST_XVFB:-$(command -v Xvfb || true)}
if [ "$zt_full" = 1 ] && [ -n "$xvfb" ] && command -v picom >/dev/null && command -v xdotool >/dev/null &&
	command -v xprop >/dev/null &&
	cc -std=c11 -O2 -Wall -Werror -o "$zt/probe" tests/zoom-probe.c "${zt_libs[@]}"; then
	tests/integration/xvfb -displayfd 3 -screen 0 800x600x24 -nolisten tcp -noreset 3>"$zt/dpy" >/dev/null 2>&1 &
	zt_x=$!
	for _ in $(seq 50); do [ -s "$zt/dpy" ] && break; sleep 0.1; done
	mkdir -p "$zt/cfg/big-wm"
	printf 'enabled=true\nmax-level=8\nstep=1.25\nanimation-ms=120\n' >"$zt/cfg/big-wm/zoom.conf"
	: >"$zt/picom.conf"
	(
		zt_bad=0
		fail() {
			echo "FALHOU: $*" >&2
			zt_bad=1
		}
		# shellcheck disable=SC2030,SC2031
		DISPLAY=":$(cat "$zt/dpy")"
		# shellcheck disable=SC2030,SC2031
		export DISPLAY XDG_CONFIG_HOME=$zt/cfg
		"$zt/probe" show &
		zt_p=$!
		picom --config "$zt/picom.conf" --backend xrender --plugins "$zt/zoom.so" 2>"$zt/picom.log" &
		zt_c=$!
		serial() { xprop -root _BIG_WM_ZOOM 2>/dev/null | sed -n 's/.* = //p'; }
		for _ in $(seq 50); do [ -n "$(serial)" ] && break; sleep 0.1; done
		[ -n "$(serial)" ] || fail "zoom: o picom não carregou o plugin ($(head -c 300 "$zt/picom.log"))"
		red() { "$zt/probe" pixel "$1" "$2" | cut -d' ' -f1; }
		# Espera a animação do zoom chegar ao valor (até 5 s): com a máquina
		# ocupada, um sleep fixo media no meio da animação.
		settle() {
			local i v
			for i in $(seq 50); do
				v=$(red "$1" "$2")
				[ "$v" -ge "$3" ] && [ "$v" -le "$4" ] && break
				sleep 0.1
			done
		}
		xdotool mousemove 400 300
		sleep 0.5
		[ "$(red 400 300)" = 100 ] && [ "$(red 600 300)" = 150 ] ||
			fail "zoom: listras antes de ampliar: $(red 400 300) $(red 600 300)"
		xdotool click 4 click 4
		sleep 0.5
		[ "$(red 600 300)" = 150 ] || fail "zoom: a rolagem sem modificadores ampliou"
		xdotool keydown ctrl keydown alt click 4 click 4 click 4 click 4 keyup alt keyup ctrl
		sleep 0.8; settle 600 300 119 121
		# 1.25^4: sob o ponteiro o mesmo; 200 px à direita, 400 + 200/2.44 = 482.
		r=$(red 400 300)
		[ "$r" -ge 99 ] && [ "$r" -le 101 ] || fail "zoom: o ponto sob o ponteiro mudou ($r, era 100)"
		r=$(red 600 300)
		[ "$r" -ge 119 ] && [ "$r" -le 121 ] || fail "zoom: 200 px à direita mostra $r (esperado ~120)"
		s1=$(serial)
		sleep 1
		[ "$(serial)" = "$s1" ] || fail "zoom: parado, o plugin continua pedindo quadros"
		xdotool mousemove 700 300
		sleep 0.5; settle 700 300 174 176
		r=$(red 700 300)
		[ "$r" -ge 174 ] && [ "$r" -le 176 ] || fail "zoom: o ponteiro andou e a área não o seguiu ($r, era 175)"
		xdotool key ctrl+alt+0
		sleep 0.8; settle 600 300 150 150
		[ "$(red 600 300)" = 150 ] && [ "$(red 100 50)" = 25 ] ||
			fail "zoom: Ctrl+Alt+0 não voltou ao quadro original: $(red 600 300) $(red 100 50)"
		# Menu Aparência > Aumentar/Diminuir Escala (big-wm-zoom): o mesmo
		# passo da roda, pela seleção do plugin; sem o plugin, avisa e sai 1.
		xdotool mousemove 400 300
		zoomcli() { PATH=$zt/nobin LANG=C session/bin/big-wm-zoom "$@" 2>>"$zt/cli.log"; }
		mkdir -p "$zt/nobin"
		zoomcli in && zoomcli in && zoomcli in && zoomcli in || fail "big-wm-zoom in: $(cat "$zt/cli.log")"
		sleep 0.8; settle 600 300 119 121
		r=$(red 600 300)
		[ "$r" -ge 119 ] && [ "$r" -le 121 ] || fail "big-wm-zoom in x4: 200 px à direita mostra $r (esperado ~120)"
		zoomcli out && zoomcli out && zoomcli out && zoomcli out || fail "big-wm-zoom out: $(cat "$zt/cli.log")"
		sleep 0.8; settle 600 300 150 150
		[ "$(red 600 300)" = 150 ] || fail "big-wm-zoom out x4 não voltou ao quadro original: $(red 600 300)"
		zoomcli in && sleep 0.5 && zoomcli reset && sleep 0.8 && settle 600 300 150 150
		[ "$(red 600 300)" = 150 ] || fail "big-wm-zoom reset não voltou ao quadro original: $(red 600 300)"
		zoomcli zoom-errado 2>/dev/null; [ $? = 2 ] || fail "big-wm-zoom: argumento inválido não deu erro de uso"
		kill "$zt_c" 2>/dev/null
		wait "$zt_c" 2>/dev/null
		zoomcli in && fail "big-wm-zoom: sem o plugin, não avisou"
		grep -q "not running" "$zt/cli.log" || fail "big-wm-zoom: sem o plugin, sem a mensagem"
		kill "$zt_c" "$zt_p" 2>/dev/null
		wait "$zt_c" "$zt_p" 2>/dev/null
		exit "$zt_bad"
	) || failures=$((failures + 1))
	kill "$zt_x" 2>/dev/null
	wait "$zt_x" 2>/dev/null
	zt_msg="com Xvfb e picom: ampliação, rolagem normal, Ctrl+Alt+0, repouso, big-wm-zoom in/out/reset"
else
	zt_msg="sem Xvfb/picom/xdotool: só as contas"
fi
rm -rf "$zt"
pass "big-wm-picom-zoom ($zt_msg)"

# big-wm-picom: --no-use-damage só num servidor X sem aceleração 2D
# (modesetting sem offload = sem glamor, ou nenhum provedor RandR); com
# glamor e com os outros drivers, o picom de sempre. BIG_WM_PICOM_USE_DAMAGE
# e um --use-damage/--no-use-damage nos argumentos valem. Picom e xrandr falsos.
pt=$(mktemp -d)
# shellcheck disable=SC2016 # os $ são dos scripts falsos, não daqui
printf '#!/bin/sh\necho "$@"\n' >"$pt/picom"
# shellcheck disable=SC2016
printf '#!/bin/sh\n[ -n "$PROVIDERS" ] || exit 1\nprintf "%%s\\n" "$PROVIDERS"\n' >"$pt/xrandr"
chmod +x "$pt/picom" "$pt/xrandr"
pt_run() { env -i PATH="$pt:/usr/bin:/bin" BIG_WM_PICOM_ZOOM=/nonexistent "$@" sh session/zoom/big-wm-picom --config c 2>/dev/null; }
ms2d='Providers: number : 1
Provider 0: id: 0x40 cap: 0x2, Sink Output crtcs: 1 outputs: 1 associated providers: 0 name:modesetting'
msgl='Providers: number : 1
Provider 0: id: 0x40 cap: 0xf, Source Output, Sink Output, Source Offload, Sink Offload crtcs: 1 outputs: 1 associated providers: 0 name:modesetting'
intel='Providers: number : 1
Provider 0: id: 0x48 cap: 0xb, Source Output, Sink Output, Sink Offload crtcs: 3 outputs: 4 associated providers: 0 name:Intel'
nvidia='Providers: number : 1
Provider 0: id: 0x1b8 cap: 0x1, Source Output crtcs: 4 outputs: 6 associated providers: 0 name:NVIDIA-0'
pt_ok=1
[ "$(pt_run PROVIDERS="$ms2d")" = "--no-use-damage --config c" ] || pt_ok=0
[ "$(pt_run PROVIDERS='Providers: number : 0')" = "--no-use-damage --config c" ] || pt_ok=0
[ "$(pt_run PROVIDERS="$msgl")" = "--config c" ] || pt_ok=0
[ "$(pt_run PROVIDERS="$intel")" = "--config c" ] || pt_ok=0
[ "$(pt_run PROVIDERS="$nvidia")" = "--config c" ] || pt_ok=0
[ "$(pt_run)" = "--config c" ] || pt_ok=0 # xrandr falhou: nada muda
[ "$(pt_run PROVIDERS="$ms2d" BIG_WM_PICOM_USE_DAMAGE=on)" = "--use-damage --config c" ] || pt_ok=0
[ "$(pt_run PROVIDERS="$msgl" BIG_WM_PICOM_USE_DAMAGE=off)" = "--no-use-damage --config c" ] || pt_ok=0
[ "$(env -i PATH="$pt:/usr/bin:/bin" PROVIDERS="$ms2d" BIG_WM_PICOM_ZOOM=/nonexistent sh session/zoom/big-wm-picom --use-damage 2>/dev/null)" = "--use-damage" ] || pt_ok=0
rm -rf "$pt"
if [ "$pt_ok" = 1 ]; then
	pass "big-wm-picom: --no-use-damage só sem aceleração 2D no servidor X (modesetting sem glamor); escolha do usuário respeitada"
else
	fail "big-wm-picom: escolha do use-damage errada"
fi

# big-wm-x11-repaint --picom-pid: depois de a raiz mudar de tamanho (ou de
# a saída primária mudar), um só SIGUSR1 ao picom (tira o picom 13 com vsync do laço de repintura); nada se
# o tamanho não mudou; nada a um processo que não é o picom (PID
# reaproveitado). O drop-in passa o PID. Com Xvfb: a raiz não muda de
# tamanho, o ConfigureNotify é sintético.
# shellcheck disable=SC2016 # $MAINPID é do systemd, não do shell
grep -qx 'ExecStartPost=-/usr/lib/big-wm/big-wm-x11-repaint --picom-pid $MAINPID' \
	session/autostart/big-wm-picom-repaint.conf ||
	fail "drop-in do picom não passa o \$MAINPID ao big-wm-x11-repaint"
xr=$(mktemp -d)
xvfb=${BIG_WM_TEST_XVFB:-$(command -v Xvfb || true)}
xr_bin=$xr/big-wm-x11-repaint
if command -v cc >/dev/null && pkg-config --exists x11 xrandr 2>/dev/null; then
	read -ra xr_flags <<<"$(pkg-config --cflags --libs x11 xrandr)"
	cc -std=c11 -D_GNU_SOURCE -O2 -Wall -Wextra -Werror -o "$xr_bin" session/x11-repaint/big-wm-x11-repaint.c "${xr_flags[@]}" ||
		fail "big-wm-x11-repaint não compila sem avisos"
fi
if [ -n "$xvfb" ] && [ -x "$xr_bin" ]; then
	tests/integration/xvfb -displayfd 3 -screen 0 800x600x24 -nolisten tcp 3>"$xr/dpy" >/dev/null 2>&1 &
	xr_x=$!
	for _ in $(seq 50); do [ -s "$xr/dpy" ] && break; sleep 0.1; done
	(
		xr_bad=0
		fail() {
			echo "FALHOU: $*" >&2
			xr_bad=1
		}
		# shellcheck disable=SC2031
		DISPLAY=":$(cat "$xr/dpy")"
		export DISPLAY
		# "picom" e "outro" falsos: anotam cada SIGUSR1 (o nome do processo é
		# o do script)
		for name in picom outro; do
			printf '#!/bin/bash\ntrap "echo usr1 >>%s/%s.log" USR1\nwhile :; do sleep 0.05; done\n' \
				"$xr" "$name" >"$xr/$name"
			chmod +x "$xr/$name"
		done
		"$xr/picom" &
		xr_p=$!
		"$xr/outro" &
		xr_o=$!
		count() { [ -e "$xr/$1.log" ] && wc -l <"$xr/$1.log" || echo 0; }
		# O picom chega a $1 SIGUSR1 (em até 10 s, com a máquina ocupada) e
		# não passa disso: um a mais sairia 1 s depois (RESET_DELAY).
		counted() {
			local _
			for _ in $(seq 100); do [ "$(count picom)" -ge "$1" ] && break; sleep 0.1; done
			sleep 1.5
			[ "$(count picom)" = "$1" ]
		}
		# sem compositor na tela, cada um espera até 5 s antes de vigiar
		"$xr_bin" --picom-pid "$xr_p" 2>>"$xr/repaint.log" &
		xr_r1=$!
		"$xr_bin" --picom-pid "$xr_o" 2>>"$xr/repaint.log" &
		xr_r2=$!
		wait "$xr_r1" && wait "$xr_r2" || fail "big-wm-x11-repaint --picom-pid saiu com erro"
		sleep 0.3
		python3 -I tests/x11-root-configure.py 800 600 # mesmo tamanho
		sleep 1.5
		[ "$(count picom)" = 0 ] || fail "x11-repaint: SIGUSR1 sem mudar de tamanho"
		python3 -I tests/x11-root-configure.py 1360 768
		sleep 0.3
		python3 -I tests/x11-root-configure.py 1920 1080 # o xrandr muda em seguida
		counted 1 || fail "x11-repaint: $(count picom) SIGUSR1 (esperado 1) depois de mudar de tamanho"
		[ "$(count outro)" = 0 ] || fail "x11-repaint: SIGUSR1 a um processo que não é o picom"
		python3 -I tests/x11-root-configure.py 1280 800
		counted 2 || fail "x11-repaint: $(count picom) SIGUSR1 (esperados 2) depois da segunda mudança de tamanho"
		# trocar a saída primária (o tamanho fica) também põe o picom no
		# laço: o gatilho é o RRScreenChangeNotify. Antes, o tamanho que o
		# helper guarda volta ao real (800x600): o servidor manda um
		# ConfigureNotify de verdade junto, e com o tamanho sintético
		# diferente ele sozinho daria o SIGUSR1, mesmo sem o RandR.
		if command -v xrandr >/dev/null; then
			python3 -I tests/x11-root-configure.py 800 600
			counted 3 || fail "x11-repaint: $(count picom) SIGUSR1 (esperados 3) de volta ao tamanho real"
			xr_base=$(count picom)
			xr_out=$(xrandr | awk '$2 == "connected" { print $1; exit }')
			xrandr --output "$xr_out" --primary
			counted $((xr_base + 1)) ||
				fail "x11-repaint: $(($(count picom) - xr_base)) SIGUSR1 (esperado 1) depois de trocar a saída primária"
		fi
		# Tela bloqueada (xsecurelock): o SIGUSR1 espera o desbloqueio. Ao
		# refazer a sessão, o picom desmapeia a janela de sobreposição onde
		# o xsecurelock desenha: a tela pisca com "INCOMPATIBLE COMPOSITOR".
		xr_base=$(count picom)
		python3 -I tests/x11-fake-lock.py >"$xr/lock.out" &
		xr_l=$!
		for _ in $(seq 50); do grep -q pronto "$xr/lock.out" && break; sleep 0.1; done
		grep -q pronto "$xr/lock.out" || fail "x11-repaint: a janela falsa do bloqueio não subiu"
		python3 -I tests/x11-root-configure.py 1024 768
		# o SIGUSR1 sairia 1 s depois (RESET_DELAY): 2 s sem nenhum
		sleep 2
		[ "$(count picom)" = "$xr_base" ] || fail "x11-repaint: SIGUSR1 com a tela bloqueada"
		kill "$xr_l" 2>/dev/null
		wait "$xr_l" 2>/dev/null
		counted $((xr_base + 1)) ||
			fail "x11-repaint: $(($(count picom) - xr_base)) SIGUSR1 (esperado 1) depois do desbloqueio"
		kill "$xr_p" "$xr_o" 2>/dev/null
		wait "$xr_p" "$xr_o" 2>/dev/null
		exit "$xr_bad"
	) || failures=$((failures + 1))
	kill "$xr_x" 2>/dev/null # leva junto os big-wm-x11-repaint (conexão fechada)
	wait "$xr_x" 2>/dev/null
	xr_msg="com Xvfb: SIGUSR1 ao picom uma vez por mudança de tamanho ou da saída primária; com a tela bloqueada, só depois do desbloqueio"
else
	xr_msg="sem Xvfb: só o drop-in"
fi
rm -rf "$xr"
pass "big-wm-x11-repaint e o laço do picom ao mudar a resolução ($xr_msg)"

# startbigwm-wayland: o wlmaker que sai com erro logo ao iniciar (sem
# renderizador aceito pelo wlroots, ex.: VirtualBox com VMSVGA sem 3D)
# sobe de novo com WLR_RENDERER=pixman; a escolha do usuário (WLR_RENDERER),
# uma saída normal e uma falha tardia não repetem. wlmaker e ajudantes
# falsos; o script com /usr/lib/big-wm trocado pelo diretório do teste.
sw=$(mktemp -d)
mkdir -p "$sw/bin" "$sw/lib" "$sw/home"
for f in big-wm-firstrun big-wm-wprefs-sync big-wm-session-ctl logger; do
	printf '#!/bin/sh\nexit 0\n' >"$sw/bin/$f"
done
for f in big-wm-dock-audio big-wm-dock-clock big-wm-dock-controller; do printf '#!/bin/sh\nexit 0\n' >"$sw/lib/$f"; done
printf 'big_wm_nocsd() { :; }\nbig_wm_step() { shift; "$@"; }\n' >"$sw/lib/big-wm-env.sh"
# wlmaker falso: como o de verdade, zera o ~/.cache/wlmaker.log ao iniciar
# (até com --help); anota o WLR_RENDERER de cada vez; falha sem o pixman
# (SW_MODE=fail), sempre (always), trava com um FATAL (trap: sai com 133,
# SIGTRAP) ou sai bem (ok)
cat >"$sw/bin/wlmaker" <<'EOF'
#!/bin/sh
mkdir -p "$HOME/.cache"
echo "wlmaker $*" >"$HOME/.cache/wlmaker.log"
[ "$1" = --help ] && exit 0
echo "${WLR_RENDERER:-auto}" >>"$SW_LOG"
case $SW_MODE in
ok) exit 0 ;;
always) exit 1 ;;
trap) echo "(FATAL) ASSERT failed: teste" >>"$HOME/.cache/wlmaker.log"; exit 133 ;;
fail) [ "$WLR_RENDERER" = pixman ] && exit 0 || exit 1 ;;
esac
EOF
chmod +x "$sw/bin"/* "$sw/lib"/*
sed "s|/usr/lib/big-wm|$sw/lib|g" session/bin/startbigwm-wayland >"$sw/start"
sw_run() { # modo, WLR_RENDERER do usuário (vazio: nenhum), segundos para repetir
	: >"$sw/log"
	env -i PATH="$sw/bin:/usr/bin:/bin" HOME="${SW_HOME:-$sw/home}" SW_LOG="$sw/log" SW_MODE="$1" \
		${2:+WLR_RENDERER=$2} ${3:+BIG_WM_WAYLAND_RETRY_SECONDS=$3} bash "$sw/start"
	sw_status=$?
	sw_calls=$(tr '\n' ' ' <"$sw/log")
}
sw_run fail
[ "$sw_status" = 0 ] && [ "$sw_calls" = "auto pixman " ] ||
	fail "startbigwm-wayland: sem renderizador, não subiu de novo com o pixman ($sw_status: $sw_calls)"
sw_run fail gles2
[ "$sw_status" = 1 ] && [ "$sw_calls" = "gles2 " ] ||
	fail "startbigwm-wayland: trocou o WLR_RENDERER do usuário ($sw_status: $sw_calls)"
sw_run ok
[ "$sw_status" = 0 ] && [ "$sw_calls" = "auto " ] ||
	fail "startbigwm-wayland: repetiu uma saída normal ($sw_status: $sw_calls)"
sw_run always '' 0
[ "$sw_status" = 1 ] && [ "$sw_calls" = "auto " ] ||
	fail "startbigwm-wayland: repetiu uma falha tardia ($sw_status: $sw_calls)"
sw_run always
[ "$sw_status" = 1 ] && [ "$sw_calls" = "auto pixman " ] ||
	fail "startbigwm-wayland: o status da segunda tentativa se perdeu ($sw_status: $sw_calls)"
# O log da sessão anterior (a que travou) vira .old antes de qualquer
# execução do wlmaker, que o zeraria; uma sessão que termina num travamento
# fica também em ~/.cache/big-wm-crash (as 5 últimas).
mkdir -p "$sw/home/.cache/big-wm-crash"
echo "(FATAL) a sessão anterior" >"$sw/home/.cache/wlmaker.log"
for n in 1 2 3 4 5 6; do
	echo velho >"$sw/home/.cache/big-wm-crash/wlmaker-2026010$n-000000.log"
	touch -d "2026-01-0$n" "$sw/home/.cache/big-wm-crash/wlmaker-2026010$n-000000.log"
done
sw_run trap '' 0
grep -q 'a sessão anterior' "$sw/home/.cache/wlmaker.log.old" 2>/dev/null ||
	fail "startbigwm-wayland: o log da sessão que travou se perdeu ($(cat "$sw/home/.cache/wlmaker.log.old" 2>&1))"
sw_crash=$(ls -t "$sw/home/.cache/big-wm-crash"/wlmaker-*.log 2>/dev/null)
grep -q 'ASSERT failed: teste' "$(echo "$sw_crash" | head -n1)" 2>/dev/null ||
	fail "startbigwm-wayland: o log do travamento não foi para ~/.cache/big-wm-crash: $sw_crash"
[ "$(echo "$sw_crash" | wc -l)" = 5 ] ||
	fail "startbigwm-wayland: ~/.cache/big-wm-crash deve guardar 5 logs: $(echo "$sw_crash" | wc -l)"
[ "$(stat -c %a "$sw/home/.cache/big-wm-crash")" = 700 ] ||
	fail "startbigwm-wayland: ~/.cache/big-wm-crash só do usuário"
rm -f "$sw/home/.cache/big-wm-crash"/*
sw_run ok
[ -z "$(ls "$sw/home/.cache/big-wm-crash")" ] || fail "startbigwm-wayland: arquivou o log de uma saída normal"
# As duas tentativas (a do pixman vem no mesmo segundo) ficam guardadas.
sw_run always
[ "$(find "$sw/home/.cache/big-wm-crash" -name 'wlmaker-*.log' | wc -l)" = 2 ] ||
	fail "startbigwm-wayland: a segunda tentativa apagou o log da primeira: $(ls "$sw/home/.cache/big-wm-crash")"
# A limpeza tira os logs do Dock e do Clip junto, também com "wlmaker-" no
# caminho do cache.
swh="$sw/wlmaker-casa"
mkdir -p "$swh/.cache/big-wm-crash"
for n in 1 2 3 4 5 6; do
	for f in wlmaker wlmdock wlmdock-clip; do
		echo velho >"$swh/.cache/big-wm-crash/$f-2026010$n-000000.log"
		touch -d "2026-01-0$n" "$swh/.cache/big-wm-crash/$f-2026010$n-000000.log"
	done
done
echo "(FATAL) x" >"$swh/.cache/wlmaker.log"
SW_HOME=$swh sw_run trap '' 0
[ -e "$swh/.cache/big-wm-crash/wlmdock-20260102-000000.log" ] || [ -e "$swh/.cache/big-wm-crash/wlmdock-clip-20260102-000000.log" ] &&
	fail "startbigwm-wayland: os logs do Dock e do Clip do log apagado ficaram: $(ls "$swh/.cache/big-wm-crash")"
[ -e "$swh/.cache/big-wm-crash/wlmdock-20260106-000000.log" ] ||
	fail "startbigwm-wayland: a limpeza apagou o log do Dock de um log guardado"
grep -q -- '--help' session/bin/startbigwm-wayland && grep -qE '^[^#]*wlmaker --help' session/bin/startbigwm-wayland &&
	fail "startbigwm-wayland: rodar o wlmaker --help zera o log da sessão anterior"
# Uma sessão aberta de um terminal Wayland (Xephyr com o startbigwm, wlmaker
# aninhado) não passa ao big-wm-session-ctl o WAYLAND_DISPLAY da sessão em
# volta: o X11 usa o próprio DISPLAY e o "stop" do Wayland, nenhum.
# shellcheck disable=SC2016 # o script falso expande as variáveis quando roda
printf '#!/bin/sh\necho "$1 W=${WAYLAND_DISPLAY:-} D=${DISPLAY:-}" >>"$SW_LOG"\n' >"$sw/bin/big-wm-session-ctl"
for f in big-wm-monitors big-wm-theme setxkbmap xrdb wmaker big-wm-appmenu; do
	printf '#!/bin/sh\nexit 0\n' >"$sw/bin/$f"
done
for f in big-wm-dock-clock big-wm-dock-layout big-wm-dockapps-autolaunch big-wm-dock-commands big-wm-clip-add; do
	printf '#!/bin/sh\nexit 0\n' >"$sw/lib/$f"
done
printf 'big_wm_keyboard_x11() { :; }\n' >"$sw/lib/big-wm-keyboard.sh"
printf 'big_wm_use_xsettings() { false; }\n' >>"$sw/lib/big-wm-env.sh"
chmod +x "$sw/bin"/* "$sw/lib"/*
sed "s|/usr/lib/big-wm|$sw/lib|g" session/bin/startbigwm >"$sw/start-x11"
: >"$sw/log"
env -i PATH="$sw/bin:/usr/bin:/bin" HOME="$sw/home" SW_LOG="$sw/log" WAYLAND_DISPLAY=wayland-0 DISPLAY=:5 \
	bash "$sw/start-x11"
sw_calls=$(tr '\n' ' ' <"$sw/log")
[ "$sw_calls" = "start W= D=:5 stop W= D=:5 " ] ||
	fail "startbigwm: o big-wm-session-ctl viu o WAYLAND_DISPLAY de fora ($sw_calls)"
: >"$sw/log"
env -i PATH="$sw/bin:/usr/bin:/bin" HOME="$sw/home" SW_LOG="$sw/log" SW_MODE=ok WAYLAND_DISPLAY=wayland-0 \
	DISPLAY=:0 bash "$sw/start"
sw_calls=$(tr '\n' ' ' <"$sw/log")
[ "$sw_calls" = "auto stop W= D= " ] ||
	fail "startbigwm-wayland: o stop viu um display de fora ($sw_calls)"
rm -rf "$sw"
pass "startbigwm-wayland: sem renderizador aceito pelo wlroots, de novo com o pixman; log do travamento guardado"

# Nome do sistema (big-wm-name) sobre os arquivos como a base os deixa: o
# os-release do filesystem (ID=manjaro), o lsb-release do community-release e
# o /etc/issue do filesystem. O ID passa a ser o da BigCommunity.
nr=$(mktemp -d)
mkdir -p "$nr/usr/lib" "$nr/etc"
cat >"$nr/usr/lib/os-release" <<'EOF'
NAME="Manjaro Linux"
PRETTY_NAME="Manjaro Linux"
ID=manjaro
ID_LIKE=arch
BUILD_ID=rolling
HOME_URL="https://communitybig.org"
LOGO="manjaro"
EOF
ln -s ../usr/lib/os-release "$nr/etc/os-release"
printf 'DISTRIB_ID="BigCommunity based in Manjaro Linux"\nDISTRIB_RELEASE="1.8.0"\nDISTRIB_DESCRIPTION="BigCommunity"\n' >"$nr/etc/lsb-release"
printf 'Manjaro Linux \\r (\\l)\n\n' >"$nr/etc/issue"
mkdir "$nr/base"
cp "$nr/usr/lib/os-release" "$nr/etc/lsb-release" "$nr/etc/issue" "$nr/base/"
for _ in 1 2; do # o hook roda a cada atualização: o resultado não pode acumular
	BIG_WM_NAME_ROOT=$nr bash data/libalpm/big-wm-name || fail "big-wm-name falhou"
done
grep -qx 'PRETTY_NAME="Big WindowMaker, based on BigLinux"' "$nr/usr/lib/os-release" &&
	grep -qx 'NAME="Big WindowMaker"' "$nr/usr/lib/os-release" &&
	grep -qx 'ID=bigcommunity' "$nr/usr/lib/os-release" &&
	grep -qx 'LOGO="big-wm"' "$nr/usr/lib/os-release" &&
	[ "$(grep -c '^NAME=' "$nr/usr/lib/os-release")" = 1 ] ||
	fail "big-wm-name: os-release $(tr '\n' ' ' <"$nr/usr/lib/os-release")"
[ -L "$nr/etc/os-release" ] || fail "big-wm-name trocou o link /etc/os-release por um arquivo"
grep -qx 'DISTRIB_DESCRIPTION="Big WindowMaker, based on BigLinux"' "$nr/etc/lsb-release" &&
	grep -qx 'DISTRIB_RELEASE="1.8.0"' "$nr/etc/lsb-release" ||
	fail "big-wm-name: lsb-release $(tr '\n' ' ' <"$nr/etc/lsb-release")"
[ "$(head -n1 "$nr/etc/issue")" = 'Big WindowMaker, based on BigLinux \r (\l)' ] ||
	fail "big-wm-name: /etc/issue $(head -n1 "$nr/etc/issue")"
grep -rqi 'bigcommunity, based\|communitybig' "$nr" --exclude-dir=base --exclude-dir=var &&
	fail "big-wm-name: sobrou a marca BigCommunity"
# Remover o pacote (pre_remove: --restore) devolve as versões dos pacotes
# donos; uma atualização do filesystem no meio troca a versão guardada.
sed -i 's/^BUILD_ID=rolling$/BUILD_ID=26.0/' "$nr/base/os-release"
cp "$nr/base/os-release" "$nr/usr/lib/os-release"
BIG_WM_NAME_ROOT=$nr bash data/libalpm/big-wm-name || fail "big-wm-name falhou depois do filesystem"
BIG_WM_NAME_ROOT=$nr bash data/libalpm/big-wm-name --restore || fail "big-wm-name --restore falhou"
cmp -s "$nr/usr/lib/os-release" "$nr/base/os-release" && cmp -s "$nr/etc/lsb-release" "$nr/base/lsb-release" &&
	cmp -s "$nr/etc/issue" "$nr/base/issue" ||
	fail "big-wm-name --restore: os arquivos não voltaram às versões da base"
[ -L "$nr/etc/os-release" ] || fail "big-wm-name --restore trocou o link /etc/os-release por um arquivo"
[ -e "$nr/var/lib/big-wm-name" ] && fail "big-wm-name --restore: as cópias ficaram"
# O aviso do administrador no /etc/issue fica quando o hook roda.
for aviso in 'Acesso restrito\n\\n \\r (\\l)\n' 'Servidor da sala 2 - \\n \\r (\\l)\n'; do
	# shellcheck disable=SC2059 # o aviso traz as quebras de linha
	printf "$aviso" >"$nr/etc/issue"
	cp "$nr/etc/issue" "$nr/base/aviso"
	BIG_WM_NAME_ROOT=$nr bash data/libalpm/big-wm-name || fail "big-wm-name falhou com um aviso no /etc/issue"
	cmp -s "$nr/etc/issue" "$nr/base/aviso" || fail "big-wm-name: trocou o aviso do administrador no /etc/issue: $aviso"
done
cp "$nr/base/issue" "$nr/etc/issue"
# Devolve só o que ainda tem o nome: um /etc/issue que o administrador
# reescreveu fica, e a sobra de uma cópia interrompida não vai para o /etc.
BIG_WM_NAME_ROOT=$nr bash data/libalpm/big-wm-name || fail "big-wm-name falhou de novo"
printf 'Meu servidor \\r\n' >"$nr/etc/issue"
echo sobra >"$nr/var/lib/big-wm-name/etc/lsb-release.Ab12Cd"
BIG_WM_NAME_ROOT=$nr bash data/libalpm/big-wm-name --restore || fail "big-wm-name --restore falhou"
[ "$(cat "$nr/etc/issue")" = 'Meu servidor \r' ] && cmp -s "$nr/etc/lsb-release" "$nr/base/lsb-release" &&
	[ ! -e "$nr/etc/lsb-release.Ab12Cd" ] && [ ! -e "$nr/var/lib/big-wm-name" ] ||
	fail "big-wm-name --restore: trocou um arquivo reescrito depois ou copiou uma sobra"
# Nome posto por uma versão que não guardava as cópias: o --restore avisa
# qual arquivo continua com ele, em vez de sair calado.
cp "$nr/base/issue" "$nr/etc/issue"
BIG_WM_NAME_ROOT=$nr bash data/libalpm/big-wm-name || fail "big-wm-name falhou de novo"
rm -rf "$nr/var/lib/big-wm-name"
nr_aviso=$(BIG_WM_NAME_ROOT=$nr LANG=C bash data/libalpm/big-wm-name --restore 2>&1 >/dev/null) ||
	fail "big-wm-name --restore falhou sem as cópias"
[[ $nr_aviso == *"/usr/lib/os-release"* && $nr_aviso == *"/etc/lsb-release"* && $nr_aviso == *"/etc/issue"* ]] &&
	grep -qF 'Big WindowMaker, based on BigLinux' "$nr/etc/issue" ||
	fail "big-wm-name --restore sem as cópias não avisou: $nr_aviso"
grep -qx '	/usr/share/libalpm/scripts/big-wm-name --restore' pkgbuild/big-wm-name.install &&
	grep -q '^	install=big-wm-name.install$' pkgbuild/PKGBUILD ||
	fail "big-wm-name: o pacote não devolve os nomes ao ser removido"
# Um arquivo sem quebra de linha no fim: a chave que falta vai numa linha dela.
printf 'DISTRIB_RELEASE="1.8.0"' >"$nr/etc/lsb-release"
BIG_WM_NAME_ROOT=$nr bash data/libalpm/big-wm-name || fail "big-wm-name falhou sem a quebra de linha no fim"
grep -qx 'DISTRIB_RELEASE="1.8.0"' "$nr/etc/lsb-release" || fail "big-wm-name: chave grudada na última linha: $(cat "$nr/etc/lsb-release")"
rm -rf "$nr"
pass "big-wm-name (os-release, lsb-release, /etc/issue; removido, devolve os da base)"

# Tela de login de reserva (big-wm-display-manager): o estado de 2026-11-14,
# display-manager.service apontando para o wdm que o pamac removeu, com o
# lightdm ainda instalado. O hook tem de habilitar o lightdm; com a unidade no
# lugar, sem gerenciador habilitado de propósito ou com a tela de login de
# outro desktop removida, não pode mexer em nada.
dr=$(mktemp -d)
mkdir -p "$dr/usr/lib/systemd/system" "$dr/etc/systemd/system"
printf '[Service]\nExecStart=/usr/bin/lightdm\n[Install]\nAlias=display-manager.service\n' \
	>"$dr/usr/lib/systemd/system/lightdm.service"
ln -s /usr/lib/systemd/system/wdm.service "$dr/etc/systemd/system/display-manager.service"
out=$(BIG_WM_DM_ROOT=$dr sh data/libalpm/big-wm-display-manager 2>&1)
[ "$(readlink "$dr/etc/systemd/system/display-manager.service")" = /usr/lib/systemd/system/lightdm.service ] ||
	fail "big-wm-display-manager: não trocou o wdm removido pelo lightdm ($out)"
printf '[Service]\nExecStart=/usr/bin/wdm\n[Install]\nAlias=display-manager.service\n' \
	>"$dr/usr/lib/systemd/system/wdm.service"
BIG_WM_DM_ROOT=$dr sh data/libalpm/big-wm-display-manager >/dev/null 2>&1
[ "$(readlink "$dr/etc/systemd/system/display-manager.service")" = /usr/lib/systemd/system/lightdm.service ] ||
	fail "big-wm-display-manager: trocou uma tela de login que estava no lugar"
# Em outro desktop (o sddm removido), a próxima tela de login é escolha de
# quem removeu a dele: só o aviso.
ln -sf /usr/lib/systemd/system/sddm.service "$dr/etc/systemd/system/display-manager.service"
out=$(BIG_WM_DM_ROOT=$dr sh data/libalpm/big-wm-display-manager 2>&1)
[ "$(readlink "$dr/etc/systemd/system/display-manager.service")" = /usr/lib/systemd/system/sddm.service ] ||
	fail "big-wm-display-manager: trocou a tela de login de outro desktop (sddm)"
[[ $out == *sddm.service* ]] || fail "big-wm-display-manager: sem aviso do sddm removido ($out)"
rm "$dr/etc/systemd/system/display-manager.service"
BIG_WM_DM_ROOT=$dr sh data/libalpm/big-wm-display-manager >/dev/null 2>&1
[ -e "$dr/etc/systemd/system/display-manager.service" ] &&
	fail "big-wm-display-manager: habilitou uma tela de login sem ninguém pedir"
rm -rf "$dr"
pass "big-wm-display-manager: tela de login removida trocada pela instalada"

# Idiomas com região ou escrita (big-wm-language-tags): o nome que o gettext 1.0
# grava vira o do locale nos tipos de arquivo e no polkit. A fonte do
# update-mime-database e os idiomas simples não mudam.
lt=$(mktemp -d)
mkdir -p "$lt/usr/share/mime/packages" "$lt/usr/share/mime/inode" "$lt/usr/share/polkit-1/actions"
{
	printf '<?xml version="1.0"?>\n'
	printf '<mime-type xmlns="http://www.freedesktop.org/standards/shared-mime-info" type="inode/directory">\n'
	printf '<comment>Folder</comment>\n'
	for lt_tag in pt pt-BR en-GB zh-Hans-CN zh-Hant-TW sr-Cyrl sr-Latn be-Cyrl kk-Cyrl nan-Hant-TW ca-valencia bn-IN de zh_HK; do
		printf '<comment xml:lang="%s">[%s]</comment>\n' "$lt_tag" "$lt_tag"
	done
	printf '</mime-type>\n'
} >"$lt/usr/share/mime/inode/directory.xml"
cp "$lt/usr/share/mime/inode/directory.xml" "$lt/usr/share/mime/packages/fonte.xml"
cp "$lt/usr/share/mime/inode/directory.xml" "$lt/usr/share/polkit-1/actions/a.policy"
BIG_WM_LANGUAGE_TAGS_ROOT=$lt bash data/libalpm/big-wm-language-tags || fail "big-wm-language-tags falhou"
lt_tags=$(sed -n 's/.*xml:lang="\([^"]*\)".*/\1/p' "$lt/usr/share/mime/inode/directory.xml" | tr '\n' ' ')
[ "$lt_tags" = "pt pt_BR en_GB zh_CN zh_TW sr sr@latin be kk nan_TW ca@valencia bn_IN de zh_HK " ] ||
	fail "big-wm-language-tags: $lt_tags"
cmp -s "$lt/usr/share/mime/inode/directory.xml" "$lt/usr/share/polkit-1/actions/a.policy" ||
	fail "big-wm-language-tags: a ação do polkit ficou diferente"
grep -q 'xml:lang="pt-BR"' "$lt/usr/share/mime/packages/fonte.xml" ||
	fail "big-wm-language-tags: mudou a fonte do update-mime-database"
BIG_WM_LANGUAGE_TAGS_ROOT=$lt bash data/libalpm/big-wm-language-tags ||
	fail "big-wm-language-tags: falhou sem nada para mudar"
# Quem lê é o GLib, no idioma de cada pessoa.
if python3 -c 'import gi' 2>/dev/null; then
	for lt_case in 'pt_BR [pt-BR]' 'pt_PT [pt]' 'zh_CN [zh-Hans-CN]' 'zh_TW [zh-Hant-TW]' 'sr_RS [sr-Cyrl]' 'de_AT [de]' 'fr Folder'; do
		out=$(XDG_DATA_HOME=$lt/none XDG_DATA_DIRS=$lt/usr/share LC_ALL=C.UTF-8 LANGUAGE=${lt_case%% *} \
			python3 -c 'from gi.repository import Gio; print(Gio.content_type_get_description("inode/directory"))')
		[ "$out" = "${lt_case#* }" ] || fail "big-wm-language-tags: em ${lt_case%% *} a pasta é '$out'"
	done
fi
rm -rf "$lt"
pass "big-wm-language-tags: tipos de arquivo e pedidos de senha no idioma com região"

# Blender com GPU AMD (big-wm-blender-hip): só oferece o hip-runtime-amd com
# uma GPU da AMD, nunca no modo live, e nunca chama o pacman: avisa na saída
# do pacman e numa notificação para quem tem sessão aberta.
hr=$(mktemp -d)
mkdir -p "$hr/bin" "$hr/run/user/1000" "$hr/run/user/1001" "$hr/run/user/969"
for hr_uid in 1000 969; do
	python3 -I -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$hr/run/user/$hr_uid/bus"
done
# Duas sessões da ana (a dela e a do gerenciador de serviços, systemd 256);
# a bia sem barramento; o lightdm (a tela de login) com barramento.
cat >"$hr/bin/loginctl" <<'EOF'
#!/bin/sh
case $1 in
list-sessions) printf '3 1000 ana seat0 10 user tty7 no -\n4 1000 ana - 11 manager - no -\n5 1001 bia - 12 user tty2 no -\n' ;;
list-users) printf '969 lightdm no active\n1000 ana no active\n1001 bia no active\n' ;;
esac
EOF
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s/runuser.log"\n' "$hr" >"$hr/bin/runuser"
printf '#!/bin/sh\ntouch "%s/pacman"\n' "$hr" >"$hr/bin/pacman"
printf '#!/bin/sh\nexit 0\n' >"$hr/bin/notify-send"
chmod +x "$hr/bin/loginctl" "$hr/bin/runuser" "$hr/bin/pacman" "$hr/bin/notify-send"
hip() {
	rm -f "$hr/runuser.log"
	BIG_WM_HIP_ROOT=$hr PATH="$hr/bin:$PATH" LANG=C sh data/libalpm/big-wm-blender-hip 2>&1
}
mkdir -p "$hr/proc" "$hr/sys/class/drm/card0/device" "$hr/sys/class/drm/card0-DP-1"
echo 'BOOT_IMAGE=/vmlinuz root=UUID=x rw' >"$hr/proc/cmdline"
echo 0x8086 >"$hr/sys/class/drm/card0/device/vendor"; echo 0x030000 >"$hr/sys/class/drm/card0/device/class"
[ -z "$(hip)" ] && [ ! -e "$hr/runuser.log" ] || fail "big-wm-blender-hip: avisou numa máquina só com GPU Intel"
mkdir -p "$hr/sys/class/drm/card1/device"
echo 0x1002 >"$hr/sys/class/drm/card1/device/vendor"; echo 0x040300 >"$hr/sys/class/drm/card1/device/class"
[ -z "$(hip)" ] && [ ! -e "$hr/runuser.log" ] || fail "big-wm-blender-hip: tomou o áudio HDMI da AMD por GPU"
echo 0x030000 >"$hr/sys/class/drm/card1/device/class"
case $(hip) in *"sudo pacman -S --asdeps hip-runtime-amd"*) ;;
*) fail "big-wm-blender-hip: não ofereceu o hip-runtime-amd com GPU AMD ($(hip))" ;; esac
[ "$(grep -c '^-u ana -- timeout 5 env DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus notify-send ' "$hr/runuser.log")" = 1 ] ||
	fail "big-wm-blender-hip: $(grep -c . "$hr/runuser.log") notificações para quem tem sessão aberta (esperada 1)"
grep -q -- '-u bia' "$hr/runuser.log" && fail "big-wm-blender-hip: notificou um usuário sem barramento"
grep -q -- '-u lightdm' "$hr/runuser.log" && fail "big-wm-blender-hip: notificou a conta da tela de login"
[ -e "$hr/pacman" ] && fail "big-wm-blender-hip: chamou o pacman"
echo 'BOOT_IMAGE=/boot/vmlinuz misobasedir=bigcommunity' >"$hr/proc/cmdline"
[ -z "$(hip)" ] && [ ! -e "$hr/runuser.log" ] || fail "big-wm-blender-hip: avisou no modo live"
grep -qx 'Target = blender' data/libalpm/big-wm-blender-hip.hook ||
	fail "big-wm-blender-hip.hook sem Target = blender"
rm -rf "$hr"
pass "big-wm-blender-hip: oferece o hip-runtime-amd só com Blender + GPU AMD, fora do live, sem chamar o pacman"

# Tema do Plymouth (plymouth-theme-big-wm antes/depois): o big-wm volta quando
# outro pacote o troca, o initramfs é refeito quando o próprio tema é
# atualizado, e o tema que o usuário escolheu fica. O
# plymouth-set-default-theme falso grava o tema e anota cada chamada.
pr=$(mktemp -d)
mkdir -p "$pr/bin" "$pr/etc/plymouth" "$pr/run"
cat >"$pr/bin/plymouth-set-default-theme" <<EOF
#!/bin/sh
echo "\$*" >>"$pr/chamadas"
printf '[Daemon]\nTheme=%s\n' "\$2" >"$pr/etc/plymouth/plymouthd.conf"
EOF
chmod +x "$pr/bin/plymouth-set-default-theme"
ply() { # tema antes, tema que outro pacote põe, pacotes da transação
	rm -f "$pr/chamadas"
	printf '[Daemon]\nTheme=%s\n' "$1" >"$pr/etc/plymouth/plymouthd.conf"
	BIG_WM_PLYMOUTH_ROOT=$pr PATH="$pr/bin:$PATH" bash themes/boot/plymouth/libalpm/plymouth-theme-big-wm antes
	printf '[Daemon]\nTheme=%s\n' "$2" >"$pr/etc/plymouth/plymouthd.conf"
	printf '%s\n' "$3" | BIG_WM_PLYMOUTH_ROOT=$pr PATH="$pr/bin:$PATH" \
		bash themes/boot/plymouth/libalpm/plymouth-theme-big-wm depois >/dev/null
	grep -h '^Theme=' "$pr/etc/plymouth/plymouthd.conf"
	cat "$pr/chamadas" 2>/dev/null
}
[ "$(ply big-wm community plymouth-theme-community)" = "$(printf 'Theme=big-wm\n-R big-wm')" ] ||
	fail "plymouth-theme-big-wm: o big-wm não voltou depois de outro pacote trocá-lo"
[ "$(ply spinner community plymouth-theme-community)" = Theme=community ] ||
	fail "plymouth-theme-big-wm: mexeu num tema que não era o big-wm"
[ "$(ply big-wm big-wm plymouth-theme-big-wm)" = "$(printf 'Theme=big-wm\n-R big-wm')" ] ||
	fail "plymouth-theme-big-wm: o initramfs não foi refeito com o tema atualizado"
[ "$(ply big-wm big-wm plymouth)" = Theme=big-wm ] ||
	fail "plymouth-theme-big-wm: refez o initramfs sem o tema mudar"
[ -e "$pr/run/plymouth-theme-big-wm.ativo" ] && fail "plymouth-theme-big-wm: a marca ficou depois da transação"
rm -rf "$pr"
pass "plymouth-theme-big-wm: o big-wm volta, o tema escolhido pelo usuário fica"

# Notificações (big-wm-notifications): funções puras (markup seguro, tempo
# relativo, busca sem acentos); o servidor num barramento e num Xvfb
# próprios (protocolo, entradas hostis, enxurrada, Não perturbe, histórico
# 0600, uma instância, clique na ação); quem fica com as notificações.
nt=$(mktemp -d)
# shellcheck disable=SC2046 # pkg-config: várias opções, separadas de propósito
if ${CC:-cc} -std=gnu11 -Wall -Wextra $(pkg-config --cflags gtk+-3.0) -o "$nt/test-util" \
	tests/notifications/test-util.c session/notifications/util.c $(pkg-config --libs gtk+-3.0) &&
	"$nt/test-util"; then
	pass "big-wm-notifications: markup, texto, tempo relativo, busca, chaves de ação"
else
	fail "big-wm-notifications: testes de util.c"
fi
nt_msg="sem Xvfb: só as funções"
xvfb=${BIG_WM_TEST_XVFB:-$(command -v Xvfb || true)}
if ! make -s notifications >/dev/null ||
	! ${CC:-cc} -Wall -Wextra -Werror -fPIC -shared -o "$nt/slow-fsync.so" tests/notifications/slow-fsync.c; then
	fail "big-wm-notifications: não compila"
elif [ -n "$xvfb" ] && command -v dbus-run-session >/dev/null; then
	tests/integration/xvfb -displayfd 3 -screen 0 800x600x24 -nolisten tcp -noreset 3>"$nt/dpy" >/dev/null 2>&1 &
	nt_x=$!
	for _ in $(seq 50); do [ -s "$nt/dpy" ] && break; sleep 0.1; done
	if DISPLAY=:$(cat "$nt/dpy") DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
		GIO_USE_VFS=local timeout 180 dbus-run-session -- python3 tests/notifications/test_server.py \
		"$PWD/session/notifications/big-wm-notifications" "$nt/slow-fsync.so"; then
		nt_msg="servidor no Xvfb: protocolo 1.2, entradas hostis, enxurrada, Não perturbe, histórico, ação, disco lento"
	else
		fail "big-wm-notifications: servidor (tests/notifications/test_server.py)"
	fi
	kill "$nt_x" 2>/dev/null
	wait "$nt_x" 2>/dev/null
fi
# Quem fica com as notificações: o big-wm-notifications; o dunst só para quem
# configurou o próprio (~/.config/dunst/dunstrc), e o dunst.service ativado
# pelo D-Bus é cortado nas sessões Big WindowMaker, nunca no Plasma/XFCE.
mkdir -p "$nt/bin" "$nt/home/.config"
# shellcheck disable=SC2016 # o $0 e o $* são do script gerado
printf '#!/bin/sh\necho "$(basename "$0") $*"\n' >"$nt/bin/big-wm-notifications"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "$(basename "$0") $*"\n' >"$nt/bin/dunst"
chmod +x "$nt/bin/big-wm-notifications" "$nt/bin/dunst"
nd=$(HOME=$nt/home XDG_CONFIG_HOME=$nt/home/.config PATH=$nt/bin:$PATH bash session/bin/big-wm-notifyd)
[ "$nd" = "big-wm-notifications " ] || fail "big-wm-notifyd: sem dunstrc do usuário deveria ser o big-wm-notifications ($nd)"
mkdir -p "$nt/home/.config/dunst" && : >"$nt/home/.config/dunst/dunstrc"
nd=$(HOME=$nt/home XDG_CONFIG_HOME=$nt/home/.config PATH=$nt/bin:$PATH bash session/bin/big-wm-notifyd)
[ "$nd" = "dunst " ] || fail "big-wm-notifyd: o dunstrc do usuário deveria manter o dunst ($nd)"
rm "$nt/home/.config/dunst/dunstrc"
# Sem sessão do logind: a de quem roda os testes não entra na conta.
printf '#!/bin/sh\nexit 0\n' >"$nt/bin/loginctl"
chmod +x "$nt/bin/loginctl"
for d in WindowMaker wlmaker; do
	HOME=$nt/home XDG_CONFIG_HOME=$nt/home/.config PATH=$nt/bin:$PATH XDG_CURRENT_DESKTOP=$d \
		bash session/lib/big-wm-autostart-condition notifications &&
		fail "dunst.service subiria junto do big-wm-notifications ($d)"
done
for d in KDE XFCE GNOME; do
	HOME=$nt/home XDG_CONFIG_HOME=$nt/home/.config PATH=$nt/bin:$PATH XDG_CURRENT_DESKTOP=$d \
		bash session/lib/big-wm-autostart-condition notifications ||
		fail "dunst.service cortado fora do Big WindowMaker ($d)"
done
grep -qx 'ExecCondition=/usr/lib/big-wm/big-wm-autostart-condition notifications' \
	session/systemd/autostart-conditions/dunst.service || fail "drop-in do dunst.service"
rm -rf "$nt"
pass "big-wm-notifications ($nt_msg); big-wm-notifyd e o dunst.service só fora do Big WindowMaker"

# Intel Gen4 (big-wm-intel-gen4): a placa da OptiPlex 760 (Q45, 0x2e12) com o
# xf86-video-intel ganha a configuração SNA; uma Intel nova (0x9a49) não; a
# configuração gerada sai quando a placa sai, a do usuário fica.
g4=$(mktemp -d)
mkdir -p "$g4/pci/0000:00:02.0" "$g4/xorg"
: >"$g4/intel_drv.so"
printf '0x8086\n' >"$g4/pci/0000:00:02.0/vendor"
printf '0x030000\n' >"$g4/pci/0000:00:02.0/class"
printf '0x2e12\n' >"$g4/pci/0000:00:02.0/device"
g4run() {
	BIG_WM_SYSFS_PCI=$g4/pci BIG_WM_INTEL_DRIVER=$g4/intel_drv.so \
		BIG_WM_INTEL_GEN4_CONF=$g4/xorg/20-big-wm-intel-gen4.conf \
		bash session/lib/big-wm-intel-gen4 "$@" >/dev/null
}
g4run && grep -q '"AccelMethod" "sna"' "$g4/xorg/20-big-wm-intel-gen4.conf" ||
	fail "big-wm-intel-gen4: a Q45 (0x2e12) ficou sem o driver intel com SNA"
grep -q '"PageFlip" "false"' "$g4/xorg/20-big-wm-intel-gen4.conf" ||
	fail "big-wm-intel-gen4: page flip ligado (oops do i915 no kernel 6.18.63)"
g4run --check || fail "big-wm-intel-gen4 --check: não reconheceu a Q45"
printf '0x9a49\n' >"$g4/pci/0000:00:02.0/device"
g4run --check && fail "big-wm-intel-gen4 --check: tratou uma Intel nova como Gen4"
g4run
[ -e "$g4/xorg/20-big-wm-intel-gen4.conf" ] &&
	fail "big-wm-intel-gen4: a configuração ficou depois de a placa sair"
printf 'Section "Device"\nEndSection\n' >"$g4/xorg/20-big-wm-intel-gen4.conf"
g4run
[ -e "$g4/xorg/20-big-wm-intel-gen4.conf" ] ||
	fail "big-wm-intel-gen4: apagou uma configuração que não era dele"
rm -rf "$g4"
pass "big-wm-intel-gen4: SNA só na Intel Gen4, e só a configuração gerada sai"

# Tela de bloqueio: o fundo (cada modo, arquivo 0600, captura só pela
# memória), a prévia, o layout do gtklock (ids que ele procura) e, com
# Xvfb, a conversa do módulo de autenticação com um authproto falso: senha
# errada mantém o diálogo, a certa sai com 0 (o xsecurelock desbloqueia).
ls_dir=$(mktemp -d)
ls_libs=(x11 xi xrandr cairo cairo-xlib pangocairo gdk-pixbuf-2.0 glycin-2 fontconfig libudev)
# O teclado na tela (X11 e Wayland): o do big-keyboard (bk/) com o desenho e
# as funções de senha do lock-osk.c, e o controle físico.
ls_osk=(session/lockscreen/lock-osk.c session/lockscreen/bk/bk-keys.c session/lockscreen/bk/bk-geom.c
	session/lockscreen/big-wm-gamepad.c)
if command -v cc >/dev/null && pkg-config --exists "${ls_libs[@]}" 2>/dev/null; then
	read -ra ls_cflags <<<"$(pkg-config --cflags "${ls_libs[@]}")"
	read -ra ls_ldlibs <<<"$(pkg-config --libs "${ls_libs[@]}")"
	# Controle físico (big-wm-gamepad.c), sem hardware: um pipe que fala evdev.
	cc -std=gnu11 -O2 -Wall -Wextra -Werror "${ls_cflags[@]}" -o "$ls_dir/test-gamepad" tests/lockscreen/test-gamepad.c \
		session/lockscreen/big-wm-gamepad.c "${ls_ldlibs[@]}" -lm &&
		"$ls_dir/test-gamepad" >/dev/null ||
		fail "big-wm-gamepad: botões, direcional, analógicos, gatilhos, repetição, desligar, navegação"
	# Os controles de teste (tests/lockscreen/vpad.c) têm uma identidade que
	# só o BIG_WM_LOCK_GAMEPAD=test aceita, mas o bloqueio instalado pode ser
	# mais antigo: nenhum é criado com um bloqueio do usuário rodando.
	user_lock() {
		local pids
		pids=$(pgrep -d ' ' -u "$UID" -x 'xsecurelock|gtklock|swaylock|i3lock') || return 1
		echo "um bloqueio do usuário roda (PID $pids)"
	}
	if pad_skip=$(user_lock); then
		:
	elif [ "${BIG_WM_LOCK_GAMEPAD:-}" = 0 ]; then
		pad_skip="BIG_WM_LOCK_GAMEPAD=0"
	elif [ ! -w /dev/uhid ] || [ ! -w /dev/uinput ]; then
		pad_skip="sem /dev/uhid e /dev/uinput graváveis"
	elif ! cc -std=gnu11 -O2 -Wall -Wextra -Werror -o "$ls_dir/vpad" tests/lockscreen/vpad.c; then
		fail "vpad (o controle de teste) não compila"
		pad_skip="o vpad não compila"
	fi
	# Quem o bwg_open abre pelo udev: no modo de teste, o controle Bluetooth
	# (uhid com o endereço do adaptador) e o do big-keyboard (uinput); nunca
	# um uhid sem endereço Bluetooth (o Sunshine) nem outro do uinput. Fora
	# do modo de teste, nenhum controle de teste.
	if [ -z "$pad_skip" ]; then
		mkfifo "$ls_dir/padin"
		exec 9<>"$ls_dir/padin"
		pad_pids=()
		"$ls_dir/vpad" "Big WM test pad $$" <&9 2>/dev/null &
		pad_pids+=($!)
		"$ls_dir/vpad" --phys "libvirtualhid/uhid/1209:b16c/$$" "Big WM test pad $$ Sunshine" <&9 2>/dev/null &
		pad_pids+=($!)
		"$ls_dir/vpad" --uinput "Big WM test pad $$ uinput" <&9 2>/dev/null &
		pad_pids+=($!)
		"$ls_dir/vpad" --uinput "Big WM Virtual Gamepad $$" <&9 2>/dev/null &
		pad_pids+=($!)
		# O udev classificou os quatro (ID_INPUT_JOYSTICK) e deu o acesso.
		for _ in $(seq 100); do
			ready=0
			for e in /sys/class/input/event*; do
				[[ $(<"$e/device/name") == *" $$"* ]] && [ -r "/dev/input/${e##*/}" ] &&
					[ "$(udevadm info -q property --property=ID_INPUT_JOYSTICK --value "$e")" = 1 ] &&
					ready=$((ready + 1))
			done
			[ "$ready" = 4 ] && break
			sleep 0.05
		done
		if [ "$ready" != 4 ]; then
			echo "aviso: o udev não entregou os controles de teste em 5 s, abertura pelo udev pulada" >&2
		else
			opened=$(BIG_WM_LOCK_GAMEPAD="test" "$ls_dir/test-gamepad" --open | grep -F " $$" | sort)
			[ "$opened" = "$(printf '%s\n' "Big WM test pad $$" "Big WM Virtual Gamepad $$" | sort)" ] ||
				fail "big-wm-gamepad: no modo de teste, abriu [${opened//$'\n'/, }] (esperado o Bluetooth e o do big-keyboard)"
			opened=$("$ls_dir/test-gamepad" --open | grep -F " $$")
			[ -z "$opened" ] || fail "big-wm-gamepad: fora do modo de teste, abriu o controle de teste [${opened//$'\n'/, }]"
		fi
		kill "${pad_pids[@]}"
		wait "${pad_pids[@]}" 2>/dev/null
		exec 9>&-
	else
		echo "aviso: controles de teste pulados: $pad_skip" >&2
	fi
	# Teclado do big-keyboard na senha: só teclas de senha, Shift/AltGr de um
	# toque e travados, Caps, teclas mortas, layouts, símbolos, repetição,
	# controle (cursor e modo apontar) e a tecla morta apagada no fim.
	cc -std=gnu11 -O2 -Wall -Wextra -Werror "${ls_cflags[@]}" -o "$ls_dir/test-osk" tests/lockscreen/test-osk.c \
		"${ls_osk[@]}" "${ls_ldlibs[@]}" -lm &&
		"$ls_dir/test-osk" >/dev/null ||
		fail "lock-osk: o teclado do big-keyboard na tela de bloqueio"
	grep -q '^commit=[0-9a-f]\{7,\}$' session/lockscreen/bk/ORIGEM ||
		fail "session/lockscreen/bk/ORIGEM: sem o commit do big-keyboard copiado"
	if [ -d ../big-keyboard/src/core ]; then
		session/lockscreen/bk/sync.sh --check ../big-keyboard >/dev/null 2>&1 ||
			echo "aviso: session/lockscreen/bk difere do ../big-keyboard (make bk-check)" >&2
	fi
	if cc -std=gnu11 -O2 -Wall -Wextra -Werror "${ls_cflags[@]}" -o "$ls_dir/big-wm-lockscreen" \
		session/lockscreen/big-wm-lockscreen.c "${ls_osk[@]}" "${ls_ldlibs[@]}" -lm; then
		ls=$ls_dir/big-wm-lockscreen
		mkdir -p "$ls_dir/cfg/big-wm"
		# Papel de parede de teste: uma PPM convertida pelo próprio gdk-pixbuf? Não:
		# o modo black/gray não precisa de imagem; o blur vem de uma PPM.
		for mode in black gray; do
			printf '[Lock]\nBackground=%s\n' "$mode" >"$ls_dir/cfg/big-wm/lock.conf"
			XDG_CONFIG_HOME=$ls_dir/cfg "$ls" background "$ls_dir/$mode.png" &&
				[ "$(stat -c %a "$ls_dir/$mode.png")" = 600 ] || fail "big-wm-lockscreen background ($mode): $(stat -c %a "$ls_dir/$mode.png" 2>&1)"
		done
		printf '[Lock]\nBackground=blur\nBlur=4\nDim=45\n' >"$ls_dir/cfg/big-wm/lock.conf"
		{ printf 'P6 64 32 255\n'; head -c $((64 * 32 * 3)) /dev/urandom; } >"$ls_dir/shot.ppm"
		XDG_CONFIG_HOME=$ls_dir/cfg "$ls" background --ppm - "$ls_dir/blur.png" <"$ls_dir/shot.ppm" &&
			python3 -I -c 'import struct,sys; d=open(sys.argv[1],"rb").read(24); w,h=struct.unpack(">II",d[16:24]); sys.exit(0 if (w,h)==(16,8) else 1)' "$ls_dir/blur.png" ||
			fail "big-wm-lockscreen background --ppm: fundo em quarto de resolução"
		{ printf 'P6 64 32 255\n'; head -c 10 /dev/zero; } >"$ls_dir/bad.ppm"
		XDG_CONFIG_HOME=$ls_dir/cfg "$ls" background --ppm "$ls_dir/bad.ppm" "$ls_dir/bad.png" &&
			[ -s "$ls_dir/bad.png" ] || fail "big-wm-lockscreen: captura curta não pode impedir o bloqueio (fundo de reserva)"
		# 32768 px passa do maior lado de uma imagem do cairo (32767): na
		# captura e numa imagem escolhida, fundo de reserva em vez de travar.
		{ printf 'P6 32768 1 255\n'; head -c $((32768 * 3)) /dev/zero; } >"$ls_dir/wide.ppm"
		XDG_CONFIG_HOME=$ls_dir/cfg "$ls" background --ppm "$ls_dir/wide.ppm" "$ls_dir/wide.png" &&
			[ -s "$ls_dir/wide.png" ] || fail "big-wm-lockscreen: captura de 32768 px sem fundo de reserva"
		python3 -I -c '
import struct, sys, zlib
w, h = 32768, 2
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
raw = b"".join(b"\0" + bytes(3 * w) for _ in range(h))
sys.stdout.buffer.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                        + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))' >"$ls_dir/wide-image.png"
		printf '[Lock]\nBackground=image\nImage=%s\n' "$ls_dir/wide-image.png" >"$ls_dir/cfg/big-wm/lock.conf"
		XDG_CONFIG_HOME=$ls_dir/cfg XDG_RUNTIME_DIR='' "$ls" background "$ls_dir/wide.png" &&
			[ -s "$ls_dir/wide.png" ] || fail "big-wm-lockscreen: imagem de 32768 px sem fundo de reserva"
		# Uma imagem de 9000 x 9000 (81 Mpx) passa do limite de 64 Mpx: o
		# tamanho vem antes dos pixels, e o fundo liso sai sem decodificá-la
		# (decodificada, o pico passaria de 500 MiB).
		python3 -I -c '
import struct, sys, zlib
w = h = 9000
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
raw = (b"\0" + bytes((w + 7) // 8)) * h
sys.stdout.buffer.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 1, 0, 0, 0, 0))
                        + chunk(b"IDAT", zlib.compress(raw, 1)) + chunk(b"IEND", b""))' >"$ls_dir/huge.png"
		printf '[Lock]\nBackground=image\nImage=%s\n' "$ls_dir/huge.png" >"$ls_dir/cfg/big-wm/lock.conf"
		XDG_CONFIG_HOME=$ls_dir/cfg XDG_RUNTIME_DIR='' python3 -I -c '
import os, sys
pid = os.posix_spawn(sys.argv[1], sys.argv[1:], os.environ)
_, status, usage = os.wait4(pid, 0)
sys.exit(0 if status == 0 and usage.ru_maxrss < 256 * 1024 else 1)' "$ls" background "$ls_dir/huge-bg.png" &&
			[ -s "$ls_dir/huge-bg.png" ] || fail "big-wm-lockscreen: imagem de 81 Mpx decodificada (pico acima de 256 MiB) ou sem fundo de reserva"
		# Uma imagem comum chega ao fundo pelo glycin: um glycin que falha
		# (o bwrap sem user namespaces) deixaria o fundo liso, 20/2a/2e.
		python3 -I -c '
import struct, sys, zlib
w, h = 64, 32
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
raw = (b"\0" + bytes((0xc8, 0x30, 0x10)) * w) * h
sys.stdout.buffer.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                        + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))' >"$ls_dir/color.png"
		printf '[Lock]\nBackground=image\nDim=0\nImage=%s\n' "$ls_dir/color.png" >"$ls_dir/cfg/big-wm/lock.conf"
		# O primeiro pixel da primeira linha não depende do filtro do PNG.
		XDG_CONFIG_HOME=$ls_dir/cfg XDG_RUNTIME_DIR='' "$ls" background "$ls_dir/color-bg.png" && python3 -I -c '
import struct, sys, zlib
d = open(sys.argv[1], "rb").read()
i, idat = 8, b""
while i < len(d):
    n, kind = struct.unpack(">I4s", d[i:i + 8])
    if kind == b"IDAT":
        idat += d[i + 8:i + 8 + n]
    i += 12 + n
pixel = zlib.decompress(idat)[1:4]
sys.exit(0 if d[25] == 2 and all(abs(a - b) <= 2 for a, b in zip(pixel, (0xc8, 0x30, 0x10))) else 1)' "$ls_dir/color-bg.png" ||
			fail "big-wm-lockscreen: Background=image sem as cores da imagem (o glycin não a abriu?)"
		printf '[Lock]\nBackground=blur\nBlur=4\nDim=45\n' >"$ls_dir/cfg/big-wm/lock.conf"
		XDG_CONFIG_HOME=$ls_dir/cfg HOME=$ls_dir "$ls" preview "$ls_dir/preview.png" 320x180 && [ -s "$ls_dir/preview.png" ] ||
			fail "big-wm-lockscreen preview"
		grep -q 'capture_x11\|load_ppm' session/lockscreen/big-wm-lockscreen.c && ! grep -q 'cairo_surface_write_to_png(shot' session/lockscreen/big-wm-lockscreen.c ||
			fail "big-wm-lockscreen: a captura bruta não pode ir para o disco"
		xvfb=${BIG_WM_TEST_XVFB:-$(command -v Xvfb || true)}
		if [ -n "$xvfb" ] && command -v xwininfo >/dev/null; then
			mkdir -p "$ls_dir/helpers"
			ln -s "$ls" "$ls_dir/helpers/auth_big_wm"
			# Cada authproto falso pede a senha com um U atrás: a resposta ao U
			# mostra que o auth_big_wm já leu o pedido, e só então a linha vai
			# para o $AUTH_LOG.prompts; o $AUTH_LOG.asked marca o pedido no
			# pipe. Os testes digitam depois do pedido, sem esperar um tempo.
			export AUTH_LOG=$ls_dir/auth.log
			cat >"$AUTH_LOG.ask" <<-'EOP'
				ask() {
					printf 'P 10\nPassword: \nU 0\n\n'
					: >"$AUTH_LOG.asked"
					read -r hdr && IFS= read -r -N "${hdr#* }" _ && read -r _ || exit 1
					echo P >>"$AUTH_LOG.prompts"
				}
			EOP
			cat >"$ls_dir/helpers/authproto_pam" <<-'EOP'
				#!/bin/bash
				. "$AUTH_LOG.ask"
				ask
				read -r hdr || exit 1
				type=${hdr%% *} len=${hdr#* }
				IFS= read -r -N "$len" pw
				read -r _
				[ "$type" = p ] && [ "$pw" = certa ] && exit 0
				printf 'e 22\nAuthentication failure\n'
				exit 1
			EOP
			chmod +x "$ls_dir/helpers/authproto_pam"
			tests/integration/xvfb -displayfd 3 -screen 0 800x600x24 -nolisten tcp 3>"$ls_dir/dpy" >/dev/null 2>&1 &
			ls_x=$!
			for _ in $(seq 50); do [ -s "$ls_dir/dpy" ] && break; sleep 0.1; done
			(
				# shellcheck disable=SC2031
				DISPLAY=":$(cat "$ls_dir/dpy")"
				# shellcheck disable=SC2031
				# Nenhum controle da máquina: só o de teste.
				export DISPLAY XDG_CONFIG_HOME=$ls_dir/cfg BIG_WM_LOCK_GAMEPAD=test
				# Um teste novo: sem marcas nem registros do anterior.
				auth_reset() {
					rm -f "$AUTH_LOG.asked" "$AUTH_LOG.go" "$AUTH_LOG.started" "$AUTH_LOG.first"
					: >"$AUTH_LOG"
					: >"$AUTH_LOG.prompts"
				}
				# Espera o auth_big_wm ler o pedido de número $1 (até 5 s).
				prompted() {
					local _
					for _ in $(seq 100); do
						[ "$(grep -c P "$AUTH_LOG.prompts")" -ge "$1" ] && return
						sleep 0.05
					done
				}
				# Como o xsecurelock: a janela do auth chega sem mapear.
				python3 -c '
import ctypes, ctypes.util, sys, time
X = ctypes.cdll.LoadLibrary(ctypes.util.find_library("X11"))
X.XOpenDisplay.restype = ctypes.c_void_p
X.XCreateSimpleWindow.restype = ctypes.c_ulong
d = ctypes.c_void_p(X.XOpenDisplay(None))
w = X.XCreateSimpleWindow(d, ctypes.c_ulong(X.XDefaultRootWindow(d)), 0, 0, 800, 600, 0, ctypes.c_ulong(0), ctypes.c_ulong(0))
X.XFlush(d)
print(w, flush=True)
time.sleep(30)' >"$ls_dir/authwin" &
				holder=$!
				for _ in $(seq 50); do [ -s "$ls_dir/authwin" ] && break; sleep 0.1; done
				XSCREENSAVER_WINDOW=$(cat "$ls_dir/authwin")
				export XSCREENSAVER_WINDOW
				mkfifo "$ls_dir/keys"
				exec 7<>"$ls_dir/keys"
				# Os testes do teclado não abrem controles: um da máquina (ou
				# um virtual, como os do Sunshine) escreveria no campo.
				printf '[Lock]\nVirtualKeyboard=false\n' >"$ls_dir/cfg/big-wm/lock.conf"
				auth_reset
				"$ls_dir/helpers/auth_big_wm" <"$ls_dir/keys" &
				au=$!
				prompted 1
				xwininfo -id "$XSCREENSAVER_WINDOW" | grep -q 'Map State: IsViewable' ||
					{ echo "FALHOU: auth_big_wm não mapeou a janela do auth (diálogo escondido)" >&2; kill "$holder" "$au"; exit 1; }
				printf 'errada\r' >&7
				prompted 2
				kill -0 "$au" 2>/dev/null || { echo "FALHOU: auth_big_wm saiu com a senha errada" >&2; exit 1; }
				printf 'certa\r' >&7
				for _ in $(seq 40); do kill -0 "$au" 2>/dev/null || break; sleep 0.1; done
				wait "$au" || { echo "FALHOU: auth_big_wm não saiu com 0 depois da senha certa" >&2; exit 1; }
				# O authproto_pam de verdade não sai com a senha errada: pede a
				# senha de novo, sem mensagem. O diálogo tem que mostrar
				# "Senha incorreta" (texto na cor de erro: #8b0000, ou #ff7070 no
				# tema escuro).
				cp "$ls_dir/helpers/authproto_pam" "$ls_dir/authproto_sai"
				cat >"$ls_dir/helpers/authproto_pam" <<-'EOP'
					#!/bin/bash
					. "$AUTH_LOG.ask"
					while :; do
						ask
						read -r hdr || exit 1
						type=${hdr%% *} len=${hdr#* }
						IFS= read -r -N "$len" pw
						read -r _
						[ "$type" = p ] && [ "$pw" = certa ] && exit 0
						sleep 0.2
					done
				EOP
				auth_reset
				"$ls_dir/helpers/auth_big_wm" <"$ls_dir/keys" &
				au=$!
				prompted 1
				printf 'errada\r' >&7
				prompted 2
				# O desenho vem depois da leitura do pedido: até 2 s por ele.
				python3 -c '
import ctypes, ctypes.util, sys, time
X = ctypes.cdll.LoadLibrary(ctypes.util.find_library("X11"))
X.XOpenDisplay.restype = ctypes.c_void_p
X.XGetImage.restype = ctypes.c_void_p
X.XGetImage.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int, ctypes.c_int, ctypes.c_uint, ctypes.c_uint, ctypes.c_ulong, ctypes.c_int]
X.XGetPixel.restype = ctypes.c_ulong
X.XGetPixel.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int]
X.XDestroyImage.argtypes = [ctypes.c_void_p]
d = ctypes.c_void_p(X.XOpenDisplay(None))
end = time.monotonic() + 2
while True:
    img = X.XGetImage(d, int(sys.argv[1]), 0, 0, 800, 600, 0xffffffff, 2)
    n = sum(1 for y in range(0, 600) for x in range(0, 800) if X.XGetPixel(img, x, y) & 0xffffff in (0x8b0000, 0xff7070))
    X.XDestroyImage(img)
    if n >= 20 or time.monotonic() > end:
        sys.exit(0 if n >= 20 else 1)
    time.sleep(0.05)' "$XSCREENSAVER_WINDOW" ||
					{ kill "$au"; echo "FALHOU: senha errada com o authproto que pede de novo, sem \"Senha incorreta\"" >&2; exit 1; }
				printf 'certa\r' >&7
				for _ in $(seq 40); do kill -0 "$au" 2>/dev/null || break; sleep 0.1; done
				wait "$au" || { echo "FALHOU: auth_big_wm não saiu com 0 depois da senha certa (authproto que pede de novo)" >&2; exit 1; }
				cp "$ls_dir/authproto_sai" "$ls_dir/helpers/authproto_pam"
				# Recusas da entrada: a senha para em 4095 bytes, um segundo
				# Enter enquanto o authproto confere não manda outra senha,
				# e um XSECURELOCK_AUTHPROTO com barra não troca o authproto.
				cat >"$ls_dir/helpers/authproto_pam" <<-'EOP'
					#!/bin/bash
					. "$AUTH_LOG.ask"
					ask
					read -r hdr || exit 1
					IFS= read -r -N "${hdr#* }" pw
					read -r _
					echo "${#pw}" >>"$AUTH_LOG"
					read -r -t 1 _ && echo segunda >>"$AUTH_LOG"
					[ "$pw" = certa ] && exit 0
					printf 'e 22\nAuthentication failure\n'
					exit 1
				EOP
				auth_reset
				"$ls_dir/helpers/auth_big_wm" <"$ls_dir/keys" &
				au=$!
				prompted 1
				head -c 4200 /dev/zero | tr '\0' x >&7
				printf '\r' >&7
				prompted 2
				printf 'certa\r\r' >&7
				for _ in $(seq 40); do kill -0 "$au" 2>/dev/null || break; sleep 0.1; done
				wait "$au" || { echo "FALHOU: auth_big_wm não saiu com 0 depois de uma senha longa e da certa" >&2; exit 1; }
				[ "$(tr '\n' ' ' <"$AUTH_LOG")" = "4095 5 " ] ||
					{ echo "FALHOU: senhas entregues ao authproto: $(tr '\n' ' ' <"$AUTH_LOG") (esperado 4095 5)" >&2; exit 1; }
				mkdir -p "$ls_dir/outro"
				printf '#!/bin/sh\nexit 0\n' >"$ls_dir/outro/sim"
				chmod +x "$ls_dir/outro/sim"
				auth_reset
				XSECURELOCK_AUTHPROTO=../outro/sim "$ls_dir/helpers/auth_big_wm" <"$ls_dir/keys" &
				au=$!
				prompted 1
				printf 'errada\r' >&7
				prompted 2
				printf '\033' >&7
				for _ in $(seq 40); do kill -0 "$au" 2>/dev/null || break; sleep 0.1; done
				kill "$au" 2>/dev/null
				wait "$au" && { echo "FALHOU: XSECURELOCK_AUTHPROTO com barra trocou o authproto (desbloqueou)" >&2; exit 1; }
				# O PAM demora a pedir a senha: um Enter antes do pedido não
				# manda nada; a senha digitada fica para o Enter depois dele.
				# As teclas estão no pipe antes do pedido.
				cat >"$ls_dir/helpers/authproto_pam" <<-'EOP'
					#!/bin/bash
					. "$AUTH_LOG.ask"
					: >"$AUTH_LOG.started"
					for _ in $(seq 100); do [ -e "$AUTH_LOG.go" ] && break; sleep 0.05; done
					ask
					read -r hdr || exit 1
					IFS= read -r -N "${hdr#* }" pw
					read -r _
					echo "${#pw}" >>"$AUTH_LOG"
					[ "$pw" = certa ] && exit 0
					printf 'e 22\nAuthentication failure\n'
					exit 1
				EOP
				auth_reset
				"$ls_dir/helpers/auth_big_wm" <"$ls_dir/keys" &
				au=$!
				for _ in $(seq 100); do [ -e "$AUTH_LOG.started" ] && break; sleep 0.05; done
				printf 'certa\r' >&7
				: >"$AUTH_LOG.go"
				prompted 1
				if ! kill -0 "$au" 2>/dev/null || [ -s "$AUTH_LOG" ]; then
					kill "$au" 2>/dev/null
					echo "FALHOU: o Enter antes do pedido do authproto mandou a senha" >&2
					exit 1
				fi
				printf '\r' >&7
				for _ in $(seq 40); do kill -0 "$au" 2>/dev/null || break; sleep 0.1; done
				wait "$au" || { echo "FALHOU: auth_big_wm não saiu com 0 no Enter depois do pedido" >&2; exit 1; }
				[ "$(<"$AUTH_LOG")" = 5 ] || { echo "FALHOU: senha entregue depois do pedido: $(<"$AUTH_LOG") (esperado 5)" >&2; exit 1; }
				# Um Enter digitado enquanto o authproto confere uma senha
				# errada chega no mesmo poll que o novo pedido (o auth_big_wm
				# parado enquanto os dois chegam): não vira uma senha vazia, nem
				# os Enter no campo vazio, que gastariam tentativas do PAM.
				cat >"$ls_dir/helpers/authproto_pam" <<-'EOP'
					#!/bin/bash
					. "$AUTH_LOG.ask"
					while :; do
						ask
						read -r hdr || exit 1
						IFS= read -r -N "${hdr#* }" pw
						read -r _
						echo "${#pw}" >>"$AUTH_LOG"
						[ "$pw" = certa ] && exit 0
						for _ in $(seq 100); do [ -e "$AUTH_LOG.go" ] && break; sleep 0.05; done
					done
				EOP
				auth_reset
				"$ls_dir/helpers/auth_big_wm" <"$ls_dir/keys" &
				au=$!
				prompted 1
				printf '\r\rerrada\r' >&7
				for _ in $(seq 100); do [ -s "$AUTH_LOG" ] && break; sleep 0.05; done
				kill -STOP "$au"
				printf '\r' >&7
				rm -f "$AUTH_LOG.asked"
				: >"$AUTH_LOG.go"
				for _ in $(seq 100); do [ -e "$AUTH_LOG.asked" ] && break; sleep 0.05; done
				kill -CONT "$au"
				prompted 2
				printf 'certa\r' >&7
				for _ in $(seq 40); do kill -0 "$au" 2>/dev/null || break; sleep 0.1; done
				kill "$au" 2>/dev/null
				wait "$au" || { echo "FALHOU: auth_big_wm não saiu com 0 depois do Enter na conferência" >&2; exit 1; }
				[ "$(tr '\n' ' ' <"$AUTH_LOG")" = "6 5 " ] ||
					{ echo "FALHOU: senhas entregues com um Enter na conferência: $(tr '\n' ' ' <"$AUTH_LOG") (esperado 6 5)" >&2; exit 1; }
				# O authproto sai com o pedido aberto e outro começa: a senha
				# digitada antes do novo pedido só vai depois dele, no Enter.
				cat >"$ls_dir/helpers/authproto_pam" <<-'EOP'
					#!/bin/bash
					. "$AUTH_LOG.ask"
					if [ ! -e "$AUTH_LOG.first" ]; then
						: >"$AUTH_LOG.first"
						ask
						for _ in $(seq 100); do [ -e "$AUTH_LOG.go" ] && break; sleep 0.05; done
						exit 1
					fi
					: >"$AUTH_LOG.started"
					read -r -t 1 _ && { echo antes >>"$AUTH_LOG"; exit 1; }
					ask
					read -r hdr || exit 1
					IFS= read -r -N "${hdr#* }" pw
					read -r _
					echo "${#pw}" >>"$AUTH_LOG"
					[ "$pw" = certa ] && exit 0
					exit 1
				EOP
				auth_reset
				"$ls_dir/helpers/auth_big_wm" <"$ls_dir/keys" &
				au=$!
				prompted 1
				: >"$AUTH_LOG.go"
				for _ in $(seq 100); do [ -e "$AUTH_LOG.started" ] && break; sleep 0.05; done
				printf 'certa\r' >&7
				prompted 2
				printf '\r' >&7
				for _ in $(seq 40); do kill -0 "$au" 2>/dev/null || break; sleep 0.1; done
				kill "$au" 2>/dev/null
				wait "$au" || { echo "FALHOU: auth_big_wm não saiu com 0 depois de um authproto novo" >&2; exit 1; }
				[ "$(tr '\n' ' ' <"$AUTH_LOG")" = "5 " ] ||
					{ echo "FALHOU: senha para o authproto novo antes do pedido: $(tr '\n' ' ' <"$AUTH_LOG") (esperado 5)" >&2; exit 1; }
				# A janela do xsecurelock some (o holder sai) e chega uma
				# tecla: o auth sai sozinho com 1, sem o "X Error" do Xlib.
				cp "$ls_dir/authproto_sai" "$ls_dir/helpers/authproto_pam"
				python3 -c '
import ctypes, ctypes.util, time
X = ctypes.cdll.LoadLibrary(ctypes.util.find_library("X11"))
X.XOpenDisplay.restype = ctypes.c_void_p
X.XCreateSimpleWindow.restype = ctypes.c_ulong
d = ctypes.c_void_p(X.XOpenDisplay(None))
w = X.XCreateSimpleWindow(d, ctypes.c_ulong(X.XDefaultRootWindow(d)), 0, 0, 800, 600, 0, ctypes.c_ulong(0), ctypes.c_ulong(0))
X.XFlush(d)
print(w, flush=True)
time.sleep(30)' >"$ls_dir/authwin2" &
				holder2=$!
				for _ in $(seq 50); do [ -s "$ls_dir/authwin2" ] && break; sleep 0.1; done
				auth_reset
				XSCREENSAVER_WINDOW=$(cat "$ls_dir/authwin2") "$ls_dir/helpers/auth_big_wm" <"$ls_dir/keys" 2>"$ls_dir/gone.err" &
				au=$!
				prompted 1
				kill "$holder2"
				wait "$holder2" 2>/dev/null
				for _ in $(seq 100); do xwininfo -id "$(cat "$ls_dir/authwin2")" >/dev/null 2>&1 || break; sleep 0.05; done
				printf 'a' >&7
				for _ in $(seq 40); do kill -0 "$au" 2>/dev/null || break; sleep 0.1; done
				if kill -0 "$au" 2>/dev/null; then
					kill -KILL "$au"
					echo "FALHOU: auth_big_wm não saiu quando a janela do xsecurelock sumiu" >&2
					exit 1
				fi
				wait "$au"
				au_status=$?
				[ "$au_status" = 1 ] ||
					{ echo "FALHOU: auth_big_wm saiu com $au_status quando a janela do xsecurelock sumiu (esperado 1)" >&2; exit 1; }
				! grep -q 'X Error' "$ls_dir/gone.err" ||
					{ echo "FALHOU: a janela do xsecurelock sumiu e o tratador padrão do Xlib encerrou o auth_big_wm" >&2; exit 1; }
				# Se o auth_big_wm saiu ao desenhar, antes de ler a tecla, ela
				# ficou na fila e entraria na senha seguinte.
				read -r -t 0.1 -n 1 _ <&7
				# Com o controle de teste: o primeiro botão abre o teclado, o
				# cursor vai a q e w, Start entrega "qw" ao authproto, que
				# aceita. Os botões vão depois que o auth_big_wm abriu o
				# controle (no modo de teste, o único que ele abre) e o authproto
				# pediu a senha.
				if [ -z "$pad_skip" ] && ! pad_skip=$(user_lock); then
					sed -i 's/= certa ]/= qw ]/' "$ls_dir/helpers/authproto_pam"
					printf '[Lock]\nKeyboardLayout=br\nKeyboardTouch=false\n' >"$ls_dir/cfg/big-wm/lock.conf"
					auth_reset
					"$ls_dir/helpers/auth_big_wm" <"$ls_dir/keys" &
					au=$!
					exec 8> >(exec "$ls_dir/vpad" "Big WM test pad $$" 2>/dev/null)
					vp=$!
					pad_open=
					for _ in $(seq 100); do
						for f in "/proc/$au/fd/"*; do
							[[ $(readlink "$f") == /dev/input/event* ]] && pad_open=1
						done
						[ -n "$pad_open" ] && break
						sleep 0.05
					done
					[ -n "$pad_open" ] || { kill "$au"; echo "FALHOU: auth_big_wm não abriu o controle de teste" >&2; exit 1; }
					prompted 1
					printf 'press A\nsleep 300\nhat down\npress A\nhat right\npress A\npress START\n' >&8
					for _ in $(seq 40); do kill -0 "$au" 2>/dev/null || break; sleep 0.1; done
					exec 8>&-
					wait "$vp"
					kill -0 "$au" 2>/dev/null && { kill "$au"; echo "FALHOU: o controle não desbloqueou (auth_big_wm continua)" >&2; exit 1; }
					wait "$au" || { echo "FALHOU: auth_big_wm não saiu com 0 depois da senha digitada pelo controle" >&2; exit 1; }
				else
					echo "aviso: controle no auth_big_wm pulado: $pad_skip" >&2
				fi
				kill "$holder" 2>/dev/null
			) || fail "big-wm-lockscreen: conversa do auth_big_wm com o authproto (teclado, controle)"
			kill "$ls_x" 2>/dev/null
		fi
		# Bloqueio com o picom do Big WindowMaker: sem o aviso "INCOMPATIBLE
		# COMPOSITOR" ao desbloquear e sem a sessão à mostra enquanto
		# bloqueado (BIG_WM_LOCK_CYCLES=30 para a rodada completa).
		tests/integration/lock-compositor.sh "$ls" data/picom.conf "${BIG_WM_LOCK_CYCLES:-4}" >"$ls_dir/lockc.log" 2>&1
		case $? in
		0 | 77) ;;
		*) fail "bloqueio com o picom: $(tail -n4 "$ls_dir/lockc.log")" ;;
		esac
		# Teclado na tela do X11: ⌨ abre, senha errada não desbloqueia, a
		# certa desbloqueia, Cancelar não desbloqueia, VirtualKeyboard=false.
		tests/integration/lock-keyboard.sh "$ls" >"$ls_dir/lockkb.log" 2>&1
		case $? in
		0 | 77) ;;
		*) fail "teclado na tela do X11: $(tail -n4 "$ls_dir/lockkb.log")" ;;
		esac
	else
		fail "big-wm-lockscreen não compila sem avisos"
	fi
fi
for id in window-box info-box clock-label date-label body-revealer body-grid input-label input-field \
	message-revealer message-box warning-label error-label unlock-button; do
	grep -q "id=\"$id\"" data/lock/gtklock-layout.ui.in || fail "gtklock: o layout perdeu o id $id"
done
grep -q 'handler="window_pw_check"' data/lock/gtklock-layout.ui.in || fail "gtklock: Enter não confere a senha"
grep -q '<property name="visibility">0</property>' data/lock/gtklock-layout.ui.in || fail "gtklock: a senha não pode aparecer"
grep -q 'view-reveal' data/lock/gtklock-layout.ui.in && fail "gtklock: sem botão de mostrar a senha"
# O leitor de tela lê o rótulo "Senha:" no campo (relação labelled-by).
grep -q '<property name="mnemonic-widget">input-field</property>' data/lock/gtklock-layout.ui.in ||
	fail "gtklock: o campo de senha sem o rótulo para o leitor de tela"
# O GtkBuilder lê o invisible-char como texto e usa o primeiro caractere:
# "9642" mostrava a senha como "999". Vai o próprio caractere.
grep -q '<property name="invisible-char">●</property>' data/lock/gtklock-layout.ui.in ||
	fail "gtklock: a senha aparece como bolinhas (●), não como dígitos"
grep -q 'already_locked' session/bin/big-wm-lock || fail "big-wm-lock: bloqueio já ativo conferido por sessão"

# Inatividade e suspensão (aba Inatividade): --idle só bloqueia no X11 se a
# sessão tem o bloqueio automático (o xss-lock; a live não o inicia); sem
# LockOnSuspend, a suspensão (XSS_SLEEP_LOCK_FD do xss-lock, --before-sleep
# do swayidle) não bloqueia. Bloqueadores de mentira: nada aparece na tela.
bl_dir=$(mktemp -d)
mkdir -p "$bl_dir/bin" "$bl_dir/cfg/big-wm" "$bl_dir/run"
chmod 700 "$bl_dir/run"
for c in xsecurelock i3lock gtklock swaylock; do
	printf '#!/bin/sh\necho %s >>"%s/locked"\n' "$c" "$bl_dir" >"$bl_dir/bin/$c"
	chmod +x "$bl_dir/bin/$c"
done
printf '#!/bin/sh\nexit 1\n' >"$bl_dir/bin/big-wm-lockscreen"
# O xss-lock "roda" com BL_XSS=0 (o texto é o script: sem expandir aqui).
# shellcheck disable=SC2016
printf '#!/bin/sh\ncase " $* " in *" xss-lock "*) exit "${BL_XSS:-1}" ;; esac\nexec /usr/bin/pgrep "$@"\n' >"$bl_dir/bin/pgrep"
chmod +x "$bl_dir/bin/big-wm-lockscreen" "$bl_dir/bin/pgrep"
bl_run() { # esperado(sim|não) descrição tipo LockOnSuspend [env...] -- args
	local want=$1 what=$2 type=$3 los=$4 got=não vars=()
	shift 4
	while [ "$#" -gt 0 ] && [ "$1" != -- ]; do vars+=("$1"); shift; done
	shift
	printf '[Idle]\nLockOnSuspend=%s\n' "$los" >"$bl_dir/cfg/big-wm/idle.conf"
	rm -f "$bl_dir/locked"
	env -i PATH="$bl_dir/bin:/usr/bin:/bin" HOME="$bl_dir" XDG_CONFIG_HOME="$bl_dir/cfg" \
		XDG_RUNTIME_DIR="$bl_dir/run" XDG_SESSION_TYPE="$type" DISPLAY=:bl WAYLAND_DISPLAY=bl-none \
		BIG_WM_DATADIR="$PWD/data" "${vars[@]}" bash session/bin/big-wm-lock "$@" >/dev/null 2>&1 </dev/null
	[ -s "$bl_dir/locked" ] && got=sim
	[ "$got" = "$want" ] || fail "big-wm-lock: $what: bloqueou=$got (esperado $want)"
}
bl_run não "X11, inatividade sem o xss-lock (sessão live)" x11 true BL_XSS=1 -- --idle
bl_run sim "X11, inatividade com o xss-lock" x11 true BL_XSS=0 -- --idle
bl_run sim "X11, suspensão com LockOnSuspend=true" x11 true XSS_SLEEP_LOCK_FD=9 --
bl_run não "X11, suspensão com LockOnSuspend=false" x11 false XSS_SLEEP_LOCK_FD=9 --
bl_run não "Wayland, suspensão (swayidle) com LockOnSuspend=0" wayland 0 -- --before-sleep
bl_run sim "X11, menu (sem argumentos) com LockOnSuspend=false" x11 false --
# Um bloqueador desta tela já rodando (o mesmo DISPLAY): nada de um segundo.
cp /usr/bin/sleep "$bl_dir/i3lock"
DISPLAY=:bl "$bl_dir/i3lock" 30 &
bl_held=$!
# Até o exec, o processo de fundo ainda é o bash: o big-wm-lock não o veria.
while kill -0 "$bl_held" 2>/dev/null && [ "$(cat "/proc/$bl_held/comm" 2>/dev/null)" != i3lock ]; do sleep 0.01; done
bl_run não "X11, tela já bloqueada" x11 true --
kill "$bl_held"
wait "$bl_held" 2>/dev/null
# O layout do gtklock com & < > | e \ numa tradução e no nome do usuário e da
# máquina: o XML continua válido e os textos saem sem esses caracteres.
mkdir "$bl_dir/layout-bin"
printf '#!/bin/sh\nprintf %%s %s\n' "'a&b<c>|d\\e'" >"$bl_dir/layout-bin/gettext"
printf '#!/bin/sh\necho %s\n' "'ana<b>&c|d'" >"$bl_dir/layout-bin/id"
printf '#!/bin/sh\necho %s\n' "'casa&|<x>'" >"$bl_dir/layout-bin/uname"
chmod +x "$bl_dir/layout-bin/"*
# shellcheck disable=SC2016 # o texto roda no bash de dentro
got=$(PATH="$bl_dir/layout-bin:$PATH" XDG_CONFIG_HOME=$bl_dir/cfg bash -c '
	source <(sed -n "/^_t() {/,/^}/p;/^_t_layout() {/,/^}/p;/^lock_opt() {/,/^}/p;/^gtklock_layout() {/,/^}/p" \
		session/bin/big-wm-lock)
	lockdir=$1 datadir=$PWD/data gtklock_layout' _ "$bl_dir" && python3 -I -c '
import sys, xml.etree.ElementTree as ET
labels = {}
for obj in ET.parse(sys.argv[1]).iter("object"):
    props = {p.get("name"): p.text for p in obj.findall("property")}
    labels[props.get("name")] = props.get("label")
print(labels["os-user"], labels["os-host"], labels["input-label"])' "$bl_dir/layout.ui" 2>&1)
[ "$got" = "anabcd casax abcde" ] || fail "big-wm-lock: layout do gtklock com caracteres do XML ou do sed: $got"
# Booleanos do lock.conf pela regra dos outros leitores: false, 0 e no (em
# qualquer caixa) desligam, e vale a última linha.
printf '[Lock]\nShowLogo=No\nShowUser=0\nShowClock=false\nShowClock=yes\nShowDate=TRUE\n' >"$bl_dir/cfg/big-wm/lock.conf"
# shellcheck disable=SC2016 # o laço roda no bash de dentro
got=$(XDG_CONFIG_HOME=$bl_dir/cfg bash -c 'source <(sed -n "/^lock_opt() {/,/^}/p" session/bin/big-wm-lock)
	for k in ShowLogo ShowUser ShowClock ShowDate ShowCapsLock; do lock_opt "$k" && printf 1 || printf 0; done')
[ "$got" = 00111 ] || fail "big-wm-lock: booleanos do lock.conf lidos como $got (esperado 00111)"
# O swayidle que cai depois de subir termina o --watch com erro, para a
# unidade o religar: só ele bloqueia ao suspender.
printf '#!/bin/sh\nsleep 6\nexit 1\n' >"$bl_dir/bin/swayidle"
# shellcheck disable=SC2016 # expandido pelo programa de mentira
printf '#!/bin/sh\n: >"$BL_DIR/monitor"\n' >"$bl_dir/bin/gdbus"
chmod +x "$bl_dir/bin/swayidle" "$bl_dir/bin/gdbus"
env -i PATH="$bl_dir/bin:/usr/bin:/bin" HOME="$bl_dir" XDG_SESSION_TYPE=wayland XDG_RUNTIME_DIR="$bl_dir/run" \
	BL_DIR="$bl_dir" bash session/bin/big-wm-lock --watch >/dev/null 2>&1 </dev/null
[ "$?" = 1 ] && [ ! -e "$bl_dir/monitor" ] ||
	fail "big-wm-lock --watch: o swayidle que caiu não devolve erro (a unidade não o religa)"
# Wayland sem o swayidle: o "loginctl lock-session" pelo caminho que o logind
# dá à sessão (o de um id "c2" não é "_3c2"). Parar a unidade (TERM no bash)
# leva o gdbus monitor e deixa o bloqueio que ele iniciou.
printf '#!/bin/sh\nexit 1\n' >"$bl_dir/bin/swayidle"
cat >"$bl_dir/bin/gdbus" <<'EOS'
#!/bin/sh
case "$1 $*" in
call*" c2") echo "(objectpath '/org/freedesktop/login1/session/c2',)" ;;
monitor*)
	echo "$*" >"$BL_DIR/monitor"
	echo $$ >"$BL_DIR/monitor.pid"
	echo "/org/freedesktop/login1/session/c2: org.freedesktop.login1.Session.Lock ()"
	exec sleep 30
	;;
*) exit 1 ;;
esac
EOS
cat >"$bl_dir/bin/swaylock" <<'EOS'
#!/bin/sh
echo $$ >"$BL_DIR/lock.pid"
exec sleep 30
EOS
chmod +x "$bl_dir/bin/swayidle" "$bl_dir/bin/gdbus" "$bl_dir/bin/swaylock"
env -i PATH="$bl_dir/bin:/usr/bin:/bin" HOME="$bl_dir" XDG_SESSION_TYPE=wayland XDG_SESSION_ID=c2 \
	XDG_RUNTIME_DIR="$bl_dir/run" BL_DIR="$bl_dir" bash session/bin/big-wm-lock --watch >/dev/null 2>&1 </dev/null &
bl_watch=$!
for _ in $(seq 100); do [ -s "$bl_dir/lock.pid" ] && break; sleep 0.05; done
grep -qF -- "--object-path /org/freedesktop/login1/session/c2" "$bl_dir/monitor" 2>/dev/null ||
	fail "big-wm-lock --watch: lock-session do logind num caminho errado"
kill "$bl_watch"
wait "$bl_watch" 2>/dev/null
bl_alive() { # pid: vivo e não zumbi
	local state
	read -r _ _ state _ 2>/dev/null <"/proc/$1/stat" && [ "$state" != Z ]
}
bl_mon=$(cat "$bl_dir/monitor.pid" 2>/dev/null) bl_lock=$(cat "$bl_dir/lock.pid" 2>/dev/null)
for _ in $(seq 40); do bl_alive "${bl_mon:-0}" || break; sleep 0.05; done
if bl_alive "${bl_mon:-0}"; then
	kill "$bl_mon"
	fail "big-wm-lock --watch: o gdbus monitor ficou depois de a unidade parar"
fi
if bl_alive "${bl_lock:-0}"; then
	kill "$bl_lock"
else
	fail "big-wm-lock --watch: parar a unidade levou o bloqueio"
fi
rm -rf "$bl_dir"
# shellcheck disable=SC2016
grep -qF 'XSECURELOCK_AUTH=$helpers/auth_big_wm' session/bin/big-wm-lock ||
	fail "big-wm-lock: o xsecurelock precisa do caminho completo do auth_big_wm (senão usa o auth_x11)"
sed -n '/^install-lockscreen:/,/^$/p' Makefile | grep -q 'ln -s' &&
	fail "install-lockscreen: o xsecurelock recusa módulos que são links simbólicos"
# Teclado na tela do Wayland: módulo do gtklock 4.0 (o gtklock recusa outra
# versão maior), carregado pelo big-wm-lock; texto só pelo campo de senha.
if pkg-config --exists gtk+-3.0 gmodule-2.0 libudev 2>/dev/null; then
	# shellcheck disable=SC2046 # flags do pkg-config, uma por palavra
	if cc -std=gnu11 -O2 -Wall -Wextra -Werror -fPIC -shared -fvisibility=hidden -o "$ls_dir/kbd.so" \
		session/lockscreen/gtklock-keyboard.c "${ls_osk[@]}" session/lockscreen/bk/bk-controls.c \
		session/lockscreen/bk/bk-ctlpaint.c $(pkg-config --cflags --libs gtk+-3.0 gmodule-2.0 libudev) -lm; then
		syms=$(nm -D --defined-only "$ls_dir/kbd.so" | awk '{print $3}' | tr '\n' ' ')
		for s in module_name module_major_version module_minor_version on_activation on_window_create \
			on_focus_change on_window_destroy; do
			[[ " $syms " == *" $s "* ]] || fail "big-wm-keyboard: falta o símbolo $s"
		done
		grep -q 'module_major_version = 5;' session/lockscreen/gtklock-keyboard.c ||
			fail "big-wm-keyboard: versão do gtklock (5; o gtklock 5 encerra com módulo de outra versão maior)"
		grep -q "'gtklock>=5'" pkgbuild/PKGBUILD ||
			fail "PKGBUILD: o módulo é da versão 5 do gtklock (gtklock>=5)"
		grep -qE 'XSendEvent|xdotool|wtype|ydotool|g_spawn|system\(|printf\(|g_print|g_message|g_debug|g_warning' \
			session/lockscreen/gtklock-keyboard.c session/lockscreen/lock-osk.c &&
			fail "big-wm-keyboard: o texto da senha só vai para o campo do gtklock (sem processos, injeção ou log)"
		# Três monitores num wlmaker headless: o campo em todos, uma senha só
		# (teclas da tela em monitores diferentes, clique noutro campo).
		tests/integration/lock-wayland.sh "$ls_dir/kbd.so" >"$ls_dir/lockwl.log" 2>&1
		case $? in
		0 | 77) ;;
		*) fail "gtklock com três monitores: $(tail -n4 "$ls_dir/lockwl.log")" ;;
		esac
	else
		fail "big-wm-keyboard não compila sem avisos"
	fi
fi
# shellcheck disable=SC2016 # o texto literal do script
grep -qF 'args+=(-m "$keyboard")' session/bin/big-wm-lock || fail "big-wm-lock: carrega o teclado na tela no gtklock"
# O módulo também cuida dos vários monitores e do sinal da senha: carregado
# mesmo com VirtualKeyboard=false.
grep -q 'lock_opt VirtualKeyboard && args+=(-m' session/bin/big-wm-lock &&
	fail "big-wm-lock: o módulo do gtklock vale para todos (VirtualKeyboard=false tira só o teclado)"
rm -rf "$ls_dir"
pass "tela de bloqueio (fundo, prévia, layout do gtklock, conversa com o authproto, controle físico)"

# Configurações > Tela de bloqueio: o lock.conf (tema automático sem chave,
# chaves que a tela não mostra, inteiros e booleanos lidos como a tela de
# bloqueio) e, num Xvfb, os rótulos que dão nome aos controles.
lst=$(mktemp -d)
lst_xvfb=${BIG_WM_TEST_XVFB:-$(command -v Xvfb || true)}
lst_x=
if [ -n "$lst_xvfb" ]; then
	tests/integration/xvfb -displayfd 3 -screen 0 1024x768x24 -nolisten tcp -noreset 3>"$lst/dpy" >/dev/null 2>&1 &
	lst_x=$!
	for _ in $(seq 50); do [ -s "$lst/dpy" ] && break; sleep 0.1; done
fi
if DISPLAY=${lst_x:+:$(cat "$lst/dpy")} timeout 60 python3 tests/lockscreen/test_lock_settings.py \
	"$PWD/session/bin/big-wm-lock-settings" >"$lst/log" 2>&1; then
	pass "big-wm-lock-settings (lock.conf, rótulos dos controles${lst_x:+ com Xvfb})"
else
	grep -E '^(FAIL|Traceback)|Error' "$lst/log" >&2
	fail "big-wm-lock-settings (tests/lockscreen/test_lock_settings.py)"
fi
if [ -n "$lst_x" ]; then
	kill "$lst_x" 2>/dev/null
	wait "$lst_x" 2>/dev/null
fi
rm -rf "$lst"

# Inatividade (big-wm-idle): pedidos para manter a tela ligada e o controle
# como atividade, nas duas sessões; o tempo do bloqueio pelo idle.conf.
id_dir=$(mktemp -d)
grep -q '^    ScreenLock = {$' data/wlmaker/Config.plist.in &&
	sed -n '/^    ScreenLock = {$/,/^    };$/p' data/wlmaker/Config.plist.in |
	grep -q 'SettingsFile = "~/.config/big-wm/idle.conf";' ||
	fail "Config.plist do wlmaker: o ScreenLock sem o SettingsFile do idle.conf"
grep -qx 'OnlyShowIn=WindowMaker;wlmaker;' session/idle/big-wm-idle.desktop ||
	fail "big-wm-idle.desktop: só nas sessões Big WindowMaker (o org.freedesktop.ScreenSaver é do Plasma, do XFCE...)"
grep -rqs 'org.freedesktop.ScreenSaver' data/dbus-1 session/systemd 2>/dev/null &&
	fail "big-wm-idle: sem ativação D-Bus do org.freedesktop.ScreenSaver (tomaria o nome nos outros desktops)"
# O bloqueador iniciado pelo big-wm-idle fica no cgroup da unidade: uma queda
# ou um Restart dele não pode encerrar a tela bloqueada.
grep -qx 'KillMode=process' session/idle/big-wm-idle-restart.conf &&
	grep -qx 'ExitType=main' session/idle/big-wm-idle-restart.conf ||
	fail "app-big-wm-idle@autostart: sem KillMode=process e ExitType=main, religar o big-wm-idle desbloqueia o X11"
grep -qx 'KillMode=process' session/autostart/big-wm-locker-restart.conf &&
	grep -qx 'ExitType=main' session/autostart/big-wm-locker-restart.conf &&
	[ -e "$destdir/usr/lib/systemd/user/app-big\x2dwm\x2dlocker@autostart.service.d/big-wm.conf" ] ||
	fail "app-big-wm-locker@autostart: sem KillMode=process e ExitType=main, a queda do xss-lock desbloqueia o X11"
if pkg-config --exists gio-unix-2.0 x11 xext xscrnsaver wayland-client libudev wayland-protocols 2>/dev/null &&
	command -v wayland-scanner >/dev/null; then
	if make -s session/idle/big-wm-idle CFLAGS="-O2 -Wall -Wextra -Werror" >"$id_dir/build.log" 2>&1 ||
		{ touch session/idle/big-wm-idle.c && make -s session/idle/big-wm-idle CFLAGS="-O2 -Wall -Wextra -Werror" >"$id_dir/build.log" 2>&1; }; then
		session/idle/big-wm-idle --help >/dev/null 2>&1 || fail "big-wm-idle --help"
		tests/integration/idle.sh session/idle/big-wm-idle >"$id_dir/idle.log" 2>&1
		case $? in
		0 | 77) ;;
		*) fail "big-wm-idle: $(grep FALHOU "$id_dir/idle.log" | head -n5)" ;;
		esac
		# O que o idle.sh pula sem falhar (sem Xvfb/xset/libXss, sem um
		# wlmaker com o LockAfter): à vista no log, como o shellcheck.
		grep -E '^idle: .*pulad' "$id_dir/idle.log" | sed 's/^/aviso: /' >&2
	else
		fail "big-wm-idle não compila sem avisos: $(tail -n5 "$id_dir/build.log")"
	fi
else
	echo "aviso: big-wm-idle não compilado nem testado (falta gio-unix-2.0, x11, xext, xscrnsaver, wayland-client, libudev, wayland-protocols ou wayland-scanner)" >&2
fi
rm -rf "$id_dir"
pass "inatividade (pedidos org.freedesktop.ScreenSaver, controle, monitor no X11, bloqueio, suspensão e escurecimento nas duas sessões; bloquear ao suspender)"

# 9. Traduções (gettext, docs/i18n/14-testes-validacao.md): catálogos
#    válidos, POTFILES completo, POT em dia, nenhum texto novo sem marcação
#    e as ferramentas no idioma da sessão (pt_BR, en_US e es_ES, este com
#    queda para o inglês no que não tem tradução).
i18n=$(mktemp -d)
# Um catálogo por chamada: vários de uma vez viram duplicatas.
for po in po/*.po welcome/po/*.po; do
	msgfmt --check -o /dev/null "$po" || fail "msgfmt --check: $po"
done
# O POTFILES falha alto: ausente, vazio ou com arquivo que não existe.
if [ -s po/POTFILES ]; then
	while IFS= read -r f; do
		case $f in '' | '#'*) continue ;; esac
		[ -f "$f" ] || fail "po/POTFILES: $f não existe"
	done <po/POTFILES
else
	fail "po/POTFILES ausente ou vazio"
fi
# Todo arquivo que traduz pelo domínio big-wm está no POTFILES.
for f in $(grep -lE '_TRANSLATION = gettext\.translation\("big-wm"|^_t\(\) \{|bindtextdomain\("big-wm"|= appmenu\._' \
	session/bin/* session/lib/big-wm-* session/*/*.c); do
	grep -qx "$f" po/POTFILES || fail "$f usa o domínio big-wm e não está no po/POTFILES"
done
msgids() { msgcat --no-wrap --no-location --sort-output "$1" | grep -E '^msg(ctxt|id|id_plural) '; }
# Completo: nada sem tradução nem fuzzy contra o POT (estatística em inglês).
complete() { # po pot
	msgmerge --quiet -o "$i18n/merged.po" "$1" "$2" &&
		LC_ALL=C msgfmt --statistics -o /dev/null "$i18n/merged.po" 2>&1 | grep -qv 'untranslated\|fuzzy'
}
if make -s pot POT="$i18n/big-wm.pot" WELCOME_POT="$i18n/welcome.pot" >/dev/null 2>"$i18n/pot.err"; then
	diff <(msgids po/big-wm.pot) <(msgids "$i18n/big-wm.pot") >"$i18n/diff" ||
		fail "po/big-wm.pot desatualizado (make update-po): $(grep -c '^[<>]' "$i18n/diff") linha(s)"
	diff <(msgids welcome/po/big-wm-welcome.pot) <(msgids "$i18n/welcome.pot") >/dev/null ||
		fail "welcome/po/big-wm-welcome.pot desatualizado (make update-po)"
	complete po/pt_BR.po "$i18n/big-wm.pot" || fail "po/pt_BR.po incompleto (strings novas sem tradução ou fuzzy)"
	complete welcome/po/pt_BR.po "$i18n/welcome.pot" || fail "welcome/po/pt_BR.po incompleto"
	[ -s "$i18n/pot.err" ] && fail "xgettext avisou: $(head -n3 "$i18n/pot.err")"
else
	fail "make pot: $(tail -n3 "$i18n/pot.err")"
fi
grep -q '^"Plural-Forms: nplurals=2; plural=(n > 1);\\n"$' po/pt_BR.po || fail "po/pt_BR.po: Plural-Forms do pt_BR (GTK/GLib)"
# Texto novo sem marcação: o esquema antigo (tr(pt, en), "if PT else") ou
# texto de interface fora de _()/N_()/ngettext()/_t. O lint tem de pegar
# um caso conhecido (senão ele mesmo quebrou e passaria tudo).
python3 -I tests/i18n/lint.py session/bin/* session/lib/big-wm-* session/*/*.c ||
	fail "texto de interface sem gettext (tests/i18n/lint.py)"
# Texto em português que ficou no código (uma tabela pela metade): só nas
# fontes do POTFILES (o big-wm-menu-migrate compara rótulos dos menus .pt_BR).
# shellcheck disable=SC2046 # um arquivo por palavra
python3 -I tests/i18n/lint.py --catalog po/pt_BR.po $(grep -v '^#' po/POTFILES) ||
	fail "texto traduzido no código em vez do msgid (tests/i18n/lint.py --catalog)"
printf '#!/usr/bin/python3\nGtk.Label(label="Texto novo")\nPT = 1\nx = "a" if PT else "b"\n' >"$i18n/novo"
printf '#!/bin/bash\nnotify-send -i x "Aviso novo"\n' >"$i18n/novo.sh"
[ "$(python3 -I tests/i18n/lint.py "$i18n/novo" "$i18n/novo.sh" | wc -l)" = 3 ] ||
	fail "tests/i18n/lint.py não pegou os textos sem marcação do exemplo"
# Cada ferramenta Python carrega o catálogo do idioma (sem abrir janela):
# pt_BR traduz, en_US fica no inglês, es_ES usa o es.po (só o que já
# existia em espanhol) e cai no inglês no resto.
for f in $(grep -v '^#' po/POTFILES); do
	case $(head -n1 "$f") in *python*) ;; *) continue ;; esac
	for l in pt_BR.UTF-8:Cancelar:Ampliação\ da\ tela en_US.UTF-8:Cancel:Screen\ zoom es_ES.UTF-8:Cancelar:Screen\ zoom; do
		IFS=: read -r lang want1 want2 <<<"$l"
		got=$(env -u DISPLAY -u WAYLAND_DISPLAY -u LANGUAGE -u LC_ALL -u LC_MESSAGES LANG="$lang" \
			BIGWM_LIBDIR="$PWD/session/lib" timeout 30 python3 -I - "$f" 2>/dev/null <<'EOF'
import runpy, sys
_ = runpy.run_path(sys.argv[1], run_name="i18n_test")["_"]
print(_("Cancel") + ":" + _("Screen zoom"))
EOF
		)
		[ "$got" = "$want1:$want2" ] || fail "$f com LANG=$lang: \"$got\" (esperado \"$want1:$want2\")"
	done
done
# Shell: big-wm-terminal (mensagem de erro) e o layout do gtklock.
for l in pt_BR.UTF-8:"a pasta não existe" en_US.UTF-8:"folder does not exist" es_ES.UTF-8:"folder does not exist"; do
	got=$(env -u LANGUAGE -u LC_ALL -u LC_MESSAGES LANG="${l%%:*}" bash -c '
		notify-send() { :; }
		export -f notify-send
		exec bash session/bin/big-wm-terminal --dir=/nada/aqui' 2>&1)
	[[ $got == *"${l#*:}: /nada/aqui"* ]] || fail "big-wm-terminal com LANG=${l%%:*}: $got"
done
got=$(LANG=pt_BR.UTF-8 bash -c 'source <(sed -n "/^_t() {/,/^}/p;/^_t_layout() {/,/^}/p" session/bin/big-wm-lock); _t_layout "Session locked"')
[ "$got" = "Sessão bloqueada" ] || fail "big-wm-lock: layout do gtklock sem tradução ($got)"
# C: big-wm-locate-pointer escreve o estado no idioma da sessão.
if pkg-config --exists x11 xi xfixes xext xcursor xrandr 2>/dev/null; then
	read -ra lp_cflags <<<"$(pkg-config --cflags x11 xi xfixes xext xcursor xrandr)"
	read -ra lp_libs <<<"$(pkg-config --libs x11 xi xfixes xext xcursor xrandr)"
	lp_bin=$i18n/lp
	cc -std=c11 -D_GNU_SOURCE -O2 "${lp_cflags[@]}" -o "$lp_bin" session/locate-pointer/big-wm-locate-pointer.c \
		"${lp_libs[@]}" -lm || fail "big-wm-locate-pointer não compila"
	for l in pt_BR.UTF-8:"Localizar o ponteiro: desligado" en_US.UTF-8:"Locate pointer: off" es_ES.UTF-8:"Locate pointer: off"; do
		mkdir -p "$i18n/xdg"
		got=$(env -u LANGUAGE -u LC_ALL -u LC_MESSAGES LANG="${l%%:*}" XDG_CONFIG_HOME="$i18n/xdg" DISPLAY='' \
			WAYLAND_DISPLAY=wayland-99 timeout 5 "$lp_bin" --disable)
		[ "$got" = "${l#*:}" ] || fail "big-wm-locate-pointer com LANG=${l%%:*}: $got"
	done
fi
# Menus padrão: cada .pt_BR com a estrutura e os comandos do inglês e sem
# rótulo esquecido em inglês (eles não passam pelo gettext).
python3 -I tests/i18n/menus.py --wings data/GNUstep/Defaults/WMRootMenu data/GNUstep/Defaults/WMRootMenu.pt_BR ||
	fail "WMRootMenu.pt_BR diverge do WMRootMenu"
python3 -I tests/i18n/menus.py data/wlmaker/RootMenu.plist data/wlmaker/RootMenu.plist.pt_BR ||
	fail "RootMenu.plist.pt_BR diverge do RootMenu.plist"
sed 's/("Tema escuro"/("Dark theme"/' data/wlmaker/RootMenu.plist.pt_BR >"$i18n/menu.pt_BR"
python3 -I tests/i18n/menus.py data/wlmaker/RootMenu.plist "$i18n/menu.pt_BR" >/dev/null &&
	fail "tests/i18n/menus.py não pegou um rótulo em inglês"
# .desktop próprios: Comment, GenericName e Keywords com o [pt_BR] (formato
# nativo, sem .desktop.in; o tabbed-dock usa .desktop.in com o meson).
for f in session/autostart/*.desktop session/autostart-wayland/*.desktop session/*/big-wm*.desktop \
	session/xsessions/*.desktop session/wayland-sessions/*.desktop data/applications/*.desktop \
	data/xfce4-helpers/*.desktop welcome/data/*.desktop; do
	for k in Comment GenericName Keywords; do
		grep -q "^$k=" "$f" && ! grep -q "^$k\[pt_BR\]=" "$f" && fail "$f: $k sem ${k}[pt_BR]"
	done
	# Nome em português sem o inglês na chave padrão
	grep -q '^Name\[pt_BR\]=' "$f" || ! grep -qE '^Name=.*([ãõçáéíóúâêô]|\b(de|do|da|dos|das|para)\b)' "$f" ||
		fail "$f: Name em português sem Name[pt_BR] (o padrão é o inglês)"
done
# Idioma da sessão no systemd --user e na ativação do D-Bus (autostart e
# aplicativos do D-Bus): LANG, LANGUAGE e os LC_* da sessão, nunca o LC_ALL;
# sem LANG na sessão, o idioma do systemd fica como está; o "stop" não o apaga.
ctl() { # saída: as chamadas do systemctl e do dbus-update-activation-environment
	# O timeout falso faz o "stop" chamar o systemctl falso, não o de verdade.
	# O wayland-bin sai do PATH: rodado numa sessão Wayland, o teste o herda.
	local path=":$PATH:"
	path=${path//:\/usr\/lib\/big-wm\/wayland-bin:/:}
	path=${path#:}
	# shellcheck disable=SC2016 # o script entre aspas simples roda no bash -c
	env -i PATH="${path%:}" HOME="$i18n" "$@" bash -c '
		systemctl() {
			# MGR_ACTIVE: o big-wm-session.target de uma sessão já está ativo.
			[ "$2" = -q ] && { [ -n "${MGR_ACTIVE:-}" ]; return; }
			echo "systemctl $*"
			[ "$2" != show-environment ] || { echo "PATH=${MGR_PATH:-/usr/local/bin:/usr/bin}" &&
				printf "%b" "${MGR_ENV:-}"; }
		}
		dbus-update-activation-environment() { echo "dbus $*"; }
		timeout() { shift; "$@"; }
		# SS_LIVE: os sockets que estão abertos (o último argumento do ss).
		ss() { local s; for s in ${SS_LIVE:-}; do [ "$s" = "${!#}" ] && echo "u_str LISTEN 0 0 $s"; done; true; }
		logger() { echo "logger $*"; }
		export -f systemctl dbus-update-activation-environment timeout ss logger
		exec bash session/bin/big-wm-session-ctl "${CTL_CMD:-start}"'
}
out=$(ctl LANG=en_US.UTF-8 LANGUAGE=en_US.UTF-8 LC_TIME=pt_BR.UTF-8 DISPLAY=:9)
dbus_line=$(grep '^dbus' <<<"$out")
unset_line=$(grep 'unset-environment' <<<"$out")
for v in LANG LANGUAGE LC_TIME DISPLAY; do
	[[ " $dbus_line " == *" $v "* ]] || fail "big-wm-session-ctl start: $v não vai para o systemd/D-Bus ($dbus_line)"
done
[[ " $unset_line " == *" LC_NUMERIC "* ]] || fail "big-wm-session-ctl start: LC_NUMERIC antigo não sai ($unset_line)"
[[ "$out" == *LC_ALL* ]] && fail "big-wm-session-ctl: não mexe no LC_ALL"
out=$(ctl DISPLAY=:9)
[[ " $out " =~ [[:space:]](LANG|LC_[A-Z]+)[[:space:]] ]] && fail "big-wm-session-ctl: sem LANG na sessão, o idioma do systemd fica ($out)"
# O wayland-bin do PATH da sessão Wayland (mpv) vai para o systemd --user e
# o D-Bus (Dock, Clip, Thunar) e sai numa sessão sem ele; o resto do PATH do
# systemd --user fica.
wb=/usr/lib/big-wm/wayland-bin
out=$(ctl PATH="$wb:$PATH" DISPLAY=:9)
grep -qx "dbus --systemd PATH=$wb:/usr/local/bin:/usr/bin" <<<"$out" ||
	fail "big-wm-session-ctl start: wayland-bin fora do PATH do systemd ($out)"
out=$(ctl MGR_PATH="/opt/x:$wb:/usr/bin" DISPLAY=:9)
grep -qx "dbus --systemd PATH=/opt/x:/usr/bin" <<<"$out" ||
	fail "big-wm-session-ctl start: wayland-bin da sessão anterior ficou ($out)"
out=$(ctl MGR_PATH="$wb:/usr/bin" PATH="$wb:$PATH" DISPLAY=:9)
[[ $out == *PATH=* ]] && fail "big-wm-session-ctl start: PATH já certo foi regravado ($out)"
# O show-environment cita com $'...' um valor com espaço; com um escape
# dentro, o PATH fica como está.
out=$(ctl MGR_PATH="\$'/home/u/Meus Apps:/usr/bin'" PATH="$wb:$PATH" DISPLAY=:9)
grep -qx "dbus --systemd PATH=$wb:/home/u/Meus Apps:/usr/bin" <<<"$out" ||
	fail "big-wm-session-ctl start: PATH citado com \$'...' gravado errado ($out)"
out=$(ctl MGR_PATH="\$'/home/u/d\\'Ávila:/usr/bin'" PATH="$wb:$PATH" DISPLAY=:9)
[[ $out == *PATH=* ]] && fail "big-wm-session-ctl start: PATH com escape foi regravado ($out)"
# O "stop" encerra os serviços, tira o wayland-bin do PATH do systemd --user
# e apaga só as variáveis da sessão (o idioma do systemd fica).
out=$(ctl CTL_CMD=stop MGR_PATH="$wb:/opt/x" PATH="$wb:$PATH" LANG=pt_BR.UTF-8 DISPLAY=:9)
grep -qx "systemctl --user stop graphical-session.target big-wm-session.target" <<<"$out" ||
	fail "big-wm-session-ctl stop: os serviços da sessão não param ($out)"
grep -qx "dbus --systemd PATH=/opt/x" <<<"$out" ||
	fail "big-wm-session-ctl stop: wayland-bin ficou no PATH do systemd ($out)"
unset_line=$(grep 'unset-environment' <<<"$out")
[[ " $unset_line " == *" DISPLAY "* ]] || fail "big-wm-session-ctl stop: DISPLAY ficou ($unset_line)"
[[ " $unset_line " =~ [[:space:]](LANG|LC_[A-Z]+)[[:space:]] ]] &&
	fail "big-wm-session-ctl stop: apagou o idioma do systemd ($unset_line)"
# Um compositor de teste (wlmaker headless, aninhado, Xephyr) não toma a
# sessão do systemd --user que roda em outro display ainda aberto: nada do
# ambiente muda e o big-wm-session.target não é religado lá dentro. Um login
# novo, um display que fechou, a mesma sessão de novo e a primeira sessão
# seguem como antes.
rt=/run/user/4242
live="MGR_ACTIVE=1 SS_LIVE=$rt/wayland-0 XDG_RUNTIME_DIR=$rt"
real="WAYLAND_DISPLAY=wayland-0\\nDISPLAY=:0\\nXDG_SESSION_ID=3\\nXDG_RUNTIME_DIR=$rt\\n"
real_x="DISPLAY=:0\\nXDG_SESSION_ID=3\\nXDG_RUNTIME_DIR=$rt\\n"
takeover() { # nome, esperado (toma|fica), ambiente do ctl (CTL_CMD=stop: o "stop")
	local name=$1 want=$2 got=fica cmd=start done_line='systemctl --user start big-wm-session.target'
	shift 2
	[[ " $* " == *" CTL_CMD=stop "* ]] && cmd=stop done_line='systemctl --user stop graphical-session.target big-wm-session.target'
	out=$(ctl "$@" 2>&1)
	grep -qx "$done_line" <<<"$out" && got=toma
	[ "$got" = "$want" ] || fail "big-wm-session-ctl $cmd: $name ($want esperado, $got): $out"
	if [ "$want" = fica ]; then
		grep -qE '^(dbus |systemctl --user (stop|unset-environment|import-environment|reset-failed|try-restart))' <<<"$out" &&
			fail "big-wm-session-ctl $cmd: $name mexeu na sessão real ($out)"
		grep -qE "$cmd ignorado: a sessão segue em (wayland-0|:0)," <<<"$out" ||
			fail "big-wm-session-ctl $cmd: $name sem o aviso no diário ($out)"
	fi
}
# shellcheck disable=SC2086 # $live: várias variáveis de ambiente
{
	takeover "wlmaker headless sem sessão do logind (env -i)" fica $live MGR_ENV="$real" WAYLAND_DISPLAY=wayland-1
	takeover "wlmaker aninhado num terminal da sessão" fica $live MGR_ENV="$real" XDG_SESSION_ID=3 WAYLAND_DISPLAY=wayland-1
	takeover "Xephyr com o startbigwm num terminal da sessão" fica $live MGR_ENV="$real" XDG_SESSION_ID=3 DISPLAY=:5
	takeover "X11 só com o socket em arquivo (-nolisten local)" fica MGR_ACTIVE=1 SS_LIVE=/tmp/.X11-unix/X0 \
		MGR_ENV="$real_x" XDG_SESSION_ID=3 DISPLAY=:5.0
	takeover "wlmaker aninhado numa sessão X11" fica MGR_ACTIVE=1 SS_LIVE=@/tmp/.X11-unix/X0 \
		MGR_ENV="$real_x" XDG_SESSION_ID=3 DISPLAY=:0 WAYLAND_DISPLAY=wayland-1
	takeover "a mesma sessão de novo" toma $live MGR_ENV="$real" XDG_SESSION_ID=3 WAYLAND_DISPLAY=wayland-0
	takeover "a mesma sessão, com o caminho inteiro do socket" toma $live MGR_ENV="$real" XDG_SESSION_ID=3 \
		WAYLAND_DISPLAY=$rt/wayland-0
	takeover "a mesma sessão X11 como :0.0" toma MGR_ACTIVE=1 SS_LIVE=@/tmp/.X11-unix/X0 \
		MGR_ENV="$real_x" XDG_SESSION_ID=3 DISPLAY=:0.0
	takeover "Xephyr fechando" fica CTL_CMD=stop $live MGR_ENV="$real" XDG_SESSION_ID=3 DISPLAY=:5
	takeover "startbigwm-wayland aninhado fechando" fica CTL_CMD=stop $live MGR_ENV="$real" XDG_SESSION_ID=3
	takeover "sair da sessão Wayland (wayland-0 já fechado, o Xwayland ainda não)" toma CTL_CMD=stop MGR_ACTIVE=1 \
		SS_LIVE=@/tmp/.X11-unix/X0 XDG_RUNTIME_DIR=$rt MGR_ENV="$real" XDG_SESSION_ID=3
	takeover "sair da sessão X11" toma CTL_CMD=stop MGR_ACTIVE=1 SS_LIVE=@/tmp/.X11-unix/X0 \
		MGR_ENV="$real_x" XDG_SESSION_ID=3 DISPLAY=:0
	takeover "login novo (outra sessão do logind)" toma $live MGR_ENV="$real" XDG_SESSION_ID=7 WAYLAND_DISPLAY=wayland-1
	takeover "display da sessão anterior já fechado" toma MGR_ACTIVE=1 XDG_RUNTIME_DIR=$rt \
		MGR_ENV="$real" XDG_SESSION_ID=3 WAYLAND_DISPLAY=wayland-1
	takeover "primeira sessão (target parado)" toma SS_LIVE=$rt/wayland-0 XDG_RUNTIME_DIR=$rt \
		MGR_ENV="$real" WAYLAND_DISPLAY=wayland-1
	takeover "BIG_WM_SESSION_CTL_FORCE=1" toma $live MGR_ENV="$real" BIG_WM_SESSION_CTL_FORCE=1 WAYLAND_DISPLAY=wayland-1
	takeover "laboratório com outro XDG_RUNTIME_DIR e o mesmo nome" fica $live MGR_ENV="$real" \
		XDG_RUNTIME_DIR=/tmp/lab WAYLAND_DISPLAY=wayland-0
	takeover "a mesma sessão X11 como unix:0" toma MGR_ACTIVE=1 SS_LIVE=@/tmp/.X11-unix/X0 \
		MGR_ENV="$real_x" XDG_SESSION_ID=3 DISPLAY=unix:0
	takeover "sair de um login antigo com outro login na sessão" fica CTL_CMD=stop $live MGR_ENV="$real" \
		XDG_SESSION_ID=2
	takeover "startbigwm no Xwayland da sessão Wayland" fica $live MGR_ENV="$real" XDG_SESSION_ID=3 DISPLAY=:0
	takeover "fechar o startbigwm do Xwayland da sessão Wayland" fica CTL_CMD=stop MGR_ACTIVE=1 \
		SS_LIVE="@/tmp/.X11-unix/X0 $rt/wayland-0" MGR_ENV="$real" XDG_RUNTIME_DIR=$rt XDG_SESSION_ID=3 DISPLAY=:0
	takeover "BIG_WM_SESSION_CTL_FORCE=0" fica $live MGR_ENV="$real" BIG_WM_SESSION_CTL_FORCE=0 WAYLAND_DISPLAY=wayland-1
}
pass "big-wm-session-ctl: compositor de teste ou aninhado não toma nem encerra a sessão"
rm -rf "$i18n"
pass "traduções (catálogos, POTFILES, POT em dia, textos marcados, idioma das ferramentas)"

# 10. Chaveiro (docs/chaveiro.md): o big-wm-session traz um Secret Service e a
# sessão passa ao D-Bus a tela onde o pedido de senha do chaveiro aparece.
pkg_session=$(sed -n '/^package_big-wm-session()/,/^}/p' pkgbuild/PKGBUILD)
grep -q "'gnome-keyring'" <<<"$pkg_session" ||
	fail "big-wm-session: sem o gnome-keyring, nenhum programa guarda senha"
for var in DISPLAY WAYLAND_DISPLAY; do
	grep -qE "^vars=\(.*\b$var\b" session/bin/big-wm-session-ctl ||
		fail "big-wm-session-ctl: $var fora do ambiente do D-Bus (o pedido de senha do chaveiro não abriria)"
done
pass "chaveiro (gnome-keyring no big-wm-session, tela no ambiente do D-Bus)"

# 11. Etapas da abertura da sessão com limite de tempo (big_wm_step): uma
# etapa travada é encerrada, vai para o diário e a sessão segue.
step=$(mktemp -d)
printf '#!/bin/sh\necho "$*" >>"%s/logger.txt"\n' "$step" >"$step/logger"
chmod +x "$step/logger"
step_run() { env -i HOME="$step" PATH="$step:/usr/bin:/bin" BIGWM_LIBDIR="$PWD/session/lib" BIG_WM_STEP_TIMEOUT="$1" \
	bash -c '. session/lib/big-wm-env.sh; shift; big_wm_step 30 "$@"; echo "rc=$?"' _ "$@"; }
started=$SECONDS
out=$(step_run 1 sleep 30)
[ $((SECONDS - started)) -lt 10 ] || fail "big_wm_step: a etapa travada não foi encerrada no limite"
[ "$out" = "rc=124" ] || fail "big_wm_step: etapa travada devia sair com 124 ($out)"
grep -q "big-wm-session etapa encerrada depois de 1 s: sleep 30" "$step/logger.txt" 2>/dev/null ||
	fail "big_wm_step: a etapa encerrada não foi para o diário ($(cat "$step/logger.txt" 2>/dev/null))"
rm -f "$step/logger.txt"
out=$(step_run 5 sh -c 'exit 3')
[ "$out" = "rc=3" ] || fail "big_wm_step: o código de saída da etapa se perdeu ($out)"
[ -e "$step/logger.txt" ] && fail "big_wm_step: etapa normal não vai para o diário"
for f in session/bin/startbigwm session/bin/startbigwm-wayland; do
	grep -qE '^big_wm_step [0-9]+ big-wm-firstrun ' "$f" ||
		fail "$f: o firstrun roda sem limite de tempo"
done
rm -rf "$step"
pass "etapas da sessão com limite de tempo (big_wm_step)"

# 12. Leitor de tela (Orca): Super+Alt+S nas duas sessões liga e desliga o
# Orca pelo big-wm-screen-reader, que também avisa os aplicativos (AT-SPI).
sr=$(mktemp -d)
mkdir -p "$sr/bin"
for c in orca gsettings systemd-run setsid pkill notify-send; do
	printf '#!/bin/sh\necho "%s $*" >>"%s/chamadas"\n' "$c" "$sr" >"$sr/bin/$c"
done
printf '#!/bin/sh\n[ -e "%s/rodando" ]\n' "$sr" >"$sr/bin/pgrep"
chmod +x "$sr/bin/"*
# PATH só com os programas simulados e os básicos: o Orca de verdade (se
# estiver instalado aqui) não pode aparecer.
for c in id gettext; do ln -s "$(command -v "$c")" "$sr/bin/$c"; done
sr_run() { env -i HOME="$sr" PATH="$sr/bin" "$BASH" session/bin/big-wm-screen-reader "$@" >/dev/null 2>&1; }
sr_run --toggle
grep -q "gsettings set org.gnome.desktop.a11y.applications screen-reader-enabled true" "$sr/chamadas" ||
	fail "big-wm-screen-reader: ligar não avisa os aplicativos (screen-reader-enabled)"
grep -q "systemd-run --user .*orca --replace" "$sr/chamadas" ||
	fail "big-wm-screen-reader: ligar não inicia o Orca ($(cat "$sr/chamadas"))"
: >"$sr/chamadas"
touch "$sr/rodando"
sr_run --toggle
grep -q "pkill -u .* -x orca" "$sr/chamadas" || fail "big-wm-screen-reader: desligar não encerra o Orca"
grep -q "screen-reader-enabled false" "$sr/chamadas" || fail "big-wm-screen-reader: desligar não desmarca a chave"
grep -q "systemd-run" "$sr/chamadas" && fail "big-wm-screen-reader: com o Orca rodando, o atalho iniciou outro"
rm -f "$sr/rodando" "$sr/bin/orca"
: >"$sr/chamadas"
sr_run --enable && fail "big-wm-screen-reader: sem o Orca instalado devia falhar"
grep -q "^notify-send" "$sr/chamadas" || fail "big-wm-screen-reader: sem o Orca, o usuário não é avisado"
grep -q "screen-reader-enabled true" "$sr/chamadas" && fail "big-wm-screen-reader: marcou a chave sem o Orca"
for f in data/GNUstep/Defaults/WMRootMenu data/GNUstep/Defaults/WMRootMenu.pt_BR; do
	grep -q 'SHORTCUT, "Mod4+Mod1+s", EXEC, "big-wm-screen-reader"' "$f" ||
		fail "$f: sem o atalho Super+Alt+S do leitor de tela"
done
for f in data/wlmaker/RootMenu.plist data/wlmaker/RootMenu.plist.pt_BR; do
	grep -q 'ShellExecute, "big-wm-screen-reader")' "$f" || fail "$f: sem o leitor de tela no menu"
done
grep -q '"Logo+Alt+S" = (ShellExecute, "big-wm-screen-reader");' data/wlmaker/Config.plist.in ||
	fail "Config.plist do wlmaker: sem o atalho Super+Alt+S do leitor de tela"
grep -q "'\"Logo+Alt+S\" = (ShellExecute, \"big-wm-screen-reader\");'" session/bin/big-wm-firstrun ||
	fail "big-wm-firstrun: contas existentes do Wayland não ganham o atalho do leitor de tela"
rm -rf "$sr"
pass "leitor de tela (Super+Alt+S liga e desliga o Orca, avisa os aplicativos)"

# 13. Narrador (BigLinux TTS): Alt+V nas duas sessões lê o texto selecionado
# pelo big-wm-narrator. O BigLinux TTS não registra o atalho no Window Maker
# nem no wlmaker; sem ele instalado, ou com a saída de som muda, o usuário é
# avisado.
na=$(mktemp -d)
mkdir -p "$na/bin"
for c in biglinux-tts-speak notify-send; do
	printf '#!/bin/sh\necho "%s $*" >>"%s/chamadas"\n' "$c" "$na" >"$na/bin/$c"
done
printf '#!/bin/sh\ncat "%s/volume"\n' "$na" >"$na/bin/wpctl"
chmod +x "$na/bin/"*
for c in cat grep gettext; do ln -s "$(command -v "$c")" "$na/bin/$c"; done
na_run() { env -i HOME="$na" PATH="$na/bin" "$BASH" session/bin/big-wm-narrator >/dev/null 2>&1; }
echo "Volume: 0.48" >"$na/volume"
na_run || fail "big-wm-narrator: com o BigLinux TTS instalado devia sair bem"
grep -q "^biglinux-tts-speak" "$na/chamadas" || fail "big-wm-narrator: não chama o biglinux-tts-speak ($(cat "$na/chamadas"))"
grep -q "^notify-send" "$na/chamadas" && fail "big-wm-narrator: avisou sem motivo"
: >"$na/chamadas"
echo "Volume: 0.48 [MUTED]" >"$na/volume"
na_run
grep -q "^notify-send .*mut" "$na/chamadas" || fail "big-wm-narrator: com o som mudo, o usuário não é avisado ($(cat "$na/chamadas"))"
grep -q "^biglinux-tts-speak" "$na/chamadas" || fail "big-wm-narrator: com o som mudo, a leitura devia acontecer mesmo assim"
: >"$na/chamadas"
rm -f "$na/bin/biglinux-tts-speak"
na_run && fail "big-wm-narrator: sem o BigLinux TTS devia falhar"
grep -q "^notify-send .*tts-biglinux" "$na/chamadas" || fail "big-wm-narrator: sem o BigLinux TTS, o usuário não é avisado"
for f in data/GNUstep/Defaults/WMRootMenu data/GNUstep/Defaults/WMRootMenu.pt_BR; do
	grep -q 'SHORTCUT, "Mod1+v", EXEC, "big-wm-narrator")' "$f" || fail "$f: sem o atalho Alt+V do narrador"
done
for f in data/wlmaker/RootMenu.plist data/wlmaker/RootMenu.plist.pt_BR; do
	grep -q 'ShellExecute, "big-wm-narrator")' "$f" || fail "$f: sem o narrador no menu"
done
grep -q '"Alt+V" = (ShellExecute, "big-wm-narrator");' data/wlmaker/Config.plist.in ||
	fail "Config.plist do wlmaker: sem o atalho Alt+V do narrador"
# Contas existentes: um menu editado ganha o item logo depois do leitor de
# tela, uma vez, e continua uma property list válida; um menu que já chama o
# narrador por outro caminho (biglinux-tts-speak, outra tecla) fica como está.
na_mig() { bash -c 'log() { :; }; config_home=$2 gnustep=$2/GNUstep datadir=$PWD/data; eval "$(sed -n "/^narrator_key_free()/,/^}/p; /^migrate_narrator_menu()/,/^}/p" session/bin/big-wm-firstrun)"; migrate_narrator_menu "$1" "$3"; migrate_narrator_menu "$1" "$3"' _ "$@"; }
for m in WMRootMenu:x11 WMRootMenu.pt_BR:x11 RootMenu.plist:wayland RootMenu.plist.pt_BR:wayland; do
	f=${m%:*} kind=${m#*:} src=data/GNUstep/Defaults/${m%:*}
	[ "$kind" = wayland ] && src=data/wlmaker/$f
	if [ "$kind" = x11 ]; then
		sed '/big-wm-narrator/d; s/^\(    (".*", SHORTCUT, "Mod4+Mod1+s", EXEC, "big-wm-screen-reader")\),$/\1/' "$src" >"$na/$f"
	else
		sed '/big-wm-narrator/d; s/^\(  (".*", ShellExecute, "big-wm-screen-reader")\),$/\1),/' "$src" >"$na/$f"
	fi
	grep -q 'big-wm-narrator' "$na/$f" && fail "teste: o menu antigo $f já tem o narrador"
	na_mig "$na/$f" "$na/cfg-$f" "$kind"
	[ "$(grep -c 'big-wm-narrator' "$na/$f")" = 1 ] || fail "big-wm-firstrun: o menu antigo $f não ganha o narrador (uma vez)"
	cmp -s "$na/$f" "$src" || fail "big-wm-firstrun: o menu $f migrado difere do padrão novo ($(diff "$src" "$na/$f" | head -4))"
	sed 's/big-wm-narrator/biglinux-tts-speak/' "$src" >"$na/proprio-$f"
	cp "$na/proprio-$f" "$na/proprio-antes"
	na_mig "$na/proprio-$f" "$na/cfg-proprio-$f" "$kind"
	cmp -s "$na/proprio-$f" "$na/proprio-antes" || fail "big-wm-firstrun: o menu $f com o narrador em outra tecla ganhou um segundo"
done
# Alt+V ocupado (no menu, nas teclas do Window Maker ou no KeyBindings do
# wlmaker, que o big-wm-wprefs-sync trocaria) ou o narrador já noutra tecla
# do wlmaker: o item entra sem atalho; o menu padrão novo perde o dele. O
# Alt+V do próprio narrador no wlmaker não ocupa.
src=data/GNUstep/Defaults/WMRootMenu.pt_BR
sed '/big-wm-narrator/d; s/^\(    (".*", SHORTCUT, "Mod4+Mod1+s", EXEC, "big-wm-screen-reader")\),$/\1/' "$src" >"$na/antigo"
for caso in menu prefs wlmaker wlmaker-tts wlmaker-caminho wlmaker-linhas wlmaker-proprio padrao editado; do
	c=$na/ocupado-$caso
	mkdir -p "$c/wlmaker" "$c/GNUstep/Defaults"
	cp "$na/antigo" "$c/menu"
	case $caso in
	menu) sed -i 's/SHORTCUT, "Mod4+r", EXEC, "big-wm-open run"/SHORTCUT, "Mod1+v", EXEC, "big-wm-open run"/' "$c/menu" ;;
	prefs) printf '{\n  NextWorkspaceKey = "Mod1+V";\n}\n' >"$c/GNUstep/Defaults/WindowMaker" ;;
	wlmaker) printf '  KeyBindings = {\n    "Alt+V" = (ShellExecute, "meu-programa");\n  };\n' >"$c/wlmaker/Config.plist" ;;
	wlmaker-tts) printf '  KeyBindings = {\n    "Alt+N" = (ShellExecute, "biglinux-tts-speak");\n  };\n' >"$c/wlmaker/Config.plist" ;;
	wlmaker-caminho) printf '  KeyBindings = {\n    "Alt+N" = (ShellExecute, "/usr/bin/biglinux-tts-speak");\n  };\n' >"$c/wlmaker/Config.plist" ;;
	wlmaker-linhas) printf '  KeyBindings = {\n    // Narrador\n    "Alt+N" = (\n      ShellExecute,\n      "/usr/bin/biglinux-tts-speak"\n    );\n  };\n' >"$c/wlmaker/Config.plist" ;;
	wlmaker-proprio) printf '  KeyBindings = {\n    "Alt+V" = (ShellExecute, "big-wm-narrator");\n  };\n' >"$c/wlmaker/Config.plist" ;;
	padrao | editado)
		cp "$src" "$c/menu"
		[ "$caso" = editado ] && sed -i 's/^\(  ("Executar\.\.\.", SHORTCUT, \)"Mod4+r"/\1"Mod4+F2"/' "$c/menu"
		printf '  KeyBindings = {\n    "Alt+V" = (ShellExecute, "meu-programa");\n  };\n' >"$c/wlmaker/Config.plist"
		;;
	esac
	[ "$caso" = menu ] && ! grep -q '"Mod1+v", EXEC, "big-wm-open run"' "$c/menu" && fail "teste: o menu de $caso não ocupa o Alt+V"
	na_mig "$c/menu" "$c" x11
	n=$(grep -c 'EXEC, "big-wm-narrator")' "$c/menu")
	python3 -I tests/plistcheck.py --wings "$c/menu" >/dev/null 2>&1 || fail "big-wm-firstrun ($caso): o menu migrado não é uma property list válida"
	if [ "$caso" = wlmaker-proprio ] || [ "$caso" = editado ]; then
		[ "$n" = 1 ] && grep -q 'SHORTCUT, "Mod1+v", EXEC, "big-wm-narrator")' "$c/menu" ||
			fail "big-wm-firstrun ($caso): o Alt+V do narrador devia ficar no menu"
	else
		[ "$n" = 1 ] && ! grep -q 'SHORTCUT, "Mod1+v", EXEC, "big-wm-narrator")' "$c/menu" ||
			fail "big-wm-firstrun ($caso): o narrador devia entrar sem atalho ($(grep -n 'narrator\|Mod1+v' "$c/menu"))"
	fi
done
# No Wayland, o Alt+V do narrador entra no KeyBindings só quando o menu X11
# não o tem noutra tecla (o big-wm-wprefs-sync levaria as duas).
na_keys() { bash -c 'log() { :; }; config_home=$1.conf; wlmaker_has_zoom() { return 1; }; wlmaker_force_close_key() { echo "\"Ctrl+Alt+Escape\" = ForceClose;"; }; eval "$(sed -n "/^migrate_wayland_keys()/,/^}/p" session/bin/big-wm-firstrun)"; migrate_wayland_keys "$1" "$2"' _ "$@"; }
printf '{\n  KeyBindings = {\n  };\n}\n' >"$na/keys-padrao"
cp "$na/keys-padrao" "$na/keys-n"
na_keys "$na/keys-padrao" data/GNUstep/Defaults/WMRootMenu.pt_BR
grep -q '"Alt+V" = (ShellExecute, "big-wm-narrator");' "$na/keys-padrao" ||
	fail "big-wm-firstrun: o Wayland não ganha o Alt+V do narrador com o menu X11 padrão"
sed 's/SHORTCUT, "Mod1+v", EXEC, "big-wm-narrator"/SHORTCUT, "Mod1+n", EXEC, "\/usr\/bin\/biglinux-tts-speak"/' \
	data/GNUstep/Defaults/WMRootMenu.pt_BR >"$na/menu-n"
na_keys "$na/keys-n" "$na/menu-n"
grep -q 'big-wm-narrator' "$na/keys-n" && fail "big-wm-firstrun: Alt+V no Wayland com o narrador no Alt+N do menu X11"
grep -q '"Ctrl+Alt+Escape" = ForceClose;' "$na/keys-n" || fail "teste: migrate_wayland_keys não rodou"
printf '{\n  KeyBindings = { // meus atalhos\n  };\n}\n' >"$na/keys-coment"
na_keys "$na/keys-coment" "$na/menu-n"
[ ! -e "$na/keys-coment.conf" ] || fail "big-wm-firstrun: atalhos que não entraram no Config.plist contados como oferecidos"
grep -q "'\"Alt+V\" = (ShellExecute, \"big-wm-narrator\");'" session/bin/big-wm-firstrun ||
	fail "big-wm-firstrun: contas existentes do Wayland não ganham o atalho do narrador"
rm -rf "$na"
pass "narrador (Alt+V lê o texto selecionado pelo BigLinux TTS; avisa sem ele ou com o som mudo)"

if [ "$failures" -gt 0 ]; then
	echo "$failures verificação(ões) falharam" >&2
	exit 1
fi
echo "todas as verificações passaram"
