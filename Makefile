# SPDX-License-Identifier: GPL-2.0-or-later
#
# Instalação do Big WindowMaker. Cada alvo corresponde a um pacote:
#
#   make install-session  DESTDIR=...   big-wm-session  (sessão X11 e base comum)
#   make install-wayland  DESTDIR=...   big-wm-wayland  (sessão Wayland experimental)
#   make install-themes   DESTDIR=...   big-wm-themes   (temas, ícones e wallpapers)
#   make install-locate-pointer DESTDIR=... big-wm-locate-pointer (sacudir o
#                                       mouse aumenta o ponteiro; forçar o
#                                       fechamento com a caveira, big-wm-xkill
#                                       e o tema de cursor big-wm-skull; C + Xlib)
#   make install-zoom DESTDIR=...       big-wm-zoom (ampliação da tela na sessão
#                                       X11: plugin do picom, C + xcb)
#   make install-lockscreen DESTDIR=... big-wm-lockscreen (tela de bloqueio
#                                       OPENSTEP: fundo e módulos do xsecurelock)
#   make install-grub-theme     DESTDIR=...   grub-theme-big-wm
#   make install-plymouth-theme DESTDIR=...   plymouth-theme-big-wm
#   make install-name           DESTDIR=...   big-wm-name     (nome do sistema)
#   make install-welcome        DESTDIR=...   big-wm-welcome  (boas-vindas, GTK 3)
#   make grub-theme-live DIR=...        tema do GRUB da ISO live (iso-profiles)
#   make check                          testes estáticos (tests/run.sh)
#
# Traduções (gettext, docs/i18n): domínio "big-wm" das ferramentas da sessão
# (po/, fontes em po/POTFILES, .mo no big-wm-session), "big-wm-welcome"
# (welcome/po). O dock com abas tem repositório próprio
# (big-windowmaker/tabbed-dock).
#   make pot                            regenera po/big-wm.pot e o do welcome
#   make update-po                      pot + msgmerge dos catálogos (.po)
#   make mo                             compila em po/build (para testar:
#                                       BIGWM_LOCALEDIR=$PWD/po/build)

# Um arquivo que falta no meio de um laço de instalação para o make: sem o -e,
# só o último comando do laço conta e o pacote sai sem ele.
.SHELLFLAGS = -ec

PREFIX     ?= /usr
SYSCONFDIR ?= /etc
BINDIR      = $(PREFIX)/bin
LIBDIR      = $(PREFIX)/lib
DATADIR     = $(PREFIX)/share
PKGDATADIR  = $(DATADIR)/big-wm

INSTALL      = install
INSTALL_BIN  = $(INSTALL) -Dm755
INSTALL_DATA = $(INSTALL) -Dm644

SESSION_BIN = startbigwm big-wm-firstrun big-wm-session-ctl big-wm-open big-wm-notifyd big-wm-clock big-wm-mixer big-wm-systemtray \
              big-wm-appmenu big-wm-launch big-wm-lock big-wm-wallpaper big-wm-launcher \
              big-wm-screenshot big-wm-kill big-wm-doctor big-wm-theme big-wm-terminal big-wm-dock-reset big-wm-monitors \
              big-wm-lock-settings big-wm-clipboard big-wm-zoom \
              big-wm-keyboard big-wm-media big-wm-app-key \
              big-wm-hp big-wm-scrcpy big-wm-airplay big-wm-compositor big-wm-screen-reader \
              big-wm-narrator
WAYLAND_BIN = startbigwm-wayland big-wm-tray big-wm-dockapps big-wm-dock-settings big-wm-wprefs-sync big-wm-about big-wm-exit

GNUSTEP_DEFAULTS = WindowMaker WMGLOBAL WMRootMenu WMRootMenu.pt_BR WMState WMWindowAttributes

WLMAKER_DATA = Config.plist.in State.plist RootMenu.plist RootMenu.plist.pt_BR Theme.plist Theme-Dark.plist

LOGO       = themes/logo/big-wm.svg
ICON_SIZES = 16 22 24 32 48 64 128 256 512
RSVG       = rsvg-convert

# Ícones do Window Maker redesenhados em SVG (themes/icons): tema XDG
# BigWindowMaker e, gerados aqui, os PNG do Window Maker (64 px, o ladrilho
# inteiro) e do wlmaker (56 px, o conteúdo do ladrilho sem a margem).
ICONS      = $(basename $(notdir $(wildcard themes/icons/svg/*.svg)))
ICON_THEME = $(DATADIR)/icons/BigWindowMaker

MESON             ?= meson

# Localizar o ponteiro ao sacudir o mouse (X11): um arquivo C, Xlib e
# extensões, sem GTK.
LOCATE_POINTER      = session/locate-pointer/big-wm-locate-pointer
LOCATE_POINTER_LIBS = x11 xi xfixes xext xcursor xrandr
PKG_CONFIG         ?= pkg-config
# Forçar o fechamento no X11 (Ctrl+Alt+Esc): como o xkill, com a caveira
# vermelha do tema de cursor big-wm-skull (também usado pelo wlmaker).
XKILL      = session/kill/big-wm-xkill
XKILL_LIBS = x11 xcursor xres
# Redesenho das janelas do Window Maker para o picom (X11), e o picom fora
# do laço de vblank quando as telas mudam: Xlib e Xrandr, sem GTK.
X11_REPAINT      = session/x11-repaint/big-wm-x11-repaint
# O org.kde.KWin.ScreenShot2 do Spectacle na sessão Wayland (residente: em C).
KWIN_SS          = session/kwin-screenshot/big-wm-kwin-screenshot
KWIN_SS_LIBS     = gio-unix-2.0
# Microfone na bandeja das duas sessões (residente: em C).
MIC_TRAY         = session/mic-tray/big-wm-mic-tray
MIC_TRAY_LIBS    = gio-unix-2.0 json-glib-1.0 dbusmenu-glib-0.4
X11_REPAINT_LIBS = x11 xrandr

# Ampliação da tela na sessão X11 (Ctrl+Alt+rolagem): plugin do picom, um
# arquivo C com xcb e libev (o laço do picom). Na sessão Wayland quem amplia
# é o wlmaker.
ZOOM_PLUGIN = session/zoom/big-wm-picom-zoom.so
ZOOM_LIBS   = xcb xcb-xinput xcb-randr xcb-keysyms pixman-1

# Tela de bloqueio (X11 e fundo do Wayland): um arquivo C, Xlib + cairo +
# gdk-pixbuf + glycin; os módulos do xsecurelock são cópias dele.
LOCKSCREEN      = session/lockscreen/big-wm-lockscreen
LOCKSCREEN_LIBS = x11 xi xrandr cairo cairo-xlib pangocairo gdk-pixbuf-2.0 glycin-2 fontconfig libudev
XSECURELOCK_DIR = $(LIBDIR)/xsecurelock
# Teclado na tela do bloqueio no Wayland: módulo do gtklock.
KEYBOARD_MODULE = session/lockscreen/big-wm-keyboard.so
KEYBOARD_LIBS   = gtk+-3.0 gmodule-2.0 libudev
# Inatividade das duas sessões: pedidos dos programas para manter a tela
# ligada (org.freedesktop.ScreenSaver) e o controle (joystick) como
# atividade. Residente: em C (GIO, Xlib, wayland-client, libudev).
IDLE      = session/idle/big-wm-idle
IDLE_LIBS = gio-unix-2.0 x11 xext xscrnsaver xrandr wayland-client libudev
IDLE_GEN  = session/idle/gen
# idle-inhibit e ext-idle-notify (wayland-protocols); o escurecimento antes
# do bloqueio usa o wlr-gamma-control ou, no monitor que recusa a gama, uma
# camada do wlr-layer-shell (o xdg-shell é referência do layer-shell) com um
# pixel (single-pixel-buffer, viewporter). Os XML wlr-* vêm com o código.
IDLE_PROTO = idle-inhibit-unstable-v1 ext-idle-notify-v1 wlr-gamma-control-unstable-v1 \
	wlr-layer-shell-unstable-v1 xdg-shell viewporter single-pixel-buffer-v1
IDLE_XML_idle-inhibit-unstable-v1      = $(WL_PROTOCOLS)/unstable/idle-inhibit/idle-inhibit-unstable-v1.xml
IDLE_XML_ext-idle-notify-v1            = $(WL_PROTOCOLS)/staging/ext-idle-notify/ext-idle-notify-v1.xml
IDLE_XML_wlr-gamma-control-unstable-v1 = session/idle/protocols/wlr-gamma-control-unstable-v1.xml
IDLE_XML_wlr-layer-shell-unstable-v1   = session/idle/protocols/wlr-layer-shell-unstable-v1.xml
IDLE_XML_xdg-shell                     = $(WL_PROTOCOLS)/stable/xdg-shell/xdg-shell.xml
IDLE_XML_viewporter                    = $(WL_PROTOCOLS)/stable/viewporter/viewporter.xml
IDLE_XML_single-pixel-buffer-v1        = $(WL_PROTOCOLS)/staging/single-pixel-buffer/single-pixel-buffer-v1.xml
IDLE_GEN_H = $(IDLE_PROTO:%=$(IDLE_GEN)/%-client-protocol.h)
IDLE_GEN_C = $(IDLE_PROTO:%=$(IDLE_GEN)/%-protocol.c)
# Controle na tela do big-keyboard por cima do bloqueio (Wayland): layout e
# desenho copiados em session/lockscreen/bk/.
GAMEPAD_OVL_SRC = session/lockscreen/bk/bk-controls.c session/lockscreen/bk/bk-ctlpaint.c
GAMEPAD_OVL_HDR = session/lockscreen/bk/bk-controls.h session/lockscreen/bk/bk-ctlpaint.h
# Teclado na tela (X11 e Wayland): o do big-keyboard (núcleo copiado em
# session/lockscreen/bk/, desenho e funções de senha no lock-osk.c) e o
# controle físico.
GAMEPAD_SRC     = session/lockscreen/big-wm-gamepad.c
OSK_SRC         = session/lockscreen/lock-osk.c session/lockscreen/bk/bk-keys.c session/lockscreen/bk/bk-geom.c \
	$(GAMEPAD_SRC)
OSK_HDR         = session/lockscreen/lock-osk.h session/lockscreen/bk/bk-keys.h session/lockscreen/bk/bk-geom.h \
	session/lockscreen/big-wm-gamepad.h
# Cópia do big-keyboard para conferir o núcleo (make bk-check).
BIG_KEYBOARD   ?= ../big-keyboard

# Notificações das duas sessões (Big WM Notification Center): servidor
# org.freedesktop.Notifications, balões, central e sininho da bandeja, em C
# com GTK 3 (o layer-shell no Wayland). O xdg-activation entrega ao
# aplicativo o token do clique na ação (wayland-scanner, wayland-protocols).
# As imagens dos remetentes, o glycin decodifica na sandbox dele.
NOTIFY      = session/notifications/big-wm-notifications
NOTIFY_SRC  = $(wildcard session/notifications/*.c)
NOTIFY_LIBS = gtk+-3.0 gtk-layer-shell-0 wayland-client x11 glycin-2
# wlr-foreign-toplevel (o clique traz a janela do aplicativo à frente): o
# XML vem com o código, o wayland-protocols não o tem.
NOTIFY_FTL  = session/notifications/protocols/wlr-foreign-toplevel-management-unstable-v1.xml
NOTIFY_GEN  = session/notifications/gen
WL_PROTOCOLS ?= $(shell $(PKG_CONFIG) --variable=pkgdatadir wayland-protocols)
WL_SCANNER   ?= wayland-scanner
BWN_VERSION  ?= $(shell date +%y.%m.%d)

# Temas de boot (themes/boot): gerados no build, sem binários no repositório.
GRUB_THEME_DIR     = /boot/grub/themes/big-wm
PLYMOUTH_THEME_DIR = $(DATADIR)/plymouth/themes/big-wm

.PHONY: pot update-po mo
.PHONY: all install install-session install-wayland install-themes notifications install-notifications \
	kwin-screenshot mic-tray \
	locate-pointer install-locate-pointer zoom install-zoom lockscreen install-lockscreen bk-check \
	install-grub-theme install-plymouth-theme install-name grub-theme-live check \
	install-welcome

all:

install: install-session install-wayland install-themes install-grub-theme install-plymouth-theme install-name \
	install-notifications

# Notificações (balões, central, sininho): substitui o dunst nas sessões
# Big WindowMaker (big-wm-notifyd escolhe; o dunst configurado pelo usuário
# continua). Pacote próprio.
install-notifications: $(NOTIFY)
	$(INSTALL_BIN) $(NOTIFY) $(DESTDIR)$(BINDIR)/big-wm-notifications

locate-pointer: $(LOCATE_POINTER) $(XKILL) $(X11_REPAINT)

notifications: $(NOTIFY)

$(NOTIFY_GEN)/xdg-activation-v1-client-protocol.h: $(WL_PROTOCOLS)/staging/xdg-activation/xdg-activation-v1.xml
	$(INSTALL) -d $(NOTIFY_GEN)
	$(WL_SCANNER) client-header $< $@

$(NOTIFY_GEN)/xdg-activation-v1-protocol.c: $(WL_PROTOCOLS)/staging/xdg-activation/xdg-activation-v1.xml
	$(INSTALL) -d $(NOTIFY_GEN)
	$(WL_SCANNER) private-code $< $@

$(NOTIFY_GEN)/wlr-foreign-toplevel-management-unstable-v1-client-protocol.h: $(NOTIFY_FTL)
	$(INSTALL) -d $(NOTIFY_GEN)
	$(WL_SCANNER) client-header $< $@

$(NOTIFY_GEN)/wlr-foreign-toplevel-management-unstable-v1-protocol.c: $(NOTIFY_FTL)
	$(INSTALL) -d $(NOTIFY_GEN)
	$(WL_SCANNER) private-code $< $@

$(NOTIFY): $(NOTIFY_SRC) session/notifications/bwn.h $(NOTIFY_GEN)/xdg-activation-v1-client-protocol.h \
		$(NOTIFY_GEN)/xdg-activation-v1-protocol.c \
		$(NOTIFY_GEN)/wlr-foreign-toplevel-management-unstable-v1-client-protocol.h \
		$(NOTIFY_GEN)/wlr-foreign-toplevel-management-unstable-v1-protocol.c
	$(CC) -std=gnu11 $(CPPFLAGS) $(CFLAGS) -Wall -Wextra -I$(NOTIFY_GEN) \
		-DLOCALEDIR='"$(DATADIR)/locale"' -DBWN_VERSION='"$(BWN_VERSION)"' \
		$$($(PKG_CONFIG) --cflags $(NOTIFY_LIBS)) -o $@ $(NOTIFY_SRC) \
		$(NOTIFY_GEN)/xdg-activation-v1-protocol.c \
		$(NOTIFY_GEN)/wlr-foreign-toplevel-management-unstable-v1-protocol.c \
		$(LDFLAGS) $$($(PKG_CONFIG) --libs $(NOTIFY_LIBS)) -lm

kwin-screenshot: $(KWIN_SS)

mic-tray: $(MIC_TRAY)

$(MIC_TRAY): $(MIC_TRAY).c
	$(CC) -std=gnu11 $(CPPFLAGS) $(CFLAGS) -Wall -Wextra -DLOCALEDIR='"$(DATADIR)/locale"' \
		$$($(PKG_CONFIG) --cflags $(MIC_TRAY_LIBS)) -o $@ $< \
		$(LDFLAGS) $$($(PKG_CONFIG) --libs $(MIC_TRAY_LIBS))

$(KWIN_SS): $(KWIN_SS).c
	$(CC) -std=gnu11 $(CPPFLAGS) $(CFLAGS) -Wall -Wextra \
		$$($(PKG_CONFIG) --cflags $(KWIN_SS_LIBS)) -o $@ $< \
		$(LDFLAGS) $$($(PKG_CONFIG) --libs $(KWIN_SS_LIBS))

$(X11_REPAINT): $(X11_REPAINT).c
	$(CC) -std=c11 -D_GNU_SOURCE $(CPPFLAGS) $(CFLAGS) -Wall -Wextra \
		$$($(PKG_CONFIG) --cflags $(X11_REPAINT_LIBS)) -o $@ $< \
		$(LDFLAGS) $$($(PKG_CONFIG) --libs $(X11_REPAINT_LIBS))

$(XKILL): $(XKILL).c
	$(CC) -std=c11 -D_GNU_SOURCE $(CPPFLAGS) $(CFLAGS) -Wall -Wextra \
		$$($(PKG_CONFIG) --cflags $(XKILL_LIBS)) -o $@ $< \
		$(LDFLAGS) $$($(PKG_CONFIG) --libs $(XKILL_LIBS))

$(LOCATE_POINTER): $(LOCATE_POINTER).c
	$(CC) -std=c11 -D_GNU_SOURCE $(CPPFLAGS) $(CFLAGS) -Wall -Wextra \
		$$($(PKG_CONFIG) --cflags $(LOCATE_POINTER_LIBS)) -o $@ $< \
		$(LDFLAGS) $$($(PKG_CONFIG) --libs $(LOCATE_POINTER_LIBS)) -lm

install-locate-pointer: $(LOCATE_POINTER) $(XKILL) $(X11_REPAINT)
	$(INSTALL_BIN) $(LOCATE_POINTER) $(DESTDIR)$(BINDIR)/big-wm-locate-pointer
	$(INSTALL_BIN) $(X11_REPAINT) $(DESTDIR)$(LIBDIR)/big-wm/big-wm-x11-repaint
	$(INSTALL_BIN) $(XKILL) $(DESTDIR)$(BINDIR)/big-wm-xkill
	$(INSTALL_DATA) data/icons/big-wm-skull/index.theme $(DESTDIR)$(DATADIR)/icons/big-wm-skull/index.theme
	$(INSTALL_DATA) data/icons/big-wm-skull/cursors/pirate $(DESTDIR)$(DATADIR)/icons/big-wm-skull/cursors/pirate
	$(INSTALL_DATA) session/locate-pointer/big-wm-locate-pointer.desktop \
		$(DESTDIR)$(SYSCONFDIR)/xdg/autostart/big-wm-locate-pointer.desktop
	$(INSTALL_DATA) session/locate-pointer/locate-pointer.conf $(DESTDIR)$(PKGDATADIR)/locate-pointer.conf

zoom: $(ZOOM_PLUGIN)

$(ZOOM_PLUGIN): session/zoom/big-wm-picom-zoom.c
	$(CC) -std=c11 -D_GNU_SOURCE $(CPPFLAGS) $(CFLAGS) -Wall -Wextra -fPIC -shared \
		$$($(PKG_CONFIG) --cflags $(ZOOM_LIBS)) -o $@ $< \
		$(LDFLAGS) $$($(PKG_CONFIG) --libs $(ZOOM_LIBS)) -lev -lm

install-zoom: $(ZOOM_PLUGIN)
	$(INSTALL) -Dm755 $(ZOOM_PLUGIN) $(DESTDIR)$(LIBDIR)/big-wm/big-wm-picom-zoom.so
	$(INSTALL_DATA) session/zoom/zoom.conf $(DESTDIR)$(PKGDATADIR)/zoom.conf

lockscreen: $(LOCKSCREEN) $(KEYBOARD_MODULE) $(IDLE)

define IDLE_PROTO_RULES
$(IDLE_GEN)/$(1)-client-protocol.h: $(IDLE_XML_$(1))
	$$(INSTALL) -d $$(IDLE_GEN)
	$$(WL_SCANNER) client-header $$< $$@

$(IDLE_GEN)/$(1)-protocol.c: $(IDLE_XML_$(1))
	$$(INSTALL) -d $$(IDLE_GEN)
	$$(WL_SCANNER) private-code $$< $$@
endef
$(foreach p,$(IDLE_PROTO),$(eval $(call IDLE_PROTO_RULES,$(p))))

$(IDLE): $(IDLE).c $(GAMEPAD_SRC) session/lockscreen/big-wm-gamepad.h $(IDLE_GEN_H) $(IDLE_GEN_C)
	$(CC) -std=gnu11 $(CPPFLAGS) $(CFLAGS) -Wall -Wextra -I$(IDLE_GEN) \
		$$($(PKG_CONFIG) --cflags $(IDLE_LIBS)) -o $@ $< $(GAMEPAD_SRC) $(IDLE_GEN_C) \
		$(LDFLAGS) $$($(PKG_CONFIG) --libs $(IDLE_LIBS)) -lm

$(KEYBOARD_MODULE): session/lockscreen/gtklock-keyboard.c $(OSK_SRC) $(OSK_HDR) $(GAMEPAD_OVL_SRC) $(GAMEPAD_OVL_HDR)
	$(CC) -std=gnu11 $(CPPFLAGS) $(CFLAGS) -Wall -Wextra -fPIC -shared -fvisibility=hidden \
		$$($(PKG_CONFIG) --cflags $(KEYBOARD_LIBS)) -o $@ $< $(OSK_SRC) $(GAMEPAD_OVL_SRC) \
		$(LDFLAGS) $$($(PKG_CONFIG) --libs $(KEYBOARD_LIBS)) -lm

$(LOCKSCREEN): $(LOCKSCREEN).c $(OSK_SRC) $(OSK_HDR)
	$(CC) -std=gnu11 $(CPPFLAGS) $(CFLAGS) -Wall -Wextra \
		$$($(PKG_CONFIG) --cflags $(LOCKSCREEN_LIBS)) -o $@ $< $(OSK_SRC) \
		$(LDFLAGS) $$($(PKG_CONFIG) --libs $(LOCKSCREEN_LIBS)) -lm

# O núcleo do teclado continua igual ao do big-keyboard? (sync.sh copia.)
bk-check:
	session/lockscreen/bk/sync.sh --check $(BIG_KEYBOARD)

install-lockscreen: $(LOCKSCREEN) $(KEYBOARD_MODULE) $(IDLE)
	$(INSTALL_BIN) $(LOCKSCREEN) $(DESTDIR)$(BINDIR)/big-wm-lockscreen
	$(INSTALL_BIN) $(IDLE) $(DESTDIR)$(BINDIR)/big-wm-idle
	$(INSTALL_DATA) session/idle/big-wm-idle.desktop $(DESTDIR)$(SYSCONFDIR)/xdg/autostart/big-wm-idle.desktop
	# A unidade que o systemd gera do autostart ("-" vira \x2d no nome).
	$(INSTALL_DATA) session/idle/big-wm-idle-restart.conf \
		"$(DESTDIR)$(LIBDIR)/systemd/user/app-big\x2dwm\x2didle@autostart.service.d/big-wm-restart.conf"
	$(INSTALL) -Dm755 $(KEYBOARD_MODULE) $(DESTDIR)$(LIBDIR)/gtklock/big-wm-keyboard.so
	$(INSTALL) -d $(DESTDIR)$(XSECURELOCK_DIR)
	# O xsecurelock só aceita módulos que sejam arquivos comuns (recusa
	# links simbólicos e cai no auth_x11): cópias, não links.
	$(INSTALL_BIN) $(LOCKSCREEN) $(DESTDIR)$(XSECURELOCK_DIR)/auth_big_wm
	$(INSTALL_BIN) $(LOCKSCREEN) $(DESTDIR)$(XSECURELOCK_DIR)/saver_big_wm

# --- Traduções ----------------------------------------------------------------

PO_LINGUAS   = $(shell sed -n '/^[a-z]/p' po/LINGUAS)
WELCOME_SRC  = welcome/big-wm-welcome $(wildcard welcome/bigwmwelcome/*.py)
# Saídas do "make pot" (os testes geram em outro lugar e comparam).
POT         ?= po/big-wm.pot
WELCOME_POT ?= welcome/po/big-wm-welcome.pot
XGETTEXT     = xgettext --from-code=UTF-8 --add-comments=TRANSLATORS \
	--msgid-bugs-address=https://github.com/big-windowmaker/big-wm/issues

# Uma chamada do xgettext por linguagem (os scripts não têm extensão): a
# linguagem de cada arquivo do POTFILES vem da extensão ou da primeira linha.
# Arquivo do POTFILES que não existe é erro (nada de POT incompleto calado).
pot:
	@set -e; py=; sh=; c=; \
	for f in $$(grep -v '^#' po/POTFILES); do \
		[ -f "$$f" ] || { echo "po/POTFILES: $$f não existe" >&2; exit 1; }; \
		case $$f in \
		*.c) c="$$c $$f" ;; \
		*) case $$(head -n1 "$$f") in *python*) py="$$py $$f" ;; *) sh="$$sh $$f" ;; esac ;; \
		esac; \
	done; \
	$(XGETTEXT) --package-name=big-wm -o $(POT) -L Python -k_ -kN_ -kngettext:1,2 -kpgettext:1c,2 $$py; \
	$(XGETTEXT) --package-name=big-wm -o $(POT) -j -L Shell -k_t -k_t_layout $$sh; \
	$(XGETTEXT) --package-name=big-wm -o $(POT) -j -L C -k_ -kN_ $$c
	@# O welcome guarda o POT sem posições (e o pt_BR.po sem quebra de linha).
	$(XGETTEXT) --package-name=big-wm-welcome --no-location -o $(WELCOME_POT) \
		-L Python -k_ -kN_ -kngettext:1,2 $(WELCOME_SRC)

update-po: pot
	for l in $(PO_LINGUAS); do \
		msgmerge --quiet --update --backup=none po/$$l.po po/big-wm.pot || exit 1; \
	done
	for po in welcome/po/*.po; do \
		msgmerge --quiet --update --backup=none --no-location --no-wrap "$$po" welcome/po/big-wm-welcome.pot || exit 1; \
	done

mo:
	for l in $(PO_LINGUAS); do \
		$(INSTALL) -d po/build/$$l/LC_MESSAGES; \
		msgfmt --check -o po/build/$$l/LC_MESSAGES/big-wm.mo po/$$l.po || exit 1; \
	done

install-welcome:
	$(INSTALL_BIN) welcome/big-wm-welcome $(DESTDIR)$(BINDIR)/big-wm-welcome
	for f in welcome/bigwmwelcome/*.py; do \
		$(INSTALL_DATA) "$$f" "$(DESTDIR)$(PKGDATADIR)/welcome/bigwmwelcome/$${f##*/}"; \
	done
	$(INSTALL_DATA) welcome/data/big-wm.svg $(DESTDIR)$(PKGDATADIR)/welcome/big-wm.svg
	$(INSTALL_DATA) welcome/data/org.bigwindowmaker.Welcome.desktop \
		$(DESTDIR)$(DATADIR)/applications/org.bigwindowmaker.Welcome.desktop
	$(INSTALL_DATA) welcome/data/big-wm-welcome-autostart.desktop \
		$(DESTDIR)$(SYSCONFDIR)/xdg/autostart/big-wm-welcome.desktop
	for po in welcome/po/*.po; do \
		l=$${po##*/}; l=$${l%.po}; \
		$(INSTALL) -d "$(DESTDIR)$(DATADIR)/locale/$$l/LC_MESSAGES"; \
		msgfmt -c -o "$(DESTDIR)$(DATADIR)/locale/$$l/LC_MESSAGES/big-wm-welcome.mo" "$$po" || exit 1; \
	done

install-session: $(MIC_TRAY)
	for f in $(SESSION_BIN); do $(INSTALL_BIN) session/bin/$$f $(DESTDIR)$(BINDIR)/$$f; done
	$(INSTALL_BIN) $(MIC_TRAY) $(DESTDIR)$(BINDIR)/big-wm-mic-tray
	# Traduções do domínio big-wm (ferramentas das duas sessões, do
	# big-wm-locate-pointer e do big-wm-lockscreen).
	for l in $(PO_LINGUAS); do \
		$(INSTALL) -d "$(DESTDIR)$(DATADIR)/locale/$$l/LC_MESSAGES"; \
		msgfmt --check -o "$(DESTDIR)$(DATADIR)/locale/$$l/LC_MESSAGES/big-wm.mo" po/$$l.po || exit 1; \
	done
	$(INSTALL_DATA) session/lib/big-wm-env.sh $(DESTDIR)$(LIBDIR)/big-wm/big-wm-env.sh
	$(INSTALL_DATA) session/lib/big-wm-keyboard.sh $(DESTDIR)$(LIBDIR)/big-wm/big-wm-keyboard.sh
	$(INSTALL_DATA) session/lib/big-wm-theme.sh $(DESTDIR)$(LIBDIR)/big-wm/big-wm-theme.sh
	$(INSTALL_DATA) session/lib/big-wm-plist $(DESTDIR)$(LIBDIR)/big-wm/big-wm-plist
	$(INSTALL_BIN) session/lib/big-wm-wmstyle $(DESTDIR)$(LIBDIR)/big-wm/big-wm-wmstyle
	$(INSTALL_BIN) session/lib/big-wm-autostart-condition $(DESTDIR)$(LIBDIR)/big-wm/big-wm-autostart-condition
	$(INSTALL_BIN) session/lib/big-wm-pamac-tray $(DESTDIR)$(LIBDIR)/big-wm/big-wm-pamac-tray
	$(INSTALL_BIN) session/lib/big-wm-dockapps-autolaunch $(DESTDIR)$(LIBDIR)/big-wm/big-wm-dockapps-autolaunch
	$(INSTALL_BIN) session/lib/big-wm-dock-audio $(DESTDIR)$(LIBDIR)/big-wm/big-wm-dock-audio
	$(INSTALL_BIN) session/lib/big-wm-dock-controller $(DESTDIR)$(LIBDIR)/big-wm/big-wm-dock-controller
	$(INSTALL_BIN) session/lib/big-wm-dock-clock $(DESTDIR)$(LIBDIR)/big-wm/big-wm-dock-clock
	$(INSTALL_BIN) session/lib/big-wm-dock-layout $(DESTDIR)$(LIBDIR)/big-wm/big-wm-dock-layout
	$(INSTALL_BIN) session/lib/big-wm-dock-commands $(DESTDIR)$(LIBDIR)/big-wm/big-wm-dock-commands
	$(INSTALL_BIN) session/lib/big-wm-clip-add $(DESTDIR)$(LIBDIR)/big-wm/big-wm-clip-add
	$(INSTALL_BIN) session/lib/big-wm-send-key $(DESTDIR)$(LIBDIR)/big-wm/big-wm-send-key
	# Aplicativos de terceiros que falhavam calados nas sessões (HPLIP sem
	# PyQt5, scrcpy sem aparelho, UxPlay sem Avahi/firewall): entradas de
	# menu próprias (OnlyShowIn=WindowMaker;wlmaker) que chamam os wrappers;
	# as do pacote ficam ocultas pelos menus das sessões. Ver
	# docs/aplicativos-hp-scrcpy-uxplay.md.
	# As janelas do Buscar aplicativos, da Área de transferência e da Tela de
	# bloqueio com o próprio ícone no Dock com Abas e nos appicons (NoDisplay:
	# fora dos menus).
	for f in Scrcpy AirPlay HPDeviceManager HPScan Launcher Clipboard LockSettings; do \
		$(INSTALL_DATA) data/applications/org.bigwindowmaker.$$f.desktop $(DESTDIR)$(DATADIR)/applications/org.bigwindowmaker.$$f.desktop; \
	done
	# Parte com root do Receptor AirPlay (pkexec, só quando o usuário pede) e
	# o perfil do ufw com as portas fixas do "uxplay -p".
	$(INSTALL_BIN) session/lib/big-wm-airplay-setup $(DESTDIR)$(LIBDIR)/big-wm/big-wm-airplay-setup
	$(INSTALL_DATA) data/ufw/big-wm-uxplay $(DESTDIR)$(SYSCONFDIR)/ufw/applications.d/big-wm-uxplay
	$(INSTALL_BIN) session/lib/big-wm-menu-migrate $(DESTDIR)$(LIBDIR)/big-wm/big-wm-menu-migrate
	# Intel Gen4 (GMA X3000/4500): driver intel com SNA no boot, antes da tela
	# de login (o modesetting com glamor trava a GPU e derruba o Xorg).
	$(INSTALL_BIN) session/lib/big-wm-intel-gen4 $(DESTDIR)$(LIBDIR)/big-wm/big-wm-intel-gen4
	$(INSTALL_DATA) session/systemd/big-wm-intel-gen4.service $(DESTDIR)$(LIBDIR)/systemd/system/big-wm-intel-gen4.service
	# Primeiro boot do sistema instalado: a remoção de pacotes vai até o fim.
	$(INSTALL_DATA) session/systemd/big-first-boot.conf \
		$(DESTDIR)$(LIBDIR)/systemd/system/big-first-boot.service.d/big-wm.conf
	# Tela de login de reserva: se o wdm ou o lightdm habilitado for
	# removido, o hook habilita outra instalada (wdm, lightdm...).
	$(INSTALL_BIN) data/libalpm/big-wm-display-manager $(DESTDIR)$(DATADIR)/libalpm/scripts/big-wm-display-manager
	$(INSTALL_DATA) data/libalpm/big-wm-display-manager.hook $(DESTDIR)$(DATADIR)/libalpm/hooks/big-wm-display-manager.hook
	# Tipos de arquivo e pedidos de senha traduzidos também para pt_BR, zh_CN,
	# sr...: o nome do idioma volta à forma que o GLib, o Qt e o polkit procuram.
	$(INSTALL_BIN) data/libalpm/big-wm-language-tags $(DESTDIR)$(DATADIR)/libalpm/scripts/big-wm-language-tags
	$(INSTALL_DATA) data/libalpm/big-wm-language-tags.hook $(DESTDIR)$(DATADIR)/libalpm/hooks/big-wm-language-tags.hook
	# Blender numa máquina com GPU AMD: avisa que o hip-runtime-amd (render na GPU)
	# pode ser instalado.
	$(INSTALL_BIN) data/libalpm/big-wm-blender-hip $(DESTDIR)$(DATADIR)/libalpm/scripts/big-wm-blender-hip
	$(INSTALL_DATA) data/libalpm/big-wm-blender-hip.hook $(DESTDIR)$(DATADIR)/libalpm/hooks/big-wm-blender-hip.hook
	# Drop-ins que cortam, só nas sessões Big WindowMaker, autostarts de outros
	# pacotes que lá não servem (ver big-wm-autostart-condition).
	for f in session/systemd/autostart-conditions/*.service; do \
		$(INSTALL_DATA) "$$f" "$(DESTDIR)$(LIBDIR)/systemd/user/$${f##*/}.d/big-wm.conf"; \
	done
	# Drop-ins de unidades de outros pacotes que mudam só o comportamento nas
	# sessões Big WindowMaker (o script chamado confere a sessão).
	for f in session/systemd/user-dropins/*.service; do \
		$(INSTALL_DATA) "$$f" "$(DESTDIR)$(LIBDIR)/systemd/user/$${f##*/}.d/big-wm.conf"; \
	done
	$(INSTALL_DATA) session/systemd/big-wm-session.target $(DESTDIR)$(LIBDIR)/systemd/user/big-wm-session.target
	for f in session/autostart/*.desktop; do $(INSTALL_DATA) $$f $(DESTDIR)$(SYSCONFDIR)/xdg/autostart/$${f##*/}; done
	# A unidade que o systemd gera do autostart do bloqueio ("-" vira \x2d).
	$(INSTALL_DATA) session/autostart/big-wm-locker-restart.conf \
		"$(DESTDIR)$(LIBDIR)/systemd/user/app-big\x2dwm\x2dlocker@autostart.service.d/big-wm.conf"
	# O picom da sessão X11 (big-wm-picom.desktop) com o big-wm-x11-repaint;
	# o picom.desktop do pacote picom só fica de fora nas sessões Big WindowMaker.
	$(INSTALL_BIN) session/zoom/big-wm-picom $(DESTDIR)$(LIBDIR)/big-wm/big-wm-picom
	$(INSTALL_DATA) session/autostart/big-wm-picom-repaint.conf \
		"$(DESTDIR)$(LIBDIR)/systemd/user/app-big\x2dwm\x2dpicom@autostart.service.d/big-wm.conf"
	$(INSTALL_DATA) session/autostart/app-picom-condition.conf \
		"$(DESTDIR)$(LIBDIR)/systemd/user/app-picom@autostart.service.d/big-wm.conf"
	$(INSTALL_DATA) session/xsessions/big-wm.desktop $(DESTDIR)$(DATADIR)/xsessions/big-wm.desktop
	for f in $(GNUSTEP_DEFAULTS); do $(INSTALL_DATA) data/GNUstep/Defaults/$$f $(DESTDIR)$(PKGDATADIR)/GNUstep/Defaults/$$f; done
	# Tema GTK de nome estável (GTK_THEME=BigWindowMaker, ver big-wm-theme.sh):
	# cada conta tem o link dela em ~/.local/share/themes, que segue o modo;
	# este, do sistema, é o claro, para quem não tem o link (root, instalador).
	$(INSTALL_DATA) data/themes/BigWindowMaker/index.theme $(DESTDIR)$(DATADIR)/themes/BigWindowMaker/index.theme
	for d in gtk-2.0 gtk-3.0 gtk-4.0 img; do ln -sfn ../OneStepBack/$$d $(DESTDIR)$(DATADIR)/themes/BigWindowMaker/$$d; done
	$(INSTALL_DATA) data/dunstrc $(DESTDIR)$(PKGDATADIR)/dunstrc
	# Modo escuro (big-wm-theme dark): o mesmo dunstrc com as cores trocadas.
	sed -f data/dunstrc-dark.sed data/dunstrc >$(DESTDIR)$(PKGDATADIR)/dunstrc-dark
	chmod 644 $(DESTDIR)$(PKGDATADIR)/dunstrc-dark
	$(INSTALL_DATA) data/picom.conf $(DESTDIR)$(PKGDATADIR)/picom.conf
	# Teclas especiais do Sun Type 6 USB e de outros teclados: o que cada uma
	# faz em cada aplicativo (as duas sessões). A lua que bloqueia em vez de
	# desligar (udev) e a tecla Compose só nele (Xorg) vêm no big-wm-sun-type6,
	# opcional: com o teclado conectado e sem o pacote, a sessão o sugere (no
	# login, o autostart; ao conectar, a regra do udev pede ao systemd --user o
	# big-wm-sun-type6-check.service).
	$(INSTALL_DATA) data/app-keys.conf $(DESTDIR)$(PKGDATADIR)/app-keys.conf
	$(INSTALL_DATA) data/inputrc $(DESTDIR)$(PKGDATADIR)/inputrc
	$(INSTALL_DATA) session/udev/70-big-wm-sun-type6-check.rules $(DESTDIR)$(LIBDIR)/udev/rules.d/70-big-wm-sun-type6-check.rules
	$(INSTALL_DATA) session/systemd/big-wm-sun-type6-check.service $(DESTDIR)$(LIBDIR)/systemd/user/big-wm-sun-type6-check.service
	$(INSTALL_DATA) data/fastfetch/ascii-art $(DESTDIR)$(PKGDATADIR)/fastfetch/ascii-art
	$(INSTALL_DATA) data/fastfetch/config.jsonc $(DESTDIR)$(PKGDATADIR)/fastfetch/config.jsonc
	$(INSTALL_DATA) data/identity/big-wm.conf $(DESTDIR)$(DATADIR)/desktop-identity/big-wm.conf
	$(INSTALL_DATA) data/rofi/big-wm.rasi $(DESTDIR)$(PKGDATADIR)/rofi/big-wm.rasi
	$(INSTALL_DATA) data/rofi/big-wm-dark.rasi $(DESTDIR)$(PKGDATADIR)/rofi/big-wm-dark.rasi
	$(INSTALL_DATA) data/xdg-desktop-portal/windowmaker-portals.conf $(DESTDIR)$(DATADIR)/xdg-desktop-portal/windowmaker-portals.conf
	# Estilo "kvantum" do Qt Quick Controls (QT_STYLE_OVERRIDE=kvantum da sessão)
	$(INSTALL_DATA) data/qt6-qml/kvantum/qmldir $(DESTDIR)$(LIBDIR)/qt6/qml/kvantum/qmldir
	# Aplicativos padrão só das sessões Big WindowMaker (pastas no Big WM FileViewer):
	# o XDG lê <sessão>-mimeapps.list antes do mimeapps.list do sistema.
	$(INSTALL_DATA) data/xdg/windowmaker-mimeapps.list $(DESTDIR)$(SYSCONFDIR)/xdg/windowmaker-mimeapps.list
	$(INSTALL_DATA) data/xdg/wlmaker-mimeapps.list $(DESTDIR)$(SYSCONFDIR)/xdg/wlmaker-mimeapps.list
	# Ajustes de .desktop de outros pacotes só no menu e no Buscar aplicativos
	# das sessões (big-wm-appmenu): fora do XDG_DATA_DIRS.
	for f in data/desktop-overrides/*.desktop; do \
		$(INSTALL_DATA) "$$f" "$(DESTDIR)$(PKGDATADIR)/desktop-overrides/$${f##*/}"; \
	done
	# Terminal padrão das sessões (AshyTerm) para o xdg-terminal-exec.
	$(INSTALL_DATA) data/xdg/windowmaker-xdg-terminals.list $(DESTDIR)$(SYSCONFDIR)/xdg/windowmaker-xdg-terminals.list
	$(INSTALL_DATA) data/xdg/wlmaker-xdg-terminals.list $(DESTDIR)$(SYSCONFDIR)/xdg/wlmaker-xdg-terminals.list
	# Aparência do xterm (reserva leve), carregada pelo startbigwm.
	$(INSTALL_DATA) data/xresources/XTerm $(DESTDIR)$(PKGDATADIR)/xresources/XTerm
	# Terminal preferido para o gerenciador de arquivos e o exo ("Abrir terminal aqui").
	$(INSTALL_DATA) data/xfce4-helpers/big-wm-terminal.desktop $(DESTDIR)$(DATADIR)/xfce4/helpers/big-wm-terminal.desktop

install-wayland: $(KWIN_SS)
	for f in $(WAYLAND_BIN); do $(INSTALL_BIN) session/bin/$$f $(DESTDIR)$(BINDIR)/$$f; done
	$(INSTALL_BIN) $(KWIN_SS) $(DESTDIR)$(BINDIR)/big-wm-kwin-screenshot
	for f in session/lib/wayland-bin/*; do $(INSTALL_BIN) $$f $(DESTDIR)$(LIBDIR)/big-wm/wayland-bin/$${f##*/}; done
	$(INSTALL_DATA) session/wayland-sessions/big-wm-wayland.desktop $(DESTDIR)$(DATADIR)/wayland-sessions/big-wm-wayland.desktop
	# Ícone do painel de informações (appicon do big-wm-about), fora do menu.
	$(INSTALL_DATA) data/applications/org.communitybig.BigWindowMaker.About.desktop $(DESTDIR)$(DATADIR)/applications/org.communitybig.BigWindowMaker.About.desktop
	for f in session/autostart-wayland/*.desktop; do $(INSTALL_DATA) $$f $(DESTDIR)$(SYSCONFDIR)/xdg/autostart/$${f##*/}; done
	# O Dock e os lançadores do Clip (wlmdock) voltam sozinhos se caírem.
	for f in session/systemd/wayland-dropins/*.service; do \
		$(INSTALL_DATA) "$$f" "$(DESTDIR)$(LIBDIR)/systemd/user/$${f##*/}.d/big-wm.conf"; \
	done
	# Vigia do WPrefs sem processo residente (big-wm-wprefs-sync --watch a liga).
	$(INSTALL_DATA) -t $(DESTDIR)$(LIBDIR)/systemd/user session/systemd/big-wm-wprefs-sync.path session/systemd/big-wm-wprefs-sync.service
	for f in $(WLMAKER_DATA); do $(INSTALL_DATA) data/wlmaker/$$f $(DESTDIR)$(PKGDATADIR)/wlmaker/$$f; done
	# Tela de bloqueio do Wayland (gtklock): layout e estilo OPENSTEP.
	$(INSTALL_DATA) -t $(DESTDIR)$(PKGDATADIR)/lock data/lock/gtklock-layout.ui.in data/lock/gtklock.css data/lock/gtklock-dark.css
	$(INSTALL_DATA) data/xdg-desktop-portal/wlmaker-portals.conf $(DESTDIR)$(DATADIR)/xdg-desktop-portal/wlmaker-portals.conf
	$(INSTALL) -d $(DESTDIR)$(DATADIR)/wlmaker/icons
	for i in $(ICONS); do \
		$(RSVG) -w 64 -h 64 --page-width=56 --page-height=56 --left=-4 --top=-4 \
			themes/icons/svg/$$i.svg -o $(DESTDIR)$(DATADIR)/wlmaker/icons/big-wm-$$i-56x56.png; \
	done

install-themes:
	cd themes/WindowMaker && find Themes Styles -type f -exec $(INSTALL) -Dm644 {} $(DESTDIR)$(DATADIR)/WindowMaker/{} \;
	# Tema de ícones BigWindowMaker: cada desenho uma vez em apps/big-wm-*,
	# os nomes padrão (themes/icons/nomes) como links para ele. Os PNG de
	# 64 px vão para os ícones do Window Maker (Clip, Dock, atributos).
	$(INSTALL_DATA) themes/icons/index.theme $(DESTDIR)$(ICON_THEME)/index.theme
	$(INSTALL) -d $(DESTDIR)$(DATADIR)/WindowMaker/Icons
	for i in $(ICONS); do \
		$(INSTALL_DATA) themes/icons/svg/$$i.svg $(DESTDIR)$(ICON_THEME)/scalable/apps/big-wm-$$i.svg; \
		$(RSVG) -w 64 -h 64 themes/icons/svg/$$i.svg -o $(DESTDIR)$(DATADIR)/WindowMaker/Icons/big-wm-$$i.png; \
	done
	grep -v -e '^#' -e '^$$' themes/icons/nomes | while read -r nome icone; do \
		[ -e themes/icons/svg/$$icone.svg ] || { echo "themes/icons/nomes: $$icone.svg não existe" >&2; exit 1; }; \
		$(INSTALL) -d $(DESTDIR)$(ICON_THEME)/scalable/$${nome%/*}; \
		ln -sfn ../apps/big-wm-$$icone.svg $(DESTDIR)$(ICON_THEME)/scalable/$$nome.svg; \
	done
	# Logo: ícone do Dock (56 px cabe no ladrilho de 64 px), tema hicolor e
	# emblema das sessões no slick-greeter (badges/<nome da sessão>.svg; o da
	# sessão Wayland leva um selo "W" para as duas não parecerem iguais).
	$(INSTALL) -d $(DESTDIR)$(DATADIR)/WindowMaker/Icons
	$(RSVG) -w 56 -h 56 $(LOGO) -o $(DESTDIR)$(DATADIR)/WindowMaker/Icons/big-wm-logo.png
	$(INSTALL_DATA) $(LOGO) $(DESTDIR)$(DATADIR)/icons/hicolor/scalable/apps/big-wm.svg
	for s in $(ICON_SIZES); do \
		$(INSTALL) -d $(DESTDIR)$(DATADIR)/icons/hicolor/$${s}x$${s}/apps; \
		$(RSVG) -w $$s -h $$s $(LOGO) -o $(DESTDIR)$(DATADIR)/icons/hicolor/$${s}x$${s}/apps/big-wm.png; \
	done
	$(INSTALL_DATA) $(LOGO) $(DESTDIR)$(DATADIR)/slick-greeter/badges/big-wm.svg
	$(INSTALL_DATA) themes/logo/big-wm-wayland.svg $(DESTDIR)$(DATADIR)/slick-greeter/badges/big-wm-wayland.svg
	for f in themes/backgrounds/*.jpg; do \
		if [ -L $$f ]; then \
			$(INSTALL) -d $(DESTDIR)$(DATADIR)/backgrounds/big-wm; \
			cp -P $$f $(DESTDIR)$(DATADIR)/backgrounds/big-wm/; \
		else \
			$(INSTALL_DATA) $$f $(DESTDIR)$(DATADIR)/backgrounds/big-wm/$${f##*/}; \
		fi; \
	done

# Tema do GRUB no estilo da tela "Window Maker Live". O pacote não o ativa:
# quem escolhe é a edição (/etc/default/grub.d no iso-profiles) ou o usuário
# (ver themes/boot/README.md).
install-grub-theme:
	themes/boot/grub/gerar.sh $(DESTDIR)$(GRUB_THEME_DIR) instalado
	$(INSTALL_BIN) themes/boot/grub/grub-resolucao $(DESTDIR)$(BINDIR)/grub-resolucao
	$(INSTALL_DATA) themes/boot/grub/big-wm-grub-resolucao.service \
		$(DESTDIR)$(LIBDIR)/systemd/system/big-wm-grub-resolucao.service

# Tema do Plymouth e os hooks do pacman que o mantêm quando outro pacote de
# tema tenta trocá-lo (só se o big-wm já era o tema ativo).
install-plymouth-theme:
	themes/boot/plymouth/gerar.sh $(DESTDIR)$(PLYMOUTH_THEME_DIR)
	$(INSTALL_BIN) themes/boot/plymouth/libalpm/plymouth-theme-big-wm \
		$(DESTDIR)$(DATADIR)/libalpm/scripts/plymouth-theme-big-wm
	for h in themes/boot/plymouth/libalpm/*.hook; do \
		$(INSTALL_DATA) $$h $(DESTDIR)$(DATADIR)/libalpm/hooks/$${h##*/}; \
	done

# Nome do sistema (big-wm-name): os-release, lsb-release e /etc/issue com
# "Big WindowMaker", reaplicado pelo hook quando a base os traz de volta.
install-name:
	$(INSTALL_BIN) data/libalpm/big-wm-name $(DESTDIR)$(DATADIR)/libalpm/scripts/big-wm-name
	$(INSTALL_DATA) data/libalpm/big-wm-name.hook $(DESTDIR)$(DATADIR)/libalpm/hooks/big-wm-name.hook

# A ISO live só copia o diretório themes/bigcommunity-live do GRUB: o tema da
# live (título "Big WindowMaker Live", textos traduzidos pelo GRUB) é gerado
# aqui e copiado para bigcommunity/wmaker/live-overlay no iso-profiles.
grub-theme-live:
	@test -n "$(DIR)" || { echo "uso: make grub-theme-live DIR=..." >&2; exit 1; }
	themes/boot/grub/gerar.sh $(DIR) live

check:
	tests/run.sh
