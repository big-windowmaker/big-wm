// SPDX-License-Identifier: GPL-2.0-or-later
//
// big-wm-idle: a inatividade das duas sessões do Big WindowMaker (aba
// Inatividade do Big WM Display Resolution): desligar o monitor, bloquear a
// tela, suspender o computador e escurecer a tela antes; e nada disso
// enquanto o usuário assiste a um vídeo ou joga com um controle.
//
// A inatividade conta só o teclado e o mouse: o protetor de tela do X e o
// wlmaker (a entrada dele). Um controle (joystick) não passa por nenhum dos
// dois, e o pedido dos programas para manter a tela ligada
// (org.freedesktop.ScreenSaver.Inhibit: Steam, jogos SDL, Firefox,
// Chromium, VLC, mpv...) não tinha quem atendesse. Este serviço:
//
//   - atende o org.freedesktop.ScreenSaver no barramento da sessão (só se
//     ninguém mais o tiver): enquanto um programa segura um pedido, nada
//     acontece; o pedido acaba com UnInhibit ou quando o programa sai do
//     barramento;
//   - lê os controles (os mesmos do teclado na tela de bloqueio,
//     big-wm-gamepad.c: só joysticks, nunca um teclado, sem gravar nada):
//     um botão, o direcional, um analógico ou um gatilho conta como
//     atividade por HOLD_SECONDS;
//   - X11: o protetor de tela do X ativa no primeiro dos eventos (menos o
//     escurecimento); o monitor desliga pelo DPMS do X; o bloqueio e a
//     suspensão contam a partir da ativação (o xss-lock só cuida da
//     suspensão do computador e do "loginctl lock-session"). Quem suspende o
//     protetor (este serviço, durante a atividade ou um pedido; jogos SDL)
//     suspende tudo;
//   - Wayland: segura um inibidor do idle-inhibit-unstable-v1 no wlmaker; os
//     avisos do ext-idle-notify-v1 (que respeitam os inibidores) marcam o
//     escurecimento e a suspensão; o wlmaker bloqueia sozinho (lê o
//     LockAfter do mesmo arquivo: ScreenLock.SettingsFile). O monitor não
//     desliga: no wlroots um monitor desligado some do Wayland (o wl_output
//     é destruído) e todos tratam como desconectado (os perfis de monitor
//     são reaplicados, o Dock muda de lugar; o wlmaker caiu assim).
//
// Ao fim da atividade ou do último pedido, a contagem recomeça do zero (a
// tela não bloqueia logo que o vídeo para).
//
// Escurecimento: antes do primeiro evento a tela escurece aos poucos (a gama
// dos monitores; no Wayland, o monitor que recusa a gama recebe uma camada
// preta translúcida do wlr-layer-shell, sem área de entrada); o teclado, o
// mouse, o controle ou um pedido devolvem o brilho na hora. Se este serviço
// cair, o compositor do Wayland devolve a gama e tira a camada sozinho (o
// autostart o reinicia: no X11 é ele quem bloqueia).
//
// Preferências: ~/.config/big-wm/idle.conf, relidas quando mudam (segundos
// sem atividade; 0: nunca):
//   LockAfter=600      bloquear a tela
//   ScreenOff=600      desligar o monitor, só no X11 (sem a chave: o mesmo do
//                      bloqueio)
//   SuspendAfter=0     suspender o computador (logind)
//   Fade=true          escurecer a tela antes do primeiro evento
//   FadeSeconds=30     por quanto tempo
//   Gamepad=true       o controle conta como atividade
//   Inhibit=true       atende os pedidos dos programas (vídeos, jogos)
//   LockOnSuspend=true (lida pelo big-wm-lock) bloquear ao suspender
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
// Escurecimento: duração (padrão e limites), brilho no fim e passo.
#define FADE_SECONDS 30
#define FADE_MIN_SECONDS 5
#define FADE_MAX_SECONDS 120
#define FADE_LEVEL 0.15
#define FADE_TICK_MS 100
// Depois do prazo, o brilho volta (o bloqueio já cobre a tela).
#define FADE_GRACE_MS 1500
// O maior tempo do protetor do X (XSetScreenSaver: 16 bits com sinal).
#define X_MAX_SECONDS 32767
// Segundos até tentar de novo um bloqueio que não abriu (X11); o dobro a cada
// falha, até o máximo.
#define LOCK_RETRY 15
#define LOCK_RETRY_MAX 120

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

// Avisos de inatividade do Wayland (ext-idle-notify-v1).
enum { NOTE_FADE, NOTE_SUSPEND, NOTE_COUNT };

static struct {
    // Preferências
    char *conf_path;
    int lock_after;
    int screen_off;
    int suspend_after;
    bool gamepad;
    bool inhibit;
    bool fade;
    int fade_seconds;
    GFileMonitor *conf_monitor;

    // Escurecimento
    bool fading;
    long long fade_t0;
    int fade_len;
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
    long long last_simulated_ms; // SimulateUserActivity (vale sem o controle)
    guint hold_source;

    // Estado aplicado
    bool held;

    // X11
    Display *dpy;
    Window root;
    bool has_xss, has_dpms, has_randr;
    int xss_event;
    int x_start;           // o protetor do X ativa aos x_start s (0: nunca)
    guint x_lock_timer, x_suspend_timer;
    bool x_idle; // entre o ON do protetor e a atividade
    guint lock_retry;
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
    struct ext_idle_notification_v1 *notes[NOTE_COUNT];
    struct zwlr_gamma_control_manager_v1 *gamma_manager;
    struct zwlr_layer_shell_v1 *layer_shell;
    struct wp_viewporter *viewporter;
    struct wp_single_pixel_buffer_manager_v1 *pixel_manager;
    GPtrArray *outputs;    // wlout
    guint gamma_release;   // os controles de gama saem depois da gama neutra
    guint wl_source;

    GMainLoop *loop;
    bool verbose;
} S = {.lock_after = DEFAULT_LOCK_AFTER,
       .screen_off = DEFAULT_LOCK_AFTER,
       .gamepad = true,
       .inhibit = true,
       .fade = true,
       .fade_seconds = FADE_SECONDS};

#define LOG(...)                                                                                                       \
    do {                                                                                                               \
        if (S.verbose)                                                                                                 \
            g_printerr("big-wm-idle: " __VA_ARGS__);                                                                   \
    } while (0)

static void update(void);
static void spawn_lock(bool idle, bool again);
static void start_suspend(void);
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

// Segundos (0: nunca) de "Chave=valor"; -1 se não vale.
static int
parse_seconds(const char *v)
{
    char *end;
    errno = 0;
    long n = strtol(v, &end, 10);
    return !errno && end != v && !*end && n >= 0 && n < 2000000 ? (int)n : -1;
}

static void
load_conf(void)
{
    int lock_after = DEFAULT_LOCK_AFTER, screen_off = -1, suspend_after = 0, fade_seconds = FADE_SECONDS;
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
            int n = parse_seconds(v);
            if (!strcmp(k, "LockAfter") && n >= 0)
                lock_after = n;
            else if (!strcmp(k, "ScreenOff") && n >= 0)
                screen_off = n;
            else if (!strcmp(k, "SuspendAfter") && n >= 0)
                suspend_after = n;
            else if (!strcmp(k, "FadeSeconds") && n >= FADE_MIN_SECONDS && n <= FADE_MAX_SECONDS)
                fade_seconds = n;
            else if (!strcmp(k, "Gamepad"))
                gamepad = parse_bool(v, true);
            else if (!strcmp(k, "Inhibit"))
                inhibit = parse_bool(v, true);
            else if (!strcmp(k, "Fade"))
                fade = parse_bool(v, true);
        }
        g_strfreev(lines);
        g_free(text);
    }
    S.lock_after = lock_after;
    // Sem a chave (o arquivo de antes desta opção): o monitor desliga junto
    // com o bloqueio, como era.
    S.screen_off = screen_off >= 0 ? screen_off : lock_after;
    S.suspend_after = suspend_after;
    S.gamepad = gamepad;
    S.inhibit = inhibit;
    S.fade = fade;
    S.fade_seconds = fade_seconds;
    LOG("preferências: LockAfter=%d ScreenOff=%d SuspendAfter=%d Fade=%d FadeSeconds=%d Gamepad=%d Inhibit=%d\n",
        S.lock_after, S.screen_off, S.suspend_after, fade, fade_seconds, gamepad, inhibit);
}

// O primeiro evento (monitor, só no X11; bloqueio ou suspensão); 0: nenhum.
static int
first_event(void)
{
    int first = 0;
    int t[] = {S.lock_after, S.wl ? 0 : S.screen_off, S.suspend_after};
    for (size_t i = 0; i < G_N_ELEMENTS(t); i++)
        if (t[i] > 0 && (!first || t[i] < first))
            first = t[i];
    return first;
}

// O escurecimento antes do primeiro evento, se cabe (com 1 minuto e 30 s de
// escurecimento: dos 30 aos 60 s); 0: sem escurecimento.
static int
fade_length(void)
{
    int first = first_event();
    return S.fade && first > S.fade_seconds ? S.fade_seconds : 0;
}

// Quando começa (o escurecimento ou, sem ele, o primeiro evento); 0: nunca.
static int
start_at(void)
{
    int first = first_event();
    return first ? first - fade_length() : 0;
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
x_cancel_timers(void)
{
    if (S.x_lock_timer)
        g_source_remove(S.x_lock_timer);
    if (S.x_suspend_timer)
        g_source_remove(S.x_suspend_timer);
    S.x_lock_timer = S.x_suspend_timer = 0;
    S.x_idle = false;
}

static void
x_apply_timeouts(void)
{
    if (!S.dpy)
        return;
    // O tempo do protetor do X é de 16 bits com sinal: até 32767 s (9 h).
    int *limited[] = {&S.lock_after, &S.screen_off, &S.suspend_after};
    for (size_t i = 0; i < G_N_ELEMENTS(limited); i++) {
        if (*limited[i] > X_MAX_SECONDS) {
            g_printerr("big-wm-idle: X11: %d s é mais que o X conta; vale %d s\n", *limited[i], X_MAX_SECONDS);
            *limited[i] = X_MAX_SECONDS;
        }
    }
    // O protetor ativa no começo (o escurecimento ou o primeiro evento); o
    // bloqueio e a suspensão contam a partir da ativação. Sem preferir
    // apagar: o X nunca apaga a tela sozinho (o monitor desliga pelo DPMS).
    S.x_start = S.has_xss ? start_at() : 0;
    // O DPMS que vence junto com o protetor vem antes dele e o ativa como
    // forçado (sem o ON normal, nada bloquearia): o protetor ativa 1 s antes.
    if (S.has_dpms && S.screen_off > 1 && S.x_start >= S.screen_off)
        S.x_start = S.screen_off - 1;
    x_cancel_timers();
    fade_stop("o tempo mudou");
    XSetScreenSaver(S.dpy, S.x_start, 0, DontPreferBlanking, AllowExposures);
    if (S.has_dpms) {
        CARD16 t = (CARD16)S.screen_off;
        DPMSSetTimeouts(S.dpy, t, t, t);
        if (S.screen_off > 0)
            DPMSEnable(S.dpy);
    }
    // O XSetScreenSaver não desativa um protetor já ativo (os prazos, que
    // contam do ON, acabaram de ser cancelados): a contagem recomeça.
    XResetScreenSaver(S.dpy);
    XFlush(S.dpy);
    LOG("X11: protetor aos %d s (escurecimento %d s), monitor %d s, bloqueio %d s, suspensão %d s\n", S.x_start,
        fade_length(), S.screen_off, S.lock_after, S.suspend_after);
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

static gboolean
on_x_lock(gpointer again)
{
    S.x_lock_timer = 0;
    LOG("X11: bloqueando por inatividade\n");
    spawn_lock(true, again != NULL);
    return G_SOURCE_REMOVE;
}

// O bloqueador do X11 não abre enquanto um menu segura o teclado: com a tela
// ainda parada, outra tentativa.
static void
retry_x_lock(void)
{
    if (S.x_idle && !S.x_lock_timer) {
        S.x_lock_timer = g_timeout_add_seconds(S.lock_retry, on_x_lock, GINT_TO_POINTER(1));
        S.lock_retry = MIN(S.lock_retry * 2, LOCK_RETRY_MAX);
    }
}

static void
on_x_lock_done(GPid pid, gint status, gpointer data)
{
    (void)data;
    g_spawn_close_pid(pid);
    if (status != 0)
        retry_x_lock();
}

static gboolean
on_x_suspend(gpointer data)
{
    (void)data;
    S.x_suspend_timer = 0;
    start_suspend();
    return G_SOURCE_REMOVE;
}

static void
x_saver_event(const XScreenSaverNotifyEvent *e)
{
    // ON (não forçado): a inatividade chegou ao começo; o servidor não ativa
    // enquanto alguém suspende o protetor (pedido, controle, jogo SDL). OFF:
    // atividade, tudo recomeça.
    // Um ON que já estava na fila quando a tela passou a ser segurada não
    // arma nada.
    if (e->state == ScreenSaverOn && !e->forced && S.x_start > 0 && !S.held) {
        if (fade_length())
            fade_start();
        x_cancel_timers();
        S.x_idle = true;
        S.lock_retry = LOCK_RETRY;
        if (S.lock_after > 0)
            S.x_lock_timer = g_timeout_add((guint)(S.lock_after - S.x_start) * 1000u, on_x_lock, NULL);
        if (S.suspend_after > 0)
            S.x_suspend_timer = g_timeout_add((guint)(S.suspend_after - S.x_start) * 1000u, on_x_suspend, NULL);
    } else if (e->state == ScreenSaverOff) {
        x_cancel_timers();
        fade_stop("atividade");
    }
}

static void
x_set_held(bool held)
{
    // Ao soltar, a contagem recomeça do zero antes de o protetor voltar a
    // contar (só um OFF; o ON vem depois do prazo inteiro).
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

// Envia o que está no buffer. Com o socket cheio (EAGAIN), tenta de novo
// quando ele aceitar mais: um inibidor criado ou destruído não fica parado
// no buffer até o próximo evento do compositor.
static guint wl_out_source;

static gboolean
on_wl_writable(gint fd, GIOCondition cond, gpointer data)
{
    (void)fd;
    (void)cond;
    (void)data;
    if (wl_display_flush(S.wl) < 0 && errno == EAGAIN)
        return G_SOURCE_CONTINUE;
    wl_out_source = 0;
    return G_SOURCE_REMOVE;
}

static void
wl_flush(void)
{
    if (wl_display_flush(S.wl) < 0 && errno == EAGAIN && !wl_out_source)
        wl_out_source = g_unix_fd_add(wl_display_get_fd(S.wl), G_IO_OUT, on_wl_writable, NULL);
}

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
    wl_flush();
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
    wl_flush();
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
    wl_flush();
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
    wl_flush();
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
    wl_flush();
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
    wl_flush();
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
    wl_flush();
}

// -- Avisos de inatividade ---------------------------------------------------

static void
note_idled(void *data, struct ext_idle_notification_v1 *note)
{
    (void)note;
    // Um aviso que o compositor mandou antes de receber o inibidor (vídeo,
    // controle) chega depois que a tela passou a ser segurada: não vale.
    if (S.held)
        return;
    switch (GPOINTER_TO_INT(data)) {
    case NOTE_FADE:
        fade_start();
        break;
    case NOTE_SUSPEND:
        start_suspend();
        break;
    }
}

static void
note_resumed(void *data, struct ext_idle_notification_v1 *note)
{
    (void)note;
    switch (GPOINTER_TO_INT(data)) {
    case NOTE_FADE:
        fade_stop("atividade");
        break;
    }
}

static const struct ext_idle_notification_v1_listener note_listener = {note_idled, note_resumed};

// Os avisos contam como o wlmaker conta o bloqueio: a mesma entrada, os
// mesmos inibidores, recomeçam ao fim do último.
static void
wl_idle_rearm(void)
{
    if (!S.wl)
        return;
    for (int i = 0; i < NOTE_COUNT; i++) {
        if (S.notes[i]) {
            ext_idle_notification_v1_destroy(S.notes[i]);
            S.notes[i] = NULL;
        }
    }
    fade_stop("o tempo mudou");
    int at[NOTE_COUNT] = {fade_length() ? start_at() : 0, S.suspend_after};
    for (int i = 0; i < NOTE_COUNT && S.idle_notifier && S.seat; i++) {
        if (at[i] <= 0)
            continue;
        S.notes[i] = ext_idle_notifier_v1_get_idle_notification(S.idle_notifier, (uint32_t)at[i] * 1000u, S.seat);
        ext_idle_notification_v1_add_listener(S.notes[i], &note_listener, GINT_TO_POINTER(i));
    }
    LOG("Wayland: escurecimento aos %d s, suspensão %d s\n", at[NOTE_FADE], at[NOTE_SUSPEND]);
    wl_flush();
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
    wl_flush();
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
    wl_flush();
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
    wl_flush();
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
    if (t >= S.fade_len * 1000LL + FADE_GRACE_MS) {
        S.fade_tick = 0;
        fade_stop("o prazo acabou");
        return G_SOURCE_REMOVE;
    }
    double p = MIN(1.0, t / (S.fade_len * 1000.0));
    gamma_apply(1.0 - (1.0 - FADE_LEVEL) * p);
    if (S.dpy)
        x_drain();
    return G_SOURCE_CONTINUE;
}

static void
fade_start(void)
{
    if (S.fading || !fade_length())
        return;
    S.fading = true;
    S.fade_len = fade_length();
    S.fade_t0 = bwg_now_ms();
    S.fade_level = 1.0;
    LOG("escurecendo por %d s\n", S.fade_len);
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
activity_recent(long long at, long long now)
{
    return at && now - at < HOLD_SECONDS * 1000LL;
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
    bool pad = S.gamepad && activity_recent(S.last_activity_ms, now);
    bool sim = activity_recent(S.last_simulated_ms, now);
    bool req = S.inhibit && g_hash_table_size(S.inhibitors) > 0;
    bool held = pad || sim || req;
    if ((pad || sim) && !S.hold_source) {
        long long last = MAX(pad ? S.last_activity_ms : 0, sim ? S.last_simulated_ms : 0);
        long long left = last + HOLD_SECONDS * 1000LL - now;
        S.hold_source = g_timeout_add((guint)MAX(left, 1) + 50, on_hold_timeout, NULL);
    }
    if (held == S.held)
        return;
    S.held = held;
    LOG("%s (controle: %d, pedidos: %u)\n", held ? "segurando a tela" : "soltando a tela", pad,
        g_hash_table_size(S.inhibitors));
    if (held)
        fade_stop("controle ou pedido");
    // Suspender o protetor do X não desativa o que já está ativo (o
    // escurecimento já começou): os prazos do bloqueio e da suspensão saem.
    if (S.dpy && held)
        x_cancel_timers();
    if (S.dpy)
        x_set_held(held);
    if (S.wl)
        wl_set_held(held);
}

// Atividade do controle (simulated: SimulateUserActivity, que vale também
// com o controle desligado na aba).
static void
activity(bool simulated)
{
    if (simulated)
        S.last_simulated_ms = bwg_now_ms();
    else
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
        activity(false);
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

// Até max bytes sem partir um caractere (o D-Bus só aceita UTF-8 válido de
// volta no GetInhibitors).
static char *
utf8_cut(const char *s, gsize max)
{
    const char *end = s;
    while (*end) {
        const char *next = g_utf8_next_char(end);
        if ((gsize)(next - s) > max)
            break;
        end = next;
    }
    return g_strndup(s, (gsize)(end - s));
}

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

// idle: por inatividade (X11); o big-wm-lock só bloqueia se a sessão tem o
// bloqueio automático (a sessão live não tem).
static void
spawn_lock(bool idle, bool again)
{
    GError *err = NULL;
    GPid pid;
    char *argv[] = {"big-wm-lock", idle ? "--idle" : NULL, again ? "again" : NULL, NULL};
    GSpawnFlags flags = G_SPAWN_SEARCH_PATH | (idle ? G_SPAWN_DO_NOT_REAP_CHILD : 0);
    if (!g_spawn_async(NULL, argv, NULL, flags, NULL, NULL, idle ? &pid : NULL, &err)) {
        g_printerr("big-wm-idle: big-wm-lock: %s\n", err->message);
        g_error_free(err);
        if (idle)
            retry_x_lock();
    } else if (idle) {
        g_child_watch_add(pid, on_x_lock_done, NULL);
    }
}

static void
start_lock(void)
{
    spawn_lock(false, false);
}

static void
on_suspend_done(GObject *src, GAsyncResult *res, gpointer data)
{
    (void)data;
    GError *err = NULL;
    GVariant *r = g_dbus_connection_call_finish(G_DBUS_CONNECTION(src), res, &err);
    if (r) {
        g_variant_unref(r);
    } else {
        g_printerr("big-wm-idle: suspender: %s\n", err->message);
        g_error_free(err);
    }
}

// Suspende pelo logind (o mesmo que o menu "Suspender"); o bloqueio ao
// suspender, se ligado, vem do big-wm-lock (xss-lock / swayidle).
static void
start_suspend(void)
{
    GError *err = NULL;
    GDBusConnection *sys = g_bus_get_sync(G_BUS_TYPE_SYSTEM, NULL, &err);
    if (!sys) {
        g_printerr("big-wm-idle: suspender: %s\n", err->message);
        g_error_free(err);
        return;
    }
    LOG("suspendendo por inatividade\n");
    g_dbus_connection_call(sys, "org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager",
                           "Suspend", g_variant_new("(b)", FALSE), NULL, G_DBUS_CALL_FLAGS_NONE, 10000, NULL,
                           on_suspend_done, NULL);
    g_object_unref(sys);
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
        in->app = utf8_cut(app, 256);
        in->reason = utf8_cut(reason, 256);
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
        activity(true);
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
    int old[] = {S.lock_after, S.screen_off, S.suspend_after, S.fade, S.fade_seconds};
    load_conf();
    int now[] = {S.lock_after, S.screen_off, S.suspend_after, S.fade, S.fade_seconds};
    if (memcmp(old, now, sizeof old)) {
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
    if (S.dpy)
        x_cancel_timers();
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
