/* SPDX-License-Identifier: GPL-2.0-or-later
 *
 * vpad: um controle de teste (uhid) para o teclado da tela de bloqueio, sem
 * hardware. Pelo uhid, como o BlueZ liga um controle Bluetooth: o kernel o
 * cria com um dispositivo HID de pai e o phys é um endereço Bluetooth (os do
 * uinput, e os do uhid sem esse phys, a tela de bloqueio não abre). Lê
 * comandos da entrada padrão:
 *   press A|B|X|Y|LB|RB|START|SELECT|L3   aperta e solta
 *   hat up|down|left|right                 direcional: aperta e solta
 *   stick X Y                              analógico esquerdo (-32768..32767)
 *   sleep MS
 * O dispositivo some quando a entrada termina. A identidade é a de teste
 * (BWG_TEST_VENDOR:BWG_TEST_PRODUCT), que a tela de bloqueio só abre com
 * BIG_WM_LOCK_GAMEPAD=test.
 *   vpad [--phys PHYS | --uinput] [NOME]
 * --phys troca o endereço Bluetooth (um uhid como o do Sunshine); --uinput
 * cria um controle do uinput, que ignora os comandos.
 */
#define _GNU_SOURCE
#include <fcntl.h>
#include <linux/input.h>
#include <linux/uhid.h>
#include <linux/uinput.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

#include "../../session/lockscreen/big-wm-gamepad.h"

/* Gamepad do HID: 15 botões (o hid-input dá ao n.º n o código
 * BTN_GAMEPAD + n - 1), direcional de 8 posições com estado nulo e os
 * analógicos X, Y, Rx, Ry de 16 bits. */
static const uint8_t descriptor[] = {
    0x05, 0x01,       /* Usage Page (Generic Desktop) */
    0x09, 0x05,       /* Usage (Game Pad) */
    0xa1, 0x01,       /* Collection (Application) */
    0x05, 0x09,       /*   Usage Page (Button) */
    0x19, 0x01,       /*   Usage Minimum (1) */
    0x29, 0x0f,       /*   Usage Maximum (15) */
    0x15, 0x00,       /*   Logical Minimum (0) */
    0x25, 0x01,       /*   Logical Maximum (1) */
    0x75, 0x01,       /*   Report Size (1) */
    0x95, 0x0f,       /*   Report Count (15) */
    0x81, 0x02,       /*   Input (Data, Variable, Absolute) */
    0x95, 0x01,       /*   Report Count (1) */
    0x81, 0x03,       /*   Input (Constant): o 16.º bit */
    0x05, 0x01,       /*   Usage Page (Generic Desktop) */
    0x09, 0x39,       /*   Usage (Hat Switch) */
    0x15, 0x00,       /*   Logical Minimum (0) */
    0x25, 0x07,       /*   Logical Maximum (7) */
    0x35, 0x00,       /*   Physical Minimum (0) */
    0x46, 0x3b, 0x01, /*   Physical Maximum (315) */
    0x65, 0x14,       /*   Unit (graus) */
    0x75, 0x04,       /*   Report Size (4) */
    0x95, 0x01,       /*   Report Count (1) */
    0x81, 0x42,       /*   Input (Data, Variable, Absolute, Null State) */
    0x65, 0x00,       /*   Unit (nenhuma) */
    0x81, 0x03,       /*   Input (Constant): o resto do byte */
    0x09, 0x30,       /*   Usage (X) */
    0x09, 0x31,       /*   Usage (Y) */
    0x09, 0x33,       /*   Usage (Rx) */
    0x09, 0x34,       /*   Usage (Ry) */
    0x16, 0x00, 0x80, /*   Logical Minimum (-32768) */
    0x26, 0xff, 0x7f, /*   Logical Maximum (32767) */
    0x75, 0x10,       /*   Report Size (16) */
    0x95, 0x04,       /*   Report Count (4) */
    0x81, 0x02,       /*   Input (Data, Variable, Absolute) */
    0xc0,             /* End Collection */
};

/* O relatório: botões (bit n - 1), direcional (8 = solto), X, Y, Rx, Ry. */
static struct {
    unsigned buttons;
    int hat;
    int axis[4];
} state = { 0, 8, { 0, 0, 0, 0 } };

static int fd;

static void
send_event(const struct uhid_event *ev)
{
    if (write(fd, ev, sizeof *ev) != sizeof *ev)
        perror("uhid");
}

static void
report(void)
{
    struct uhid_event ev;
    memset(&ev, 0, sizeof ev);
    ev.type = UHID_INPUT2;
    uint8_t *d = ev.u.input2.data;
    d[0] = (uint8_t)(state.buttons & 0xff);
    d[1] = (uint8_t)(state.buttons >> 8);
    d[2] = (uint8_t)state.hat;
    for (int i = 0; i < 4; i++) {
        uint16_t v = (uint16_t)state.axis[i];
        d[3 + 2 * i] = (uint8_t)(v & 0xff);
        d[4 + 2 * i] = (uint8_t)(v >> 8);
    }
    ev.u.input2.size = 11;
    send_event(&ev);
}

static void
msleep(int ms)
{
    struct timespec ts = { ms / 1000, (long)(ms % 1000) * 1000000L };
    nanosleep(&ts, NULL);
}

/* O botão do HID que vira cada código do evdev (BTN_GAMEPAD + n - 1). */
static int
button(const char *n)
{
    static const struct {
        const char *name;
        int code;
    } t[] = {
        { "A", BTN_SOUTH }, { "B", BTN_EAST },     { "X", BTN_NORTH },        { "Y", BTN_WEST },
        { "LB", BTN_TL },   { "RB", BTN_TR },      { "START", BTN_START },    { "SELECT", BTN_SELECT },
        { "L3", BTN_THUMBL }, { "MODE", BTN_MODE },
    };
    for (size_t i = 0; i < sizeof t / sizeof t[0]; i++)
        if (!strcmp(t[i].name, n))
            return t[i].code - BTN_GAMEPAD + 1;
    return -1;
}

static int
create_uinput(const char *name)
{
    int u = open("/dev/uinput", O_WRONLY | O_CLOEXEC);
    if (u < 0) {
        perror("/dev/uinput");
        return -1;
    }
    struct uinput_setup us = { .id = { BUS_USB, BWG_TEST_VENDOR, BWG_TEST_PRODUCT, 1 } };
    snprintf(us.name, sizeof us.name, "%s", name);
    struct uinput_abs_setup abs = { .absinfo = { .minimum = -32768, .maximum = 32767 } };
    int ok = ioctl(u, UI_SET_EVBIT, EV_KEY) == 0 && ioctl(u, UI_SET_EVBIT, EV_ABS) == 0;
    for (int c = BTN_SOUTH; ok && c <= BTN_THUMBR; c++)
        ok = ioctl(u, UI_SET_KEYBIT, c) == 0;
    for (abs.code = ABS_X; ok && abs.code <= ABS_Y; abs.code++)
        ok = ioctl(u, UI_ABS_SETUP, &abs) == 0;
    if (!ok || ioctl(u, UI_DEV_SETUP, &us) != 0 || ioctl(u, UI_DEV_CREATE) != 0) {
        perror("uinput");
        close(u);
        return -1;
    }
    return u;
}

int
main(int argc, char **argv)
{
    const char *phys = "02:00:00:00:b1:6c", *name = "Big WM test pad";
    int uinput = 0, a = 1;
    if (a + 1 < argc && !strcmp(argv[a], "--phys")) {
        phys = argv[a + 1];
        a += 2;
    } else if (a < argc && !strcmp(argv[a], "--uinput")) {
        uinput = 1;
        a++;
    }
    if (a < argc)
        name = argv[a];
    char line[128];
    if (uinput) {
        int u = create_uinput(name);
        if (u < 0)
            return 2;
        fprintf(stderr, "vpad: pronto\n");
        while (fgets(line, sizeof line, stdin))
            ;
        ioctl(u, UI_DEV_DESTROY);
        close(u);
        return 0;
    }
    fd = open("/dev/uhid", O_RDWR | O_CLOEXEC);
    if (fd < 0) {
        perror("/dev/uhid");
        return 2;
    }
    struct uhid_event ev;
    memset(&ev, 0, sizeof ev);
    ev.type = UHID_CREATE2;
    snprintf((char *)ev.u.create2.name, sizeof ev.u.create2.name, "%s", name);
    snprintf((char *)ev.u.create2.phys, sizeof ev.u.create2.phys, "%s", phys);
    ev.u.create2.rd_size = sizeof descriptor;
    ev.u.create2.bus = BUS_BLUETOOTH;
    ev.u.create2.vendor = BWG_TEST_VENDOR;
    ev.u.create2.product = BWG_TEST_PRODUCT;
    memcpy(ev.u.create2.rd_data, descriptor, sizeof descriptor);
    if (write(fd, &ev, sizeof ev) != sizeof ev) {
        perror("uhid");
        return 2;
    }
    report();
    fprintf(stderr, "vpad: pronto\n");
    while (fgets(line, sizeof line, stdin)) {
        char cmd[16], a1[16] = "", a2[16] = "";
        if (sscanf(line, "%15s %15s %15s", cmd, a1, a2) < 1)
            continue;
        if (!strcmp(cmd, "press") && button(a1) > 0) {
            state.buttons |= 1u << (button(a1) - 1);
            report();
            msleep(40);
            state.buttons &= ~(1u << (button(a1) - 1));
            report();
        } else if (!strcmp(cmd, "hat")) {
            /* posições do HID, de 45 em 45 graus a partir de cima */
            static const char *const hat[] = { "up", "", "right", "", "down", "", "left" };
            for (int i = 0; i < 7; i += 2)
                if (!strcmp(a1, hat[i]))
                    state.hat = i;
            report();
            msleep(40);
            state.hat = 8;
            report();
        } else if (!strcmp(cmd, "stick")) {
            state.axis[0] = atoi(a1);
            state.axis[1] = atoi(a2);
            report();
        } else if (!strcmp(cmd, "sleep")) {
            msleep(atoi(a1));
            continue;
        }
        msleep(60); /* o tempo de uma pessoa entre dois botões */
    }
    memset(&ev, 0, sizeof ev);
    ev.type = UHID_DESTROY;
    send_event(&ev);
    close(fd);
    return 0;
}
