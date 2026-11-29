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
// Escurecimento: nos FADE_SECONDS antes do bloqueio a tela escurece aos
// poucos (gama dos monitores); o teclado, o mouse, o controle ou um pedido
// devolvem o brilho na hora. Quem marca o início é quem conta a inatividade:
//   - X11: o protetor de tela do X ativa FADE_SECONDS antes e o xss-lock
//     (com -n, aviso) bloqueia no ciclo seguinte, FADE_SECONDS depois. O
//     protetor "externo" que o próprio xss-lock registra impede que o X
//     apague a tela no início (só um programa pode registrá-lo: este não o
//     faz). Quem suspende o protetor (XScreenSaverSuspend: jogos SDL)
//     suspende também o escurecimento;
//   - Wayland: o aviso do ext-idle-notify-v1 do wlmaker, que respeita os
//     inibidores. A gama vem do wlr-gamma-control; o monitor que a recusa
//     (máquina virtual, luz noturna) recebe uma camada preta translúcida
//     (wlr-layer-shell, sem área de entrada). Se este serviço cair, o
//     compositor devolve a gama e tira a camada sozinho.
//
// Preferências: ~/.config/big-wm/idle.conf (Configurações > Monitores, aba
// Inatividade), relidas quando mudam:
//   LockAfter=600   segundos sem atividade até bloquear (0: nunca)
//   Gamepad=true    o controle conta como atividade
//   Inhibit=true    atende os pedidos dos programas (vídeos, jogos)
//   Fade=true       escurece a tela aos poucos antes de bloquear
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
#include <sys/mman.h>
#include <unistd.h>

#include <X11/Xlib.h>
#include <X11/extensions/Xrandr.h>
#include <X11/extensions/dpms.h>
#include <X11/extensions/scrnsaver.h>
#include <wayland-client.h>

#include "../lockscreen/big-wm-gamepad.h"
#include "ext-idle-notify-v1-client-protocol.h"
#include "idle-inhibit-unstable-v1-client-protocol.h"
#include "single-pixel-buffer-v1-client-protocol.h"
#include "viewporter-client-protocol.h"
#include "wlr-gamma-control-unstable-v1-client-protocol.h"
#include "wlr-layer-shell-unstable-v1-client-protocol.h"

// Atividade do controle vale por este tempo; o bloqueio conta a partir do
// fim dele.
#define HOLD_SECONDS 30
// O mesmo padrão do X, do wlmaker (ScreenLock.IdleSeconds) e da aba.
#define DEFAULT_LOCK_AFTER 600
// Escurecimento: duração, brilho no fim e passo.
#define FADE_SECONDS 30
#define FADE_LEVEL 0.15
#define FADE_TICK_MS 100
// Depois do prazo, o brilho volta (o bloqueio já cobre a tela).
#define FADE_GRACE_MS 1500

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

// Um CRTC do X: a gama de antes do escurecimento e a da vez.
typedef struct {
    RRCrtc crtc;
    XRRCrtcGamma *orig, *cur;
} xcrtc;

// Um monitor do Wayland e, durante o escurecimento, o controle de gama dele
// ou (quando o monitor recusa a gama) uma camada preta translúcida.
typedef struct {
    uint32_t name;
    struct wl_output *output;
    struct zwlr_gamma_control_v1 *ctl;
    uint32_t size; // 0: o tamanho ainda não chegou
    struct wl_surface *ov_surface;
    struct zwlr_layer_surface_v1 *ov_layer;
    struct wp_viewport *ov_viewport;
    struct wl_buffer *ov_buffer;
    bool ov_configured;
} wlout;

static struct {
    // Preferências
    char *conf_path;
    int lock_after;
    bool gamepad;
    bool inhibit;
    bool fade;
    GFileMonitor *conf_monitor;

    // Escurecimento
    bool fading;
    long long fade_t0;
    double fade_level;
    guint fade_tick;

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
    Window root;
    bool has_xss, has_dpms, has_randr;
    int xss_event;
    bool x_fade;           // o protetor do X tem o ciclo do escurecimento
    xcrtc *crtcs;
    int ncrtcs;
    guint x_source;

    // Wayland
    struct wl_display *wl;
    struct wl_compositor *compositor;
    struct zwp_idle_inhibit_manager_v1 *inhibit_manager;
    struct wl_surface *surface;
    struct zwp_idle_inhibitor_v1 *wl_inhibitor;
    struct wl_seat *seat;
    struct ext_idle_notifier_v1 *idle_notifier;
    struct ext_idle_notification_v1 *idle_note;
    struct zwlr_gamma_control_manager_v1 *gamma_manager;
    struct zwlr_layer_shell_v1 *layer_shell;
    struct wp_viewporter *viewporter;
    struct wp_single_pixel_buffer_manager_v1 *pixel_manager;
    GPtrArray *outputs;    // wlout
    guint gamma_release;   // os controles de gama saem depois da gama neutra
    guint wl_source;

    GMainLoop *loop;
    bool verbose;
} S = {.lock_after = DEFAULT_LOCK_AFTER, .gamepad = true, .inhibit = true, .fade = true};

#define LOG(...)                                                                                                       \
    do {                                                                                                               \
        if (S.verbose)                                                                                                 \
            g_printerr("big-wm-idle: " __VA_ARGS__);                                                                   \
    } while (0)

static void update(void);
static void fade_start(void);
static void fade_stop(const char *why);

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
    int lock_after = DEFAULT_LOCK_AFTER;
    bool gamepad = true, inhibit = true, fade = true;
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
            } else if (!strcmp(k, "Fade")) {
                fade = parse_bool(v, true);
            }
        }
        g_strfreev(lines);
        g_free(text);
    }
    S.lock_after = lock_after;
    S.gamepad = gamepad;
    S.inhibit = inhibit;
    S.fade = fade;
    LOG("preferências: LockAfter=%d Gamepad=%d Inhibit=%d Fade=%d\n", lock_after, gamepad, inhibit, fade);
}

// O escurecimento cabe antes do bloqueio (com 1 minuto: dos 30 aos 60 s).
static bool
fade_wanted(void)
{
    return S.fade && S.lock_after > FADE_SECONDS;
}

// == X11 ====================================================================

static int
x_io_error(Display *d)
{
    (void)d;
    // A sessão X terminou: sem nada a fazer.
    exit(0);
}

static int
x_error(Display *d, XErrorEvent *e)
{
    // Um pedido recusado (outro programa já registrou um protetor externo,
    // um CRTC que sumiu) não derruba o serviço.
    char msg[128];
    XGetErrorText(d, e->error_code, msg, sizeof msg);
    g_printerr("big-wm-idle: X11: %s (pedido %d.%d)\n", msg, e->request_code, e->minor_code);
    return 0;
}

static void
x_apply_timeouts(void)
{
    if (!S.dpy)
        return;
    // Com o escurecimento, o protetor ativa FADE_SECONDS antes e o xss-lock
    // (-n) bloqueia no ciclo; sem ele, ciclo 0: o xss-lock bloqueia na
    // ativação. 0: nunca.
    bool fade = fade_wanted() && S.has_xss;
    int timeout = fade ? S.lock_after - FADE_SECONDS : S.lock_after;
    // Sem preferir apagar: sem o xss-lock (sessão live) o X não apaga a tela
    // no início do escurecimento (o monitor desliga pelo DPMS, no prazo);
    // com ele, o protetor externo dele vale de qualquer jeito.
    XSetScreenSaver(S.dpy, timeout, fade ? FADE_SECONDS : 0, fade ? DontPreferBlanking : PreferBlanking,
                    AllowExposures);
    S.x_fade = fade;
    if (!fade)
        fade_stop("escurecimento desligado");
    if (S.has_dpms) {
        // O monitor desliga junto com o bloqueio (o padrão do Xorg: os dois
        // aos 10 minutos); nunca bloquear também deixa o monitor ligado.
        CARD16 t = (CARD16)MIN(S.lock_after, 65535);
        DPMSSetTimeouts(S.dpy, t, t, t);
    }
    XFlush(S.dpy);
    LOG("X11: bloqueio e DPMS em %d s, escurecimento %s\n", S.lock_after, fade ? "sim" : "não");
}

// Gama dos CRTCs ligados, guardada no início do escurecimento (a luz noturna
// e o --gamma do xrandr voltam como estavam).
static void
x_gamma_save(void)
{
    if (!S.has_randr || S.crtcs)
        return;
    XRRScreenResources *res = XRRGetScreenResourcesCurrent(S.dpy, S.root);
    if (!res)
        return;
    S.crtcs = g_new0(xcrtc, res->ncrtc);
    for (int i = 0; i < res->ncrtc; i++) {
        XRRCrtcInfo *ci = XRRGetCrtcInfo(S.dpy, res, res->crtcs[i]);
        bool on = ci && ci->mode != None;
        if (ci)
            XRRFreeCrtcInfo(ci);
        int size = on ? XRRGetCrtcGammaSize(S.dpy, res->crtcs[i]) : 0;
        XRRCrtcGamma *orig = size > 1 ? XRRGetCrtcGamma(S.dpy, res->crtcs[i]) : NULL;
        if (!orig)
            continue;
        xcrtc *c = &S.crtcs[S.ncrtcs++];
        c->crtc = res->crtcs[i];
        c->orig = orig;
        c->cur = XRRAllocGamma(orig->size);
    }
    XRRFreeScreenResources(res);
}

static void
x_gamma_set(double level)
{
    for (int i = 0; i < S.ncrtcs; i++) {
        xcrtc *c = &S.crtcs[i];
        for (int j = 0; j < c->orig->size; j++) {
            c->cur->red[j] = (unsigned short)(c->orig->red[j] * level);
            c->cur->green[j] = (unsigned short)(c->orig->green[j] * level);
            c->cur->blue[j] = (unsigned short)(c->orig->blue[j] * level);
        }
        XRRSetCrtcGamma(S.dpy, c->crtc, c->cur);
    }
    XFlush(S.dpy);
}

static void
x_gamma_restore(void)
{
    for (int i = 0; i < S.ncrtcs; i++) {
        XRRSetCrtcGamma(S.dpy, S.crtcs[i].crtc, S.crtcs[i].orig);
        XRRFreeGamma(S.crtcs[i].orig);
        XRRFreeGamma(S.crtcs[i].cur);
    }
    g_clear_pointer(&S.crtcs, g_free);
    S.ncrtcs = 0;
    XFlush(S.dpy);
}

static void
x_saver_event(const XScreenSaverNotifyEvent *e)
{
    // ON (não forçado): o aviso, FADE_SECONDS antes do ciclo que bloqueia.
    // OFF: atividade. O ciclo (o bloqueio) fica com o fim do prazo do
    // escurecimento.
    if (e->state == ScreenSaverOn && !e->forced && S.x_fade)
        fade_start();
    else if (e->state == ScreenSaverOff)
        fade_stop("atividade");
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

static void x_drain(void);

static gboolean
on_x_readable(gint fd, GIOCondition cond, gpointer data)
{
    (void)fd;
    (void)data;
    if (cond & (G_IO_HUP | G_IO_ERR))
        x_io_error(S.dpy);
    x_drain();
    return G_SOURCE_CONTINUE;
}

// Também depois de pedidos com resposta (a gama): um evento que chegou junto
// fica na fila do Xlib, sem o descritor avisar.
static void
x_drain(void)
{
    while (XPending(S.dpy)) {
        XEvent ev;
        XNextEvent(S.dpy, &ev);
        if (S.has_xss && ev.type == S.xss_event + ScreenSaverNotify)
            x_saver_event((XScreenSaverNotifyEvent *)&ev);
    }
}

static bool
x_open(void)
{
    S.dpy = XOpenDisplay(NULL);
    if (!S.dpy)
        return false;
    XSetIOErrorHandler(x_io_error);
    XSetErrorHandler(x_error);
    S.root = DefaultRootWindow(S.dpy);
    int ev, err, major, minor;
    S.has_xss = XScreenSaverQueryExtension(S.dpy, &S.xss_event, &err) &&
                XScreenSaverQueryVersion(S.dpy, &major, &minor) && (major > 1 || (major == 1 && minor >= 1));
    S.has_dpms = DPMSQueryExtension(S.dpy, &ev, &err) && DPMSCapable(S.dpy);
    S.has_randr = XRRQueryExtension(S.dpy, &ev, &err) && XRRQueryVersion(S.dpy, &major, &minor) &&
                  (major > 1 || (major == 1 && minor >= 3));
    if (S.has_xss)
        XScreenSaverSelectInput(S.dpy, S.root, ScreenSaverNotifyMask);
    S.x_source = g_unix_fd_add(ConnectionNumber(S.dpy), G_IO_IN | G_IO_HUP | G_IO_ERR, on_x_readable, NULL);
    LOG("X11: MIT-SCREEN-SAVER %s, DPMS %s, RandR %s\n", S.has_xss ? "sim" : "não", S.has_dpms ? "sim" : "não",
        S.has_randr ? "sim" : "não");
    return true;
}

// == Wayland ================================================================

// -- Camada (o monitor recusou a gama: máquina virtual, luz noturna) --------

static void
ov_close(wlout *o)
{
    if (o->ov_buffer)
        wl_buffer_destroy(o->ov_buffer);
    if (o->ov_viewport)
        wp_viewport_destroy(o->ov_viewport);
    if (o->ov_layer)
        zwlr_layer_surface_v1_destroy(o->ov_layer);
    if (o->ov_surface)
        wl_surface_destroy(o->ov_surface);
    o->ov_buffer = NULL;
    o->ov_viewport = NULL;
    o->ov_layer = NULL;
    o->ov_surface = NULL;
    o->ov_configured = false;
}

static void
ov_set(wlout *o, double level)
{
    if (!o->ov_configured)
        return;
    // Preto com alfa (pré-multiplicado: só o alfa muda), um pixel esticado
    // pelo viewport até o tamanho do monitor.
    uint32_t alpha = (uint32_t)((1.0 - level) * UINT32_MAX);
    struct wl_buffer *b = wp_single_pixel_buffer_manager_v1_create_u32_rgba_buffer(S.pixel_manager, 0, 0, 0, alpha);
    wl_surface_attach(o->ov_surface, b, 0, 0);
    wl_surface_damage(o->ov_surface, 0, 0, INT32_MAX, INT32_MAX);
    wl_surface_commit(o->ov_surface);
    if (o->ov_buffer)
        wl_buffer_destroy(o->ov_buffer);
    o->ov_buffer = b;
}

static void
ov_configure(void *data, struct zwlr_layer_surface_v1 *layer, uint32_t serial, uint32_t w, uint32_t h)
{
    wlout *o = data;
    zwlr_layer_surface_v1_ack_configure(layer, serial);
    if (w && h)
        wp_viewport_set_destination(o->ov_viewport, (int)w, (int)h);
    o->ov_configured = true;
    ov_set(o, S.fade_level);
    wl_display_flush(S.wl);
}

static void
ov_closed(void *data, struct zwlr_layer_surface_v1 *layer)
{
    (void)layer;
    ov_close(data);
}

static const struct zwlr_layer_surface_v1_listener ov_listener = {ov_configure, ov_closed};

static void
ov_open(wlout *o)
{
    if (o->ov_surface || !S.layer_shell || !S.viewporter || !S.pixel_manager || !S.compositor)
        return;
    o->ov_surface = wl_compositor_create_surface(S.compositor);
    // Sem área de entrada: o clique e o ponteiro passam para as janelas (e
    // acordam a tela, pelo wlmaker).
    struct wl_region *none = wl_compositor_create_region(S.compositor);
    wl_surface_set_input_region(o->ov_surface, none);
    wl_region_destroy(none);
    o->ov_viewport = wp_viewporter_get_viewport(S.viewporter, o->ov_surface);
    o->ov_layer = zwlr_layer_shell_v1_get_layer_surface(S.layer_shell, o->ov_surface, o->output,
                                                        ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY, "big-wm-idle-fade");
    zwlr_layer_surface_v1_set_anchor(o->ov_layer,
                                     ZWLR_LAYER_SURFACE_V1_ANCHOR_TOP | ZWLR_LAYER_SURFACE_V1_ANCHOR_BOTTOM |
                                         ZWLR_LAYER_SURFACE_V1_ANCHOR_LEFT | ZWLR_LAYER_SURFACE_V1_ANCHOR_RIGHT);
    zwlr_layer_surface_v1_set_size(o->ov_layer, 0, 0);
    zwlr_layer_surface_v1_set_exclusive_zone(o->ov_layer, -1);
    zwlr_layer_surface_v1_add_listener(o->ov_layer, &ov_listener, o);
    wl_surface_commit(o->ov_surface);
    LOG("Wayland: camada translúcida num monitor\n");
}

static void
wlout_free(gpointer p)
{
    wlout *o = p;
    if (o->ctl)
        zwlr_gamma_control_v1_destroy(o->ctl);
    ov_close(o);
    wl_output_destroy(o->output);
    g_free(o);
}

static void
wl_gamma_write(wlout *o, double level)
{
    // Uma tabela (vermelho, verde, azul) num memfd para cada passo.
    size_t bytes = (size_t)o->size * 3 * sizeof(uint16_t);
    int fd = memfd_create("big-wm-idle-gamma", MFD_CLOEXEC);
    if (fd < 0)
        return;
    uint16_t *t = ftruncate(fd, (off_t)bytes) == 0 ? mmap(NULL, bytes, PROT_WRITE, MAP_SHARED, fd, 0) : MAP_FAILED;
    if (t != MAP_FAILED) {
        for (uint32_t i = 0; i < o->size; i++)
            t[i] = t[o->size + i] = t[2 * o->size + i] = (uint16_t)(65535.0 * i / (o->size - 1) * level);
        munmap(t, bytes);
        zwlr_gamma_control_v1_set_gamma(o->ctl, fd);
    }
    close(fd);
}

static void
gamma_size(void *data, struct zwlr_gamma_control_v1 *ctl, uint32_t size)
{
    (void)ctl;
    wlout *o = data;
    o->size = size > 1 ? size : 0;
    LOG("Wayland: gama de %u pontos num monitor\n", size);
    if (o->size && S.fading)
        wl_gamma_write(o, S.fade_level);
    wl_display_flush(S.wl);
}

static void
gamma_failed(void *data, struct zwlr_gamma_control_v1 *ctl)
{
    // O monitor não tem tabela de gama (e o renderizador não a aplica:
    // máquina virtual, pixman) ou outro programa (luz noturna) já a
    // controla: a camada translúcida no lugar.
    wlout *o = data;
    zwlr_gamma_control_v1_destroy(ctl);
    o->ctl = NULL;
    o->size = 0;
    LOG("Wayland: gama recusada num monitor\n");
    if (S.fading)
        ov_open(o);
    wl_display_flush(S.wl);
}

static const struct zwlr_gamma_control_v1_listener gamma_listener = {gamma_size, gamma_failed};

static gboolean
on_gamma_release(gpointer data)
{
    (void)data;
    S.gamma_release = 0;
    for (guint i = 0; i < S.outputs->len; i++) {
        wlout *o = g_ptr_array_index(S.outputs, i);
        if (o->ctl) {
            zwlr_gamma_control_v1_destroy(o->ctl);
            o->ctl = NULL;
        }
        o->size = 0;
    }
    wl_display_flush(S.wl);
    return G_SOURCE_REMOVE;
}

static void
wl_gamma_open(void)
{
    // Um escurecimento logo depois do outro reaproveita os controles.
    if (S.gamma_release) {
        g_source_remove(S.gamma_release);
        S.gamma_release = 0;
    }
    for (guint i = 0; i < S.outputs->len; i++) {
        wlout *o = g_ptr_array_index(S.outputs, i);
        if (o->ctl || o->ov_surface)
            continue;
        if (!S.gamma_manager) {
            ov_open(o);
            continue;
        }
        o->size = 0;
        o->ctl = zwlr_gamma_control_manager_v1_get_gamma_control(S.gamma_manager, o->output);
        zwlr_gamma_control_v1_add_listener(o->ctl, &gamma_listener, o);
    }
    wl_display_flush(S.wl);
}

static void
wl_gamma_set(double level)
{
    for (guint i = 0; i < S.outputs->len; i++) {
        wlout *o = g_ptr_array_index(S.outputs, i);
        if (o->ctl && o->size)
            wl_gamma_write(o, level);
        else if (o->ov_surface)
            ov_set(o, level);
    }
    wl_display_flush(S.wl);
}

static void
wl_gamma_restore(void)
{
    // Destruir o controle devolve a gama de antes (o compositor cuida). Antes,
    // a gama neutra e um quadro: quando é o renderizador que aplica a gama
    // (Vulkan, monitor sem tabela), o wlroots 0.20 não refaz a imagem ao
    // destruir o controle e a tela ficaria escura.
    bool pending = false;
    for (guint i = 0; i < S.outputs->len; i++) {
        wlout *o = g_ptr_array_index(S.outputs, i);
        if (o->ctl && o->size) {
            wl_gamma_write(o, 1.0);
            pending = true;
        } else if (o->ctl) {
            zwlr_gamma_control_v1_destroy(o->ctl);
            o->ctl = NULL;
        }
        ov_close(o);
    }
    if (pending && !S.gamma_release)
        S.gamma_release = g_timeout_add(500, on_gamma_release, NULL);
    wl_display_flush(S.wl);
}

static void
idle_idled(void *data, struct ext_idle_notification_v1 *note)
{
    (void)data;
    (void)note;
    if (fade_wanted())
        fade_start();
}

static void
idle_resumed(void *data, struct ext_idle_notification_v1 *note)
{
    (void)data;
    (void)note;
    fade_stop("atividade");
}

static const struct ext_idle_notification_v1_listener idle_listener = {idle_idled, idle_resumed};

// O aviso vem FADE_SECONDS antes do bloqueio do wlmaker (que conta do mesmo
// jeito: a mesma entrada, os mesmos inibidores, recomeça ao fim do último).
static void
wl_idle_rearm(void)
{
    if (!S.wl)
        return;
    if (S.idle_note) {
        ext_idle_notification_v1_destroy(S.idle_note);
        S.idle_note = NULL;
    }
    fade_stop("o tempo mudou");
    if (fade_wanted() && S.idle_notifier && S.seat) {
        S.idle_note = ext_idle_notifier_v1_get_idle_notification(
            S.idle_notifier, (uint32_t)(S.lock_after - FADE_SECONDS) * 1000u, S.seat);
        ext_idle_notification_v1_add_listener(S.idle_note, &idle_listener, NULL);
        LOG("Wayland: escurecimento aos %d s\n", S.lock_after - FADE_SECONDS);
    }
    wl_display_flush(S.wl);
}

static void
registry_global(void *data, struct wl_registry *reg, uint32_t name, const char *iface, uint32_t version)
{
    (void)data;
    (void)version;
    if (!strcmp(iface, wl_compositor_interface.name)) {
        S.compositor = wl_registry_bind(reg, name, &wl_compositor_interface, 1);
    } else if (!strcmp(iface, zwp_idle_inhibit_manager_v1_interface.name)) {
        S.inhibit_manager = wl_registry_bind(reg, name, &zwp_idle_inhibit_manager_v1_interface, 1);
    } else if (!strcmp(iface, wl_seat_interface.name) && !S.seat) {
        S.seat = wl_registry_bind(reg, name, &wl_seat_interface, 1);
    } else if (!strcmp(iface, ext_idle_notifier_v1_interface.name)) {
        // Versão 1: o aviso respeita os inibidores (vídeos, jogos, controle).
        S.idle_notifier = wl_registry_bind(reg, name, &ext_idle_notifier_v1_interface, 1);
    } else if (!strcmp(iface, zwlr_gamma_control_manager_v1_interface.name)) {
        S.gamma_manager = wl_registry_bind(reg, name, &zwlr_gamma_control_manager_v1_interface, 1);
    } else if (!strcmp(iface, zwlr_layer_shell_v1_interface.name)) {
        S.layer_shell = wl_registry_bind(reg, name, &zwlr_layer_shell_v1_interface, 1);
    } else if (!strcmp(iface, wp_viewporter_interface.name)) {
        S.viewporter = wl_registry_bind(reg, name, &wp_viewporter_interface, 1);
    } else if (!strcmp(iface, wp_single_pixel_buffer_manager_v1_interface.name)) {
        S.pixel_manager = wl_registry_bind(reg, name, &wp_single_pixel_buffer_manager_v1_interface, 1);
    } else if (!strcmp(iface, wl_output_interface.name)) {
        wlout *o = g_new0(wlout, 1);
        o->name = name;
        o->output = wl_registry_bind(reg, name, &wl_output_interface, 1);
        g_ptr_array_add(S.outputs, o);
        // Um monitor ligado durante o escurecimento escurece também.
        if (S.fading)
            wl_gamma_open();
    }
}

static void
registry_remove(void *data, struct wl_registry *reg, uint32_t name)
{
    (void)data;
    (void)reg;
    for (guint i = 0; i < S.outputs->len; i++) {
        wlout *o = g_ptr_array_index(S.outputs, i);
        if (o->name == name) {
            g_ptr_array_remove_index(S.outputs, i);
            break;
        }
    }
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
    if (!S.idle_notifier || !S.seat || (!S.gamma_manager && !(S.layer_shell && S.viewporter && S.pixel_manager)))
        g_printerr("big-wm-idle: o compositor não tem o ext-idle-notify-v1 e o wlr-gamma-control ou o "
                   "wlr-layer-shell: sem escurecimento\n");
    wl_idle_rearm();
    wl_display_flush(S.wl);
    S.wl_source = g_unix_fd_add(wl_display_get_fd(S.wl), G_IO_IN | G_IO_HUP | G_IO_ERR, on_wl_readable, NULL);
    return true;
}

// == Escurecimento ==========================================================

static void
gamma_apply(double level)
{
    S.fade_level = level;
    if (S.dpy)
        x_gamma_set(level);
    if (S.wl)
        wl_gamma_set(level);
}

static gboolean
on_fade_tick(gpointer data)
{
    (void)data;
    long long t = bwg_now_ms() - S.fade_t0;
    if (t >= FADE_SECONDS * 1000LL + FADE_GRACE_MS) {
        S.fade_tick = 0;
        fade_stop("o prazo acabou");
        return G_SOURCE_REMOVE;
    }
    double p = MIN(1.0, t / (FADE_SECONDS * 1000.0));
    gamma_apply(1.0 - (1.0 - FADE_LEVEL) * p);
    if (S.dpy)
        x_drain();
    return G_SOURCE_CONTINUE;
}

static void
fade_start(void)
{
    if (S.fading)
        return;
    S.fading = true;
    S.fade_t0 = bwg_now_ms();
    S.fade_level = 1.0;
    LOG("escurecendo: o bloqueio vem em %d s\n", FADE_SECONDS);
    if (S.dpy)
        x_gamma_save();
    if (S.wl)
        wl_gamma_open();
    S.fade_tick = g_timeout_add(FADE_TICK_MS, on_fade_tick, NULL);
}

static void
fade_stop(const char *why)
{
    if (!S.fading)
        return;
    S.fading = false;
    if (S.fade_tick) {
        g_source_remove(S.fade_tick);
        S.fade_tick = 0;
    }
    if (S.dpy)
        x_gamma_restore();
    if (S.wl)
        wl_gamma_restore();
    LOG("brilho de volta (%s)\n", why);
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
    if (held)
        fade_stop("controle ou pedido");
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
    bool old_fade = S.fade;
    load_conf();
    if (S.lock_after != old || S.fade != old_fade) {
        x_apply_timeouts();
        wl_idle_rearm();
    }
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
    S.outputs = g_ptr_array_new_with_free_func(wlout_free);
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

    // Ao sair, a tela volta ao normal (o brilho também: a gama neutra chega
    // à tela antes de os controles saírem).
    fade_stop("saindo");
    if (S.gamma_release) {
        g_source_remove(S.gamma_release);
        wl_display_roundtrip(S.wl);
        g_usleep(300 * 1000);
        on_gamma_release(NULL);
    }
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
