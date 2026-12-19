# Sun Type 6 USB: diagnóstico

Dezembro de 2026. Estação com kernel 6.18, sessão Wayland (wlmaker
`1:0.8.r96.g5576886-27`, big-wm 1.3.2), `LANG=pt_BR.UTF-8`, layout `us(intl)`.

## Resumo

| Problema | Causa | Correção |
|---|---|---|
| A lua pode desligar o computador | O kernel traduz o código HID `0x70066` (Power) do teclado para `KEY_POWER`, e o logind trata como o botão de energia | hwdb só para o `0430:0005`: `KEY_COFFEE`, que bloqueia a tela |
| ´ e c dão **ć** | O Chromium (VSCodium, navegadores, Electron) compõe os acentos com uma tabela própria, sem a exceção brasileira | O wlmaker entrega o `ç` pronto só a esses programas |
| Compose, ' e c dão **ć** | A tabela Compose do pt_BR só troca `dead_acute` + c | `~/.XCompose` com as seis sequências, se a conta ainda não tem um |
| Copy, Paste, Undo, Front... não fazem nada | Chegam às sessões com o keysym certo, mas quase nenhum programa os atende | Ação por aplicativo nas duas sessões |
| Volume e brilho no X11 não fazem nada | Nenhum programa da sessão X11 atendia as teclas multimídia, ao contrário do que o README dizia | `CommandKeys` no Window Maker |

## Teclado

USB `0430:0005`, uma interface HID (`03/01/01`), um só dispositivo de evento.
O `udev` lhe dá a etiqueta `power-switch`: o logind ouve as teclas de energia
dele. O mouse Sun (`0430:0100`) é outro dispositivo e não foi tocado.

Os códigos abaixo foram lidos do mapa do kernel (`EVIOCGKEYCODE_V2`), sem
apertar nenhuma tecla:

| Tecla | Código HID | Tecla do kernel | Keysym |
|---|---|---|---|
| Stop | 70078 | `KEY_STOP` | `Cancel` |
| Again | 70079 | `KEY_AGAIN` | `Redo` |
| Props | 70076 | `KEY_PROPS` | `SunProps` |
| Undo | 7007a | `KEY_UNDO` | `Undo` |
| Front | 70077 | `KEY_FRONT` | `SunFront` |
| Copy | 7007c | `KEY_COPY` | `XF86Copy` |
| Open | 70074 | `KEY_OPEN` | `XF86Open` |
| Paste | 7007d | `KEY_PASTE` | `XF86Paste` |
| Find | 7007e | `KEY_FIND` | `Find` |
| Cut | 7007b | `KEY_CUT` | `XF86Cut` |
| Help | 70075 | `KEY_HELP` | `Help` |
| Mudo, Volume −, Volume + | 7007f, 70081, 70080 | `KEY_MUTE`, `KEY_VOLUMEDOWN`, `KEY_VOLUMEUP` | `XF86Audio…` |
| Compose | 70065 | `KEY_COMPOSE` | `Menu`; `Multi_key` com `compose:menu` |
| Lua | 70066, o único de energia no teclado | `KEY_POWER` | `XF86PowerOff` |

Depois, cada tecla foi apertada uma vez com o teclado tomado por um programa
de captura (nada chegou à sessão) e a lua já protegida: os códigos batem,
a lua envia o `70066` e os losangos, `700e3` e `700e7`.

`solaris:sun_compat` foi descartado: transforma Stop e Again em F11 e F12.

## A lua

Com o padrão do logind (`HandlePowerKey=poweroff`), o `KEY_POWER` de
qualquer dispositivo `power-switch` desliga o computador. Um atalho no
compositor não evita isso: o logind lê o dispositivo por conta própria.

O wlmaker anterior também não aceitava o atalho certo. `XF86ScreenSaver` na
configuração era procurado sem diferenciar maiúsculas e encontrava outro
keysym (`XF86Screensaver`, `0x10081245`) em vez do que a tecla produz
(`0x1008ff2d`).

## A cedilha

Digitação no wlmaker aninhado, layout `us(intl)`, pt_BR:

| Programa | ´ c | AltGr+, | Compose , c |
|---|---|---|---|
| GTK 3, GTK 4, Qt 6, Firefox | ç | ç | ç |
| VSCodium (Electron) no Wayland e no XWayland | **ć** | ç | ç |
| VSCodium no Window Maker (X11) | ç | ç | ç |

Nos programas do Chromium, o compositor não tem o `text-input-v3` e o
programa cai na tabela embutida dele, que não olha nem o idioma nem o
`~/.XCompose`. No X11, o GTK compõe antes dele e o resultado sai certo.

Tabelas lidas pela libxkbcommon 1.13.2 nas 14 sequências do ensaio: pt_BR
acerta 10, en_US acerta 8 e as duas acertam 14 com as seis regras do
`~/.XCompose`.
