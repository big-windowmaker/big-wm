#!/usr/bin/python3 -I
# Gera o logo do fastfetch a partir do PNG do logo (rsvg-convert).
# Uso: gerar-ascii.py logo.png colunas linhas > ascii-art
#
# O VTE da distribuição não tem sixel, então a imagem é desenhada com blocos: cada
# célula do terminal vale 2x3 pontos (sextantes) em duas cores de 24 bits. Onde o
# logo é transparente aparece o fundo do terminal.
import sys
import unicodedata

from PIL import Image

LARGURA, ALTURA = 2, 3
PONTOS = LARGURA * ALTURA
MEIA_ESQUERDA = (0, 2, 4)
AMOSTRAS = 8  # pixels por ponto em cada direção


def bloco(mascara):
    if mascara == 0:
        return " "
    acesos = [i for i in range(PONTOS) if mascara >> i & 1]
    if tuple(acesos) == MEIA_ESQUERDA:
        return "▌"
    if len(acesos) == 3 and not set(acesos) & set(MEIA_ESQUERDA):
        return "▐"
    return unicodedata.lookup("BLOCK SEXTANT-" + "".join(str(i + 1) for i in acesos))


def media(cores):
    return tuple(round(sum(c[i] for c in cores) / len(cores)) for i in range(3))


def erro(cores):
    centro = media(cores)
    return sum((c[i] - centro[i]) ** 2 for c in cores for i in range(3))


def celula(pontos):
    """O bloco e as cores (texto, fundo) que mais se aproximam dos pontos."""
    opacos = [i for i, p in enumerate(pontos) if p[3] >= 128]
    if not opacos:
        return " ", None, None
    cores = [p[:3] for p in pontos]
    if len(opacos) < PONTOS:
        return bloco(sum(1 << i for i in opacos)), media([cores[i] for i in opacos]), None
    # Uma cor só vai no fundo: o bloco cheio de algumas fontes deixa frestas.
    melhor = (0, erro(cores))
    for mascara in range(1, 1 << (PONTOS - 1)):
        dentro = [c for i, c in enumerate(cores) if mascara >> i & 1]
        fora = [c for i, c in enumerate(cores) if not mascara >> i & 1]
        custo = erro(dentro) + erro(fora)
        # Uma segunda cor quase igual só engorda o arquivo.
        if custo + 300 < melhor[1]:
            melhor = (mascara, custo)
    mascara = melhor[0]
    if not mascara:
        return " ", None, media(cores)
    fora = [c for i, c in enumerate(cores) if not mascara >> i & 1]
    dentro = [c for i, c in enumerate(cores) if mascara >> i & 1]
    return bloco(mascara), media(dentro), media(fora)


origem, colunas, linhas = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
grande = Image.open(origem).convert("RGBa").resize(
    (colunas * LARGURA * AMOSTRAS, linhas * ALTURA * AMOSTRAS), Image.Resampling.LANCZOS)
pontos = grande.resize((colunas * LARGURA, linhas * ALTURA), Image.Resampling.BOX).convert("RGBA").load()

for linha in range(linhas):
    texto, atual = "", (None, None)
    for coluna in range(colunas):
        simbolo, frente, fundo = celula([
            pontos[coluna * LARGURA + x, linha * ALTURA + y]
            for y in range(ALTURA) for x in range(LARGURA)])
        if simbolo == " ":
            frente = atual[0]
        if (frente, fundo) != atual:
            if atual[1] and not fundo:
                texto += "\033[49m"
            if frente != atual[0]:
                texto += "\033[38;2;{};{};{}m".format(*frente)
            if fundo and fundo != atual[1]:
                texto += "\033[48;2;{};{};{}m".format(*fundo)
            atual = (frente, fundo)
        texto += simbolo
    print(texto + "\033[0m")
