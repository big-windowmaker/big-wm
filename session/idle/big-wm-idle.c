// SPDX-License-Identifier: GPL-2.0-or-later
//
// big-wm-idle: a tela não apaga nem bloqueia enquanto o usuário assiste a um
// vídeo ou joga com um controle, nas duas sessões do Big WindowMaker.
//
// O bloqueio por inatividade conta só o teclado e o mouse: o xss-lock (X11)
// segue o protetor de tela do servidor X e o wlmaker (Wayland), a entrada
// dele. Um controle (joystick) não passa por nenhum dos dois, e o pedido dos
// programas para manter a tela ligada (org.freedesktop.ScreenSaver.Inhibit:
// Steam, jogos SDL, Firefox, Chromium, VLC, mpv...) não tinha quem atendesse.
// Este serviço:
//
//   - atende o org.freedesktop.ScreenSaver no barramento da sessão (só se
//     ninguém mais o tiver): enquanto um programa segura um pedido, a tela
//     não apaga nem bloqueia; o pedido acaba com UnInhibit ou quando o
//     programa sai do barramento;
//   - lê os controles (os mesmos do teclado na tela de bloqueio,
//     big-wm-gamepad.c: só joysticks, nunca um teclado, sem gravar nada):
//     um botão, o direcional, um analógico ou um gatilho conta como
//     atividade por HOLD_SECONDS;
//   - X11: aplica o tempo do bloqueio (protetor de tela e DPMS do servidor X,
//     que disparam o xss-lock) e, enquanto há atividade ou pedido, suspende
//     o protetor (XScreenSaverSuspend);
//   - Wayland: segura um inibidor do idle-inhibit-unstable-v1 no wlmaker
//     (que lê o tempo sozinho, do mesmo arquivo: ScreenLock.SettingsFile).
//
// Ao fim da atividade ou do último pedido, a contagem recomeça do zero (a
// tela não bloqueia logo que o vídeo para).
//
// Preferências: ~/.config/big-wm/idle.conf (Configurações > Monitores, aba
// Inatividade), relidas quando mudam:
//   LockAfter=600   segundos sem atividade até bloquear (0: nunca)
//   Gamepad=true    o controle conta como atividade
//   Inhibit=true    atende os pedidos dos programas (vídeos, jogos)
//
// Sem polling: o laço do GLib espera o barramento, o udev, os controles, a
// conexão com o X ou o compositor, o arquivo e um prazo.
//
//   big-wm-idle            serviço (autostart das duas sessões)
//   big-wm-idle --status   mostra os pedidos ativos de quem roda (D-Bus)

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <gio/gio.h>
#include <glib-unix.h>
#include <locale.h>
#include <math.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <X11/Xlib.h>
#include <X11/extensions/dpms.h>
#include <X11/extensions/scrnsaver.h>
#include <wayland-client.h>

#include "../lockscreen/big-wm-gamepad.h"
#include "idle-inhibit-unstable-v1-client-protocol.h"

// Atividade do controle vale por este tempo; o bloqueio conta a partir do
// fim dele.
#define HOLD_SECONDS 30
#define DEFAULT_LOCK_AFTER 600

static const char introspection_xml[] =
    "<node>"
    " <interface name='org.freedesktop.ScreenSaver'>"
    "  <method name='Inhibit'>"
    "   <arg name='application_name' type='s' direction='in'/>"
    "   <arg name='reason_for_inhibit' type='s' direction='in'/>"
    "   <arg name='cookie' type='u' direction='out'/>"
    "  </method>"
    "  <method name='UnInhibit'>"
    "   <arg name='cookie' type='u' direction='in'/>"
    "  </method>"
    "  <method name='SimulateUserActivity'/>"
    "  <method name='GetActive'>"
    "   <arg type='b' direction='out'/>"
    "  </method>"
    "  <method name='GetActiveTime'>"
    "   <arg name='seconds' type='u' direction='out'/>"
    "  </method>"
    "  <method name='GetSessionIdleTime'>"
    "   <arg name='seconds' type='u' direction='out'/>"
    "  </method>"
    "  <method name='SetActive'>"
    "   <arg type='b' direction='in'/>"
    "   <arg type='b' direction='out'/>"
    "  </method>"
    "  <method name='Lock'/>"
    "  <method name='GetInhibitors'>"
    "   <arg type='a(sss)' direction='out'/>"
    "  </method>"
    "  <signal name='ActiveChanged'>"
    "   <arg type='b'/>"
    "  </signal>"
    " </interface>"
    "</node>";

typedef struct {
    guint cookie;
    char *sender;
    char *app;
    char *reason;
    guint watch_id;
} inhibitor;

static struct {
    // Preferências
    char *conf_path;
    int lock_after;        // -1: o arquivo não diz (X11: nada é mudado)
    bool gamepad;
    bool inhibit;
    GFileMonitor *conf_monitor;

    // Pedidos (org.freedesktop.ScreenSaver)
    GHashTable *inhibitors; // cookie -> inhibitor
    guint next_cookie;
    GDBusNodeInfo *node;
    GDBusConnection *bus;

    // Controles
    bwg pads;
    unsigned pads_generation;
    GArray *pad_sources;   // guint
    long long last_activity_ms; // 0: nenhuma
    guint hold_source;

    // Estado aplicado
    bool held;

    // X11
    Display *dpy;
    bool has_xss, has_dpms;
    guint x_source;

    // Wayland
    struct wl_display *wl;
    struct wl_compositor *compositor;
    struct zwp_idle_inhibit_manager_v1 *inhibit_manager;
    struct wl_surface *surface;
    struct zwp_idle_inhibitor_v1 *wl_inhibitor;
    guint wl_source;

    GMainLoop *loop;
    bool verbose;
} S = {.lock_after = -1, .gamepad = true, .inhibit = true};

#define LOG(...)                                                                                                       \
    do {                                                                                                               \
        if (S.verbose)                                                                                                 \
            g_printerr("big-wm-idle: " __VA_ARGS__);                                                                   \
    } while (0)

static void update(void);

// == Preferências ===========================================================

static bool
parse_bool(const char *v, bool def)
{
    if (!g_ascii_strcasecmp(v, "true") || !strcmp(v, "1"))
        return true;
    if (!g_ascii_strcasecmp(v, "false") || !strcmp(v, "0"))
        return false;
    return def;
}

static void
load_conf(void)
{
    int lock_after = -1;
    bool gamepad = true, inhibit = true;
    char *text = NULL;
    if (g_file_get_contents(S.conf_path, &text, NULL, NULL)) {
        char **lines = g_strsplit(text, "\n", -1);
        for (char **l = lines; *l; l++) {
            char *line = g_strstrip(*l);
            char *eq = strchr(line, '=');
            if (!eq || line[0] == '#' || line[0] == '[')
                continue;
            *eq = '\0';
            const char *k = line, *v = eq + 1;
            if (!strcmp(k, "LockAfter")) {
                char *end;
                errno = 0;
                long n = strtol(v, &end, 10);
                if (!errno && end != v && !*end && n >= 0 && n < 2000000)
                    lock_after = (int)n;
            } else if (!strcmp(k, "Gamepad")) {
                gamepad = parse_bool(v, true);
            } else if (!strcmp(k, "Inhibit")) {
                inhibit = parse_bool(v, true);
            }
        }
        g_strfreev(lines);
        g_free(text);
    }
    S.lock_after = lock_after;
    S.gamepad = gamepad;
    S.inhibit = inhibit;
    LOG("preferências: LockAfter=%d Gamepad=%d Inhibit=%d\n", lock_after, gamepad, inhibit);
}

// == X11 ====================================================================

static int
x_io_error(Display *d)
{
    (void)d;
    // A sessão X terminou: sem nada a fazer.
    exit(0);
}

static void
x_apply_timeouts(void)
{
    if (!S.dpy || S.lock_after < 0)
        return;
    int timeout, interval, blanking, exposures;
    XGetScreenSaver(S.dpy, &timeout, &interval, &blanking, &exposures);
    XSetScreenSaver(S.dpy, S.lock_after, interval, blanking, exposures);
    if (S.has_dpms) {
        // O monitor desliga junto com o bloqueio (o padrão do Xorg: os dois
        // aos 10 minutos); nunca bloquear também deixa o monitor ligado.
        CARD16 t = (CARD16)MIN(S.lock_after, 65535);
        DPMSSetTimeouts(S.dpy, t, t, t);
    }
    XFlush(S.dpy);
    LOG("X11: protetor de tela e DPMS em %d s\n", S.lock_after);
}

static void
x_set_held(bool held)
{
    // Ao soltar, a contagem recomeça do zero antes de o protetor voltar a
    // contar (o xss-lock recebe só um OFF; o ON, que bloqueia, vem depois
    // do prazo inteiro).
    if (!held)
        XResetScreenSaver(S.dpy);
    if (S.has_xss)
        XScreenSaverSuspend(S.dpy, held ? True : False);
    XFlush(S.dpy);
}

static gboolean
on_x_readable(gint fd, GIOCondition cond, gpointer data)
{
    (void)fd;
    (void)data;
    if (cond & (G_IO_HUP | G_IO_ERR))
        x_io_error(S.dpy);
    while (XPending(S.dpy)) {
        XEvent ev;
        XNextEvent(S.dpy, &ev);
    }
    return G_SOURCE_CONTINUE;
}

static bool
x_open(void)
{
    S.dpy = XOpenDisplay(NULL);
    if (!S.dpy)
        return false;
    XSetIOErrorHandler(x_io_error);
    int ev, err, major, minor;
    S.has_xss = XScreenSaverQueryExtension(S.dpy, &ev, &err) && XScreenSaverQueryVersion(S.dpy, &major, &minor) &&
                (major > 1 || (major == 1 && minor >= 1));
    S.has_dpms = DPMSQueryExtension(S.dpy, &ev, &err) && DPMSCapable(S.dpy);
    S.x_source = g_unix_fd_add(ConnectionNumber(S.dpy), G_IO_IN | G_IO_HUP | G_IO_ERR, on_x_readable, NULL);
    LOG("X11: MIT-SCREEN-SAVER %s, DPMS %s\n", S.has_xss ? "sim" : "não", S.has_dpms ? "sim" : "não");
    return true;
}

// == Wayland ================================================================

static void
registry_global(void *data, struct wl_registry *reg, uint32_t name, const char *iface, uint32_t version)
{
    (void)data;
    (void)version;
    if (!strcmp(iface, wl_compositor_interface.name))
        S.compositor = wl_registry_bind(reg, name, &wl_compositor_interface, 1);
    else if (!strcmp(iface, zwp_idle_inhibit_manager_v1_interface.name))
        S.inhibit_manager = wl_registry_bind(reg, name, &zwp_idle_inhibit_manager_v1_interface, 1);
}

static void
registry_remove(void *data, struct wl_registry *reg, uint32_t name)
{
    (void)data;
    (void)reg;
    (void)name;
}

static const struct wl_registry_listener registry_listener = {registry_global, registry_remove};

static void
wl_set_held(bool held)
{
    if (!S.inhibit_manager || !S.surface)
        return;
    if (held && !S.wl_inhibitor) {
        // O wlmaker conta o inibidor de qualquer superfície (não olha se
        // ela aparece): a superfície fica sem papel e sem conteúdo.
        S.wl_inhibitor = zwp_idle_inhibit_manager_v1_create_inhibitor(S.inhibit_manager, S.surface);
    } else if (!held && S.wl_inhibitor) {
        zwp_idle_inhibitor_v1_destroy(S.wl_inhibitor);
        S.wl_inhibitor = NULL;
    }
    wl_display_flush(S.wl);
}

static gboolean
on_wl_readable(gint fd, GIOCondition cond, gpointer data)
{
    (void)fd;
    (void)data;
    if ((cond & (G_IO_HUP | G_IO_ERR)) || wl_display_dispatch(S.wl) < 0) {
        // O compositor terminou: a sessão acabou.
        g_main_loop_quit(S.loop);
        return G_SOURCE_REMOVE;
    }
    wl_display_flush(S.wl);
    return G_SOURCE_CONTINUE;
}

static bool
wl_open(void)
{
    S.wl = wl_display_connect(NULL);
    if (!S.wl)
        return false;
    struct wl_registry *reg = wl_display_get_registry(S.wl);
    wl_registry_add_listener(reg, &registry_listener, NULL);
    wl_display_roundtrip(S.wl);
    if (!S.compositor || !S.inhibit_manager) {
        g_printerr("big-wm-idle: o compositor não tem o idle-inhibit-unstable-v1\n");
    } else {
        S.surface = wl_compositor_create_surface(S.compositor);
    }
    wl_display_flush(S.wl);
    S.wl_source = g_unix_fd_add(wl_display_get_fd(S.wl), G_IO_IN | G_IO_HUP | G_IO_ERR, on_wl_readable, NULL);
    return true;
}

// == Estado =================================================================

static bool
activity_recent(long long now)
{
    return S.last_activity_ms && now - S.last_activity_ms < HOLD_SECONDS * 1000LL;
}

static gboolean
on_hold_timeout(gpointer data)
{
    (void)data;
    S.hold_source = 0;
    update();
    return G_SOURCE_REMOVE;
}

static void
update(void)
{
    long long now = bwg_now_ms();
    bool pad = S.gamepad && activity_recent(now);
    bool req = S.inhibit && g_hash_table_size(S.inhibitors) > 0;
    bool held = pad || req;
    if (pad && !S.hold_source) {
        long long left = S.last_activity_ms + HOLD_SECONDS * 1000LL - now;
        S.hold_source = g_timeout_add((guint)MAX(left, 1) + 50, on_hold_timeout, NULL);
    }
    if (held == S.held)
        return;
    S.held = held;
    LOG("%s (controle: %d, pedidos: %u)\n", held ? "segurando a tela" : "soltando a tela", pad,
        g_hash_table_size(S.inhibitors));
    if (S.dpy)
        x_set_held(held);
    if (S.wl)
        wl_set_held(held);
}

static void
activity(void)
{
    S.last_activity_ms = bwg_now_ms();
    if (!S.held || !S.hold_source)
        update();
}

// == Controles ==============================================================

static void pads_rewatch(void);

static gboolean
on_pad_readable(gint fd, GIOCondition cond, gpointer data)
{
    (void)cond;
    (void)data;
    // O monitor do udev vem primeiro em bwg_fds (antes de bwg_handle, que
    // pode tirar um controle desligado da lista).
    int fds[BWG_MAX_PADS + 1];
    int nf = bwg_fds(&S.pads, fds, BWG_MAX_PADS + 1);
    bool from_pad = false;
    for (int i = 0; i < nf; i++)
        if (fds[i] == fd)
            from_pad = !(i == 0 && S.pads.monitor);
    enum bwg_action acts[BWG_MAX_ACTIONS];
    int n = bwg_handle(&S.pads, fd, bwg_now_ms(), acts, BWG_MAX_ACTIONS);
    // Um botão, o direcional, o analógico esquerdo ou um gatilho geram uma
    // ação (ou ficam segurados); o analógico direito (a câmera nos jogos)
    // conta quando passa da metade. Um analógico parado perto do centro
    // (ruído) não conta.
    const bwg_pad *p = bwg_active(&S.pads);
    bool moved = n > 0 || S.pads.held || (p && (fabs(p->rx) > 0.5 || fabs(p->ry) > 0.5 || p->trig || p->stick));
    if (from_pad && moved && S.gamepad)
        activity();
    if (S.pads.generation != S.pads_generation) {
        pads_rewatch();
        return G_SOURCE_REMOVE;
    }
    return G_SOURCE_CONTINUE;
}

static void
pads_rewatch(void)
{
    for (guint i = 0; i < S.pad_sources->len; i++) {
        guint id = g_array_index(S.pad_sources, guint, i);
        GSource *src = g_main_context_find_source_by_id(NULL, id);
        if (src && !g_source_is_destroyed(src))
            g_source_remove(id);
    }
    g_array_set_size(S.pad_sources, 0);
    S.pads_generation = S.pads.generation;
    int fds[BWG_MAX_PADS + 1];
    int n = bwg_fds(&S.pads, fds, BWG_MAX_PADS + 1);
    for (int i = 0; i < n; i++) {
        guint id = g_unix_fd_add(fds[i], G_IO_IN | G_IO_HUP | G_IO_ERR, on_pad_readable, NULL);
        g_array_append_val(S.pad_sources, id);
    }
    LOG("%d controle(s)\n", S.pads.npads);
}

static void
pads_open(void)
{
    bwg_open(&S.pads);
    // Testes: um descritor com eventos evdev no lugar dos controles.
    const char *test_fd = getenv("BIG_WM_IDLE_TEST_PAD_FD");
    if (test_fd && *test_fd) {
        int fd = atoi(test_fd);
        fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK);
        bwg_add_fd(&S.pads, fd, -32768, 32767);
    }
    pads_rewatch();
}

// == org.freedesktop.ScreenSaver ============================================

static void
inhibitor_free(gpointer p)
{
    inhibitor *in = p;
    if (in->watch_id)
        g_bus_unwatch_name(in->watch_id);
    g_free(in->sender);
    g_free(in->app);
    g_free(in->reason);
    g_free(in);
}

static void
on_sender_vanished(GDBusConnection *c, const char *name, gpointer data)
{
    (void)c;
    // Um programa que saiu (ou travou) sem UnInhibit: os pedidos dele acabam.
    GHashTableIter it;
    gpointer k, v;
    bool changed = false;
    g_hash_table_iter_init(&it, S.inhibitors);
    while (g_hash_table_iter_next(&it, &k, &v)) {
        inhibitor *in = v;
        if (!strcmp(in->sender, name)) {
            LOG("%s (%s) saiu: pedido %u acabou\n", in->app, name, in->cookie);
            g_hash_table_iter_remove(&it);
            changed = true;
        }
    }
    (void)data;
    if (changed)
        update();
}

static void
start_lock(void)
{
    GError *err = NULL;
    char *argv[] = {"big-wm-lock", NULL};
    if (!g_spawn_async(NULL, argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, &err)) {
        g_printerr("big-wm-idle: big-wm-lock: %s\n", err->message);
        g_error_free(err);
    }
}

static void
on_method(GDBusConnection *c, const char *sender, const char *path, const char *iface, const char *method,
          GVariant *params, GDBusMethodInvocation *inv, gpointer data)
{
    (void)path;
    (void)iface;
    (void)data;
    if (!strcmp(method, "Inhibit")) {
        const char *app, *reason;
        g_variant_get(params, "(&s&s)", &app, &reason);
        inhibitor *in = g_new0(inhibitor, 1);
        do {
            in->cookie = ++S.next_cookie;
        } while (!in->cookie || g_hash_table_contains(S.inhibitors, GUINT_TO_POINTER(in->cookie)));
        in->sender = g_strdup(sender);
        in->app = g_strndup(app, 256);
        in->reason = g_strndup(reason, 256);
        g_hash_table_insert(S.inhibitors, GUINT_TO_POINTER(in->cookie), in);
        // O vigia avisa também se o programa já saiu antes disto.
        in->watch_id = g_bus_watch_name_on_connection(c, sender, G_BUS_NAME_WATCHER_FLAGS_NONE, NULL,
                                                      on_sender_vanished, NULL, NULL);
        LOG("pedido %u de %s (%s): %s\n", in->cookie, in->app, sender, in->reason);
        g_dbus_method_invocation_return_value(inv, g_variant_new("(u)", in->cookie));
        update();
    } else if (!strcmp(method, "UnInhibit")) {
        guint cookie;
        g_variant_get(params, "(u)", &cookie);
        inhibitor *in = g_hash_table_lookup(S.inhibitors, GUINT_TO_POINTER(cookie));
        // Só quem fez o pedido o termina.
        if (in && !strcmp(in->sender, sender)) {
            LOG("pedido %u de %s acabou\n", cookie, in->app);
            g_hash_table_remove(S.inhibitors, GUINT_TO_POINTER(cookie));
            update();
        }
        g_dbus_method_invocation_return_value(inv, NULL);
    } else if (!strcmp(method, "SimulateUserActivity")) {
        activity();
        g_dbus_method_invocation_return_value(inv, NULL);
    } else if (!strcmp(method, "GetActive")) {
        g_dbus_method_invocation_return_value(inv, g_variant_new("(b)", FALSE));
    } else if (!strcmp(method, "GetActiveTime") || !strcmp(method, "GetSessionIdleTime")) {
        g_dbus_method_invocation_return_value(inv, g_variant_new("(u)", 0));
    } else if (!strcmp(method, "SetActive")) {
        gboolean on;
        g_variant_get(params, "(b)", &on);
        if (on)
            start_lock();
        g_dbus_method_invocation_return_value(inv, g_variant_new("(b)", on));
    } else if (!strcmp(method, "Lock")) {
        start_lock();
        g_dbus_method_invocation_return_value(inv, NULL);
    } else if (!strcmp(method, "GetInhibitors")) {
        GVariantBuilder b;
        g_variant_builder_init(&b, G_VARIANT_TYPE("a(sss)"));
        GHashTableIter it;
        gpointer k, v;
        g_hash_table_iter_init(&it, S.inhibitors);
        while (g_hash_table_iter_next(&it, &k, &v)) {
            inhibitor *in = v;
            g_variant_builder_add(&b, "(sss)", in->app, in->reason, in->sender);
        }
        g_dbus_method_invocation_return_value(inv, g_variant_new("(a(sss))", &b));
    } else {
        g_dbus_method_invocation_return_error(inv, G_DBUS_ERROR, G_DBUS_ERROR_UNKNOWN_METHOD, "%s", method);
    }
}

static const GDBusInterfaceVTable vtable = {on_method, NULL, NULL, {0}};

static void
on_bus_acquired(GDBusConnection *c, const char *name, gpointer data)
{
    (void)name;
    (void)data;
    S.bus = c;
    // Os dois caminhos usados pelos programas (o do KDE e o do freedesktop).
    const char *paths[] = {"/org/freedesktop/ScreenSaver", "/ScreenSaver"};
    for (size_t i = 0; i < G_N_ELEMENTS(paths); i++) {
        GError *err = NULL;
        if (!g_dbus_connection_register_object(c, paths[i], S.node->interfaces[0], &vtable, NULL, NULL, &err)) {
            g_printerr("big-wm-idle: %s: %s\n", paths[i], err->message);
            g_error_free(err);
        }
    }
}

static void
on_name_lost(GDBusConnection *c, const char *name, gpointer data)
{
    (void)data;
    if (!c)
        g_printerr("big-wm-idle: sem o barramento da sessão\n");
    else
        g_printerr("big-wm-idle: %s já tem dono: só o controle conta\n", name);
}

static void
on_conf_changed(GFileMonitor *m, GFile *f, GFile *other, GFileMonitorEvent ev, gpointer data)
{
    (void)m;
    (void)f;
    (void)other;
    (void)data;
    if (ev != G_FILE_MONITOR_EVENT_CHANGES_DONE_HINT && ev != G_FILE_MONITOR_EVENT_CREATED &&
        ev != G_FILE_MONITOR_EVENT_DELETED && ev != G_FILE_MONITOR_EVENT_MOVED_IN &&
        ev != G_FILE_MONITOR_EVENT_RENAMED)
        return;
    int old = S.lock_after;
    load_conf();
    if (S.lock_after != old)
        x_apply_timeouts();
    update();
}

static gboolean
on_signal_quit(gpointer data)
{
    (void)data;
    g_main_loop_quit(S.loop);
    return G_SOURCE_REMOVE;
}

static int
status(void)
{
    GError *err = NULL;
    GDBusConnection *c = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, &err);
    GVariant *r = c ? g_dbus_connection_call_sync(c, "org.freedesktop.ScreenSaver", "/org/freedesktop/ScreenSaver",
                                                  "org.freedesktop.ScreenSaver", "GetInhibitors", NULL,
                                                  G_VARIANT_TYPE("(a(sss))"), G_DBUS_CALL_FLAGS_NONE, 2000, NULL, &err)
                    : NULL;
    if (!r) {
        g_printerr("big-wm-idle: %s\n", err ? err->message : "?");
        g_clear_error(&err);
        return 1;
    }
    GVariantIter *it;
    const char *app, *reason, *sender;
    g_variant_get(r, "(a(sss))", &it);
    while (g_variant_iter_next(it, "(&s&s&s)", &app, &reason, &sender))
        printf("%s\t%s\t%s\n", app, reason, sender);
    g_variant_iter_free(it);
    g_variant_unref(r);
    return 0;
}

int
main(int argc, char **argv)
{
    setlocale(LC_ALL, "");
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--status"))
            return status();
        if (!strcmp(argv[i], "--verbose") || !strcmp(argv[i], "-v")) {
            S.verbose = true;
        } else {
            g_printerr("uso: big-wm-idle [--verbose] | --status\n");
            return !strcmp(argv[i], "--help") ? 0 : 2;
        }
    }

    S.conf_path = g_build_filename(g_get_user_config_dir(), "big-wm", "idle.conf", NULL);
    S.inhibitors = g_hash_table_new_full(g_direct_hash, g_direct_equal, NULL, inhibitor_free);
    S.pad_sources = g_array_new(FALSE, FALSE, sizeof(guint));
    S.loop = g_main_loop_new(NULL, FALSE);
    load_conf();

    // A sessão: Wayland (o XWayland também deixa um DISPLAY) ou X11.
    const char *type = g_getenv("XDG_SESSION_TYPE");
    bool wayland = g_getenv("WAYLAND_DISPLAY") && (!type || !strcmp(type, "wayland"));
    if (wayland ? !wl_open() : !x_open()) {
        g_printerr("big-wm-idle: sem a sessão gráfica (%s)\n", wayland ? "Wayland" : "X11");
        return 1;
    }
    x_apply_timeouts();

    GFile *f = g_file_new_for_path(S.conf_path);
    S.conf_monitor = g_file_monitor_file(f, G_FILE_MONITOR_WATCH_MOVES, NULL, NULL);
    if (S.conf_monitor)
        g_signal_connect(S.conf_monitor, "changed", G_CALLBACK(on_conf_changed), NULL);
    g_object_unref(f);

    S.node = g_dbus_node_info_new_for_xml(introspection_xml, NULL);
    guint owner = g_bus_own_name(G_BUS_TYPE_SESSION, "org.freedesktop.ScreenSaver", G_BUS_NAME_OWNER_FLAGS_DO_NOT_QUEUE,
                                 on_bus_acquired, NULL, on_name_lost, NULL, NULL);
    pads_open();

    g_unix_signal_add(SIGTERM, on_signal_quit, NULL);
    g_unix_signal_add(SIGINT, on_signal_quit, NULL);
    g_main_loop_run(S.loop);

    // Ao sair, a tela volta ao normal.
    if (S.held) {
        S.held = false;
        if (S.dpy)
            x_set_held(false);
        if (S.wl)
            wl_set_held(false);
    }
    g_bus_unown_name(owner);
    bwg_close(&S.pads);
    if (S.dpy)
        XCloseDisplay(S.dpy);
    if (S.wl)
        wl_display_disconnect(S.wl);
    return 0;
}
