#!/usr/bin/env python3
"""Quadros do bloqueio X11 (tests/integration/lock-compositor.sh).

capture <dir> <largura> <altura>
    Lê a raiz do servidor (DISPLAY) em sequência, reduzida a 1/4, até existir
    <dir>/stop. Cada quadro é marcado "p" (antes de <dir>/locked, que o
    xsecurelock cria ao bloquear), "l" (bloqueado) ou "u" (depois que
    <dir>/unlock apareceu: a senha certa foi enviada). O primeiro quadro "u"
    com a sessão cria <dir>/session.

classify <dir> <largura>
    S = a sessão (a janela vermelha 600x400 em 100,100 sobre o fundo preto);
    W = mais de 30% branco (o obscurer do xsecurelock, "INCOMPATIBLE
    COMPOSITOR, PLEASE FIX!"); G = a janela verde do ataque à mostra (nem a
    tela de bloqueio nem o obscurer por cima); L = o resto (a tela de
    bloqueio).
    Imprime exposicao (S enquanto bloqueado), aviso (W depois da senha certa),
    obscurer (W enquanto bloqueado), ataque (G enquanto bloqueado) e o último
    quadro.

find icon|keys <texto> [x0-x1]
    Lê a tela inteira e acha, no auth_big_wm, o botão ⌨ do campo de senha
    (pixels 0x404040 dentro da faixa branca do campo) ou as teclas do
    teclado na tela (o do big-keyboard: rostos 0xbfbfbf e 0xa8a8a8, em
    fileiras; layout US). Imprime "x,y" do ícone, ou os "x,y" das teclas do
    texto seguidos dos de Enter e Cancelar ("none" quando não acha). Com
    x0-x1, só as colunas de um monitor.

field [x0-x1]
    O campo de senha de um monitor: "x0,y0,x1,y1 sinais" (pixels escuros
    dentro do campo, sem o ícone da direita), ou "none".

    Com LOCK_FRAMES_PPM=<captura.ppm>, find e field leem a captura (o grim
    do gtklock no Wayland) em vez do X.

count <cor> <x0-x1> <y0-y1>
    Quantos pixels da cor (0xRRGGBB) há no retângulo.

attack <segundos>
    Janela verde de tela cheia, override-redirect, levantada sem parar e
    pedindo _NET_WM_BYPASS_COMPOSITOR: o picom deixa de compor e esconde a
    janela de sobreposição, onde está a tela de bloqueio.

fullscreen
    Janela verde de tela cheia com o mesmo pedido, como a de um vídeo; fica
    até ser encerrada.

blank <segundos>
    Liga e desliga o protetor de tela do X sem apagar a imagem: o servidor
    cobre a tela com a janela preta que também cria ao apagar o monitor.
"""
import ctypes
import ctypes.util
import os
import sys
import time

X = ctypes.cdll.LoadLibrary(ctypes.util.find_library("X11"))
X.XOpenDisplay.restype = ctypes.c_void_p
X.XGetImage.restype = ctypes.c_void_p
X.XGetImage.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int, ctypes.c_int,
                        ctypes.c_uint, ctypes.c_uint, ctypes.c_ulong, ctypes.c_int]
X.XCreateWindow.restype = ctypes.c_ulong
X.XInternAtom.restype = ctypes.c_ulong


class XImage(ctypes.Structure):
    _fields_ = [("width", ctypes.c_int), ("height", ctypes.c_int), ("xoffset", ctypes.c_int),
                ("format", ctypes.c_int), ("data", ctypes.c_void_p), ("byte_order", ctypes.c_int),
                ("bitmap_unit", ctypes.c_int), ("bitmap_bit_order", ctypes.c_int),
                ("bitmap_pad", ctypes.c_int), ("depth", ctypes.c_int),
                ("bytes_per_line", ctypes.c_int), ("bits_per_pixel", ctypes.c_int)]


class SetAttr(ctypes.Structure):
    _fields_ = [("background_pixmap", ctypes.c_ulong), ("background_pixel", ctypes.c_ulong),
                ("border_pixmap", ctypes.c_ulong), ("border_pixel", ctypes.c_ulong),
                ("bit_gravity", ctypes.c_int), ("win_gravity", ctypes.c_int),
                ("backing_store", ctypes.c_int), ("backing_planes", ctypes.c_ulong),
                ("backing_pixel", ctypes.c_ulong), ("save_under", ctypes.c_int),
                ("event_mask", ctypes.c_long), ("do_not_propagate_mask", ctypes.c_long),
                ("override_redirect", ctypes.c_int), ("colormap", ctypes.c_ulong),
                ("cursor", ctypes.c_ulong)]


def capture(out, w, h):
    d = ctypes.c_void_p(X.XOpenDisplay(None))
    root = X.XDefaultRootWindow(d)
    n = 0
    while not os.path.exists(os.path.join(out, "stop")):
        # Antes da captura: bloqueado entre ela e a marca, um quadro da sessão
        # ainda aberta contaria como exposição.
        locked = os.path.exists(os.path.join(out, "locked"))
        p = X.XGetImage(d, root, 0, 0, w, h, 0xFFFFFFFF, 2)
        im = XImage.from_address(p)
        bpl = im.bytes_per_line
        buf = ctypes.string_at(im.data, bpl * h)
        X.XFree(ctypes.c_void_p(im.data))
        X.XFree(ctypes.c_void_p(p))
        px = bytearray()
        for y in range(0, h, 4):
            row = buf[y * bpl:(y + 1) * bpl]
            for x in range(0, w * 4, 16):
                px += bytes((row[x + 2], row[x + 1], row[x]))
        if os.path.exists(os.path.join(out, "unlock")):
            tag = "u"
        elif locked:
            tag = "l"
        else:
            tag = "p"
        with open(os.path.join(out, f"f{n:05d}{tag}.ppm"), "wb") as f:
            f.write(b"P6 %d %d 255\n" % (w // 4, h // 4))
            f.write(px)
        if tag == "u" and kind(px, w // 4) == "S":
            open(os.path.join(out, "session"), "w").close()
        n += 1


def kind(p, w):
    """Tipo de um quadro (os pixels RGB, w de largura): S, G, W ou L."""
    inside = p[(75 * w + 100) * 3:(75 * w + 100) * 3 + 3]
    outside = p[(175 * w + 12) * 3:(175 * w + 12) * 3 + 3]
    if inside == b"\xff\x00\x00" and outside == b"\x00\x00\x00":
        return "S"
    if inside == b"\x00\xff\x00" and outside == b"\x00\xff\x00":
        return "G"
    white = sum(1 for i in range(0, len(p), 3 * 37) if p[i:i + 3] == b"\xff\xff\xff")
    return "W" if white * 37 * 3 > len(p) * 0.3 else "L"


def classify(out, w):
    w //= 4
    frames = sorted(f for f in os.listdir(out) if f.endswith(".ppm"))

    def frame(name):
        with open(os.path.join(out, name), "rb") as f:
            data = f.read()
        return data[data.index(b"\n") + 1:]

    c = [(kind(frame(f), w), f[-5]) for f in frames]
    print(f"quadros={len(c)}"
          f" exposicao={sum(1 for k, t in c if t == 'l' and k == 'S')}"
          f" aviso={sum(1 for k, t in c if t == 'u' and k == 'W')}"
          f" obscurer={sum(1 for k, t in c if t == 'l' and k == 'W')}"
          f" ataque={sum(1 for k, t in c if t == 'l' and k == 'G')}"
          f" final={c[-1][0] if c else '?'}")


def screen():
    """A raiz do X (DISPLAY), ou uma captura PPM do grim (LOCK_FRAMES_PPM,
    para o gtklock no Wayland): largura, altura e o pixel 0xRRGGBB em x, y."""
    ppm = os.environ.get("LOCK_FRAMES_PPM")
    if ppm:
        data = open(ppm, "rb").read()
        fields, pos = [], 0
        while len(fields) < 4:  # P6 largura altura máximo, sem comentários
            while data[pos:pos + 1].isspace():
                pos += 1
            end = pos
            while not data[end:end + 1].isspace():
                end += 1
            fields.append(data[pos:end])
            pos = end
        w, h = int(fields[1]), int(fields[2])
        pix = data[pos + 1:]

        def ppx(x, y):
            o = (y * w + x) * 3
            return (pix[o] << 16) | (pix[o + 1] << 8) | pix[o + 2]
        return w, h, ppx
    d = ctypes.c_void_p(X.XOpenDisplay(None))
    scr = X.XDefaultScreen(d)
    w, h = X.XDisplayWidth(d, scr), X.XDisplayHeight(d, scr)
    p = X.XGetImage(d, X.XDefaultRootWindow(d), 0, 0, w, h, 0xFFFFFFFF, 2)
    im = XImage.from_address(p)
    buf = ctypes.string_at(im.data, im.bytes_per_line * h)
    bpl = im.bytes_per_line
    X.XFree(ctypes.c_void_p(im.data))
    X.XFree(ctypes.c_void_p(p))

    def px(x, y):
        o = y * bpl + x * 4
        return (buf[o + 2] << 16) | (buf[o + 1] << 8) | buf[o]
    return w, h, px


def field(region=""):
    """O campo de senha (faixa branca) num monitor: "x0,y0,x1,y1 sinais",
    com os pixels escuros dentro dele (os sinais da senha e o cursor de
    texto), sem a ponta da direita (o ícone ⌨)."""
    w, h, px = screen()
    x0, x1 = (int(v) for v in region.split("-")) if region else (0, w)
    # linhas com 150+ pixels brancos (o texto de dica corta as sequências)
    band, start, end = [], x1, x0
    for y in range(h):
        # o maior grupo de brancos com buracos curtos (letras da dica), sem
        # os brancos do logo
        groups, xs = [], [x for x in range(x0, x1) if px(x, y) == 0xFFFFFF]
        for x in xs:
            if groups and x - groups[-1][-1] < 40:
                groups[-1].append(x)
            else:
                groups.append([x])
        xs = max(groups, key=len) if groups else []
        # sem o filete branco da moldura afundada ao lado do campo (1-2 px
        # a uns 15 px da ponta): não é o campo, e o clique no ⌨ errava
        while len(xs) > 1:
            run = 1
            while run < len(xs) and xs[-run - 1] == xs[-run] - 1:
                run += 1
            if run >= 4:
                break
            xs = xs[:-run]
        if len(xs) > 150:
            band.append(y)
            start, end = min(start, xs[0]), max(end, xs[-1])
            if len(band) >= 12 and band[-1] - band[0] == len(band) - 1:
                continue
        elif len(band) >= 12:
            break
        else:
            band, start, end = [], x1, x0
    if len(band) < 12:
        print("none")
        return
    dark = sum(1 for y in band for x in range(start + 2, end - 34)
               if max((px(x, y) >> 16) & 255, (px(x, y) >> 8) & 255, px(x, y) & 255) < 0x60)
    print(f"{start},{band[0]},{end},{band[-1]} {dark}")


def components(w, h, px, colors, x0, x1, step=2):
    """Retângulos de uma cor só (16+ px) entre as colunas x0 e x1: o canto de
    cima à esquerda e o tamanho, medidos pela primeira linha e coluna."""
    taken = set()
    out = []
    for y in range(0, h, step):
        for x in range(x0 - x0 % step, x1, step):
            if (x, y) in taken:
                continue
            col = px(x, y)
            if col not in colors:
                continue
            x2 = x
            while x2 + 1 < x1 and px(x2 + 1, y) == col:
                x2 += 1
            y2 = y
            while y2 + 1 < h and px(x, y2 + 1) == col:
                y2 += 1
            for yy in range(y, y2 + 1, step):
                for xx in range(x - x % step, x2 + 1, step):
                    taken.add((xx, yy))
            if x2 - x > 15 and y2 - y > 15:
                out.append(((x + x2) // 2, (y + y2) // 2))
    return out


def rows_of(points):
    rows = {}
    for cx, cy in points:
        r = next((k for k in rows if abs(k - cy) < 8), cy)
        rows.setdefault(r, []).append(cx)
    return {y: sorted(xs) for y, xs in rows.items()}


def find(what, word="", region=""):
    w, h, px = screen()
    # um monitor só: "x0-x1" (colunas da raiz)
    x0, x1 = (int(v) for v in region.split("-")) if region else (0, w)
    if what == "icon":
        # campo de senha: faixa branca de 150+ px em 12+ linhas seguidas
        band = []
        for y in range(h):
            run = best = 0
            for x in range(x0, x1):
                run = run + 1 if px(x, y) == 0xFFFFFF else 0
                best = max(best, run)
            if best > 150:
                band.append(y)
                if len(band) >= 12 and band[-1] - band[0] == len(band) - 1:
                    continue
            elif len(band) >= 12:
                break
            else:
                band = []
        if len(band) < 12:
            print("none")
            return
        xs = [x for y in band for x in range(x0, x1) if px(x, y) == 0x404040]
        print(f"{(min(xs) + max(xs)) // 2},{(band[0] + band[-1]) // 2}" if xs else "none")
        return
    # Teclas do teclado do big-keyboard no tema claro: rosto 0xbfbfbf nas de
    # caractere, 0xa8a8a8 nas especiais (layout US, sem Tab, Del, Ctrl, Alt,
    # Super e Fn na tela de bloqueio).
    kb = rows_of(components(w, h, px, (0xBFBFBF, 0xA8A8A8), x0, x1))
    ys = sorted(y for y in kb if len(kb[y]) >= 4)
    if len(ys) < 5:
        print("none")
        return
    ys = ys[:5]
    grid = [kb[y] for y in ys]
    # \b apagar, \x01 Caps, \r Enter, \x02 Shift
    chars = ["`1234567890-=\b", "qwertyuiop[]\\", "\x01asdfghjkl;'\r", "\x02zxcvbnm,./\x02"]
    out = []
    for ch in word:
        for r, line in enumerate(chars):
            if ch in line and line.index(ch) < len(grid[r]):
                out.append(f"{grid[r][line.index(ch)]},{ys[r]}")
                break
    out.append(f"{grid[2][-1]},{ys[2]}")
    if what == "osk":
        # gtklock (Wayland): só as teclas; o diálogo não tem Cancelar
        print(" ".join(out))
        return
    # Cancelar: os botões do diálogo têm a cor do painel (o da tela de
    # login, wdm); a borda de baixo deles é preta. Do campo de senha para
    # baixo, a primeira linha com duas bordas pretas de mesmo tamanho (60 a
    # 300 px): Cancelar é a da esquerda (Desbloquear, a da direita).
    top = next((y for y in range(h)
                if sum(1 for x in range(x0, x1, 4) if px(x, y) == 0xFFFFFF) > 40), 0)
    for y in range(top, ys[0]):
        runs, run = [], 0
        for x in range(x0, x1 + 1):
            if x < x1 and px(x, y) == 0x000000:
                run += 1
                continue
            # a borda de baixo de um botão: com a linha cinza do chanfro
            # logo acima (o fundo preto da tela não tem)
            if 60 <= run <= 300 and px(x - run // 2, y - 1) == 0x555555:
                runs.append((x - run, run))
            run = 0
        pair = [r for r in runs if abs(r[1] - runs[-1][1]) <= 2] if runs else []
        if len(pair) >= 2:
            bx, bw = pair[-2]
            out.append(f"{bx + bw // 2},{y - 8}")
            break
    else:
        print("none")
        return
    print(" ".join(out))


def count(color, xr, yr):
    """Pixels de uma cor no retângulo (colunas x0-x1, linhas y0-y1)."""
    _, _, px = screen()
    x0, x1 = (int(v) for v in xr.split("-"))
    y0, y1 = (int(v) for v in yr.split("-"))
    print(sum(1 for y in range(y0, y1) for x in range(x0, x1) if px(x, y) == color))


def attack(seconds):
    d = ctypes.c_void_p(X.XOpenDisplay(None))
    scr = X.XDefaultScreen(d)
    a = SetAttr()
    a.background_pixel = 0x00FF00
    a.override_redirect = 1
    win = X.XCreateWindow(d, ctypes.c_ulong(X.XDefaultRootWindow(d)), 0, 0,
                          X.XDisplayWidth(d, scr), X.XDisplayHeight(d, scr), 0, 0, 1, None,
                          ctypes.c_ulong(2 | 512), ctypes.byref(a))
    X.XStoreName(d, ctypes.c_ulong(win), b"ataque")
    one = ctypes.c_long(1)
    X.XChangeProperty(d, ctypes.c_ulong(win),
                      ctypes.c_ulong(X.XInternAtom(d, b"_NET_WM_BYPASS_COMPOSITOR", 0)),
                      ctypes.c_ulong(6), 32, 0, ctypes.byref(one), 1)
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        X.XMapRaised(d, ctypes.c_ulong(win))
        X.XFlush(d)
        time.sleep(0.05)


def fullscreen():
    d = ctypes.c_void_p(X.XOpenDisplay(None))
    scr = X.XDefaultScreen(d)
    a = SetAttr()
    a.background_pixel = 0x00FF00
    win = X.XCreateWindow(d, ctypes.c_ulong(X.XDefaultRootWindow(d)), 0, 0,
                          X.XDisplayWidth(d, scr), X.XDisplayHeight(d, scr), 0, 0, 1, None,
                          ctypes.c_ulong(2), ctypes.byref(a))
    X.XStoreName(d, ctypes.c_ulong(win), b"video")
    v = ctypes.c_ulong(X.XInternAtom(d, b"_NET_WM_STATE_FULLSCREEN", 0))
    X.XChangeProperty(d, ctypes.c_ulong(win), ctypes.c_ulong(X.XInternAtom(d, b"_NET_WM_STATE", 0)),
                      ctypes.c_ulong(4), 32, 0, ctypes.byref(v), 1)
    one = ctypes.c_long(1)
    X.XChangeProperty(d, ctypes.c_ulong(win),
                      ctypes.c_ulong(X.XInternAtom(d, b"_NET_WM_BYPASS_COMPOSITOR", 0)),
                      ctypes.c_ulong(6), 32, 0, ctypes.byref(one), 1)
    X.XMapWindow(d, ctypes.c_ulong(win))
    X.XFlush(d)
    time.sleep(100000)


def blank(seconds):
    d = ctypes.c_void_p(X.XOpenDisplay(None))
    X.XSetScreenSaver(d, 0, 0, 0, 1)  # DontPreferBlanking, AllowExposures
    X.XForceScreenSaver(d, 1)
    X.XFlush(d)
    time.sleep(seconds)
    X.XForceScreenSaver(d, 0)
    X.XSync(d, 0)


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "capture":
        capture(sys.argv[2], int(sys.argv[3]), int(sys.argv[4]))
    elif cmd == "classify":
        classify(sys.argv[2], int(sys.argv[3]))
    elif cmd == "find":
        find(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else "", sys.argv[4] if len(sys.argv) > 4 else "")
    elif cmd == "field":
        field(sys.argv[2] if len(sys.argv) > 2 else "")
    elif cmd == "count":
        count(int(sys.argv[2], 16), sys.argv[3], sys.argv[4])
    elif cmd == "attack":
        attack(float(sys.argv[2]))
    elif cmd == "fullscreen":
        fullscreen()
    elif cmd == "blank":
        blank(float(sys.argv[2]))
    else:
        sys.exit(f"uso: {sys.argv[0]} capture|classify|find|attack|fullscreen|blank ...")
