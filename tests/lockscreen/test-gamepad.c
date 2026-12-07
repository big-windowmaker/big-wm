/* SPDX-License-Identifier: GPL-2.0-or-later
 * big-wm-gamepad sem hardware: um pipe que fala o protocolo evdev. */
#define _GNU_SOURCE
#include "../../session/lockscreen/big-wm-gamepad.h"

#include <fcntl.h>
#include <linux/input.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

static int fails;
#define CHECK(c, ...)                                                                                                   \
    do {                                                                                                                \
        if (!(c)) {                                                                                                     \
            fprintf(stderr, "FALHOU %s:%d: ", __FILE__, __LINE__);                                                      \
            fprintf(stderr, __VA_ARGS__);                                                                               \
            fputc('\n', stderr);                                                                                        \
            fails++;                                                                                                    \
        }                                                                                                               \
    } while (0)

static void
send(int w, int type, int code, int value)
{
    struct input_event e = { .type = (unsigned short)type, .code = (unsigned short)code, .value = value };
    if (write(w, &e, sizeof e) != sizeof e)
        fails++;
}

static int
pump(bwg *g, int r, long long now, enum bwg_action *out)
{
    return bwg_handle(g, r, now, out, BWG_MAX_ACTIONS);
}

int
main(int argc, char **argv)
{
    bwg g;
    /* --open: os controles que o bwg_open abre de verdade (pelo udev), um
     * nome por linha, para os dispositivos do vpad */
    if (argc > 1 && !strcmp(argv[1], "--open")) {
        bwg_open(&g);
        for (int i = 0; i < g.npads; i++) {
            char name[256] = "";
            ioctl(g.pad[i].fd, EVIOCGNAME(sizeof name), name);
            printf("%s\n", name);
        }
        bwg_close(&g);
        return 0;
    }
    memset(&g, 0, sizeof g);
    int p[2];
    if (pipe2(p, O_NONBLOCK | O_CLOEXEC) != 0)
        return 2;
    bwg_add_fd(&g, p[0], -32768, 32767);
    enum bwg_action out[BWG_MAX_ACTIONS];

    /* botões: A, X, Start; soltar não gera nada; repetição do kernel ignorada */
    send(p[1], EV_KEY, BTN_SOUTH, 1);
    send(p[1], EV_KEY, BTN_SOUTH, 2);
    send(p[1], EV_KEY, BTN_SOUTH, 0);
    send(p[1], EV_KEY, BTN_NORTH, 1);
    send(p[1], EV_KEY, BTN_START, 1);
    int n = pump(&g, p[0], 0, out);
    CHECK(n == 3 && out[0] == BWG_PRESS && out[1] == BWG_BACKSPACE && out[2] == BWG_ENTER, "botões: n=%d", n);

    /* direcional (hat): uma ação por mudança, depois repetição */
    send(p[1], EV_ABS, ABS_HAT0X, 1);
    n = pump(&g, p[0], 1000, out);
    CHECK(n == 1 && out[0] == BWG_RIGHT, "hat direita: n=%d", n);
    CHECK(bwg_timeout(&g, 1000) == 400, "primeira repetição em 400 ms: %d", bwg_timeout(&g, 1000));
    CHECK(bwg_tick(&g, 1399, out, 4) == 0, "cedo demais");
    CHECK(bwg_tick(&g, 1400, out, 4) == 1 && out[0] == BWG_RIGHT, "repetição");
    CHECK(bwg_timeout(&g, 1400) == 110, "repetições a cada 110 ms");
    send(p[1], EV_ABS, ABS_HAT0X, 0);
    n = pump(&g, p[0], 1450, out);
    CHECK(n == 0 && bwg_timeout(&g, 1450) == -1, "soltar o direcional para a repetição");

    /* analógico: liga a 60 %, não liga a 50 %, solta abaixo de 35 % */
    send(p[1], EV_ABS, ABS_Y, -16384); /* 50 % para cima */
    n = pump(&g, p[0], 2000, out);
    CHECK(n == 0, "50%% não é direção: n=%d", n);
    send(p[1], EV_ABS, ABS_Y, -26000);
    n = pump(&g, p[0], 2010, out);
    CHECK(n == 1 && out[0] == BWG_UP, "analógico para cima: n=%d", n);
    send(p[1], EV_ABS, ABS_Y, -14000); /* 43 %: ainda segurado */
    n = pump(&g, p[0], 2020, out);
    CHECK(n == 0 && g.held == BWG_UP, "histerese");
    send(p[1], EV_ABS, ABS_Y, 0);
    n = pump(&g, p[0], 2030, out);
    CHECK(n == 0 && g.held == 0, "centro solta");

    /* botões do direcional (BTN_DPAD_*), como no Steam Deck e no DualSense */
    send(p[1], EV_KEY, BTN_DPAD_DOWN, 1);
    n = pump(&g, p[0], 3000, out);
    CHECK(n == 1 && out[0] == BWG_DOWN, "dpad para baixo");
    send(p[1], EV_KEY, BTN_DPAD_DOWN, 0);
    pump(&g, p[0], 3010, out);

    /* dois botões do direcional: soltar um volta ao que ainda está apertado */
    send(p[1], EV_KEY, BTN_DPAD_UP, 1);
    send(p[1], EV_KEY, BTN_DPAD_RIGHT, 1);
    pump(&g, p[0], 3100, out);
    send(p[1], EV_KEY, BTN_DPAD_RIGHT, 0);
    pump(&g, p[0], 3110, out);
    CHECK(g.held == BWG_UP, "soltar a direita mantém o para cima: held=%d", g.held);
    send(p[1], EV_KEY, BTN_DPAD_UP, 0);
    pump(&g, p[0], 3120, out);
    CHECK(g.held == 0, "soltar tudo: held=%d", g.held);

    /* SYN_DROPPED: o que chega até o SYN_REPORT é descartado e o estado é
     * relido do dispositivo (num pipe, nada fica preso) */
    send(p[1], EV_KEY, BTN_DPAD_LEFT, 1);
    pump(&g, p[0], 3200, out);
    send(p[1], EV_SYN, SYN_DROPPED, 0);
    send(p[1], EV_KEY, BTN_SOUTH, 1); /* descartado */
    send(p[1], EV_SYN, SYN_REPORT, 0);
    n = pump(&g, p[0], 3210, out);
    CHECK(n == 0 && g.held == 0, "SYN_DROPPED não deixa direção presa: n=%d held=%d", n, g.held);
    send(p[1], EV_KEY, BTN_SOUTH, 1);
    n = pump(&g, p[0], 3220, out);
    CHECK(n == 1 && out[0] == BWG_PRESS, "depois do SYN_REPORT, os eventos voltam: n=%d", n);

    /* DualShock/DualSense (hid-playstation): □ é BTN_WEST e apaga, △ é
     * BTN_NORTH e dá espaço, como o X e o Y do Xbox */
    g.pad[0].positional = 1;
    send(p[1], EV_KEY, BTN_WEST, 1);
    send(p[1], EV_KEY, BTN_NORTH, 1);
    n = pump(&g, p[0], 3300, out);
    CHECK(n == 2 && out[0] == BWG_BACKSPACE && out[1] == BWG_SPACE, "□ apaga, △ espaço: n=%d", n);
    g.pad[0].positional = 0;

    /* modo apontar (como no big-keyboard): o analógico direito só guarda a
     * posição; gatilhos analógicos agem ao passar da metade e soltam abaixo
     * de 30 %; gatilhos digitais e o clique do analógico direito */
    CHECK(bwg_active(&g) == &g.pad[0], "controle ativo");
    send(p[1], EV_ABS, ABS_RX, 32767);
    send(p[1], EV_ABS, ABS_RY, -32768);
    n = pump(&g, p[0], 3400, out);
    CHECK(n == 0 && g.pad[0].rx > 0.99 && g.pad[0].ry < -0.99, "analógico direito: n=%d rx=%.2f", n, g.pad[0].rx);
    send(p[1], EV_ABS, ABS_Z, 100); /* 39 % */
    n = pump(&g, p[0], 3410, out);
    CHECK(n == 0, "gatilho abaixo da metade: n=%d", n);
    send(p[1], EV_ABS, ABS_Z, 200);
    send(p[1], EV_ABS, ABS_Z, 255); /* segurado: uma ação só */
    n = pump(&g, p[0], 3420, out);
    CHECK(n == 1 && out[0] == BWG_LT, "gatilho esquerdo: n=%d", n);
    send(p[1], EV_ABS, ABS_Z, 0);
    send(p[1], EV_ABS, ABS_RZ, 255);
    n = pump(&g, p[0], 3430, out);
    CHECK(n == 1 && out[0] == BWG_RT, "gatilho direito: n=%d", n);
    send(p[1], EV_ABS, ABS_RZ, 0);
    send(p[1], EV_KEY, BTN_TL2, 1);
    send(p[1], EV_KEY, BTN_TR2, 1);
    send(p[1], EV_KEY, BTN_THUMBR, 1);
    n = pump(&g, p[0], 3440, out);
    CHECK(n == 3 && out[0] == BWG_LT && out[1] == BWG_RT && out[2] == BWG_R3, "LT, RT e R3 digitais: n=%d", n);
    /* no modo apontar, o analógico esquerdo aponta e não move o cursor */
    g.no_stick_nav = 1;
    send(p[1], EV_ABS, ABS_X, 32767);
    n = pump(&g, p[0], 3450, out);
    CHECK(n == 0 && g.held == 0 && g.pad[0].sx > 0.99, "no_stick_nav: n=%d held=%d", n, g.held);
    send(p[1], EV_ABS, ABS_X, 0);
    pump(&g, p[0], 3460, out);
    g.no_stick_nav = 0;

    /* o controle desligado sai da lista */
    close(p[1]);
    n = pump(&g, p[0], 4000, out);
    CHECK(g.npads == 0, "controle desligado: npads=%d", g.npads);

    /* navegação espacial: duas fileiras desalinhadas */
    bwg_rect r[] = {
        { 0, 0, 10, 10 }, { 12, 0, 10, 10 }, { 24, 0, 10, 10 }, /* fileira 0 */
        { 5, 12, 10, 10 }, { 17, 12, 20, 10 },                   /* fileira 1 */
    };
    CHECK(bwg_spatial(r, 5, 0, BWG_RIGHT) == 1, "direita");
    CHECK(bwg_spatial(r, 5, 2, BWG_RIGHT) == 0, "volta ao início da fileira");
    CHECK(bwg_spatial(r, 5, 0, BWG_LEFT) == 2, "volta ao fim da fileira");
    CHECK(bwg_spatial(r, 5, 1, BWG_DOWN) == 3 || bwg_spatial(r, 5, 1, BWG_DOWN) == 4, "para baixo");
    CHECK(bwg_spatial(r, 5, 2, BWG_DOWN) == 4, "para baixo, a mais próxima");
    CHECK(bwg_spatial(r, 5, 4, BWG_UP) == 2 || bwg_spatial(r, 5, 4, BWG_UP) == 1, "para cima");
    CHECK(bwg_spatial(r, 5, -1, BWG_RIGHT) == 0, "sem cursor: a primeira");

    /* quem entra como controle: nunca um teclado, nem com botões de gamepad,
     * nem um controle virtual além do do big-keyboard. Os DEVPATH são os do
     * sysfs: um controle USB (xpad), um Bluetooth pelo uhid do BlueZ (o phys
     * é o endereço do adaptador) e pelo hidp, um uhid do Sunshine e os do
     * uinput (Sunshine, Steam Input, big-keyboard). */
    static const char usb[] = "/devices/pci0000:00/0000:00:14.0/usb1/1-2/1-2:1.0/input/input21/event18",
                      uhid[] = "/devices/virtual/misc/uhid/0005:054C:0CE6.0004/input/input25/event20",
                      hidp[] = "/devices/pci0000:00/0000:00:14.0/usb1/1-7/1-7:1.0/bluetooth/hci0/hci0:256/"
                               "0005:057E:2009.0005/input/input26/event21",
                      uinput[] = "/devices/virtual/input/input334/event30", bt[] = "a4:c3:f0:12:5b:9e";
    struct {
        const char *joystick, *keyboard, *devpath, *name, *phys;
        int pad;
        const char *what;
    } udev[] = {
        { "1", NULL, usb, "Microsoft X-Box 360 pad", "usb-0000:00:14.0-2/input0", 1, "joystick USB" },
        { "1", "0", usb, "Microsoft X-Box 360 pad", NULL, 1, "joystick USB com ID_INPUT_KEYBOARD=0" },
        { "1", NULL, uhid, "DualSense Wireless Controller", bt, 1, "joystick Bluetooth (uhid)" },
        { "1", NULL, uhid, "DualSense Wireless Controller", "A4:C3:F0:12:5B:9E", 1, "Bluetooth em maiúsculas" },
        { "1", NULL, hidp, "Pro Controller", "a4:c3:f0:12:5b:9e", 1, "joystick Bluetooth (hidp)" },
        { "1", NULL, usb, NULL, NULL, 1, "joystick USB sem nome" },
        { "1", "1", usb, "Big WM Virtual Gamepad", NULL, 0, "joystick que também é teclado" },
        { NULL, NULL, usb, "Microsoft X-Box 360 pad", NULL, 0, "sem ID_INPUT_JOYSTICK" },
        { "0", NULL, usb, "Microsoft X-Box 360 pad", NULL, 0, "ID_INPUT_JOYSTICK=0" },
        { "1", NULL, uhid, "Sunshine (libvirtualhid) PS5 Controller", "libvirtualhid/uhid/054c:0ce6/0", 0,
          "joystick uhid do Sunshine" },
        { "1", NULL, uhid, "DualSense Wireless Controller", NULL, 0, "uhid sem phys" },
        { "1", NULL, uhid, "DualSense Wireless Controller", "a4:c3:f0:12:5b:9", 0, "uhid com endereço curto" },
        { "1", NULL, uhid, "DualSense Wireless Controller", "a4:c3:f0:12:5b:9ex", 0, "uhid com endereço longo" },
        { "1", NULL, uhid, "DualSense Wireless Controller", "a4:c3:f0:12:5b-9e", 0, "uhid sem os dois-pontos" },
        { "1", NULL, uhid, "DualSense Wireless Controller", "a4:c3:f0:12:5b:9g", 0, "uhid com um não hexadecimal" },
        { "1", NULL, uhid, "Big WM Virtual Gamepad", NULL, 0, "uhid com o nome do big-keyboard" },
        { "1", NULL, uinput, "Sunshine (libvirtualhid) X-Box 360 Controller", NULL, 0, "joystick virtual do Sunshine" },
        { "1", NULL, uinput, "Microsoft X-Box 360 pad 0", NULL, 0, "joystick virtual do Steam Input" },
        { "1", NULL, uinput, "Steam Deck", bt, 0, "uinput com phys Bluetooth" },
        { "1", NULL, uinput, NULL, NULL, 0, "joystick virtual sem nome" },
        { "1", NULL, uinput, "Big WM Virtual Gamepad", NULL, 1, "controle virtual do big-keyboard" },
        { "1", NULL, uinput, "Big WM Virtual Gamepad (compatível com Xbox 360)", NULL, 1,
          "controle virtual do big-keyboard (Xbox 360)" },
        { "1", NULL, NULL, "Microsoft X-Box 360 pad", bt, 0, "sem DEVPATH" },
    };
    for (size_t k = 0; k < sizeof udev / sizeof *udev; k++)
        CHECK(bwg_udev_is_pad(udev[k].joystick, udev[k].keyboard, udev[k].devpath, udev[k].name, udev[k].phys) ==
                  udev[k].pad,
              "udev: %s", udev[k].what);
    struct {
        int codes[4], pad;
        const char *what;
    } kinds[] = {
        { { BTN_SOUTH, BTN_EAST, BTN_START, -1 }, 1, "gamepad" },
        { { KEY_Q, KEY_A, KEY_Z, KEY_ENTER }, 0, "teclado" },
        { { BTN_SOUTH, KEY_A, -1, -1 }, 0, "teclado com BTN_SOUTH" },
        { { BTN_SOUTH, KEY_ENTER, -1, -1 }, 0, "controle com Enter" },
        { { BTN_LEFT, BTN_RIGHT, -1, -1 }, 0, "mouse" },
    };
    for (size_t k = 0; k < sizeof kinds / sizeof *kinds; k++) {
        enum { BITS = 8 * sizeof(unsigned long) };
        unsigned long keys[KEY_MAX / BITS + 1] = { 0 };
        for (int c = 0; c < 4 && kinds[k].codes[c] >= 0; c++)
            keys[kinds[k].codes[c] / BITS] |= 1UL << (kinds[k].codes[c] % BITS);
        CHECK(bwg_keys_are_pad(keys) == kinds[k].pad, "teclas de um %s", kinds[k].what);
    }

    if (!fails)
        printf("big-wm-gamepad: todos os casos passaram\n");
    return fails ? 1 : 0;
}
