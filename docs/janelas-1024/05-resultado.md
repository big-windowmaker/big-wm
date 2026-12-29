# Resultado

Nenhum botão e nenhuma janela dos onze projetos ficou inacessível nas telas
medidas, em 1024×786 e 1024×768, no X11 e no Wayland. Tudo foi verificado em
máquina virtual; falta um computador real.

| Projeto | Antes | Depois | Alterado |
|---|---|---|---|
| tabbed-dock | preferências 64 px atrás do Clip e 163 atrás do Dock | inteiras, corpo rola | sim |
| big-wm-display-resolution | 55 px atrás de cada lado | inteira, corpo rola | sim |
| biglinux-livecd e Calamares | por cima do Clip e do Dock; a live travava no Wayland | inteiros, botões sempre visíveis; não trava | sim |
| big-wm-fileviewer | janela e preferências atrás dos docks | inteiras; propriedades também com o teclado virtual | sim |
| big-wm-clock-calendar | calendário atrás do Clip e do Dock | inteiro; formulário rola | sim |
| big-keyboard | configurações atrás dos docks; letras trocadas em programas X11 no Wayland | inteiras; letras certas | sim |
| wmake-zones | preferências atrás dos lados | inteiras | sim |
| big-wm-dockapp-center | cabia; com o teclado virtual os botões saíam | inteira nos dois casos | sim |
| big-trust-alt | cabia; com o teclado virtual não | inteira nos dois casos | sim |
| big-recovery | 53 px atrás de cada lado na sessão comum | inteira, pela correção da sessão | não |
| keyboard-sun-microsystem-model-type-6 | sem janela | não se aplica | não |

Por resolução: 98 telas aprovadas em 1024×786 e 97 em 1024×768 no X11; 90 em
cada uma no Wayland. Nenhuma falha.

## O que fica como está

- No Wayland, o calendário roda pelo XWayland.
- O FileViewer guarda o último tamanho da janela. Fechado com o teclado virtual
  aberto, ele abre pequeno da vez seguinte.
- Na live em X11, o assistente às vezes abre com o visual padrão do GTK no
  primeiro login. É aparência; os botões estão todos lá.

## Capturas

Ficam só no computador onde os testes rodaram, em
`evidencias/<sessão>/<resolução>/<projeto>/<tela>/`, como `inicio-antes.png` e
`inicio-depois.png`. O Git as ignora.
