# Sun Type 6 USB: implementação

Nada residente foi acrescentado. Cada tecla é atendida por quem já a recebe:
o kernel (lua), o compositor ou o Window Maker (atalhos).

```mermaid
flowchart LR
  K[teclado 0430:0005] --> U["hwdb: lua = KEY_COFFEE"]
  U --> W["wlmaker: KeyBindings"]
  U --> X["Window Maker: CommandKeys"]
  W -->|AppKey| R[app-keys.conf]
  X -->|big-wm-app-key| R
  W & X --> M["big-wm-media<br/>volume, brilho, aviso"]
  W & X --> L[big-wm-lock]
```

## Peças

O `big-wm-sun-type6` é o pacote do repositório
[keyboard-sun-microsystem-model-type-6](https://github.com/big-windowmaker/keyboard-sun-microsystem-model-type-6):
serve em qualquer Arch ou Manjaro. Só quem tem o teclado precisa dele: o
`big-wm-session` não depende dele e o sugere quando o teclado está conectado
(veja [A sugestão do pacote](#a-sugestão-do-pacote)). Os outros arquivos são
do big-wm.

| Arquivo | Pacote | Papel |
|---|---|---|
| `data/udev/61-big-wm-sun-type6.hwdb` | big-wm-sun-type6 | `70066` vira `coffee`, só no `b0003v0430p0005` |
| `pkgbuild/big-wm-sun-type6.install` | big-wm-sun-type6 | Recompila o hwdb no `/usr` (como o hook do systemd) e relê só os eventos do `0430:0005` já conectado, para valer sem reiniciar; ao remover, faz o mesmo e avisa que a lua volta a desligar |
| `data/xorg/61-big-wm-sun-type6.conf` | big-wm-sun-type6 | X11: `compose:menu,eurosign:4` só neste teclado |
| `data/app-keys.conf` | big-wm-session | O que cada tecla faz em cada aplicativo, nas duas sessões |
| `session/bin/big-wm-app-key` | big-wm-session | X11: digita o atalho da regra (xdotool) |
| `session/lib/big-wm-send-key` | big-wm-session | X11: `native` entrega a tecla à janela por `XSendEvent` |
| `session/bin/big-wm-media` | big-wm-session | Volume, mudo e brilho com o valor confirmado |
| `session/bin/big-wm-keyboard` | big-wm-session | Perfil do usuário: estado, pôr, tirar, migrar; `suggest` oferece o `big-wm-sun-type6` a quem tem o teclado |
| `session/udev/70-big-wm-sun-type6-check.rules` | big-wm-session | Ao conectar o `0430:0005`, pede ao systemd --user o `big-wm-sun-type6-check.service` |
| `session/systemd/big-wm-sun-type6-check.service` | big-wm-session | `big-wm-keyboard suggest`, só nas sessões Big WindowMaker |
| `session/autostart/big-wm-sun-type6-check.desktop` | big-wm-session | O mesmo no login |
| `session/bin/big-wm-lock` | big-wm-session | Um bloqueio só por vez e aviso quando falha |
| `session/lib/big-wm-keyboard.sh` | big-wm-session | O `setxkbmap` global só quando o servidor está com outro layout, modelo ou opções |
| `wlmaker` 0234, 0235 | packages | Ações e opções novas do compositor |
| `windowmaker` 0039 | packages | `CommandKeys` |
| `windowmaker` 0040 | packages | Os avisos do compilador no código antigo |

## wlmaker

- **`AppKey`** (`"XF86Copy" = (AppKey, Copy);`) procura a regra do aplicativo
  em foco e envia as teclas pelo próprio assento. Funciona igual para clientes
  Wayland e XWayland, sem xdotool e sem processo novo. `native` entrega a
  tecla ao aplicativo e `none` não faz nada. Os modificadores saem pelas
  teclas que o mapa tem para eles (com `ctrl:swapcaps`, o Ctrl é o Caps), e
  uma letra que o layout em uso não tem (russo, grego) vem de outro layout.
  Hyper, Meta ou Level5 seguros são soltos durante o envio e voltam depois.
- **`WindowRaiseLower`**, e `WindowRaise` e `WindowLower`, que não faziam nada.
  Como no Window Maker: a janela sobe se outra por cima a cobre; se nada a
  cobre, desce. Uma janela em tela cheia não conta.
- **`Repeat`** como terceiro item de um atalho: no máximo dez execuções por
  segundo, e para ao soltar. Só o teclado que segura a tecla repete.
- **`Keyboard.Devices`**: opções, modelo, layout ou variante de um teclado só,
  pelo `fabricante:produto` ou pelo nome. `AddOptions` soma às do sistema.
- **`Keyboard.AcuteCedilla`**: `Chromium`, `Always` ou `Never` (o padrão do
  wlmaker). Segura o acento agudo até a tecla seguinte; se for c, entrega
  `ccedilla`; se não, entrega o acento e a tecla como vieram. Reconhece o
  Chromium também em Flatpak e Snap. Se o foco muda, o acento guardado é
  descartado, como o aplicativo faria. O acento é do assento, não de um
  teclado: ´ num teclado e c no outro também dão ç. O aplicativo não recebe a
  soltura de uma tecla cujo aperto foi guardado.
- **Tela bloqueada**: só volume, mudo, brilho, troca de console e o próprio
  bloqueio continuam valendo, também com `bind_with_logo`. Nenhum atalho da
  roda do mouse vale.
- **`app-keys.conf`** é lido junto com os atalhos: depois de editá-lo, o
  `big-wm-keyboard reload` (ou ReloadConfiguration) relê. `[desktop]` vale
  quando nada tem o foco do teclado; um painel ou lançador em foco conta como
  programa sem nome e recebe `[default]`.

## Window Maker

`CommandKeys` em `~/GNUstep/Defaults/WindowMaker`: tecla = comando, com
`Repeat` (volume e brilho) ou `Release` (executa ao soltar, para a tecla
digitada não se misturar com a que está apertada). Uma janela com "Não
associar atalhos de teclado" nos atributos continua recebendo todas.

Os keycodes de cada tecla são procurados de novo quando o teclado ou o layout
muda e quando o `xmodmap` muda o mapa. Uma tecla segurada é reconhecida pela
autorrepetição do servidor (`xset r rate`), não por um tempo fixo.

## Regras por aplicativo

`/usr/share/big-wm/app-keys.conf` é comentado e lido como o inih do wlmaker
o lê (`nome = valor` ou `nome: valor`, linha recuada continua a anterior). O usuário cria
`~/.config/big-wm/app-keys.conf` só com o que muda:

```ini
[terminal]
Copy = Ctrl+Insert

[meu-editor]
match = gedit, org.gnome.TextEditor
Find = Ctrl+Shift+F
```

Uma seção com o nome de uma do sistema soma à dela: as teclas do usuário vêm
antes, e um `match` nela acrescenta padrões. `;` depois de um espaço começa um
comentário. As duas sessões leem o arquivo do mesmo jeito.

No Wayland, `big-wm-keyboard reload` relê. No X11 vale na tecla seguinte.
`all = valor` numa seção vale para todas as teclas dela, também em
`[default]` e `[desktop]`.

## Volume e brilho

Volume por `wpctl` (ou `pactl`), sempre na saída padrão do momento. O brilho
é o do monitor da janela em foco: `brightnessctl` num painel interno e
`ddcutil` (DDC/CI) num externo.

Num monitor VGA real, o `ddcutil` levava 8 s por chamada e perdia uma
gravação de vez em quando. Por isso o script pula as verificações iniciais,
grava até ler o valor de volta e junta numa ordem só os passos que chegam
enquanto ele trabalha. Cada passo ficou em cerca de 0,3 s.

O aviso é uma notificação transitória que se atualiza no lugar. Sem suporte,
avisa uma vez por sessão.

## Bloqueio

`big-wm-lock` usa uma trava de arquivo (`flock`) enquanto o bloqueador abre:
toques repetidos dão um bloqueio só. Sem `XDG_RUNTIME_DIR` não há trava, mas
o bloqueador abre do mesmo jeito. Se nenhum bloqueador abre, sai com erro e
mostra "A tela não foi bloqueada". O i3lock encerrado com a sessão não conta
como falha.

## Perfil existente

O `big-wm-firstrun` chama `big-wm-keyboard migrate` a cada login. Ele age uma
vez por conta:

1. Só entram teclas que o usuário não usa. As de volume e brilho só mudam se
   ainda são as do padrão anterior.
2. O arquivo é gravado num temporário e trocado de uma vez, depois de uma
   cópia `*.bak-<data>`. Comentários, formatação e permissões ficam.
3. Um wlmaker sem `AppKey` recusaria a configuração inteira: com ele, as
   teclas não entram, e saem se o pacote for rebaixado.
4. O `~/.XCompose` só é criado em português e se não existir.
5. O que entrou fica anotado em `~/.config/big-wm/migrations/*.json`. O
   `undo` tira só isso, e só o que continua como foi posto: uma tecla que o
   usuário já tinha, igual à do padrão, fica.
6. Um arquivo que não dá para ler ou gravar não interrompe o login: fica uma
   linha no diário.

A sincronização do WPrefs não mexe nestas teclas.

## A sugestão do pacote

O `big-wm-sun-type6` não vem instalado com o Big WindowMaker: só serve a quem
tem o teclado. A sessão o oferece quando ele faz falta, sem processo
residente:

1. **No login**, o autostart `big-wm-sun-type6-check` roda o
   `big-wm-keyboard suggest`.
2. **Ao conectar o teclado**, a regra `70-big-wm-sun-type6-check.rules` do
   udev, que só casa o `0430:0005`, pede ao systemd --user de cada conta o
   `big-wm-sun-type6-check.service` (`SYSTEMD_USER_WANTS`). A unidade só age
   nas sessões Big WindowMaker, como os autostarts. A regra casa o `eventN`
   do teclado, não o dispositivo USB: o evento do USB chega antes de o
   `eventN` existir, e o systemd só pede o serviço depois que o udev acaba o
   `eventN`, com o hwdb da lua já aplicado.

O `suggest` avisa só se as três coisas forem verdade: um Sun Type 6 USB está
conectado, a lua dele ainda não é `coffee` no udev e o pacote não está
instalado (`pacman -Qq`). Sem sessão gráfica, não faz nada. O aviso é uma
notificação crítica, que fica na tela, com dois botões:

| Botão | O que faz |
|---|---|
| Instalar | Abre o `pamac-installer big-wm-sun-type6`; sem o pamac, um terminal com `sudo pacman -S big-wm-sun-type6` |
| Não avisar mais | Grava `~/.config/big-wm/migrations/special-keys-sun-type6-suggest`; apague o arquivo para voltar a ser avisado |

Um aviso por vez: se o login e o udev chamarem juntos, o segundo sai. A
trava (`$XDG_RUNTIME_DIR/big-wm-sun-type6-suggest.lock`) é pega antes de
tudo, e as três condições e a marca do **Não avisar mais** são conferidas com
ela; a marca é gravada antes de soltá-la. O arquivo da trava é aberto sem
seguir link e sem truncar. **Instalar** espera o instalador fechar: chamado
pelo serviço do udev, o systemd encerraria junto com o serviço o que ficasse
rodando. No login, o servidor de notificações pode subir depois do autostart,
e o `suggest` tenta de novo por meio minuto. O `big-wm-keyboard status`
também diz para instalar o pacote quando a lua está sem proteção e ele falta.

## Desfazer

| O quê | Como |
|---|---|
| Na conta | `big-wm-keyboard undo` (tira só o que foi posto) |
| O pacote | `sudo pacman -R big-wm-sun-type6`. **A tecla volta a desligar o computador**, e a sessão volta a sugerir o pacote enquanto o teclado estiver conectado (Não avisar mais para isso). |
| A lua, no sistema | `sudo ln -s /dev/null /etc/udev/hwdb.d/61-big-wm-sun-type6.hwdb && sudo systemd-hwdb --usr update` e reconectar o teclado. **A tecla volta a desligar o computador.** |
| Compose no X11 | `NoExtract = usr/share/X11/xorg.conf.d/61-big-wm-sun-type6.conf` no `/etc/pacman.conf` e `sudo rm /usr/share/X11/xorg.conf.d/61-big-wm-sun-type6.conf`. Sem o arquivo, a sessão também não põe as opções. Um `InputClass` em `/etc/X11/xorg.conf.d` não serve: o Xorg lê o `/usr/share` depois. |

O hwdb é recompilado com `--usr`, como faz o hook do systemd do Arch: sem ele,
o `systemd-hwdb update` grava um `/etc/udev/hwdb.bin`, que passa a valer no
lugar do `/usr/lib/udev/hwdb.bin`. O `systemd-hwdb-update.service` só o refaz
no boot seguinte a uma atualização do `/usr`: até lá, o que um pacote muda no
hwdb (instalar ou remover este) não vale. Quem tem um `/etc/udev/hwdb.bin` que
nenhum pacote instalou pode apagá-lo e rodar `sudo systemd-hwdb --usr update`.

## Limites conhecidos

- **VSCodium:** com o foco no terminal embutido, a tecla Undo suspende o
  programa (`Ctrl+Z`). De fora, o terminal e o editor são a mesma janela.
- **Compose, ´, c** (com o acento morto depois do Compose) dá "c" nos
  programas do Chromium. Compose, vírgula, c e ´, c dão ç.
- **X11 sem layout no `localectl`:** a tecla Compose só neste teclado precisa
  do `xorg-xinput`.
- **X11 nas máquinas virtuais e jogos:** a tecla é entregue à janela por um
  evento sintético (`XSendEvent`), que alguns programas ignoram (o xterm, por
  padrão). No Wayland ela passa de verdade.
- **X11, Sun conectado no meio da sessão:** o Xorg dá a ele só
  `compose:menu,eurosign:4`, sem as opções do `localectl` (como
  `grp:alt_shift_toggle`), até o próximo login. Quem usa opções no
  `localectl` deve entrar de novo depois de conectar o teclado (uma cópia do
  arquivo em `/etc` não adianta: o Xorg lê o `/usr/share` depois).
- **Copy e Paste num terminal** só usam Ctrl+Shift nos terminais da seção
  `[terminal]`. Num terminal que não está lá, Copy envia Ctrl+C: acrescente o
  nome dele num `match` do arquivo do usuário.
- **Props** abre as propriedades do item nos gerenciadores de arquivos da
  seção `[filemanager]`. Nos outros programas e na área de trabalho, abre as
  preferências.
- **Help na área de trabalho** abre os atalhos pelo `big-wm-welcome`; sem ele
  instalado, não faz nada.
