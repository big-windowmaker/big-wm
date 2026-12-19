# Sun Type 6 USB: validação

Dezembro de 2026. O que foi testado, como, e o que ainda depende das mãos no
teclado.

As sessões receberam eventos com os mesmos códigos que o kernel declara para
cada tecla. O resultado mostra que os programas respondem certo a esses
códigos. Todas as teclas do ensaio já foram apertadas no teclado real,
isoladas da sessão e com a lua protegida: os códigos batem com os
declarados, e a lua envia o `70066`. Segurada 1,8 s, ela gerou 42 repetições
do kernel, que o bloqueio já ignora (um bloqueador só nos ensaios). O que as
teclas fazem numa sessão com os pacotes instalados, e as luzes, falta
conferir no [roteiro](#roteiro-com-o-teclado).

## Tipos de evidência

| Sigla | O que é |
|---|---|
| **M** | Lido do teclado conectado: mapa do kernel, `udev`, descritores USB. Sem apertar tecla |
| **S** | Evento simulado: teclado virtual num wlmaker aninhado, ou XTest num Xvfb com Window Maker. Programas, atalhos e perfil são os reais; volume, notificação e monitor são de mentira |
| **R** | Equipamento real: o monitor VGA da estação por DDC/CI |
| **F** | Tecla física, lida com o teclado tomado por um programa de captura (`EVIOCGRAB`): nada chegou à sessão. Só os códigos das teclas do ensaio foram registrados |

As sessões simuladas usaram os pacotes já corrigidos e uma cópia do perfil
em uso na estação, migrada pelo `big-wm-keyboard migrate`.

## Resultado por tecla

Sessões: **W** = cliente Wayland, **XW** = XWayland, **X** = Window Maker
(X11). "Evento observado" é o código lido do teclado (M) e depois simulado
(S). A coluna Físico vale para todas as sessões.

| Tecla | Evento observado | Resultado esperado | Resultado obtido | Sessão | Evidência | Simulado | Físico |
|---|---|---|---|---|---|---|---|
| Help | 70075, `KEY_HELP` | F1; na área de trabalho, os atalhos | Abre os atalhos do Big WindowMaker | W, X | M, S, F | aprovado | código confirmado; ação pendente |
| Stop | 70078, `KEY_STOP` | Esc | Esc no terminal | W, XW, X | M, S, F | aprovado | código confirmado; ação pendente |
| Again | 70079, `KEY_AGAIN` | Refazer | Refaz no GTK 4, Qt 6, Firefox, VSCodium e Thunar; nada no terminal | W, XW, X | M, S, F | aprovado | código confirmado; ação pendente |
| Props | 70076, `KEY_PROPS` | Propriedades do item; na área de trabalho, as preferências | Diálogo do arquivo no Thunar; Preferências na área de trabalho | W, X | M, S, F | aprovado | código confirmado; ação pendente |
| Undo | 7007a, `KEY_UNDO` | Desfazer, sem suspender o terminal | Desfaz nos mesmos programas; o processo do terminal continua | W, XW, X | M, S, F | aprovado, menos o terminal embutido do VSCodium | código confirmado; ação pendente |
| Front | 70077, `KEY_FRONT` | Alterna frente e fundo | Alterna a cada toque | W, X | M, S, F | aprovado | código confirmado; ação pendente |
| Copy | 7007c, `KEY_COPY` | Copiar; nunca interromper | Copia; nenhum SIGINT no foot e no xterm, também com Num Lock e Caps Lock | W, XW, X | M, S, F | aprovado | código confirmado; ação pendente |
| Open | 70074, `KEY_OPEN` | Abrir; na área de trabalho, a pasta pessoal | Abre o arquivo selecionado no Thunar e a pasta pessoal | W, X | M, S, F | aprovado | código confirmado; ação pendente |
| Paste | 7007d, `KEY_PASTE` | Colar | Cola texto e arquivos | W, XW, X | M, S, F | aprovado | código confirmado; ação pendente |
| Find | 7007e, `KEY_FIND` | Localizar | Abre a busca no Thunar e no Firefox | W, X | M, S, F | aprovado | código confirmado; ação pendente |
| Cut | 7007b, `KEY_CUT` | Recortar | Recorta texto e arquivos; nada no terminal | W, XW, X | M, S, F | aprovado | código confirmado; ação pendente |
| Compose | 70065, `KEY_COMPOSE` | `Multi_key` só neste teclado | Compose, vírgula, c = ç; as outras sequências do `~/.XCompose` também | W, XW, X | M, S, F | aprovado | código confirmado; ação pendente |
| Mudo | 7007f, `KEY_MUTE` | Alterna uma vez por toque | Uma vez, mesmo segurado; com aviso | W, X | M, S, F | aprovado | código confirmado; ação pendente |
| Volume + e − | 70080, 70081 | 5% por passo, até 100% | 5% por passo; repete ao segurar e para ao soltar | W, X | M, S, F | aprovado | código confirmado; ação pendente |
| Shift + volume | os mesmos | Brilho 5%, volume igual | Só o brilho muda. Monitor real: 148 → 156 → 148, cerca de 0,3 s por passo | W, X | M, S, R, F | aprovado | código confirmado; ação pendente |
| Shift + Mudo | o mesmo | Abre Monitores, sem mudar o som | Abre Monitores; som igual | W, X | M, S, F | aprovado | código confirmado; ação pendente |
| Lua | 70066, `KEY_POWER`; com a regra, `KEY_COFFEE` | Bloqueia uma vez, sem energia e sem tecla para o programa | Curta, dupla, longa e com Shift: um bloqueador. O programa recebe 0 bytes | W, X | M, S, F | aprovado | código confirmado; ação pendente |
| Losangos (Super) | 700e3, 700e7, `KEY_LEFTMETA`, `KEY_RIGHTMETA` | Os dois iguais; Super+L bloqueia | Super+E pelos dois lados; Super+L bloqueia | W, X | S, F | aprovado | código confirmado; ação pendente |
| Print | `KEY_SYSRQ` | Captura da tela; com Shift, da área | As duas | W, X | S | aprovado | pendente |
| Teclado numérico, Num, Caps | os comuns | Números e setas; atalhos continuam | Alternam certo; Copy continua copiando com as travas ligadas | W, X | S | aprovado | pendente |
| Scroll Lock, Pause | os comuns | Não atrapalham a digitação | A letra seguinte chega certa | W | S | aprovado | pendente |
| LEDs | `0x1f` declarado | Num, Caps, Scroll e Compose acendem | Não dá para simular | nenhuma | M | não se aplica | pendente |

## Acentos

Frase digitada tecla a tecla no layout `us(intl)`:
`Ação, açúcar, coração, maçã, São João, Ç, café, avô, você, à, ü, €`, e
depois `"'\[]{}` com os acentos seguidos de espaço.

| Programa | Wayland | XWayland | X11 |
|---|---|---|---|
| GTK 3 | aprovado | aprovado | aprovado |
| GTK 4 | aprovado | não se aplica | aprovado |
| Qt 6 | aprovado | aprovado | aprovado |
| Firefox | aprovado | aprovado | aprovado |
| VSCodium (Chromium) | aprovado; antes, **ć** | aprovado; antes, **ć** | aprovado |

O ciclo digitar, recortar, colar, desfazer, refazer e copiar passou nos
mesmos programas. O GTK 3 é a exceção: o campo de texto dele não tem
desfazer.

Um segundo teclado ABNT2 virtual, usado ao mesmo tempo no Wayland e no
XWayland, escreveu a mesma frase com o layout dele. O € é a exceção: no ABNT2,
AltGr+E faz `°`, o que mostra que as opções do Sun não passam para os outros.

## Bloqueio

| Caso | Resultado | Evidência |
|---|---|---|
| Wayland, gtklock real, um e dois monitores | As duas saídas cobertas, um bloqueador | S |
| X11, xsecurelock real | Um bloqueador, tela de senha na frente | S |
| Teclas com a tela bloqueada | O programa não recebe nada; o volume continua | S |
| Bloqueador que falha | Erro, aviso "A tela não foi bloqueada", nada de energia | S |
| Outra sessão da mesma conta já bloqueada | Não conta como bloqueada | S |
| Desbloqueio com a senha | Não testado: exige a senha do usuário | pendente |

## Perfil e instalação

| Caso | Resultado |
|---|---|
| Migrar a cópia do perfil em uso | Só as teclas novas entram; atalhos próprios ficam |
| Migrar outra vez | Nada muda |
| `undo` | Os arquivos voltam idênticos aos originais |
| Sincronização do WPrefs depois | Nada muda |
| wlmaker antigo com o perfil novo | As teclas saem, a sessão abre |
| Sem o Sun conectado | `status` informa; nada falha |
| Sem `ddcutil`, `brightnessctl`, `notify-send` ou monitor com DDC/CI | Avisa uma vez e segue |

Os pacotes `windowmaker` -29, `wlmaker` -28 e os do `big-wm` foram compilados
com o `makepkg` antes da [revisão](#revisão); os ensaios desta página são
dessa versão. Esse `wlmaker` -28 local é o que o packages publicou como -29,
com os mesmos 0234 e 0235: o -28 do packages já tinha saído, sem eles. Os testes próprios do Window Maker e do wlmaker (30 de 30)
passaram. Com os binários extraídos dos pacotes, a área de trabalho, o som, o
brilho, os acentos, a edição e a lua passaram de novo nas duas sessões. O
`pacman -U --print` aceita o conjunto por cima do instalado; **a instalação em
si não foi feita**.

A regra da lua, compilada numa raiz à parte com as do systemd, só responde
ao `0430:0005`: o mouse Sun, um teclado Logitech e o botão do gabinete ficam
fora.

## Testes automáticos

| Conjunto | Resultado |
|---|---|
| `tests/sun-type6/lock.sh`, `media.sh`, `profile.sh` | 11, 29 e 81 verificações, todas certas (eram 10, 26 e 56 antes das revisões; as da lua e do `.install` passaram para o `tests/run.sh` do `big-wm-sun-type6`, e as 17 da sugestão do pacote entraram no `profile.sh`, no lugar da que conferia a dependência) |
| `tests/run.sh` inteiro | 91 certas e 1 falha, corrigida em seguida |
| ShellCheck, lint de textos, catálogos | Sem erros |

A falha era do próprio teste: `tests/integration/idle.sh` abria o modelo novo
do `Config.plist` com o wlmaker instalado, que ainda não conhece `AppKey`.
Agora ele pula essa parte com um wlmaker antigo e passa inteiro com o novo.

Depois da correção, a suíte inteira rodou de novo: todas as verificações
passaram (88). Nessa segunda vez a estação estava sem ShellCheck e sem Xvfb,
e as partes que dependem deles foram puladas; na primeira, elas rodaram.

## Revisão

Uma revisão do código, em 18 de dezembro, achou e corrigiu o seguinte. A
coluna Teste diz qual ganhou teste automático. Para o bloqueio, as regras por
aplicativo e o `WindowRaiseLower`, o teste novo também foi rodado contra o
código antigo, e falhou.

| Onde | Problema | Correção | Teste |
|---|---|---|---|
| `big-wm-lock` | Sem `XDG_RUNTIME_DIR`, o gtklock e o swaylock nem eram chamados (redirecionamento para um descritor vazio) | O descritor da trava passa a ser o `/dev/null` | sim |
| `big-wm-lock` | O i3lock encerrado com a sessão avisava "A tela não foi bloqueada" | O encerramento não conta como falha | não |
| `big-wm-media` | Com o `pactl`, volume ilegível levava o Volume + a 100% | Nada muda se o volume não pode ser lido | sim |
| `big-wm-media` | O estado em `/tmp` aceitava pasta de outro dono ou link | Dono e links conferidos nos dois níveis | não |
| `big-wm-app-key` e `AppKey` | Uma seção `[terminal]` do usuário com `match` próprio apagava os padrões do sistema: o Copiar do foot virava Ctrl+C | Os `match` de todos os arquivos somam | sim, nos dois |
| `big-wm-app-key` | `; comentário` no fim da linha entrava no valor | Cortado, como no wlmaker | sim |
| `big-wm-app-key` | `native` sem janela em foco chamava o xdotool sem janela | Sai sem fazer nada | não |
| `.install` da lua | O `systemd-hwdb update` rodava uma vez por teclado | Uma vez só | sim (no `big-wm-sun-type6`) |
| `AppKey` | Os modificadores eram sempre as teclas da esquerda: com `ctrl:swapcaps` o Ctrl+C saía como Caps+C | As teclas vêm do mapa | sim |
| `AppKey` | Com um layout sem letras latinas em uso, os atalhos não saíam | A letra vem de outro layout | sim |
| `AppKey` | Padrão com mais de 127 letras era ignorado; falta de memória deixava uma regra pela metade | Sem limite; a regra incompleta é descartada | sim, o padrão longo |
| `AppKey` | Pelo menu (sem tecla), não enviava nada | Usa o teclado do assento | não |
| `AppKey` | Uma janela X11 qualquer em foco era tomada pela janela ativa | Confere o processo da janela X11 | não |
| `Repeat` | Dois teclados segurando teclas repetiam o atalho um do outro; um atalho que parou de valer (tela bloqueada) seguia repetindo | A repetição é do teclado que a começou e para quando o atalho não vale | sim |
| `AcuteCedilla` | O resultado da detecção do Chromium ficava guardado pelo número do processo, que se repete; Flatpak não era reconhecido | Sem cache; os arquivos são procurados na raiz do próprio processo | sim, sem o Flatpak |
| `AcuteCedilla` | O acento guardado esperava a superfície antiga, que podia já não existir | Descartado quando o foco muda | não |
| `WindowRaiseLower` | Com uma janela em tela cheia em outro monitor, a janela do topo nunca descia | A tela cheia não conta como topo | sim |
| `CommandKeys` | Só o primeiro código de cada tecla era capturado; teclas fora do mapa na partida se perdiam; duas teclas seguradas ao mesmo tempo se atrapalhavam; sem `DetectableAutoRepeat`, o modo `Release` disparava a cada repetição | Até quatro códigos, de novo quando o teclado ou o layout muda, estado por tecla e repetição reconhecida também sem a extensão; aviso quando a tecla tira um atalho ou o modo é inválido | não |
| `packages` | O `.SRCINFO` do `wlmaker` e do `windowmaker` não acompanhava o `PKGBUILD` | Gerado de novo | sim, no `tools/check.sh` do repositório keyboard-sun-microsystem-model-type-6 |

### Segunda revisão

Depois da publicação, três revisões independentes (wlmaker; Window Maker, CI
e documentação; big-wm) acharam o seguinte. Todo teste novo desta tabela foi
rodado também contra o código anterior, e falhou.

| Onde | Problema | Correção | Teste |
|---|---|---|---|
| `.install` da lua | `systemd-hwdb update` gravava `/etc/udev/hwdb.bin`, que passa a valer no lugar do `/usr/lib/udev/hwdb.bin` e esconde as mudanças do hwdb até o boot seguinte | `systemd-hwdb --usr update`, como o hook do systemd | sim |
| `big-wm-app-key` | `native` no X11: o xdotool usa o XTEST com a janela em foco, o atalho do Window Maker pegava a tecla de novo e chamava o script sem fim | `big-wm-send-key`, por `XSendEvent` | sim, também num X de verdade |
| `big-wm-keyboard undo` | Tirava atalhos iguais ao padrão que o usuário já tinha e punha os comandos de volume antigos mesmo onde não existiam | O `apply` anota o que pôs; o `undo` tira só isso | sim |
| `big-wm-keyboard` | Um dicionário fechado na mesma linha da última entrada (`{"Logo+L" = LockScreen}`) fazia o script cair; um arquivo sem permissão de gravação também | Ordem estável das edições; o erro vira uma linha no diário | sim |
| `big-wm-keyboard.sh` | O layout global era conferido só por layout e variante; o `setxkbmap` somava as opções às do servidor | Modelo e opções também; as do sistema no lugar | sim |
| `big-wm-keyboard.sh` | Apagar o arquivo do Xorg não desfazia a Compose: a sessão a punha de novo | A sessão só põe as opções do Sun com o arquivo | sim |
| `big-wm-app-key` | O leitor do `app-keys.conf` diferia do inih do wlmaker (`nome: valor`, linha recuada, `[seção] ; comentário`) | Mesmas regras; conferido com o inih compilado | sim |
| `big-wm-media` | No X11, com o DDX da Intel (`HDMI1`) ou da AMD (`HDMI-A-0`), o brilho ia para outro monitor | O conector vem da EDID | sim |
| `big-wm-media` | Um passo escrito enquanto a fila de brilho era levada podia se perder | Trava da fila | não |
| `big-wm-lock` | Com a máquina carregada, a espera de 8 s pela outra chamada vencia e um segundo bloqueador abria | Espera até 30 s e, mesmo assim, só abre se nada estiver bloqueado | sim |
| `wlmaker` | Atalhos da roda do mouse (como Ctrl+Alt+roda, zoom) valiam com a tela bloqueada | Nenhum atalho da roda no bloqueio | sim |
| `wlmaker` | Com `bind_with_logo`, volume e brilho não valiam com a tela bloqueada | O Logo acrescentado não conta | sim |
| `AcuteCedilla` | ´ num teclado ficava guardado enquanto se digitava no outro, e aparecia depois, fora de ordem | O acento guardado é do assento | sim |
| `AcuteCedilla` | O aplicativo recebia a soltura do ´ e do c que nunca viu apertados | Não recebe | sim |
| `AppKey` | Hyper, Meta e Level5 seguros iam junto com o atalho (Ctrl+Hyper+C) | Soltos pelo que fazem no mapa | sim |
| `AppKey` | `all` não valia em `[default]` e `[desktop]` | Vale | sim |
| `WindowRaiseLower` | A janela descia só se fosse a primeira da pilha inteira: com dois monitores, uma janela visível subia sem mudar nada | Como no Window Maker: desce se nada por cima a cobre | sim |
| `app_keys` (teste) | O teste do Chromium falhava com `/tmp` sem execução | Usa o `TMPDIR` e pula esse caso se não puder executar | conferido num `/tmp` noexec |
| `CommandKeys` | Depois do `xmodmap`, as teclas ficavam nos códigos antigos; com autorrepetição lenta (mais de 2 s) o modo Press rodava duas vezes; uma soltura perdida engolia o toque seguinte por 2 s | Os códigos seguem o `XkbMapNotify`; o limite vem da autorrepetição do servidor | teste isolado, fora do Window Maker |
| `CommandKeys` | A mensagem do commit dizia que todos os códigos da tecla eram capturados | Até quatro, os da tecla sem Shift no primeiro grupo | não se aplica |
| Documentação | Desfazer a Compose com uma `InputClass` em `/etc` não funciona (o Xorg lê o `/usr/share` depois); desfazer a lua falhava para quem a instalou à mão; Props, Help e Copy prometiam mais do que fazem | Receitas e textos corrigidos | não se aplica |
| CI | Um ShellCheck mais novo reprovava linhas antigas do big-wm, e o build dependia do `check`, então nunca rodava | Só reprovam avisos que o patch traz; os jobs são independentes; a suíte inteira do big-wm roda com o patch. Ela achou ainda quatro avisos do ShellCheck 0.12 no código novo e um no antigo (`tests/integration/lock-compositor.sh`), todos corrigidos | no próprio CI |
| Window Maker | O log do CI mostrou sete avisos do compilador no código antigo: uma gravidade desconhecida nas dicas da janela (`WM_NORMAL_HINTS`, que vem do programa) deixava a posição da janela sem valor; com a glibc nova, seis lugares guardavam o `strchr()` de uma string `const`, e um deles (`FindImage()`) escrevia nela | Patch 0040: a gravidade desconhecida vale como `StaticGravity`, o `FindImage()` usa uma cópia e os outros guardam um ponteiro `const` | no próprio CI, sem nenhum aviso |

Depois das duas revisões, os testes do wlmaker (30 de 30) passaram com a
árvore corrigida, sem nenhum aviso de compilação, e a `.SRCINFO` de cada
pacote é a que o `makepkg` gera. O `tests/run.sh` inteiro passou (88
verificações), sem ShellCheck, Xvfb e `/dev/uinput` nesta estação: as partes
que dependem deles ficam para o CI. O `windowmaker` com o 0039 corrigido não
pôde ser compilado aqui (falta o autoconf): os arquivos mudados passaram pelo
compilador só na sintaxe, sem aviso novo, e a compilação com os testes fica
para o CI.

### Pacote próprio

A lua e a Compose saíram do `big-wm-session` para o pacote
`big-wm-sun-type6`, deste repositório (`pkgbuild/PKGBUILD`, o mesmo da receita
do packages): servem também fora do Big WindowMaker, como os outros projetos
com repositório e pacote próprios. Ele é opcional: o `big-wm-session` não
depende dele e o sugere só com o teclado conectado.

| O quê | Resultado |
|---|---|
| `tests/run.sh` do pacote (o `check()`) | 26 verificações: o hwdb compilado só muda a lua do `0430:0005` (o botão do gabinete, outros Sun, um Logitech e o teclado do notebook ficam como estão), as opções do Xorg existem no `xkeyboard-config`, o `XCompose`, o `.install` com um `/sys` de mentira, o `make install` e o ShellCheck |
| Testes contra versões quebradas | O `.install` sem `--usr`, relendo todo teclado da Sun ou só o primeiro evento do Sun Type 6, e o hwdb casando qualquer produto da Sun: todos reprovam. A primeira versão do teste deixava passar o segundo caso, e ganhou um Sun de outro modelo |
| `makepkg` e `namcap` | O pacote compila e passa no `check()`; o namcap só avisa que o `systemd` "pode não ser necessário", porque não lê o `.install`. O aviso de que o pacote era 77% documentação foi corrigido: a documentação fica no repositório |
| CI, num contêiner Manjaro | Instalado, a lua aparece no hwdb do sistema, sem `/etc/udev/hwdb.bin`; removido, ela sai e o aviso aparece. Sobre um `big-wm-session` antigo que tinha os arquivos, o pacote sozinho é recusado (conflito de arquivos); o `big-wm-session` novo entra sem puxá-lo, e depois dele, ou na mesma transação, o pacote entra e fica com os arquivos |
| A sugestão (`profile.sh`) | Com `/sys`, `udevadm`, `pacman` e `notify-send` de mentira: nada sem o Sun, com a lua já protegida, com o pacote instalado ou sem sessão gráfica; o aviso com Instalar e Não avisar mais quando falta; Instalar abre o pamac com o pacote e espera por ele; com outro aviso na tela, nada; a trava que é link não é seguida; Não avisar mais grava a marca e cala os seguintes; o `status` manda instalar ou reconectar; a regra do udev só casa o `0430:0005`; a unidade só age nas sessões Big WindowMaker |

## Roteiro com o teclado

Leva poucos minutos. Faça na ordem: o passo 2 garante que a lua não desliga
nada antes de ela ser apertada. Os códigos das teclas já foram conferidos.

1. Salve seu trabalho. Instale os pacotes novos (`big-wm-sun-type6`,
   `wlmaker`, `windowmaker` e os do `big-wm`) e o `ddcutil`, que o brilho de
   um monitor externo exige. Saia da sessão e entre de novo.
2. Rode `big-wm-keyboard`. **Só continue se aparecer "Tecla da lua:
   bloqueia a tela".** Se não aparecer, desconecte o teclado, conecte e rode de novo.
3. Aperte a lua curta, longa e com Shift. Depois aperte-a com a tela já
   bloqueada.
4. Num editor, digite a frase dos acentos e use Cut, Paste, Undo, Again e
   Copy. No VSCodium, confira ´ e c.
5. Num terminal, rode `sleep 60` e aperte Copy: o `sleep` continua.
6. Aperte Help, Open e Props na área de trabalho, Front com duas janelas
   sobrepostas e Find no Firefox.
7. Aperte volume, mudo, e os dois com Shift.
8. Confira as luzes de Num, Caps e Scroll Lock e a da Compose.
9. Desconecte e reconecte o teclado; depois suspenda e acorde o computador.
    Rode `big-wm-keyboard` e repita a lua e a Compose nas duas vezes.
10. Repita os passos 3 a 7 na sessão Window Maker (X11).

Anote só a tecla e o resultado, sem o que foi digitado.

| Passo | Wayland | X11 | Observação |
|---|---|---|---|
| 2 e 3, lua | | | |
| 4, acentos e edição | | | |
| 5, Copy no terminal | | | |
| 6, área de trabalho e janelas | | | |
| 7, som e brilho | | | |
| 8, luzes | | | |
| 9, reconexão e suspensão | | | |
