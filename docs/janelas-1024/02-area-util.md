# Área útil

| Situação | 1024×786 | 1024×768 |
|---|---|---|
| Docks de fábrica (Clip à esquerda, Dock à direita, Dock com Abas embaixo) | 896×672 em 64,0 | 896×654 em 64,0 |
| Dock com Abas oculto automaticamente | 896×786 | 896×768 |
| Teclado virtual acoplado, X11 | 896×462 em 64,0 | 896×449 em 64,0 |
| Teclado virtual acoplado, Wayland | 896×462 em 64,0 | 896×444 em 64,0 |

Os valores incluem a moldura da janela.

## Quem informa o quê

- **X11**: o Window Maker publica `_NET_WORKAREA`. Com `NoWindowOverDock`, a
  coluna do Dock e a do Clip saem de todas as áreas: a publicada, a usada para
  posicionar e a usada para maximizar. Antes saíam só ao maximizar e posicionar,
  e um programa que perguntava a área recebia a largura inteira.
- **Wayland**: o wlmaker calcula a área pelas zonas exclusivas dos painéis.
- **Dock com Abas**: reserva a própria altura (`_NET_WM_STRUT_PARTIAL` no X11,
  zona exclusiva no Wayland), se a pessoa não desligou a reserva.

Dois painéis na mesma coluna contam uma vez. Um painel ausente não desconta
nada: a sessão de Recuperação usa a tela inteira, menos a barra dela.

## Teclado acoplado no Wayland

O teclado acoplado ocupa a largura inteira e fica por cima dos docks, como no
X11. O wlmaker reconhece a superfície pelo nome dela na camada (`big-keyboard`):
a altura do teclado e a do Dock com Abas não se somam, o Dock e o Clip não se
encolhem para desviar dele, e a área livre é o que sobra entre os dois. Ao
ocultar o teclado, a área volta.

Se o Clip fica curto por outro motivo, os ícones que não cabem vão para uma
segunda coluna, e o wlmaker reserva essa coluna, porque foi ele que a criou. Uma
segunda coluna que a pessoa montou continua sem reserva, como no Window Maker.

## Menus

No Wayland, o menu de uma janela abre dentro da área livre. Antes ele podia
passar por baixo do Dock.
