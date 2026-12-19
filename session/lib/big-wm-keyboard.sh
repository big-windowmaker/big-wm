# shellcheck shell=bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Layout de teclado do sistema para as sessões do Big WindowMaker.
# Carregado com "."; define XKB_LAYOUT, XKB_MODEL, XKB_VARIANT e XKB_OPTIONS.
#
# Ordem: configuração X11 do systemd-localed (localectl); se ela não existir
# (comum no BigLinux: o Plasma guarda o layout por conta própria e o
# localectl mostra "(unset)"), o teclado do console (/etc/vconsole.conf)
# traduzido pela tabela do systemd (kbd-model-map); por fim, "us".
# BIGWM_VCONSOLE e BIGWM_KBD_MAP trocam os arquivos lidos (testes).

big_wm_keyboard() {
	local status keymap line
	XKB_LAYOUT='' XKB_MODEL='' XKB_VARIANT='' XKB_OPTIONS=''

	status=$(LC_ALL=C localectl status 2>/dev/null)
	XKB_LAYOUT=$(sed -n 's/^ *X11 Layout: //p' <<<"$status")
	XKB_MODEL=$(sed -n 's/^ *X11 Model: //p' <<<"$status")
	XKB_VARIANT=$(sed -n 's/^ *X11 Variant: //p' <<<"$status")
	XKB_OPTIONS=$(sed -n 's/^ *X11 Options: //p' <<<"$status")
	[ "$XKB_LAYOUT" = "(unset)" ] && XKB_LAYOUT=

	if [ -z "$XKB_LAYOUT" ]; then
		keymap=$(sed -n 's/^KEYMAP=//p' "${BIGWM_VCONSOLE:-/etc/vconsole.conf}" 2>/dev/null | tr -d "\"'")
		local map=${BIGWM_KBD_MAP:-/usr/share/systemd/kbd-model-map}
		if [ -n "$keymap" ] && [ -r "$map" ]; then
			line=$(awk -v k="$keymap" '$1 == k {print $2, $3, $4, $5; exit}' "$map")
			if [ -n "$line" ]; then
				read -r XKB_LAYOUT XKB_MODEL XKB_VARIANT XKB_OPTIONS <<<"$line"
			fi
		fi
	fi

	# "-" é o "vazio" da kbd-model-map.
	[ "$XKB_MODEL" = - ] && XKB_MODEL=
	[ "$XKB_VARIANT" = - ] && XKB_VARIANT=
	[ "$XKB_OPTIONS" = - ] && XKB_OPTIONS=
	XKB_LAYOUT=${XKB_LAYOUT:-us}
	XKB_MODEL=${XKB_MODEL:-pc105}
}

# Sessão X11: aplica o layout do sistema (layout, modelo, variante e opções),
# se o servidor ainda não está com ele. O setxkbmap vale para todos os
# teclados e apagaria as opções que o Xorg deu a um só
# (61-big-wm-sun-type6.conf, do big-wm-sun-type6); e as do Xorg tiram desse
# teclado as do localectl. Nos dois casos o Sun Type 6 USB (0430:0005) recebe
# de novo as do sistema mais as dele, com o xinput instalado, enquanto o
# arquivo do Xorg existir (apagá-lo desfaz as duas coisas).
_big_wm_xkb_options() { # "a,b" -> lista ordenada, sem repetidas
	local list=()
	IFS=, read -ra list <<<"${1//[[:space:]]/,}"
	printf '%s\n' "${list[@]}" | sed '/^$/d' | sort -u | paste -sd,
}
big_wm_keyboard_x11() {
	local now id
	big_wm_keyboard
	now=$(setxkbmap -query 2>/dev/null)
	if [ "$(sed -n 's/^layout: *//p' <<<"$now")" = "$XKB_LAYOUT" ] &&
		[ "$(sed -n 's/^variant: *//p' <<<"$now")" = "$XKB_VARIANT" ] &&
		[ "$(sed -n 's/^model: *//p' <<<"$now")" = "$XKB_MODEL" ] &&
		[ "$(_big_wm_xkb_options "$(sed -n 's/^options: *//p' <<<"$now")")" = "$(_big_wm_xkb_options "$XKB_OPTIONS")" ]; then
		[ -n "$XKB_OPTIONS" ] || return 0
	else
		# -option "": as do sistema no lugar das que o servidor tem.
		setxkbmap -option "" -layout "$XKB_LAYOUT" -model "$XKB_MODEL" ${XKB_VARIANT:+-variant "$XKB_VARIANT"} \
			${XKB_OPTIONS:+-option "$XKB_OPTIONS"} 2>/dev/null
	fi
	command -v xinput >/dev/null || return 0
	[ -e "${BIGWM_XORG_SUN:-/usr/share/X11/xorg.conf.d/61-big-wm-sun-type6.conf}" ] ||
		[ -e /etc/X11/xorg.conf.d/61-big-wm-sun-type6.conf ] || return 0
	for id in $(xinput list --id-only 2>/dev/null | tr -dc '0-9\n'); do
		xinput list-props "$id" 2>/dev/null | grep -q 'Device Product ID.*:[[:space:]]*1072, 5$' || continue
		setxkbmap -device "$id" -option compose:menu -option eurosign:4 2>/dev/null
	done
	return 0
}
