# Testes

Máquina virtual `BigWM-Layout-1024`, 28 de dezembro de 2026, português do
Brasil, escala de 100%, tema padrão. "Antes" são os pacotes publicados no
[big-wm] com a versão 1.5.0; "depois", os pacotes locais dos ramos
`janelas-1024`. O executável em uso foi comparado por soma SHA-256 com o do
pacote.

No X11 a posição vem do servidor (`xwininfo` mais a moldura). No Wayland vem da
diferença entre a captura da tela vazia e a captura com a janela. Essa medida não
enxerga o que está atrás de um dock, e por isso cada captura também foi olhada.

## Contagem

| Grupo | X11 1024×786 | X11 1024×768 | Wayland 1024×786 | Wayland 1024×768 | Falhas |
|---|---|---|---|---|---|
| Telas principais | 45 | 45 | 45 | 45 | 0 |
| Telas internas e diálogos | 33 | 32 | 30 | 30 | 0 |
| Com o teclado virtual acoplado | 20 | 20 | 15 | 15 | 0 |

Planejados e executados: 375. Aprovados: 375. No estado publicado, com as mesmas
telas principais, 10 janelas falhavam no X11 e 5 no Wayland, em cada resolução;
16 telas não foram medidas antes.

O repositório keyboard-sun-microsystem-model-type-6 não tem janela: não se aplica.

## Outras verificações

| Verificação | Resultado |
|---|---|
| Troca de resolução com janelas abertas (786, 768, 1920×1080 e volta) | Aprovado: X11 13, Wayland 14 janelas |
| Fonte a 125% | Aprovado: X11 56, Wayland 47 telas |
| Tema escuro | Aprovado: X11 12, Wayland 18 telas |
| Idioma de texto longo (alemão), X11 | Aprovado: 10 telas |
| Duas saídas | Aprovado: 8 programas em cada sessão, com a wlmaker -40 |
| 1920×1080 | Aprovado: X11 12, Wayland 16, com a wlmaker -40 |
| 1366×768 no X11, 1360×768 no Wayland | Aprovado: 12 e 12. A placa virtual não anuncia 1366×768 no Wayland |
| Dock com Abas oculto, reiniciado e sem reserva | Aprovado |
| Teclado virtual aberto, oculto e aberto de novo | Aprovado: a área livre volta |
| Digitação pelo teclado virtual em programa X11 e em programa Wayland | Aprovado: letras, ç, acento, Shift, Ctrl+A e teclado físico em seguida |
| Tela cheia e maximizar | Aprovado |
| Sessão de Recuperação | Aprovado nas duas resoluções |
| Tela de login | Aprovado |
| Live: assistente e Calamares, X11 e Wayland, as duas resoluções | Aprovado, da primeira página a "Concluir" |
| Instalação completa a partir do X11 e do Wayland | Aprovado: o sistema instalado inicia |
| Live no Wayland parada por mais de dez minutos | Aprovado: não trava |
| Computador real | Não testado |

## Testes dos repositórios

| Projeto | Resultado |
|---|---|
| big-wm | 99 aprovados |
| wlmaker | 30 aprovados |
| tabbed-dock | 15 aprovados |
| big-wm-display-resolution | 100 aprovados |
| biglinux-livecd | 214 aprovados, 1 ignorado |
| iso-profiles | 99 aprovados |
| big-wm-fileviewer | unidade 5; interface X11 28; interface Wayland 27 e 1 ignorado |
| big-wm-clock-calendar | 11 aprovados |
| big-keyboard | 8 aprovados; `vpad` falhou uma vez ao abrir o dispositivo virtual e passou nas três repetições |
| wmake-zones | 11 aprovados |
| big-wm-dockapp-center | 5 aprovados |
| big-trust-alt | 277 e 35 aprovados |

## Custo

| Medida | Publicado | Corrigido |
|---|---|---|
| wlmaker parado, 20 s: tempo de CPU | 7 tiques | 7 tiques |
| wlmaker parado, 20 s: vezes que acordou | 480 | 479 |
| wlmaker: memória (PSS) | 19,7 MiB | 20,2 MiB |
| Window Maker parado, 20 s | 1 tique | 0 |
| Dock com Abas parado, 20 s | 3 tiques | 0 |
| Abrir preferências do Dock com Abas | 63 ms | 67 ms |
| Abrir Calendário | 193 ms | 178 ms |
| Abrir Monitores | 467 ms | 430 ms |
| Abrir FileViewer | 252 ms | 241 ms |
| Abrir preferências do wmake-zones | 207 ms | 225 ms |
| Abrir Central de DockApps | 196 ms | 202 ms |

Medidas do wlmaker feitas antes dos patches 0253 e 0254, que não acrescentam
trabalho com a sessão parada.

## Telas principais

| Projeto e tela | Sessão e backend | Resolução | Área útil e moldura | Ação testada | Antes | Depois | Resultado |
|---|---|---|---|---|---|---|---|
| big-wm-tabbed-dock: preferencias | X11, Window Maker | 1024×786 | 896×672; 882×672 em 72,0 | abrir | 64 px sob o Clip, 163 px sob o Dock (1123×599) | inteira | Aprovado |
| big-wm-display-resolution: principal | X11, Window Maker | 1024×786 | 896×672; 878×667 em 73,5 | abrir | 55 px sob o Clip, 55 px sob o Dock (1006×667) | inteira | Aprovado |
| big-wm-fileviewer: principal | X11, Window Maker | 1024×786 | 896×672; 896×449 em 64,115 | abrir | 53 px sob o Clip, 53 px sob o Dock (1002×635) | inteira | Aprovado |
| big-wm-fileviewer: preferencias | X11, Window Maker | 1024×786 | 896×672; 879×655 em 72,12 | abrir | 83 px sob o Dock com Abas (879×755) | inteira | Aprovado |
| big-wm-fileviewer: renomear | X11, Window Maker | 1024×786 | 896×672; 691×449 em 166,115 | abrir | cabia (691×525) | inteira | Aprovado |
| big-wm-clock-calendar: calendario | X11, Window Maker | 1024×786 | 896×672; 896×672 em 64,0 | abrir | 40 px sob o Clip, 66 px sob o Dock (1002×672) | inteira | Aprovado |
| big-wm-clock-calendar: novo-evento | X11, Window Maker | 1024×786 | 896×672; 623×555 em 200,62 | abrir | cabia (604×563) | inteira | Aprovado |
| big-keyboard: ajustes | X11, Window Maker | 1024×786 | 896×672; 862×635 em 81,22 | abrir | 53 px sob o Clip, 53 px sob o Dock (1002×635) | inteira | Aprovado |
| wmake-zones: preferencias | X11, Window Maker | 1024×786 | 896×672; 862×595 em 81,42 | abrir | 39 px sob o Clip, 38 px sob o Dock (973×555) | inteira | Aprovado |
| wmake-zones: editor | X11, Window Maker | 1024×786 | 896×672; 862×595 em 81,42 | abrir | cabia (862×595) | inteira | Aprovado |
| wmake-zones: sobre | X11, Window Maker | 1024×786 | 896×672; 471×422 em 276,128 | abrir | cabia (471×422) | inteira | Aprovado |
| big-recovery: principal | X11, Window Maker | 1024×786 | 896×672; 896×635 em 64,0 | abrir | 53 px sob o Clip, 53 px sob o Dock (1002×635) | inteira | Aprovado |
| big-wm: boas-vindas | X11, Window Maker | 1024×786 | 896×672; 702×635 em 161,22 | abrir | cabia (702×635) | inteira | Aprovado |
| big-wm: sobre | X11, Window Maker | 1024×786 | 896×672; 430×437 em 298,135 | abrir | cabia (430×437) | inteira | Aprovado |
| big-wm: area-de-transferencia | X11, Window Maker | 1024×786 | 896×672; 722×595 em 151,42 | abrir | cabia (722×595) | inteira | Aprovado |
| big-wm: lancador | X11, Window Maker | 1024×786 | 896×672; 622×555 em 202,76 | abrir | cabia (622×555) | inteira | Aprovado |
| big-wm: bloqueio | X11, Window Maker | 1024×786 | 896×672; 781×672 em 64,0 | abrir | 64 px sob o Clip, 188 px sob o Dock, 20 px sob o Dock com Abas (1148×692) | inteira | Aprovado |
| big-wm: dock-ajustes | X11, Window Maker | 1024×786 | 896×672; 422×626 em 301,26 | abrir | cabia (422×630) | inteira | Aprovado |
| big-wm: diagnostico | X11, Window Maker | 1024×786 | 896×672; 762×595 em 131,42 | abrir | cabia (762×595) | inteira | Aprovado |
| big-wm: sair | X11, Window Maker | 1024×786 | 896×672; 380×195 em 323,256 | abrir | cabia (380×195) | inteira | Aprovado |
| big-wm: airplay | X11, Window Maker | 1024×786 | 896×672; 583×217 em 220,231 | abrir | cabia (583×217) | inteira | Aprovado |
| big-wm: scrcpy | X11, Window Maker | 1024×786 | 896×672; 608×308 em 208,185 | abrir | cabia (608×308) | inteira | Aprovado |
| big-wm: wprefs | X11, Window Maker | 1024×786 | 896×672; 522×425 em 251,127 | abrir | cabia (522×425) | inteira | Aprovado |
| big-wm: executar | X11, Window Maker | 1024×786 | 896×672; 545×278 em 240,214 | abrir | cabia (545×278) | inteira | Aprovado |
| big-wm: dockapp-ajustes | X11, Window Maker | 1024×786 | 896×672; 422×146 em 301,266 | abrir | cabia (422×150) | inteira | Aprovado |
| big-wm-dockapp-center: principal | X11, Window Maker | 1024×786 | 896×672; 788×560 em 118,59 | abrir | cabia (788×560) | inteira | Aprovado |
| big-trust-alt: principal | X11, Window Maker | 1024×786 | 896×672; 722×672 em 64,0 | abrir | cabia (722×672) | inteira | Aprovado |
| big-wm-fileviewer: propriedades | X11, Window Maker | 1024×786 | 896×672; 546×486 em 239,96 | abrir | cabia (546×486) | inteira | Aprovado |
| big-keyboard: ajustes-keyboard | X11, Window Maker | 1024×786 | 896×672; 862×635 em 81,22 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-gamepad | X11, Window Maker | 1024×786 | 896×672; 862×635 em 81,22 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-overlay | X11, Window Maker | 1024×786 | 896×672; 862×635 em 81,22 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-remote | X11, Window Maker | 1024×786 | 896×672; 862×635 em 81,22 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-games | X11, Window Maker | 1024×786 | 896×672; 862×635 em 81,22 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-xcloud | X11, Window Maker | 1024×786 | 896×672; 862×635 em 81,22 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-lock | X11, Window Maker | 1024×786 | 896×672; 862×635 em 81,22 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-advanced | X11, Window Maker | 1024×786 | 896×672; 862×635 em 81,22 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-zones | X11, Window Maker | 1024×786 | 896×672; 862×595 em 81,42 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-tiling | X11, Window Maker | 1024×786 | 896×672; 862×595 em 81,42 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-monitors | X11, Window Maker | 1024×786 | 896×672; 862×595 em 81,42 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-appearance | X11, Window Maker | 1024×786 | 896×672; 862×595 em 81,42 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-keys | X11, Window Maker | 1024×786 | 896×672; 862×595 em 81,42 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-rules | X11, Window Maker | 1024×786 | 896×672; 862×595 em 81,42 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-advanced | X11, Window Maker | 1024×786 | 896×672; 862×595 em 81,42 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-scroll | X11, Window Maker | 1024×786 | 896×672; 862×595 em 81,42 | abrir | não medido | inteira | Aprovado |
| big-wm-tabbed-dock: preferencias | X11, Window Maker | 1024×768 | 896×654; 882×654 em 72,0 | abrir | 64 px sob o Clip, 163 px sob o Dock (1123×599) | inteira | Aprovado |
| big-wm-display-resolution: principal | X11, Window Maker | 1024×768 | 896×654; 878×649 em 73,5 | abrir | 55 px sob o Clip, 55 px sob o Dock (1006×649) | inteira | Aprovado |
| big-wm-fileviewer: principal | X11, Window Maker | 1024×768 | 896×654; 896×449 em 64,106 | abrir | 53 px sob o Clip, 53 px sob o Dock (1002×635) | inteira | Aprovado |
| big-wm-fileviewer: preferencias | X11, Window Maker | 1024×768 | 896×654; 879×654 em 72,0 | abrir | 101 px sob o Dock com Abas (879×755) | inteira | Aprovado |
| big-wm-fileviewer: renomear | X11, Window Maker | 1024×768 | 896×654; 691×449 em 166,106 | abrir | cabia (691×525) | inteira | Aprovado |
| big-wm-clock-calendar: calendario | X11, Window Maker | 1024×768 | 896×654; 896×654 em 64,0 | abrir | 40 px sob o Clip, 66 px sob o Dock (1002×654) | inteira | Aprovado |
| big-wm-clock-calendar: novo-evento | X11, Window Maker | 1024×768 | 896×654; 623×555 em 200,53 | abrir | cabia (604×563) | inteira | Aprovado |
| big-keyboard: ajustes | X11, Window Maker | 1024×768 | 896×654; 862×635 em 81,13 | abrir | 53 px sob o Clip, 53 px sob o Dock (1002×635) | inteira | Aprovado |
| wmake-zones: preferencias | X11, Window Maker | 1024×768 | 896×654; 862×595 em 81,33 | abrir | 39 px sob o Clip, 38 px sob o Dock (973×555) | inteira | Aprovado |
| wmake-zones: editor | X11, Window Maker | 1024×768 | 896×654; 862×595 em 81,33 | abrir | cabia (862×595) | inteira | Aprovado |
| wmake-zones: sobre | X11, Window Maker | 1024×768 | 896×654; 471×422 em 276,119 | abrir | cabia (471×422) | inteira | Aprovado |
| big-recovery: principal | X11, Window Maker | 1024×768 | 896×654; 896×635 em 64,0 | abrir | 53 px sob o Clip, 53 px sob o Dock (1002×635) | inteira | Aprovado |
| big-wm: boas-vindas | X11, Window Maker | 1024×768 | 896×654; 702×635 em 161,13 | abrir | cabia (702×635) | inteira | Aprovado |
| big-wm: sobre | X11, Window Maker | 1024×768 | 896×654; 430×437 em 298,126 | abrir | cabia (430×437) | inteira | Aprovado |
| big-wm: area-de-transferencia | X11, Window Maker | 1024×768 | 896×654; 722×595 em 151,33 | abrir | cabia (722×595) | inteira | Aprovado |
| big-wm: lancador | X11, Window Maker | 1024×768 | 896×654; 622×555 em 202,67 | abrir | cabia (622×555) | inteira | Aprovado |
| big-wm: bloqueio | X11, Window Maker | 1024×768 | 896×654; 781×654 em 64,0 | abrir | 64 px sob o Clip, 188 px sob o Dock, 38 px sob o Dock com Abas (1148×692) | inteira | Aprovado |
| big-wm: dock-ajustes | X11, Window Maker | 1024×768 | 896×654; 422×626 em 301,17 | abrir | cabia (422×630) | inteira | Aprovado |
| big-wm: diagnostico | X11, Window Maker | 1024×768 | 896×654; 762×595 em 131,33 | abrir | cabia (762×595) | inteira | Aprovado |
| big-wm: sair | X11, Window Maker | 1024×768 | 896×654; 380×195 em 323,247 | abrir | cabia (380×195) | inteira | Aprovado |
| big-wm: airplay | X11, Window Maker | 1024×768 | 896×654; 583×217 em 220,222 | abrir | cabia (583×217) | inteira | Aprovado |
| big-wm: scrcpy | X11, Window Maker | 1024×768 | 896×654; 608×308 em 208,176 | abrir | cabia (608×308) | inteira | Aprovado |
| big-wm: wprefs | X11, Window Maker | 1024×768 | 896×654; 522×425 em 251,118 | abrir | cabia (522×425) | inteira | Aprovado |
| big-wm: executar | X11, Window Maker | 1024×768 | 896×654; 545×278 em 240,205 | abrir | cabia (545×278) | inteira | Aprovado |
| big-wm: dockapp-ajustes | X11, Window Maker | 1024×768 | 896×654; 422×146 em 301,257 | abrir | cabia (422×150) | inteira | Aprovado |
| big-wm-dockapp-center: principal | X11, Window Maker | 1024×768 | 896×654; 788×560 em 118,50 | abrir | cabia (788×560) | inteira | Aprovado |
| big-trust-alt: principal | X11, Window Maker | 1024×768 | 896×654; 722×654 em 64,0 | abrir | cabia (722×654) | inteira | Aprovado |
| big-wm-fileviewer: propriedades | X11, Window Maker | 1024×768 | 896×654; 546×486 em 239,87 | abrir | cabia (546×486) | inteira | Aprovado |
| big-keyboard: ajustes-keyboard | X11, Window Maker | 1024×768 | 896×654; 862×635 em 81,13 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-gamepad | X11, Window Maker | 1024×768 | 896×654; 862×635 em 81,13 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-overlay | X11, Window Maker | 1024×768 | 896×654; 862×635 em 81,13 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-remote | X11, Window Maker | 1024×768 | 896×654; 862×635 em 81,13 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-games | X11, Window Maker | 1024×768 | 896×654; 862×635 em 81,13 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-xcloud | X11, Window Maker | 1024×768 | 896×654; 862×635 em 81,13 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-lock | X11, Window Maker | 1024×768 | 896×654; 862×635 em 81,13 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-advanced | X11, Window Maker | 1024×768 | 896×654; 862×635 em 81,13 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-zones | X11, Window Maker | 1024×768 | 896×654; 862×595 em 81,33 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-tiling | X11, Window Maker | 1024×768 | 896×654; 862×595 em 81,33 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-monitors | X11, Window Maker | 1024×768 | 896×654; 862×595 em 81,33 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-appearance | X11, Window Maker | 1024×768 | 896×654; 862×595 em 81,33 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-keys | X11, Window Maker | 1024×768 | 896×654; 862×595 em 81,33 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-rules | X11, Window Maker | 1024×768 | 896×654; 862×595 em 81,33 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-advanced | X11, Window Maker | 1024×768 | 896×654; 862×595 em 81,33 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-scroll | X11, Window Maker | 1024×768 | 896×654; 862×595 em 81,33 | abrir | não medido | inteira | Aprovado |
| big-wm-tabbed-dock: preferencias | Wayland, wlmaker | 1024×786 | 896×672; 882×672 em 78,0 | abrir | conteúdo cortado atrás dos docks (896×589) | inteira | Aprovado |
| big-wm-display-resolution: principal | Wayland, wlmaker | 1024×786 | 896×672; 896×672 em 64,0 | abrir | cabia (896×672) | inteira | Aprovado |
| big-wm-fileviewer: principal | Wayland, wlmaker | 1024×786 | 896×672; 896×672 em 64,0 | abrir | cabia (896×633) | inteira | Aprovado |
| big-wm-fileviewer: preferencias | Wayland, wlmaker | 1024×786 | 896×672; 879×653 em 64,0 | abrir | conteúdo cortado atrás dos docks (879×672) | inteira | Aprovado |
| big-wm-fileviewer: renomear | Wayland, wlmaker | 1024×786 | 896×672; 691×447 em 64,0 | abrir | cabia (691×523) | inteira | Aprovado |
| big-wm-clock-calendar: calendario | Wayland, wlmaker | 1024×786 | 896×672; 896×672 em 64,0 | abrir | cabia (896×672) | inteira | Aprovado |
| big-wm-clock-calendar: novo-evento | Wayland, wlmaker | 1024×786 | 896×672; 623×553 em 64,0 | abrir | cabia (604×561) | inteira | Aprovado |
| big-keyboard: ajustes | Wayland, wlmaker | 1024×786 | 896×672; 862×633 em 64,0 | abrir | conteúdo cortado atrás dos docks (896×633) | inteira | Aprovado |
| wmake-zones: preferencias | Wayland, wlmaker | 1024×786 | 896×672; 862×593 em 64,0 | abrir | conteúdo cortado atrás dos docks (896×553) | inteira | Aprovado |
| wmake-zones: editor | Wayland, wlmaker | 1024×786 | 896×672; 862×593 em 64,0 | abrir | cabia (862×593) | inteira | Aprovado |
| wmake-zones: sobre | Wayland, wlmaker | 1024×786 | 896×672; 461×395 em 64,0 | abrir | cabia (461×395) | inteira | Aprovado |
| big-recovery: principal | Wayland, wlmaker | 1024×786 | 896×672; 896×633 em 64,39 | abrir | cabia (896×633) | inteira | Aprovado |
| big-wm: boas-vindas | Wayland, wlmaker | 1024×786 | 896×672; 702×633 em 64,0 | abrir | cabia (702×633) | inteira | Aprovado |
| big-wm: sobre | Wayland, wlmaker | 1024×786 | 896×672; 430×439 em 64,0 | abrir | cabia (430×439) | inteira | Aprovado |
| big-wm: area-de-transferencia | Wayland, wlmaker | 1024×786 | 896×672; 722×593 em 64,0 | abrir | cabia (722×593) | inteira | Aprovado |
| big-wm: lancador | Wayland, wlmaker | 1024×786 | 896×672; 622×553 em 64,0 | abrir | cabia (622×553) | inteira | Aprovado |
| big-wm: bloqueio | Wayland, wlmaker | 1024×786 | 896×672; 781×672 em 179,0 | abrir | conteúdo cortado atrás dos docks (896×672) | inteira | Aprovado |
| big-wm: dock-ajustes | Wayland, wlmaker | 1024×786 | 896×672; 422×624 em 64,0 | abrir | cabia (422×620) | inteira | Aprovado |
| big-wm: diagnostico | Wayland, wlmaker | 1024×786 | 896×672; 762×593 em 64,0 | abrir | cabia (762×593) | inteira | Aprovado |
| big-wm: sair | Wayland, wlmaker | 1024×786 | 896×672; 378×185 em 323,244 | abrir | cabia (378×185) | inteira | Aprovado |
| big-wm: airplay | Wayland, wlmaker | 1024×786 | 896×672; 583×207 em 64,0 | abrir | cabia (583×207) | inteira | Aprovado |
| big-wm: scrcpy | Wayland, wlmaker | 1024×786 | 896×672; 608×332 em 64,0 | abrir | cabia (608×332) | inteira | Aprovado |
| big-wm: wprefs | Wayland, wlmaker | 1024×786 | 896×672; 522×415 em 64,0 | abrir | cabia (522×415) | inteira | Aprovado |
| big-wm: executar | Wayland, wlmaker | 1024×786 | 896×672; 545×276 em 64,0 | abrir | cabia (545×276) | inteira | Aprovado |
| big-wm: dockapp-ajustes | Wayland, wlmaker | 1024×786 | 896×672; 422×144 em 64,0 | abrir | cabia (422×140) | inteira | Aprovado |
| big-wm-dockapp-center: principal | Wayland, wlmaker | 1024×786 | 896×672; 788×558 em 64,0 | abrir | cabia (787×558) | inteira | Aprovado |
| big-trust-alt: principal | Wayland, wlmaker | 1024×786 | 896×672; 722×672 em 238,0 | abrir | cabia (722×672) | inteira | Aprovado |
| big-wm-fileviewer: propriedades | Wayland, wlmaker | 1024×786 | 896×672; 546×484 em 64,0 | abrir | cabia (546×484) | inteira | Aprovado |
| big-keyboard: ajustes-keyboard | Wayland, wlmaker | 1024×786 | 896×672; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-gamepad | Wayland, wlmaker | 1024×786 | 896×672; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-overlay | Wayland, wlmaker | 1024×786 | 896×672; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-remote | Wayland, wlmaker | 1024×786 | 896×672; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-games | Wayland, wlmaker | 1024×786 | 896×672; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-xcloud | Wayland, wlmaker | 1024×786 | 896×672; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-lock | Wayland, wlmaker | 1024×786 | 896×672; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-advanced | Wayland, wlmaker | 1024×786 | 896×672; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-zones | Wayland, wlmaker | 1024×786 | 896×672; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-tiling | Wayland, wlmaker | 1024×786 | 896×672; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-monitors | Wayland, wlmaker | 1024×786 | 896×672; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-appearance | Wayland, wlmaker | 1024×786 | 896×672; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-keys | Wayland, wlmaker | 1024×786 | 896×672; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-rules | Wayland, wlmaker | 1024×786 | 896×672; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-advanced | Wayland, wlmaker | 1024×786 | 896×672; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-scroll | Wayland, wlmaker | 1024×786 | 896×672; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-wm: notificacoes | Wayland, wlmaker | 1024×786 | 896×672; 428×254 em 520,12 | abrir | cabia (428×214) | inteira | Aprovado |
| big-wm-tabbed-dock: preferencias | Wayland, wlmaker | 1024×768 | 896×654; 882×654 em 78,0 | abrir | conteúdo cortado atrás dos docks (896×589) | inteira | Aprovado |
| big-wm-display-resolution: principal | Wayland, wlmaker | 1024×768 | 896×654; 896×654 em 64,0 | abrir | cabia (896×654) | inteira | Aprovado |
| big-wm-fileviewer: principal | Wayland, wlmaker | 1024×768 | 896×654; 896×654 em 64,0 | abrir | cabia (896×633) | inteira | Aprovado |
| big-wm-fileviewer: preferencias | Wayland, wlmaker | 1024×768 | 896×654; 879×653 em 64,0 | abrir | conteúdo cortado atrás dos docks (879×654) | inteira | Aprovado |
| big-wm-fileviewer: renomear | Wayland, wlmaker | 1024×768 | 896×654; 691×447 em 64,0 | abrir | cabia (691×523) | inteira | Aprovado |
| big-wm-clock-calendar: calendario | Wayland, wlmaker | 1024×768 | 896×654; 896×654 em 64,0 | abrir | cabia (896×654) | inteira | Aprovado |
| big-wm-clock-calendar: novo-evento | Wayland, wlmaker | 1024×768 | 896×654; 623×553 em 64,0 | abrir | cabia (604×561) | inteira | Aprovado |
| big-keyboard: ajustes | Wayland, wlmaker | 1024×768 | 896×654; 862×633 em 64,0 | abrir | conteúdo cortado atrás dos docks (896×633) | inteira | Aprovado |
| wmake-zones: preferencias | Wayland, wlmaker | 1024×768 | 896×654; 862×593 em 64,0 | abrir | conteúdo cortado atrás dos docks (896×553) | inteira | Aprovado |
| wmake-zones: editor | Wayland, wlmaker | 1024×768 | 896×654; 862×593 em 64,0 | abrir | cabia (862×593) | inteira | Aprovado |
| wmake-zones: sobre | Wayland, wlmaker | 1024×768 | 896×654; 461×395 em 64,0 | abrir | cabia (461×395) | inteira | Aprovado |
| big-recovery: principal | Wayland, wlmaker | 1024×768 | 896×654; 896×633 em 64,21 | abrir | cabia (896×633) | inteira | Aprovado |
| big-wm: boas-vindas | Wayland, wlmaker | 1024×768 | 896×654; 702×633 em 64,0 | abrir | cabia (702×633) | inteira | Aprovado |
| big-wm: sobre | Wayland, wlmaker | 1024×768 | 896×654; 430×439 em 64,0 | abrir | cabia (430×439) | inteira | Aprovado |
| big-wm: area-de-transferencia | Wayland, wlmaker | 1024×768 | 896×654; 722×593 em 64,0 | abrir | cabia (722×593) | inteira | Aprovado |
| big-wm: lancador | Wayland, wlmaker | 1024×768 | 896×654; 622×553 em 64,0 | abrir | cabia (622×553) | inteira | Aprovado |
| big-wm: bloqueio | Wayland, wlmaker | 1024×768 | 896×654; 781×654 em 179,0 | abrir | conteúdo cortado atrás dos docks (896×654) | inteira | Aprovado |
| big-wm: dock-ajustes | Wayland, wlmaker | 1024×768 | 896×654; 422×624 em 64,0 | abrir | cabia (422×620) | inteira | Aprovado |
| big-wm: diagnostico | Wayland, wlmaker | 1024×768 | 896×654; 762×593 em 64,0 | abrir | cabia (762×593) | inteira | Aprovado |
| big-wm: sair | Wayland, wlmaker | 1024×768 | 896×654; 378×185 em 323,235 | abrir | cabia (378×185) | inteira | Aprovado |
| big-wm: airplay | Wayland, wlmaker | 1024×768 | 896×654; 583×207 em 64,0 | abrir | cabia (583×207) | inteira | Aprovado |
| big-wm: scrcpy | Wayland, wlmaker | 1024×768 | 896×654; 608×332 em 64,0 | abrir | cabia (608×332) | inteira | Aprovado |
| big-wm: wprefs | Wayland, wlmaker | 1024×768 | 896×654; 522×415 em 64,0 | abrir | cabia (522×415) | inteira | Aprovado |
| big-wm: executar | Wayland, wlmaker | 1024×768 | 896×654; 545×276 em 64,0 | abrir | cabia (545×276) | inteira | Aprovado |
| big-wm: dockapp-ajustes | Wayland, wlmaker | 1024×768 | 896×654; 422×144 em 64,0 | abrir | cabia (422×140) | inteira | Aprovado |
| big-wm-dockapp-center: principal | Wayland, wlmaker | 1024×768 | 896×654; 788×558 em 64,0 | abrir | cabia (787×558) | inteira | Aprovado |
| big-trust-alt: principal | Wayland, wlmaker | 1024×768 | 896×654; 722×654 em 238,0 | abrir | cabia (722×654) | inteira | Aprovado |
| big-wm-fileviewer: propriedades | Wayland, wlmaker | 1024×768 | 896×654; 546×484 em 64,0 | abrir | cabia (546×484) | inteira | Aprovado |
| big-keyboard: ajustes-keyboard | Wayland, wlmaker | 1024×768 | 896×654; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-gamepad | Wayland, wlmaker | 1024×768 | 896×654; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-overlay | Wayland, wlmaker | 1024×768 | 896×654; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-remote | Wayland, wlmaker | 1024×768 | 896×654; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-games | Wayland, wlmaker | 1024×768 | 896×654; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-xcloud | Wayland, wlmaker | 1024×768 | 896×654; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-lock | Wayland, wlmaker | 1024×768 | 896×654; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-keyboard: ajustes-advanced | Wayland, wlmaker | 1024×768 | 896×654; 862×633 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-zones | Wayland, wlmaker | 1024×768 | 896×654; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-tiling | Wayland, wlmaker | 1024×768 | 896×654; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-monitors | Wayland, wlmaker | 1024×768 | 896×654; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-appearance | Wayland, wlmaker | 1024×768 | 896×654; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-keys | Wayland, wlmaker | 1024×768 | 896×654; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-rules | Wayland, wlmaker | 1024×768 | 896×654; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-advanced | Wayland, wlmaker | 1024×768 | 896×654; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| wmake-zones: pref-scroll | Wayland, wlmaker | 1024×768 | 896×654; 862×593 em 64,0 | abrir | não medido | inteira | Aprovado |
| big-wm: notificacoes | Wayland, wlmaker | 1024×768 | 896×654; 428×254 em 520,12 | abrir | cabia (428×214) | inteira | Aprovado |
| big-wm: notificacoes | X11, Window Maker | 1024×786 | 896×672; conferida na imagem | abrir | não medido | inteira | Aprovado |
| big-wm: notificacoes | X11, Window Maker | 1024×768 | 896×654; conferida na imagem | abrir | não medido | inteira | Aprovado |

## Telas internas e diálogos

| Projeto e tela | Sessão e backend | Resolução | Área útil e moldura | Ação testada | Depois | Resultado |
|---|---|---|---|---|---|---|
| big-wm-fileviewer: pref-lateral | X11, Window Maker | 1024×786 | 896×672; 879×655 em 72,12 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-comportamento | X11, Window Maker | 1024×786 | 896×672; 879×655 em 72,12 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-avancado | X11, Window Maker | 1024×786 | 896×672; 879×655 em 72,12 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-atalhos | X11, Window Maker | 1024×786 | 896×672; 879×655 em 72,12 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: detalhes | X11, Window Maker | 1024×786 | 896×672; 644×460 em 190,109 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: mapa | X11, Window Maker | 1024×786 | 896×672; 788×560 em 118,59 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: mais | X11, Window Maker | 1024×786 | 896×672; 788×560 em 118,59 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: configurar | X11, Window Maker | 1024×786 | 896×672; 896×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: desinstalar | X11, Window Maker | 1024×786 | 896×672; 788×560 em 118,59 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-display-resolution: inatividade | X11, Window Maker | 1024×786 | 896×672; 878×667 em 73,5 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-display-resolution: sobre | X11, Window Maker | 1024×786 | 896×672; 555×422 em 234,127 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-display-resolution: salvar-como | X11, Window Maker | 1024×786 | 896×672; 220×144 em 402,266 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: menu | X11, Window Maker | 1024×786 | 896×672; 722×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: procurar | X11, Window Maker | 1024×786 | 896×672; 722×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: escolher | X11, Window Maker | 1024×786 | 896×672; 896×654 em 64,9 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm: clipboard-prefs | X11, Window Maker | 1024×786 | 896×672; 536×492 em 244,93 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: contas | X11, Window Maker | 1024×786 | 896×672; 562×495 em 231,88 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: menu | X11, Window Maker | 1024×786 | 896×672; 896×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-tabbed-dock: preferencias | X11, Window Maker | 1024×786 | 896×672; 882×672 em 72,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: tela | X11, Window Maker | 1024×786 | 896×672; 896×635 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: area-de-trabalho | X11, Window Maker | 1024×786 | 896×672; 896×635 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: voltar | X11, Window Maker | 1024×786 | 896×672; 896×635 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: ajuda | X11, Window Maker | 1024×786 | 896×672; 896×635 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: espaco | X11, Window Maker | 1024×786 | 896×672; 896×635 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: programas | X11, Window Maker | 1024×786 | 896×672; 896×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: drivers | X11, Window Maker | 1024×786 | 896×672; 896×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: informacoes | X11, Window Maker | 1024×786 | 896×672; 896×654 em 64,12 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: popup | X11, Window Maker | 1024×786 | 896×672; conferida na imagem | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: preferencias | X11, Window Maker | 1024×786 | 896×672; 642×610 em 191,34 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: historico | X11, Window Maker | 1024×786 | 896×672; 722×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: sobre | X11, Window Maker | 1024×786 | 896×672; 362×639 em 331,20 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: importar-escolher | X11, Window Maker | 1024×786 | 896×672; 896×654 em 64,9 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: exportar | X11, Window Maker | 1024×786 | 896×672; 205×131 em 409,270 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-lateral | X11, Window Maker | 1024×768 | 896×654; 879×654 em 72,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-comportamento | X11, Window Maker | 1024×768 | 896×654; 879×654 em 72,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-avancado | X11, Window Maker | 1024×768 | 896×654; 879×654 em 72,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-atalhos | X11, Window Maker | 1024×768 | 896×654; 879×654 em 72,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: detalhes | X11, Window Maker | 1024×768 | 896×654; 644×460 em 190,100 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: mapa | X11, Window Maker | 1024×768 | 896×654; 788×560 em 118,50 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: mais | X11, Window Maker | 1024×768 | 896×654; 788×560 em 118,50 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: configurar | X11, Window Maker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: desinstalar | X11, Window Maker | 1024×768 | 896×654; 788×560 em 118,50 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-display-resolution: inatividade | X11, Window Maker | 1024×768 | 896×654; 878×649 em 73,5 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-display-resolution: sobre | X11, Window Maker | 1024×768 | 896×654; 555×422 em 234,118 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-display-resolution: salvar-como | X11, Window Maker | 1024×768 | 896×654; 220×144 em 402,257 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: menu | X11, Window Maker | 1024×768 | 896×654; 722×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: procurar | X11, Window Maker | 1024×768 | 896×654; 722×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: escolher | X11, Window Maker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: area-de-trabalho | X11, Window Maker | 1024×768 | 896×654; 896×635 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: tela | X11, Window Maker | 1024×768 | 896×654; 896×635 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: voltar | X11, Window Maker | 1024×768 | 896×654; 896×635 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: ajuda | X11, Window Maker | 1024×768 | 896×654; 896×635 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: espaco | X11, Window Maker | 1024×768 | 896×654; 896×635 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: drivers | X11, Window Maker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm: clipboard-prefs | X11, Window Maker | 1024×768 | 896×654; 536×492 em 244,84 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: programas | X11, Window Maker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: informacoes | X11, Window Maker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: menu | X11, Window Maker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: popup | X11, Window Maker | 1024×768 | 896×654; conferida na imagem | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: contas | X11, Window Maker | 1024×768 | 896×654; 562×495 em 231,79 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: preferencias | X11, Window Maker | 1024×768 | 896×654; 642×610 em 191,25 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: historico | X11, Window Maker | 1024×768 | 896×654; 722×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: sobre | X11, Window Maker | 1024×768 | 896×654; 362×639 em 331,11 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: importar-escolher | X11, Window Maker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: exportar | X11, Window Maker | 1024×768 | 896×654; 205×131 em 409,261 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-lateral | Wayland, wlmaker | 1024×786 | 896×672; 879×653 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-comportamento | Wayland, wlmaker | 1024×786 | 896×672; 879×653 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-avancado | Wayland, wlmaker | 1024×786 | 896×672; 879×653 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-atalhos | Wayland, wlmaker | 1024×786 | 896×672; 879×653 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: detalhes | Wayland, wlmaker | 1024×786 | 896×672; 788×558 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: mapa | Wayland, wlmaker | 1024×786 | 896×672; 788×558 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: mais | Wayland, wlmaker | 1024×786 | 896×672; 788×558 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: configurar | Wayland, wlmaker | 1024×786 | 896×672; 896×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: desinstalar | Wayland, wlmaker | 1024×786 | 896×672; 788×558 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-display-resolution: inatividade | Wayland, wlmaker | 1024×786 | 896×672; 896×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-display-resolution: sobre | Wayland, wlmaker | 1024×786 | 896×672; 896×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-display-resolution: salvar-como | Wayland, wlmaker | 1024×786 | 896×672; 896×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: menu | Wayland, wlmaker | 1024×786 | 896×672; 722×672 em 88,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: procurar | Wayland, wlmaker | 1024×786 | 896×672; 722×672 em 208,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: escolher | Wayland, wlmaker | 1024×786 | 896×672; 896×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: area-de-trabalho | Wayland, wlmaker | 1024×786 | 896×672; 896×633 em 64,39 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: tela | Wayland, wlmaker | 1024×786 | 896×672; 896×633 em 64,39 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: voltar | Wayland, wlmaker | 1024×786 | 896×672; 896×633 em 64,39 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: ajuda | Wayland, wlmaker | 1024×786 | 896×672; 896×633 em 64,39 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: espaco | Wayland, wlmaker | 1024×786 | 896×672; 896×633 em 64,39 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: drivers | Wayland, wlmaker | 1024×786 | 896×672; 896×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm: clipboard-prefs | Wayland, wlmaker | 1024×786 | 896×672; 722×593 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: contas | Wayland, wlmaker | 1024×786 | 896×672; 896×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: preferencias | Wayland, wlmaker | 1024×786 | 896×672; 722×672 em 136,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: historico | Wayland, wlmaker | 1024×786 | 896×672; 722×672 em 160,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: sobre | Wayland, wlmaker | 1024×786 | 896×672; 722×672 em 184,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: programas | Wayland, wlmaker | 1024×786 | 896×672; 896×652 em 64,20 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: informacoes | Wayland, wlmaker | 1024×786 | 896×672; 896×652 em 64,20 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: importar-escolher | Wayland, wlmaker | 1024×786 | 896×672; 896×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: exportar | Wayland, wlmaker | 1024×786 | 896×672; 896×672 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-lateral | Wayland, wlmaker | 1024×768 | 896×654; 879×653 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-comportamento | Wayland, wlmaker | 1024×768 | 896×654; 879×653 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-avancado | Wayland, wlmaker | 1024×768 | 896×654; 879×653 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-fileviewer: pref-atalhos | Wayland, wlmaker | 1024×768 | 896×654; 879×653 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: detalhes | Wayland, wlmaker | 1024×768 | 896×654; 788×558 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: mapa | Wayland, wlmaker | 1024×768 | 896×654; 788×558 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: mais | Wayland, wlmaker | 1024×768 | 896×654; 788×558 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: configurar | Wayland, wlmaker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-dockapp-center: desinstalar | Wayland, wlmaker | 1024×768 | 896×654; 788×558 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-display-resolution: inatividade | Wayland, wlmaker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-display-resolution: sobre | Wayland, wlmaker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-display-resolution: salvar-como | Wayland, wlmaker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: menu | Wayland, wlmaker | 1024×768 | 896×654; 722×654 em 208,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: procurar | Wayland, wlmaker | 1024×768 | 896×654; 722×654 em 208,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: escolher | Wayland, wlmaker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: area-de-trabalho | Wayland, wlmaker | 1024×768 | 896×654; 896×633 em 64,21 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: tela | Wayland, wlmaker | 1024×768 | 896×654; 896×633 em 64,21 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: voltar | Wayland, wlmaker | 1024×768 | 896×654; 896×633 em 64,21 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: ajuda | Wayland, wlmaker | 1024×768 | 896×654; 896×633 em 64,21 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: espaco | Wayland, wlmaker | 1024×768 | 896×654; 896×633 em 64,21 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: drivers | Wayland, wlmaker | 1024×768 | 896×654; 896×633 em 64,21 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm: clipboard-prefs | Wayland, wlmaker | 1024×768 | 896×654; 722×593 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: contas | Wayland, wlmaker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: preferencias | Wayland, wlmaker | 1024×768 | 896×654; 722×654 em 232,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: historico | Wayland, wlmaker | 1024×768 | 896×654; 722×654 em 238,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-trust-alt: sobre | Wayland, wlmaker | 1024×768 | 896×654; 722×654 em 238,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: programas | Wayland, wlmaker | 1024×768 | 896×654; 896×652 em 64,2 | abrir pelo próprio programa | inteira | Aprovado |
| big-recovery: informacoes | Wayland, wlmaker | 1024×768 | 896×654; 896×652 em 64,2 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: importar-escolher | Wayland, wlmaker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |
| big-wm-clock-calendar: exportar | Wayland, wlmaker | 1024×768 | 896×654; 896×654 em 64,0 | abrir pelo próprio programa | inteira | Aprovado |

## Teclado virtual acoplado

| Projeto e tela | Sessão e backend | Resolução | Área útil e moldura | Ação testada | Depois | Resultado |
|---|---|---|---|---|---|---|
| big-wm-tabbed-dock: preferencias | X11, Window Maker | 1024×786 | 896×462; 882×462 em 72,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-display-resolution: principal | X11, Window Maker | 1024×786 | 896×462; 878×457 em 73,5 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-fileviewer: principal | X11, Window Maker | 1024×786 | 896×462; 831×351 em 96,59 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-fileviewer: preferencias | X11, Window Maker | 1024×786 | 896×462; 879×462 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-fileviewer: renomear | X11, Window Maker | 1024×786 | 896×462; 691×449 em 166,10 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-clock-calendar: novo-evento | X11, Window Maker | 1024×786 | 896×462; 623×462 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-keyboard: ajustes | X11, Window Maker | 1024×786 | 896×462; 862×462 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| wmake-zones: preferencias | X11, Window Maker | 1024×786 | 896×462; 862×462 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| wmake-zones: editor | X11, Window Maker | 1024×786 | 896×462; 862×462 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| wmake-zones: sobre | X11, Window Maker | 1024×786 | 896×462; 471×422 em 276,23 | abrir com o teclado na tela | inteira | Aprovado |
| big-recovery: principal | X11, Window Maker | 1024×786 | 896×462; 896×462 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: boas-vindas | X11, Window Maker | 1024×786 | 896×462; 702×449 em 161,10 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: sobre | X11, Window Maker | 1024×786 | 896×462; 430×437 em 298,25 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: bloqueio | X11, Window Maker | 1024×786 | 896×462; 781×462 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: dock-ajustes | X11, Window Maker | 1024×786 | 896×462; 422×462 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: sair | X11, Window Maker | 1024×786 | 896×462; 380×195 em 323,151 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: executar | X11, Window Maker | 1024×786 | 896×462; 545×278 em 240,109 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: dockapp-ajustes | X11, Window Maker | 1024×786 | 896×462; 422×146 em 301,161 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-dockapp-center: principal | X11, Window Maker | 1024×786 | 896×462; 788×462 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-trust-alt: principal | X11, Window Maker | 1024×786 | 896×462; 722×462 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-tabbed-dock: preferencias | X11, Window Maker | 1024×768 | 896×449; 882×449 em 72,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-display-resolution: principal | X11, Window Maker | 1024×768 | 896×449; 878×444 em 73,5 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-fileviewer: principal | X11, Window Maker | 1024×768 | 896×449; 896×449 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-fileviewer: preferencias | X11, Window Maker | 1024×768 | 896×449; 879×449 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-fileviewer: renomear | X11, Window Maker | 1024×768 | 896×449; 691×449 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-clock-calendar: novo-evento | X11, Window Maker | 1024×768 | 896×449; 623×449 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-keyboard: ajustes | X11, Window Maker | 1024×768 | 896×449; 862×449 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| wmake-zones: preferencias | X11, Window Maker | 1024×768 | 896×449; 862×449 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| wmake-zones: editor | X11, Window Maker | 1024×768 | 896×449; 862×449 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| wmake-zones: sobre | X11, Window Maker | 1024×768 | 896×449; 471×422 em 276,17 | abrir com o teclado na tela | inteira | Aprovado |
| big-recovery: principal | X11, Window Maker | 1024×768 | 896×449; 896×449 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: boas-vindas | X11, Window Maker | 1024×768 | 896×449; 702×436 em 161,10 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: sobre | X11, Window Maker | 1024×768 | 896×449; 430×437 em 298,12 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: bloqueio | X11, Window Maker | 1024×768 | 896×449; 781×449 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: dock-ajustes | X11, Window Maker | 1024×768 | 896×449; 422×449 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: sair | X11, Window Maker | 1024×768 | 896×449; 380×195 em 323,144 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: executar | X11, Window Maker | 1024×768 | 896×449; 545×278 em 240,103 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: dockapp-ajustes | X11, Window Maker | 1024×768 | 896×449; 422×146 em 301,155 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-dockapp-center: principal | X11, Window Maker | 1024×768 | 896×449; 788×449 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-trust-alt: principal | X11, Window Maker | 1024×768 | 896×449; 722×449 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-tabbed-dock: preferencias | Wayland, wlmaker | 1024×786 | 896×462; 882×462 em 78,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-display-resolution: principal | Wayland, wlmaker | 1024×786 | 896×462; 896×462 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-fileviewer: principal | Wayland, wlmaker | 1024×786 | 896×462; 831×348 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-fileviewer: preferencias | Wayland, wlmaker | 1024×786 | 896×462; 879×462 em 81,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-clock-calendar: calendario | Wayland, wlmaker | 1024×786 | 896×462; 896×462 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-clock-calendar: novo-evento | Wayland, wlmaker | 1024×786 | 896×462; 623×462 em 184,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-keyboard: ajustes | Wayland, wlmaker | 1024×786 | 896×462; 862×462 em 98,0 | abrir com o teclado na tela | inteira | Aprovado |
| wmake-zones: preferencias | Wayland, wlmaker | 1024×786 | 896×462; 862×462 em 98,0 | abrir com o teclado na tela | inteira | Aprovado |
| wmake-zones: editor | Wayland, wlmaker | 1024×786 | 896×462; 862×462 em 98,0 | abrir com o teclado na tela | inteira | Aprovado |
| wmake-zones: sobre | Wayland, wlmaker | 1024×786 | 896×462; 461×395 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-recovery: principal | Wayland, wlmaker | 1024×786 | 896×462; 896×462 em 64,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: bloqueio | Wayland, wlmaker | 1024×786 | 896×462; 781×462 em 179,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-dockapp-center: principal | Wayland, wlmaker | 1024×786 | 896×462; 788×462 em 172,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-trust-alt: principal | Wayland, wlmaker | 1024×786 | 896×462; 722×462 em 238,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-fileviewer: propriedades | Wayland, wlmaker | 1024×786 | 896×462; 546×462 em 376,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-tabbed-dock: preferencias | Wayland, wlmaker | 1024×768 | 896×449; 831×335 em 129,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-display-resolution: principal | Wayland, wlmaker | 1024×768 | 896×449; 831×335 em 129,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-fileviewer: principal | Wayland, wlmaker | 1024×768 | 896×449; 831×335 em 129,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-fileviewer: preferencias | Wayland, wlmaker | 1024×768 | 896×449; 831×335 em 129,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-clock-calendar: calendario | Wayland, wlmaker | 1024×768 | 896×449; 831×335 em 129,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-clock-calendar: novo-evento | Wayland, wlmaker | 1024×768 | 896×449; 623×335 em 273,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-keyboard: ajustes | Wayland, wlmaker | 1024×768 | 896×449; 831×335 em 129,0 | abrir com o teclado na tela | inteira | Aprovado |
| wmake-zones: preferencias | Wayland, wlmaker | 1024×768 | 896×449; 831×335 em 129,0 | abrir com o teclado na tela | inteira | Aprovado |
| wmake-zones: editor | Wayland, wlmaker | 1024×768 | 896×449; 831×335 em 129,0 | abrir com o teclado na tela | inteira | Aprovado |
| wmake-zones: sobre | Wayland, wlmaker | 1024×768 | 896×449; 461×335 em 369,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-recovery: principal | Wayland, wlmaker | 1024×768 | 896×449; 831×335 em 129,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm: bloqueio | Wayland, wlmaker | 1024×768 | 896×449; 781×335 em 153,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-dockapp-center: principal | Wayland, wlmaker | 1024×768 | 896×449; 788×335 em 172,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-trust-alt: principal | Wayland, wlmaker | 1024×768 | 896×449; 722×335 em 201,0 | abrir com o teclado na tela | inteira | Aprovado |
| big-wm-fileviewer: propriedades | Wayland, wlmaker | 1024×768 | 896×449; 546×335 em 225,0 | abrir com o teclado na tela | inteira | Aprovado |
