# Paridade X11 ↔ Wayland

Matriz viva da sessão **Big WindowMaker — Wayland** (wlmaker) comparada com a
sessão **X11** (Window Maker), que é a referência. Cada linha diz o que foi
testado e onde. As evidências vêm da VM de testes (QEMU/KVM, virtio-gpu sem
3D, BIOS, sistema instalado a partir da ISO de 2026-10-26 e atualizado com os
pacotes desta versão), do teste de integração do CI (`tests/integration/`,
contêiner Manjaro com wlmaker headless) e do pipeline da ISO
(`big-windowmaker/build-iso`, run 40385383947: smoke test e instalação em
BIOS e UEFI).

**Status:** ✅ funciona e foi testado · 🔧 funciona com diferença ou sem teste
automático · ⏳ em correção (link para o item) · ❌ limitação conhecida, com
alternativa · ❓ pendente de hardware real.
**Prioridade:** P0 bloqueia uso/segurança · P1 quebra fluxo essencial ·
P2 consistência · P3 polimento.

Como reproduzir os testes: [wayland-test-lab.md](wayland-test-lab.md).

## Sessão e login

| ID | Recurso | X11 | Wayland | Solução / arquivo | Teste | Status |
|---|---|---|---|---|---|---|
| L1 | Entrar pelo greeter (slick-greeter) | ✅ | ✅ | `startbigwm-wayland` | VM instalada (captura) | ✅ |
| L2 | Autologin na sessão Wayland | ✅ | sem o grupo `autologin` o PAM recusa e o LightDM entra em laço tentando um greeter X11 num servidor "wayland" | o live usa a sessão `livecd` (X11); autologin Wayland exige o grupo `autologin` (padrão do Arch) | VM: `lightdm.log` | ❌ P2 (LightDM) |
| L3 | Saber qual sessão está escolhida no greeter | igual | igual | emblema próprio `big-wm-wayland.svg` com selo "W" | — | ✅ |
| L4 | Ambiente no `systemd --user` (`WAYLAND_DISPLAY`, `XDG_SESSION_ID`, `XDG_SESSION_TYPE`) | ✅ | ✅ | `big-wm-session-ctl` | VM: `systemctl --user show-environment` | ✅ |
| L5 | Novo login depois de uma sessão encerrada sem "stop" (X caiu, LightDM reiniciado) | autostart não subia | idem | `big-wm-session-ctl start` limpa o ambiente velho e reinicia o target | VM: 4 reinícios seguidos | ✅ |
| L6 | Atualização de quem já usava a versão anterior | menu e canto ativo migrados | menu e `Config.plist` migrados | `big-wm-firstrun` (troca só linhas antigas; menu idêntico ao modelo antigo vai para `.bak-*`) | `tests/run.sh`; VM (log `big-wm-firstrun`) | ✅ |
| L7 | Não afetar Plasma/XFCE/GNOME | ✅ | ✅ | autostarts com `OnlyShowIn`; drop-ins liberam tudo fora das sessões Big WindowMaker | `tests/run.sh` | ✅ |
| L8 | Tela de login wdm (opcional; na ISO fica instalada e desativada) | ✅ | ✅ abre `startbigwm-wayland` | big-wm-packages/wdm | VM: `~/.xsession-errors` ("wdm: sessão Wayland iniciada") | ✅ |
| L9 | Sair da sessão sem deixar serviços morrendo com o X | ✅ | ✅ | `big-wm-session-ctl stop` para o `graphical-session.target` e espera (antes o autostart parava depois, com o X já fechado: unidades falhas e picom abortando) | contêiner com `systemd --user`: 0 unidades falhas ao fechar o X (eram 5) | ✅ |
| L10 | Portais com a configuração da sessão mesmo acordados antes do login | ✅ | ✅ (`wlmaker-portals.conf`, backend wlr) | `big-wm-session-ctl start` reinicia os portais que um serviço do login (biglinux-snapshot-detect) acordou sem `DISPLAY`/`XDG_CURRENT_DESKTOP` | contêiner com `systemd --user`: portal reiniciado com `XDG_CURRENT_DESKTOP` | ✅ |
| L11 | Sair pelo atalho (Ctrl+Alt+Backspace → `Quit`) | ✅ | ✅ também com a opção XKB `terminate:ctrl_alt_bksp` (br-abnt2 e outros mapas do kbd-model-map), que antes fazia a tecla virar `Terminate_Server` e o atalho não casar | wlmaker patch 0103 (atalhos casam também com o keysym do 1º nível) | VM (QMP send-key): sessão termina e o wdm volta; 4 ciclos de login/logout do `tests/perf` saindo pelo atalho | ✅ |
| L12 | Sair, Reiniciar e Desligar pelo menu pedem confirmação, com "Salvar a sessão" | ✅ (diálogo do Window Maker no Sair) | ✅ | `big-wm-exit`: o mesmo diálogo (título, pergunta, "Salvar a sessão", Cancelar). Salvar guarda os aplicativos das janelas abertas e o próximo login os abre de novo; a caixa começa como o `SaveSessionOnExit` do Window Maker. O Sair encerra o wlmaker por SIGTERM (patch 0165). O atalho de sair continua sem pergunta | `tests/run.sh`; laboratório sem janela (Esc cancela, Enter confirma, o Sair de verdade encerra o wlmaker) | ✅ |
| L13 | Compositor de teste não toma a sessão (wlmaker headless ou aninhado, Xephyr com o `startbigwm`, mesmo usuário) | mesmo caminho: o `startbigwm` num Xephyr chama o mesmo `start` | o Dock, os dockapps, a bandeja, as notificações e o bloqueio subiam no wlmaker de teste e sumiam da tela ao fechá-lo | `big-wm-session-ctl start` e `stop` não mudam nada quando o display principal do systemd --user (o Wayland, senão o X11) continua aberto e não é o de quem chama (`ss` confere o socket); o `start` de outro login do logind toma; um `startbigwm` no Xwayland da sessão Wayland também é de teste; o `startbigwm` ignora o `WAYLAND_DISPLAY` herdado; `BIG_WM_SESSION_CTL_FORCE=1` força | `tests/run.sh` (teste, aninhado no Wayland e no X11, Xephyr, mesma sessão em outra grafia, login novo, display fechado, primeira sessão, `stop` do teste e da sessão real, os dois lançadores); máquina real: o laboratório headless de capturas com `env -i` | ✅ |

## Menus e aplicativos

| ID | Recurso | X11 | Wayland | Solução / arquivo | Teste | Status |
|---|---|---|---|---|---|---|
| M1 | Menu raiz com a mesma estrutura | ✅ | ✅ (mesmos itens e submenus) | `data/wlmaker/RootMenu.plist*` | VM: F12 + navegação por teclado (captura) | ✅ |
| M2 | Aplicativos por categoria, traduzidos | ✅ (refeito a cada abertura) | ✅ (gerado no início da sessão; o wlmaker carrega o menu uma vez) | `big-wm-appmenu --wlmaker` (`GeneratePlistMenu`) | `tests/run.sh`; CI | 🔧 P3: app instalado durante a sessão só aparece no próximo login |
| M3 | Clique direito rápido na área de trabalho | abre o menu | abre o menu (clique com menos de 3 px de movimento não aciona item; arrastar até o item aciona) | wlmaker patch 0015 | teste unitário do wlmaker | ✅ |
| M4 | Buscar aplicativos (Super+Espaço) | ✅ rofi com o tema | ✅ rofi com o tema (nativo Wayland) | `big-wm-open apps` | VM | ✅ |
| M5 | Executar... | ✅ | ✅ | `big-wm-open run` | — | 🔧 |
| M6 | Papéis de parede | ✅ `wmsetbg` | ✅ `swaybg`, escolha guardada | `big-wm-wallpaper`, `big-wm-appmenu --wallpapers` | `tests/run.sh` | 🔧 |
| M7 | Temas e estilos (Aparência) | ✅ | ✅ Aparência > Temas e Estilos aplicam o estilo do Window Maker (`setstyle`), convertido para o `Theme.plist` na hora | `big-wm-wprefs-sync --open-menu`; wlmaker patch 0079 (recarregar) | `tests/wprefs`; CI (captura `wayland-wprefs-after.png`) | 🔧 texturas com imagem viram cor sólida |
| M7b | Tema de ícones do GTK | ✅ bigicons-papient (escuro: bigicons-papient-dark) | ✅ o mesmo | `big-wm-theme` (a cada login, pelo `big-wm-firstrun`, e ao trocar o modo) grava o tema no gsettings, que o GTK lê no Wayland, e no `settings.ini` do GTK 3 e 4, que o GTK lê no X11 sem XSETTINGS; antes a conta instalada ficava com o Adwaita nas duas. Tema de ícones escolhido pelo usuário fica | contêiner: GTK no Xvfb e no wlmaker headless leem o mesmo tema antes/depois (Adwaita → bigicons-papient → -dark → claro); `tests/run.sh` | ✅ |
| M8 | Preferências (WPrefs) | ✅ | ✅ o próprio WPrefs (XWayland, Configurações > Window Maker); o que ele grava chega ao wlmaker em menos de 1 s | `big-wm-wprefs-sync` + wlmaker patches 0075–0079; ver [Preferências do Window Maker no Wayland](#preferências-do-window-maker-wprefs-no-wayland) | `tests/wprefs` (34 testes, com arquivos gravados pelo WPrefs); CI | 🔧 o que o wlmaker não tem fica de fora (tabela) |
| M9 | Aplicativos X11 (XWayland) | nativo | ✅ | `--start_xwayland` | CI (`xeyes`) | ✅ |

## Preferências do Window Maker (WPrefs) no Wayland

O WPrefs também abre na sessão Wayland (XWayland), pelo menu Configurações >
Window Maker, e tudo o que ele grava em `~/GNUstep/Defaults` (e o que o
`setstyle`, o editor de menu e os papéis de parede gravam) passa para o
wlmaker pelo **`big-wm-wprefs-sync`**:

- **No login**, o `startbigwm-wayland` roda `big-wm-wprefs-sync --no-reload`
  antes de o wlmaker ler a configuração (o `big-wm-firstrun wayland` já
  copiou os padrões do Big WindowMaker para `~/GNUstep/Defaults`, para o
  WPrefs começar deles).
- **Durante a sessão**, o autostart `big-wm-wayland-wprefs-sync` roda
  `big-wm-wprefs-sync --watch`, que liga a unidade
  `big-wm-wprefs-sync.path` do `systemd --user` e sai: quem vigia
  `~/GNUstep/Defaults` e `~/GNUstep/Library/WindowMaker` é o systemd, sem
  processo residente (antes, 16,2 MiB de Python a sessão inteira). A cada
  gravação roda `big-wm-wprefs-sync --triggered`, que junta as gravações em
  sequência do WPrefs (0,4 s), sincroniza e recarrega o wlmaker só se algo
  mudou. Medido na VM: 0,51–0,52 s do `wdwrite` até o `Config.plist` do
  wlmaker (o vigia residente: 0,46–0,48 s). Sem `systemd --user`, com
  `WMAKER_USER_ROOT` ou com `--watch --inotify`, vale o vigia por inotify.
- **Recarregar sem sair**: depois de gravar, o sync manda `SIGHUP` ao wlmaker
  (só quando o binário tem o patch 0079 — um wlmaker sem ele terminaria com o
  sinal; nesse caso vale no próximo login). O wlmaker relê o `Config.plist`
  e aplica atalhos, teclado, mouse, foco, posicionamento, cantos ativos, o
  tema e o menu raiz (o menu só se estiver fechado). O mesmo pela ação
  `ReloadConfiguration` ou pelo menu Sessão > Recarregar a configuração.
  Valem só no próximo login: nomes e número das áreas de trabalho
  (`State.plist`) e a tecla de mover janelas para janelas já abertas.
- **Modo claro/escuro** (`big-wm-theme`): o estilo padrão de referência é o
  do modo (`BigWindowMaker.style` ou `BigWindowMaker-Dark.style`), então a
  troca de modo em si não é "mudança do WPrefs": o wlmaker fica com o tema
  curado do modo (`Theme.plist` ou `Theme-Dark.plist`, que o `big-wm-theme`
  escolhe no `ThemeFile`). O `big-wm-theme` chama o `big-wm-wprefs-sync`
  depois de trocar, e o wlmaker recarrega: a troca vale na hora, sem novo
  login.

**Mesclagem.** Cada valor convertido é um item (arquivo + caminho no plist).
O estado da última sincronização fica em `~/.config/wlmaker/.wprefs-sync.json`.
Um item só é gravado quando o valor que vem do Window Maker **mudou** desde a
última vez; o resto dos arquivos do wlmaker fica como está, com os
comentários (a edição é feita no texto, só no trecho do valor). Assim uma
edição à mão no `Config.plist`/`Theme.plist` sobrevive enquanto o WPrefs não
mexer no mesmo item; se mexer, o WPrefs vence (fica registrado no log).
Na primeira vez a referência é a configuração padrão do Big WindowMaker: só
o que o usuário mudou na sessão X11 é levado — exceto os atalhos de teclado,
que vão todos (o Wayland ganha Alt+M, Alt+1…Alt+0 etc., que só existiam no
X11). Um item que volta ao padrão recebe o valor do arquivo padrão do
wlmaker (`/usr/share/big-wm/wlmaker`), não a conversão: o tema curado do Big
WindowMaker volta exatamente como era. O menu raiz é um item só: se o menu
do Window Maker mudar, o `RootMenu.plist` é gerado de novo e uma versão
editada à mão vai antes para `RootMenu.plist.bak-<data>`. O tema também é
tratado inteiro: quando a aparência do Window Maker difere do estilo padrão
do modo, `~/.config/wlmaker/Theme.plist` é gerado do tema curado do modo com
as diferenças por cima (marcado "Gerado pelo big-wm-wprefs-sync" no início)
e o `ThemeFile` aponta para ele; sem diferenças, o arquivo sai e o
`ThemeFile` volta ao tema do modo. Ele é refeito só quando a aparência ou o
modo mudam (uma edição à mão fica até lá e então vai para
`Theme.plist.bak-<data>`). Um `Theme.plist` sem a marca (feito pelo usuário)
ou um `ThemeFile` para outro arquivo não são tocados, e a aparência do
Window Maker não é levada. Ações que só existem no wlmaker do Big WindowMaker (patches) só são
usadas se aparecem no binário instalado: uma ação desconhecida impediria o
wlmaker de iniciar. Sem `~/.config/wlmaker/Config.plist` (sessão Wayland
nunca usada) o sync não faz nada; o primeiro login Wayland faz tudo.

Comandos: `big-wm-wprefs-sync` (sincroniza e recarrega), `--dry-run` (mostra
o que mudaria), `--full` (aplica todos os valores convertidos), `--reload`,
`--watch`, `--open-menu`/`--open-plmenu` (submenus gerados). Testes:
`python3 -I -m unittest discover -s tests/wprefs` (também no `tests/run.sh`),
com arquivos gravados pelo próprio WPrefs 0.96 em
`tests/wprefs/fixtures/wprefs-real`; no CI, `tests/integration/wayland.sh`
muda o estilo com o `wdwrite`, sincroniza e confere na captura que a barra de
título mudou sem reiniciar o wlmaker.

Patches do wlmaker (big-windowmaker/packages, `wlmaker/0075`–`0079`, branch
`feature/wprefs-reload` do fork): 0075 ações `WorkspaceSwitchTo`,
`WindowToWorkspace` e `WindowToggleShaded`; 0076 cantos ativos com comando
(e a correção dos cantos de baixo, que estavam trocados); 0077 `Justify` do
título; 0078 seção `Mouse` (aceleração, duplo clique) e `FocusMode = Sloppy`;
0079 recarregar com `SIGHUP`/`ReloadConfiguration`.

**Legenda:** ✅ já funciona igual no Wayland (nativo, sem conversão) ·
🔄 convertido pelo `big-wm-wprefs-sync` · 🩹 convertido e precisou de patch no
wlmaker (feito) · ❌ não dá (motivo na linha).

### Foco das janelas

| Chave | Wayland | Status |
|---|---|---|
| `FocusMode` (manual / auto, sloppy) | `FocusMode = Click / Sloppy` (a janela sob o ponteiro é ativada, sem subir) | 🩹 0078 |
| `RaiseDelay` (subir sozinha) | o wlmaker não tem auto-raise | ❌ |
| `IgnoreFocusClick` | o wlmaker sempre entrega ao aplicativo o clique que ativa a janela | ❌ |
| `AutoFocus` (focar janelas novas) | sempre ligado no wlmaker | ✅ |
| `CirculateRaise` | Alt+Tab do wlmaker sempre sobe a janela | ✅ |
| `ColormapMode` | não existe colormap no Wayland | ❌ |

### Manipulação de janelas

| Chave | Wayland | Status |
|---|---|---|
| `WindowPlacement` | `WindowPlacement`: center → Center; auto, smart, cascade, random, manual → Smart | 🔄 |
| `WindowPlaceOrigin` | sem equivalente | ❌ |
| `EdgeResistance`, `Attraction` | o wlmaker não tem resistência nem atração nas bordas | ❌ |
| `OpaqueMove`, `OpaqueResize`, `OpaqueMoveResizeKeyboard` | o Wayland sempre move e redimensiona com o conteúdo | ✅ |
| `NoWindowOverDock`, `NoWindowOverIcons` | maximizar e posicionar usam a área útil, sem cobrir Dock e Clip (patches 0031, 0044) | ✅ |
| `DragMaximizedWindow`, `ResizeIncrement` (Mod+roda) | sem equivalente | ❌ |

### Menus

| Chave | Wayland | Status |
|---|---|---|
| `ScrollableMenus` | menus maiores que a tela deslizam (patch 0063) | ✅ |
| `WrapMenus` | submenus abrem do outro lado quando não cabem (patch 0062) | ✅ |
| `MenuScrollSpeed`, `AlignSubmenus` | velocidade e alinhamento fixos | ❌ |
| `ViKeyMenus` (h j k l) | `ViKeyMenus` do `Config.plist`: h j k l como as setas em todos os menus | ✅ |

### Ícones, miniaturas e ergonomia

| Chave | Wayland | Status |
|---|---|---|
| `IconPosition`, `IconificationStyle`, `AutoArrangeIcons`, `MiniPreviewSize`, `MiniwindowPreviewBalloons`, `StickyIcons`, `IconSize`, `EnforceIconMargin` | o wlmaker não tem mini-ícones nem área de ícones (D8) | ❌ |
| `SingleClickLaunch` | o sync copia a chave do WPrefs para o `Config.plist`; o wlmdock e as gavetas a leem (padrão NO, clique duplo, como no Window Maker: D17) | ✅ |
| `MoveDisplay`, `ResizeDisplay` | o wlmaker não mostra posição/tamanho ao mover | ❌ |
| `WorkspaceBorder`, `WorkspaceBorderSize` | sem equivalente | ❌ |
| `AppIconBalloons` | balões dos ícones do Dock, do Clip e dos dockapps sempre ligados, como no Big WindowMaker X11 (D13); a chave não é lida | 🔧 |
| `HelpBalloons`, `WindowTitleBalloons`, `MiniwindowTitleBalloons` | sem esses balões no wlmaker | ❌ |
| `BounceAppIconsWhenUrgent`, `RaiseAppIconsWhenBouncing`, `DoNotMakeAppIconsBounce` | os appicons (`big-wm-appicons`, `docs/wayland-appicons.md`) não pulam | ❌ |
| `PixmapPath` | usado para achar a imagem do `WorkspaceBack` | 🔄 |
| `IconPath` | o wlmdock procura ícones nos diretórios dele | ❌ |

### Dock, Clip e áreas de trabalho

| Chave | Wayland | Status |
|---|---|---|
| `DisableDock` | esconde o autostart do Dock (wlmdock) e o para/inicia na hora; um override do Big Tabbed Dock tem prioridade | 🔄 |
| `DisableClip` | some só a coluna de lançadores do Clip (`wlmdock --clip`); o Clip faz parte do wlmaker (os dockapps se prendem nele) | 🔄 parcial |
| `DisableDrawers` | o wlmaker não tem gavetas | ✅ |
| `ClipAutoraiseDelay`, `ClipAutolowerDelay`, `ClipAutoexpandDelay`, `ClipAutocollapseDelay` | o Clip do wlmaker não sobe, desce nem recolhe | ❌ |
| `CycleWorkspaces` | o wlmaker sempre dá a volta da última para a primeira | ✅ |
| `AdvanceToNewWorkspace`, `DontLinkWorkspaces` | arrastar a janela para a área seguinte não existe | ❌ |
| `WorkspaceNameDisplayPosition` | o nome aparece só no Clip | ❌ |
| Nomes das áreas (`WMState` > `Workspaces`) | `State.plist` > `Workspaces` | 🔄 próximo login |

### Outros (Configurações), expert e caminhos

| Chave | Wayland | Status |
|---|---|---|
| `DisableAnimations`, `IconSlideSpeed`, `ShadeSpeed`, `SmoothWorkspaceBack`, `Superfluous` | o wlmaker não tem animações | ❌ |
| `ColormapSize`, `DisableDithering` | o Wayland é sempre em cores reais | ❌ |
| `NewStyle` (barra de título new/old/next) | um estilo de barra só | ❌ |
| `AntialiasedText` | o wlmaker sempre suaviza | ✅ |
| `HotplugMonitor` | o wlroots trata a conexão de monitores | ✅ |
| `DisableMiniwindows` | o wlmaker não tem mini-ícones | ✅ |
| `NoXSetStuff` | só muda o WPrefs | ✅ |
| `IgnoreGtkHints`, `EnableWorkspacePager`, `UseSaveUnders`, `DontConfirmKill`, `DisableBlinking`, `CycleActiveHeadOnly`, `CycleAllWorkspaces`, `CycleIgnoreMinimized`, `WindowListAppIcons`, `SwitchPanelImages`, `ShowClipTitle`, `HighlightActiveApp`, `KbdModeLock`, `WindowSnapping`, `SnapEdgeDetect`, `SnapCornerDetect`, `SnapToTopMaximizesFullscreen`, `MoveHalfMaximizedWindowsBetweenScreens`, `AlternativeHalfMaximized`, `PointerWithHalfMaxWindows`, `OpenTransientOnOwnerWorkspace`, `WrapAppiconsInDock`, `DbClickFullScreen`, `CloseRootMenuByLeftOrRightMouseClick`, `KeepDockOnPrimaryHead`, `MouseWheelFocus` | recursos que o wlmaker não tem (sessão X11, painel de troca, encaixe nas bordas, meia tela, pager); o duplo clique no título enrola a janela (patch 0019) | ❌ |

### Atalhos de teclado

Nome das teclas: `Mod1`/`Alt`/`Meta` → `Alt`, `Control` → `Ctrl`, `Mod4`/`Super`/`Hyper` → `Logo`,
`Shift`, `Mod2`, `Mod3`, `Mod5`; `Shift+Tab` vira `Shift+…+ISO_Left_Tab` (é o que o wlmaker recebe);
tecla com `Lock` ou nome que o xkbcommon não conhece é ignorada (o wlmaker não iniciaria).

| Ação do Window Maker | Ação do wlmaker | Status |
|---|---|---|
| `RootMenuKey` | `RootMenu` | 🔄 |
| `CloseKey` | `WindowClose` | 🔄 |
| `MaximizeKey` | `WindowToggleMaximized` | 🔄 |
| `MiniaturizeKey` | `WindowMinimize` | 🔄 |
| `RaiseKey`, `LowerKey` | `WindowRaise`, `WindowLower` (o wlmaker ainda não os implementa: só registra no log) | 🔄 |
| `FocusNextKey`, `FocusPrevKey` | `TaskNext`, `TaskPrevious` | 🔄 |
| `NextWorkspaceKey`, `PrevWorkspaceKey` | `WorkspaceNext`, `WorkspacePrevious` | 🔄 |
| `MoveToNextWorkspaceKey`, `MoveToPrevWorkspaceKey` | `WindowToNextWorkspace`, `WindowToPreviousWorkspace` | 🔄 |
| `ExitKey` | `Quit` | 🔄 |
| `RunKey` | `ShellExecute big-wm-open run` | 🔄 |
| `ScreenCaptureKey`, `WindowCaptureKey`, `PartialCaptureKey` | `ShellExecute big-wm-screenshot full / window / area` | 🔄 |
| `SHORTCUT` dos itens do menu raiz | atalho com a ação do item | 🔄 |
| `Workspace1Key` … `Workspace10Key` | `(WorkspaceSwitchTo, "N")` | 🩹 0075 |
| `MoveToWorkspace1Key` … `MoveToWorkspace10Key` | `(WindowToWorkspace, "N")` | 🩹 0075 |
| `ShadeKey` | `WindowToggleShaded` | 🩹 0075 |
| `WindowListKey`, `WindowMenuKey`, `HideKey`, `HideOthersKey`, `MinimizeAllKey`, `VMaximizeKey`, `HMaximizeKey`, `LHMaximizeKey`, `RHMaximizeKey`, `THMaximizeKey`, `BHMaximizeKey`, `TLCMaximizeKey`, `TRCMaximizeKey`, `BLCMaximizeKey`, `BRCMaximizeKey`, `MaximusKey`, `CenterKey`, `KeepOnTopKey`, `KeepAtBottomKey`, `OmnipresentKey`, `RaiseLowerKey`, `MoveResizeKey`, `SelectKey`, `FocusWindowLeftKey`, `FocusWindowRightKey`, `FocusWindowUpKey`, `FocusWindowDownKey`, `GroupNextKey`, `GroupPrevKey`, `MarkSetKey`, `MarkUnsetKey`, `MarkBringKey`, `MarkJumpKey`, `MarkSwapKey`, `WorkspaceMapKey`, `LastWorkspaceKey`, `NextWorkspaceLayerKey`, `PrevWorkspaceLayerKey`, `MoveToLastWorkspaceKey`, `MoveToNextWorkspaceLayerKey`, `MoveToPrevWorkspaceLayerKey`, `WindowShortcut1Key` … `WindowShortcut10Key`, `MoveTo12to6Head`, `MoveTo6to12Head`, `WindowRelaunchKey`, `ScreenSwitchKey`, `DockRaiseLowerKey`, `ClipRaiseLowerKey`, `ToggleKbdModeKey`, `KeychainTimeoutDelay` | o wlmaker não tem a ação (lista de janelas, menu da janela pelo teclado, ocultar aplicativo, meia tela/cantos, manter acima, marcas, pager, troca de idioma do teclado por janela); o atalho não é criado | ❌ |

### Cantos ativos

| Chave | Wayland | Status |
|---|---|---|
| `HotCorners`, `HotCornerDelay`, `HotCornerActions` | `HotCorner`: `TriggerDelay` e `TopLeftEnter`… com `(ShellExecute, "comando")`; `big-wm-lock` vira `LockScreen`. O grupo vai inteiro (canto vazio = sem ação) | 🩹 0076 |
| `HotCornerEdge` | o canto do wlmaker é o último pixel | ❌ |

### Mouse e teclado

| Chave | Wayland | Status |
|---|---|---|
| Velocidade (`xset m N/10 T` no `autostart`) | `Mouse = { AccelSpeed; AccelProfile; }` do libinput (escala logarítmica: 2 → 0, 10 → 1; `1/1` = Flat) | 🩹 0078 |
| Limiar (`T` do `xset m`) | o libinput não tem limiar | ❌ |
| `DoubleClickTime` | `Mouse.DoubleClickTime` (duplo clique no título); os aplicativos WINGs leem o próprio `WMGLOBAL` | 🩹 0078 |
| `ModifierKey` (arrastar janelas) | `Cursor.MoveWindowModifier` (janelas abertas depois da mudança) | 🔄 |
| `MouseLeftButtonAction`, `MouseMiddleButtonAction`, `MouseRightButtonAction`, `MouseBackwardButtonAction`, `MouseForwardButtonAction`, `MouseWheelAction`, `MouseWheelTiltAction`, `DisableWSMouseActions` | `RootMouse` do `Config.plist`: cada botão abre o menu de aplicativos (segurado, soltar num item o executa; clicado, o menu fica, e o mesmo botão em outro ponto o reabre ali) ou nada; a roda e a inclinação trocam de área de trabalho ou de janela (para cima: a seguinte, como o Button4 do Window Maker); `DisableWSMouseActions` desliga tudo. `OpenWindowListMenu` e `SelectWindows` ainda não fazem nada no Wayland | 🔧 |
| Repetição do teclado (`xset r rate D R` no `autostart`) | `Keyboard.Repeat` (`Delay`, `Rate`). O painel de teclado do WPrefs 0.96 não é compilado ("not_yet_fully_implemented") | 🔄 |
| Layout do teclado | as duas sessões leem o do sistema (`localectl`) | ✅ |

### Aparência (estilo) e fontes

Texturas: `solid` → `SOLID`; `hgradient`/`vgradient`/`dgradient` → `HGRADIENT`/`VGRADIENT`/`DGRADIENT`;
`mhgradient`/`mvgradient`/`mdgradient` → degradê da primeira à última cor; `igradient` → cor média;
`thgradient`/`tvgradient`/`tdgradient` → o degradê, sem a imagem; `tpixmap`/`spixmap`/`cpixmap`/`mpixmap`/`fpixmap`
→ a cor de fundo da textura (o wlmaker não desenha imagens nas barras). Cores: `#rgb`, `#rrggbb`,
`#rrrrggggbbbb`, `rgb:r/g/b` e nomes do X11 (`rgb.txt`). Fontes (fontconfig ou XLFD): primeira família,
negrito a partir de `weight=180`/`bold`, `pixelsize` ou `size` (pontos × 96/72).

| Chave | Wayland (`Theme.plist`) | Status |
|---|---|---|
| `FTitleBack`, `UTitleBack` | `Window.TitleBar.FocussedFill`, `BlurredFill` | 🔄 |
| `FTitleColor`, `UTitleColor` | `Window.TitleBar.FocussedTextColor`, `BlurredTextColor` | 🔄 |
| `TitleJustify` | `Window.TitleBar.Justify` (Left/Center/Right) | 🩹 0077 |
| `ResizebarBack` | `Window.ResizeBar.Fill` | 🔄 |
| `FrameBorderColor`, `FrameBorderWidth` | `Window.Border.Color`, `Width` | 🔄 |
| `FrameFocusedBorderColor`, `FrameSelectedBorderColor` | o wlmaker tem uma cor de borda só | ❌ |
| `PTitleBack`, `PTitleColor` (dona da janela focada) | o wlmaker não tem esse estado | ❌ |
| `MenuTextBack`, `MenuTextColor`, `MenuDisabledColor` | `Menu.Item.Fill`, `EnabledTextColor`, `DisabledTextColor` | 🔄 |
| `HighlightColor`, `HighlightTextColor` | `Menu.Item.HighlightedFill` (sólido), `HighlightedTextColor` | 🔄 |
| `MenuStyle` | `flat` → `Menu.Item.BezelWidth = 0`; `normal`/`singletexture` → 1 (a textura é sempre por item) | 🔄 |
| `MenuTitleBack`, `MenuTitleColor`, `MenuTitleFont` | o título dos menus usa o estilo da barra de título das janelas | ❌ |
| `IconBack` | `Tile.Fill` (ladrilhos do Clip e dos dockapps) | 🔄 |
| `ClipTitleColor`, `ClipTitleFont` | `Clip.TextColor`, `Clip.Font` | 🔄 |
| `CClipTitleColor` | o Clip do wlmaker não recolhe | ❌ |
| `IconTitleColor`, `IconTitleBack`, `IconTitleFont` | sem mini-ícones | ❌ |
| `WindowTitleExtendSpace`, `MenuTitleExtendSpace`, `MenuTextExtendSpace` | alturas fixas no tema | ❌ |
| `WindowTitleFont`, `MenuTextFont` | `Window.TitleBar.Font`, `Menu.Item.Font` | 🔄 |
| `LargeDisplayFont` | `TaskList.Font` (a lista do Alt+Tab, o texto grande do wlmaker) | 🔄 |
| `SystemFont`, `BoldSystemFont`, `DefaultFontSize` (`WMGLOBAL`) | o WPrefs e os outros aplicativos WINGs leem o `WMGLOBAL` também no XWayland | ✅ |
| `WorkspaceBack` | papel de parede: imagem (`spixmap`/`fpixmap` → fill, `mpixmap` → fit, `cpixmap` → center, `tpixmap` → tile, caminho resolvido pelo `PixmapPath`) ou cor (`color:#rrggbb`) em `~/.config/big-wm/wallpaper`, aplicado pelo `big-wm-wallpaper` (swaybg); a cor também em `BackgroundColor` | 🔄 |
| `WorkspaceSpecificBack` (fundo por área) | o swaybg é um fundo para todas as áreas | ❌ |
| Estilos e temas (`setstyle`, menu Aparência) | menus Aparência > Temas e Estilos gerados pelo `big-wm-wprefs-sync --open-menu` (`setstyle` + sync) | 🔄 |

### Menu raiz (editor de menu do WPrefs) e atributos

| Item do `WMRootMenu` | `RootMenu.plist` | Status |
|---|---|---|
| `EXEC`, `SHEXEC` | `ShellExecute` (`arandr` → `big-wm-display-resolution`, `xkill` → `big-wm-kill`, `big-wm-zoom in` → `ZoomIn`, `big-wm-zoom out` → `ZoomOut`, `wmake-zones CMD` → `Zones, CMD`, `big-wm-lock` → `LockScreen`; `big-wm-locate-pointer` sai, só X11) — ver [menu-configuracoes.md](menu-configuracoes.md) | 🔄 |
| `SHORTCUT` | atalho no `KeyBindings` | 🔄 |
| `OPEN_PLMENU "\|\| big-wm-appmenu …"` | `GeneratePlistMenu "big-wm-appmenu --wlmaker …"` | 🔄 |
| `OPEN_PLMENU` (outro comando ou arquivo), `OPEN_MENU` (diretórios `WITH` comando, arquivo de menu no formato antigo, `\| comando`) | `GeneratePlistMenu "big-wm-wprefs-sync --open-…"`, convertido ao abrir a sessão; `WITH setstyle` sincroniza o estilo, `WITH wmsetbg` vira `big-wm-wallpaper` | 🔄 |
| `WORKSPACE_MENU` | submenu com Nova, Remover a última, Anterior, Próxima | 🔄 |
| `EXIT`, `SHUTDOWN` | `Quit` | 🔄 |
| `RESTART` (sem argumento) | "recarregar a configuração" (`big-wm-wprefs-sync`): o wlmaker relê tudo, o Dock e o Clip recomeçam, e o Dock, o Clip, os dockapps e os appicons que tinham caído voltam (o compositor em si não reinicia sem fechar a sessão) | 🔄 |
| `RESTART outro-wm`, `HIDE_OTHERS`, `SHOW_ALL`, `ARRANGE_ICONS`, `REFRESH`, `SAVE_SESSION`, `CLEAR_SESSION`, `LEGAL_PANEL`, `WINDOWS_MENU`; comandos com `%a`/`%A` (perguntam) ou `%w`/`%W` (id de janela X11) | o item sai do menu Wayland (submenu vazio também) | ❌ |
| `WMRootMenu` como caminho de um arquivo de menu | lido (plist ou formato antigo com `#include`) | 🔄 |
| Atributos de janela (`WMWindowAttributes`: sem barra, sempre acima, área fixa, ícone…) | `WindowAttributes` do `Config.plist` (o sync traz do Inspetor): `NoMiniaturizeButton`, `NoCloseButton` e `NoResizebar`, pelo app ID (Wayland) ou instância/classe (X11), com `*` para todos; janela de tamanho fixo sem a barra de redimensionar, como no Window Maker. Os outros atributos (sem barra de título, sempre acima, área fixa, ícone) ainda não | 🔧 |
| Idioma (locale) e terminal | o WPrefs não tem esses painéis; as duas sessões usam o idioma do sistema e o `big-wm-open terminal` | ✅ |

**Contagem** (linhas das tabelas acima): ✅ 15 já funcionam no Wayland ·
🔄 40 convertidos pelo `big-wm-wprefs-sync` · 🩹 8 convertidos com patch no
wlmaker (feitos, 0075–0079) · 🔧 2 com o Dock do Window Maker (0084, 0086: D13, D17) · ❌ 34 sem equivalente. As linhas ❌ juntam cerca
de 160 chaves e itens do WPrefs, quase todos de recursos que o wlmaker não
tem: mini-ícones e área de ícones, balões fora do Dock/Clip, animações, regras por aplicativo,
meia tela e encaixe nas bordas, ações de cliques na área de trabalho.

## Dock, Clip e bandeja

| ID | Recurso | X11 | Wayland | Solução / arquivo | Teste | Status |
|---|---|---|---|---|---|---|
| D1 | Lançadores no Dock | ✅ | ✅ | `data/wlmaker/State.plist` | VM | ✅ |
| D2 | Indicador de aplicativo em execução no Dock | ✅ três pontinhos no canto do lançador cujo aplicativo não está aberto; pontilhado enquanto abre | ✅ o mesmo: os três pontinhos do Window Maker (make3Dots) quando o aplicativo do `AppID` não tem janela, o ladrilho pontilhado enquanto abre (até a janela aparecer, no máximo 10 s); lançadores sem `AppID` contam como abertos enquanto o processo lançado vive | wlmaker patch 0086 | teste unitário do wlmaker (`launcher`: pontinhos sem janela, nenhum com janela); captura headless | ✅ |
| D3 | Dockapps (relógio/calendário, volume, CPU, memória, rede, organização de janelas, histórico, desligar, olhos) | ✅ | ✅ os mesmos do Dock do X11, pelo XWayland (wlmaker 20: a janela de ícone vira o ladrilho, com a forma do X Shape, os menus por cima de tudo e os diálogos), na ordem do Dock do X11 (`Dock.Dockapps`); os olhos são o `wlmeyes --dockapp` (o wmeyes no XWayland não vê o ponteiro). Sem XWayland ou sem o programa: os nativos `wlm*`. Voltam para onde estavam ao abrir de novo (`Dockapps.plist`) | `big-wm-dockapps` (lista em `~/.config/big-wm/dockapps`; pula os da lista `Removed`) | Xvfb com wlmaker aninhado e Window Maker lado a lado (`docs/wayland-dockapps.md`, 07/11); VM instalada (07/11) | ✅ |
| D3b | Dockapp acoplado inicia com a sessão | ✅ o Window Maker acopla dockapp com "Iniciar quando o Window Maker iniciar" ligado (patch 0016 do windowmaker; o usuário ainda desliga nas Configurações do ícone); `big-wm-dockapps-autolaunch` liga uma vez os acoplados antes disso (classe `DockApp` ou programa do catálogo do menu Configurações > Dockapps: wmfsm, wmglobe, wmgtemp, wmcliphist, wmeyes...) e respeita quem foi desligado depois | ✅ `big-wm-dockapps` inicia, além do padrão, os dockapps do catálogo que estão em "Order" (Clip) ou "Dock" do `Dockapps.plist`; os de `Removed` não | windowmaker patch 0016; `session/lib/big-wm-dockapps-autolaunch`; `session/bin/big-wm-dockapps` | Xvfb: wmaker do build com o ícone arrastado ao Dock (wmcpuload, wmglobe, wmfsm, wmcliphist, `wmeyes -w` gravados com `AutoLaunch = Yes`; xterm com `No`; o wmaker sem o patch grava `No`); `tests/run.sh` (migração com classes próprias e Thunar intocado; Wayland com Order/Dock/Removed), os dois com controle negativo; cópia do `WMState` real: só os 6 dockapps mudam | ✅ |
| D4 | Dockapp de volume | ✅ wmix | ✅ `wlmmixer` (nativo, PulseAudio/PipeWire) | patch do wlmaker (big-wm-packages) | VM: sessão real (captura 26/10) | ✅ |
| D5 | Dockapps X11 (wmcube, wmfsm, wmglobe, wmgtemp, wmshutdown...) | ✅ | ✅ os conferidos no laboratório entram no menu Configurações > Dockapps do Wayland (com o XWayland); os outros ficam no item "Sobre os dockapps do X11" | wlmaker 20 (patches 0123, 0124); `big-wm-appmenu` (`XWAYLAND_DOCKAPPS`) | Xvfb com wlmaker aninhado (07/11): menu do wmcliphist, diálogo do wmshutdown (sem o barramento do sistema), wmeyes parado (por isso o wlmeyes) | ✅ |
| D6 | Bandeja (StatusNotifierItem): rede, atualizações, Bluetooth, som (Sound Switcher Indicator) | ✅ wmsystemtray + snixembed | ✅ `big-wm-tray`: o mesmo ladrilho de 64×64 do wmsystemtray, **um dockapp como os outros** (o wlmaker adota a superfície layer-shell de namespace `wlmaker-dockapp` como ladrilho: arrasta-se entre o Dock, o Clip e as gavetas com o fantasma, solta fora explode e entra em `Removed` — o autostart (`--autostart`) não a inicia mais, volta por Configurações > Dockapps —, menu do Window Maker dos dockapps, Dock position; começa no Dock, depois dos lançadores, pelo `Dock.Dockapps` do `State.plist`; a região de entrada são só os ícones e as setas, o resto do ladrilho é do wlmaker): 4 ícones de 24×24 (ou 9 de 16×16, Configurações... > Ícones pequenos, o `-s`), paginação `<- 1/2 ->` com as setas do XPM do wmsystemtray e a fonte 5x8 (clique nas setas, roda sobre elas, SIGUSR1/SIGUSR2); fundo do Tile do tema do wlmaker, claro ou escuro na hora (`big-wm-theme`); balão do Window Maker com o ToolTip/Title/Id do item e, sobre o resto do ladrilho, o balão do wlmaker com o nome do dockapp; esquerdo/meio/direito/rolagem vão para o item (menu dbusmenu), direito fora dos ícones abre o menu do Window Maker do ladrilho (Configurações... > Ícones pequenos, Terminar com a confirmação do wlmaker); ícone por IconName, IconThemePath, IconPixmap, atenção, sobreposição e, quando o tema não tem o nome (pamac-tray no início: `org.manjaro.pamac`), o ícone do .desktop. Igual aos outros dockapps (wlmaker patches 0097–0099) | `session/bin/big-wm-tray` | CI e contêiner: `tests/integration/wayland-tray.sh` (30 verificações: arrastada do Dock para o Clip e de volta, menu do wlmaker fora dos ícones; 1/2 com 5 itens falsos, setas e roda pelo ponteiro virtual do compositor, Activate/SecondaryActivate/ContextMenu/Scroll, balão, Passive→Active, modo escuro na tela, instância única); `tests/run.sh` (paginação, áreas de clique, balão, temas); VM live: wlmaker aninhado no X11 ao lado do wmsystemtray real com nm-applet e pamac-tray (capturas 27/10); VM instalada: nm-applet, pamac-tray e Sound Switcher com ícone pelo tema (`--state`); VM instalada com os pacotes deste ramo, wlmaker aninhado na sessão Wayland: a bandeja no Dock, arrastada para o Clip (fantasma) e de volta, menu do Window Maker, solta fora (kaboom, Removed, `--autostart` não a inicia, aberta de novo volta ao Dock), menu dbusmenu do nm-applet por cima de tudo (capturas 27/10) | ✅ |
| D7 | Ícones XEmbed antigos (GtkStatusIcon) | ✅ | ❌ não existe XEmbed no Wayland | apps atuais usam SNI | — | ❌ P3 |
| D8 | Ícones de janelas minimizadas | ✅ (com ícone de reserva) | 🔧 miniaturizar esconde a janela (botão, menu da janela, pedido do app; Alt+Tab ou ativação a devolve), sem mini-ícone; o Big Tabbed Dock lista as janelas (foreign-toplevel) | wlmaker patches 0020, 0021 e 0042; a "Icon area" é roadmap upstream | teste unitário do wlmaker | 🔧 P2 |
| D9 | Clip no canto superior esquerdo com Navegador e Arquivos fixos | ✅ | ✅ `wlmdock --clip` (`Clip.Launchers` no `State.plist`) | autostart `big-wm-wayland-clip` com `WLR_RENDERER=pixman` (o wlmdock caía no nó DRM e ficava invisível) | VM: sessão real (captura 26/10); CI: Dock e Clip sobem e saem com status 0 junto com o compositor | ✅ |
| D10 | Menu do botão direito no Dock, Clip e dockapps (como no X11) | ✅ | ✅ o menu do Window Maker em todo ladrilho: no Dock, **Dock position** (Normal / Auto raise & lower / Manter sobre outros), **Add a drawer**, **Executar**, **Trazer aqui** (ou Mostrar Aqui), **Esconder** (ou Mostrar), **Configurações...**, **Terminar**; no Clip, **Opções do Clip** (Manter sobre outros, Autoraise) no lugar dos dois primeiros e **Remover Ícone** nos lançadores; desabilitado o que não se aplica, como no X11 (Trazer aqui/Esconder sem janela aberta, Terminar sem processo). Textos do `pt.po` do Window Maker (Add a drawer, Normal e Auto raise & lower não são traduzidos lá); Posição do Dock como no `pt_BR.po` da sessão X11 (wlmaker 20). Sem duplicar: o "Preferências" dos dockapps virou o **Configurações...** deles (submenu com as opções, como antes), "Lançar/Encerrar/Remover" do wlmdock deram lugar a Executar/Terminar/arrastar para fora. Extras que já existiam e não têm par no X11 ficam depois: mover para cima/baixo, mover Dock/Clip de lado, Restaurar lançadores padrão. **Terminar** pede confirmação como no X11: o diálogo do wlmaker no estilo do Window Maker ("Terminar Aplicação", "... será fechado à força. Qualquer mudança não salva será perdida. Confirme, por favor.", Não / Sim com Enter), com o logo do Dock | wlmaker patches 0084 e 0088 (diálogo; o compositor abre o menu também para os ladrilhos do `wlmdock`); `big-wm-dock-settings` (DockSettingsCommand) | headless: capturas dos menus; CI: `wayland-dock.sh` (captura) | ✅ |
| D11 | Arrastar dockapps e lançadores entre o Dock e o Clip, com o fantasma do lugar | ✅ | ✅ o ladrilho vai com o ponteiro e o fantasma (o ícone embranquecido, como o MakeGhostIcon) mostra onde vai ficar: no próprio dock até 3 ladrilhos de distância, no outro quando bem em cima dele (wDockSnapIcon); ao soltar, o ícone desliza até o lugar. Lançadores vão para os lançadores do Dock ou do Clip; dockapps para os dockapps do Dock (logo depois dos lançadores dele) ou do Clip. Dockapps se arrastam pela borda do ladrilho (ou com Alt), como no X11. A bandeja (`big-wm-tray`) é um desses dockapps (D6). Gavetas: D15 | wlmaker patches 0080, 0082, 0084 | CI: `tests/integration/wayland-dock.sh` (Clip → Dock → Clip pelo ponteiro virtual, `Dockapps.plist` e `DockappTiles`; a bandeja vai para depois do dockapp e volta); teste unitário `tile_drag.snap`, `dockapps.two_docks`; capturas headless | ✅ |
| D12 | Soltar fora do Dock/Clip: "kaboom" | ✅ ícone de aplicativo fechado explode (DoKaboom) e sai do dock; aplicativo aberto ou travado volta para o dock (com Alt, um aberto sai sem explodir e vira ícone solto) | ✅ a mesma animação (pedaços de 4×4, metade sorteada, a cada 20 ms, até saírem da tela) e as mesmas regras para lançadores (Travado = `Lock = Yes`). Dockapp: no X11 um dockapp aberto voltaria ao Dock (ou, com Alt, ficaria solto); no Wayland não há ícones soltos, então — como pedido — ele explode, é encerrado e vai para `Removed` no `Dockapps.plist` (não inicia mais com a sessão até ser aberto de novo pelo menu Configurações > Dockapps) | wlmaker patches 0080, 0084; `big-wm-dockapps` | CI: `wayland-dock.sh` (processo encerrado, `Removed`); teste unitário `dock_fx.kaboom`; capturas headless | ✅ (diferença de regra para dockapps documentada) |
| D13 | Balão com o nome sobre os ícones do Dock/Clip (`AppIconBalloons`) | ✅ | ✅ o balão do Window Maker (caixa arredondada, contorno e ponta, Noto Sans Bold 12 px, atraso de 1 s e sem atraso ao passar de um ícone para o outro): nome e (comando) para lançadores e dockapps, o nome da área no Clip quando tem mais de 5 letras; cores do tema (`Balloon` no `Theme.plist`, padrão preto no branco como no X11 claro e escuro) | wlmaker patches 0080, 0084 | teste unitário `dock_fx.balloon` (posição, desenho, atraso); CI `wayland-dock.sh` (captura) | ✅ |
| D14 | Dock position: Normal, Auto raise & lower, Manter sobre outros (e Opções do Clip) | ✅ | ✅ Normal põe o Dock (lançadores, dockapps, gavetas e a bandeja) abaixo das janelas, Manter sobre outros acima (padrão), Auto raise & lower sobe 600 ms depois de o ponteiro chegar e desce depois de sair (ClipAutoraiseDelay/ClipAutolowerDelay); guardado como `Lowered`/`AutoRaiseLower`, os nomes do WMState. Conferido com uma janela GTK arrastada sobre o Dock: antes o Normal não descia o Dock (as janelas ficavam abaixo da camada bottom do layer-shell, corrigido) e o Auto raise ficava levantado (a troca de camada perdia o "leave", agora o ponteiro é conferido a cada segundo) | wlmaker patches 0084, 0095, 0096 | headless: capturas com a janela sobre o Dock nos três níveis (Manter sobre outros: Dock por cima; Normal: janela por cima; Auto raise: janela por cima, Dock por cima com o ponteiro nele, por baixo de novo ao sair) | ✅ |
| D15 | Gavetas (Add a drawer) | ✅ | ✅ como no Window Maker: **Add a drawer** põe o ladrilho da gaveta (ícone `Dock.DrawerIcon`, o Drawer do X11, com a seta) depois do lançador clicado; clique duplo (ou simples, com SingleClickLaunch) abre/fecha; com **Autocollapse** abre 600 ms depois de o ponteiro chegar e fecha 1 s depois de sair; lançadores e dockapps entram arrastados (sobre o ladrilho da gaveta ela abre), saem e se reordenam com o fantasma; o menu dos ícones da gaveta tem **Drawer options** (Manter sobre outros e Autoraise seguem o Dock, desabilitados como no X11; Minimizado; Autocollapse) e **Remover Ícone**; o ladrilho da gaveta tem **Remove drawer** no lugar de Terminar, com o diálogo "Drawer / All icons in this drawer will be detached!" (Ok/Cancelar) se não estiver vazia; vazia, solta fora explode; com ícones, volta para o lugar. Guardado no `State.plist` (entrada `Drawer = Yes; Id; AutoCollapse; Collapsed; Launchers` do Dock) e no `Dockapps.plist` (`Drawer.<Id>`) | wlmaker patches 0089–0092; `Dock.DrawerIcon` no `State.plist` | headless: capturas (Add a drawer, arrastar para a gaveta com o fantasma, menus, diálogo, kaboom da gaveta vazia, reinício com a gaveta e o dockapp nela); unitários `drawer.entry`, `dock_launchers.edited`, `launcher.drawer` | ✅ |
| D16 | Configurações... do lançador ("Configurações de Aplicação na posição Dock") | ✅ | ✅ `big-wm-dock-settings`: caminho e argumentos, AppID, **Comando para o botão do meio** (`PasteCommand`, %s é a seleção), **Comando para arquivos arrastados e soltos** (`DropCommand`, %d são os arquivos), imagem do ícone (Navegar...), Iniciar com a sessão (`AutoLaunch`), Travado (`Lock`); também os lançadores das gavetas (`launcher Drawer.<Id> N`); dockapps: o submenu com as opções deles. O botão do meio num lançador lê a seleção primária (senão a área de transferência) e roda o PasteCommand; arquivos arrastados de um aplicativo e soltos num lançador (Dock, Clip ou gaveta aberta) rodam o DropCommand. O wlmaker não tinha arrastar e soltar entre aplicativos: agora tem (wl_data_device, com o ícone arrastado); o wlmdock não recebe a soltura, o compositor pega o text/uri-list do aplicativo. Os comandos rodam com `/bin/sh -c` como no X11, mas a seleção e os caminhos vão como argumentos ("$@"), sem passar pelo shell | `session/bin/big-wm-dock-settings`; `DockSettingsCommand` no `Config.plist`; wlmaker patches 0093, 0094 | headless: Travado (como antes); PasteCommand pelo botão do meio no Clip e numa gaveta com `wl-copy --primary` (texto com `;`, `$(...)` e aspas chegou intacto num só argumento); arrastar dois arquivos de uma janela GTK para um lançador do Clip e de uma gaveta (DropCommand recebeu os caminhos decodificados); arrastar entre janelas GTK passou a funcionar | ✅ |
| D17 | Clique duplo para abrir (`SingleClickLaunch = NO`); clique duplo em aplicativo aberto o mostra | ✅ | ✅ igual; `SingleClickLaunch = Yes` no `Config.plist` volta ao clique simples; o tempo é o `Mouse.DoubleClickTime` | wlmaker patch 0086 | — | 🔧 sem teste automático |
| D18 | Clicar fora de um menu de aplicativo (popup) o fecha | ✅ | ✅ clicar na área de trabalho encerra o grab do xdg_popup (antes o menu do GTK ficava aberto) | wlmaker patch 0085 | headless: menu de um GtkMenuButton fecha com o clique na área de trabalho; sem o patch, continua aberto (contraprova) | ✅ |
| D19 | Menus de contexto e submenus no lugar (XWayland e Wayland nativo, perto das bordas e em vários monitores) | ✅ | ✅ no ponteiro, invertendo perto da borda da saída; antes, menus do XWayland iam longe (GParted) e os do Wayland passavam da borda | wlmaker 34, patch 0147 | `tests/integration/wayland-popups.sh` (33: 5/6 falham; 34: 6/6); laboratório: Thunar, Kate, GTK X11, dois monitores ([wayland-popup-regression-tests.md](wayland-popup-regression-tests.md)) | ✅ (sessão real: próximo login) |
| D20 | Arrastar o Dock e o Clip | ✅ o Clip vai para qualquer lugar; o Dock corre pela borda e troca de lado e de monitor | ✅ segurar e arrastar pelo Clip ou pelo quadrado principal do Dock leva tudo junto (lançadores, dockapps, faixas do Clip, gavetas), também entre monitores. O Clip fica onde for solto; o Dock, na borda mais próxima. Solto um sobre o outro: trocam de lugar ou o de baixo abre espaço. Sem o monitor, vai para o principal e volta com ele. Posição em `Edge`, `Anchor`, `Offset`, `Inset` e `Output` do `State.plist`. **Restaurar lançadores padrão** só repõe os que faltam, sem tirar os do usuário | wlmaker 27, patches 0227–0233; `big-wm-tray` (posição pelo `Main` publicado em `wlmaker-docks-<display>.plist`) | headless com três monitores: arraste nos três níveis (D14), saída desligada e tela bloqueada no meio do arraste, reinício; unitários `dock_position`, `layer.docked`, `dock_launchers.with_defaults` | ✅ |

## Janelas

| ID | Recurso | X11 | Wayland | Solução / arquivo | Teste | Status |
|---|---|---|---|---|---|---|
| W1 | Barra de título do Window Maker em apps GTK 3/4 e libadwaita | ✅ gtk-nocsd | ✅ gtk-nocsd + protocolo de decoração do KDE | wlmaker patch 0002; `big_wm_nocsd` em `big-wm-env.sh` (só com wlmaker que tem o protocolo) | VM, wlmaker headless: gnome-calculator e gedit (capturas) | ✅ |
| W2 | Barra de título em apps Qt | ✅ | ✅ (`xdg-decoration`) | — | CI | ✅ |
| W3 | Alt+Tab, maximizar, tela cheia, fechar, mover entre áreas | ✅ | ✅ | `Config.plist` | — | 🔧 |
| W4 | Ativação de janela (abrir app já aberto, links) | ✅ | ✅ `xdg-activation-v1` (na área de trabalho atual) | wlmaker patch 0001 | cliente de teste no wlmaker headless; CI | ✅ |
| W5 | Diálogos de arquivo do portal presos à janela | ✅ | 🔧 `xdg-foreign` v1/v2 anunciado; o wlmaker ainda não aplica `set_parent` | wlmaker patch 0008 | — | 🔧 P2 |
| W6 | Métodos de entrada (IBus/Fcitx5) | ✅ | ❌ sem `text-input`/`input-method` no wlmaker | — | CI (XFAIL) | ❌ P2 |

## Bloqueio, energia e serviços

| ID | Recurso | X11 | Wayland | Solução / arquivo | Teste | Status |
|---|---|---|---|---|---|---|
| S1 | Bloquear (menu, Super+L) com a janela OPENSTEP | ✅ xsecurelock + `auth_big_wm`/`saver_big_wm` (PAM pelo `authproto_pam`); i3lock de reserva | ✅ gtklock com o layout do Big WindowMaker (`ext-session-lock`); swaylock de reserva | `big-wm-lock`, `big-wm-lockscreen` | X11 na VM: fundo desfocado, quadradinhos, "Wrong password", desbloqueio pelo PAM, fundo apagado depois, 2× em 192 dpi. Wayland na VM: gtklock bloqueia em 0,21 s, fundo desfocado pelo grim, quadradinhos, "Login failed", desbloqueio, fundo apagado depois | ✅ |
| S1b | Seletor de zonas ou menu do dockapp abertos na hora do bloqueio | ✅ fecham sozinhos depois de 30 s parados (soltam o teclado) | ✅ o seletor larga o teclado para a tela de bloqueio | wmake-zones 0.3.0; wlmaker patch 0117 | X11: na VM, o teclado fica livre 32 s depois de abrir o menu; Wayland: swaylock com o seletor aberto no teste do wmake-zones (falhava sem o patch) | ✅ |
| S2 | `loginctl lock-session` | ✅ xss-lock `--session` | ✅ | `big-wm-lock --watch` | VM | ✅ |
| S3 | Bloquear antes de suspender | ✅ (`XSS_SLEEP_LOCK_FD`) | ✅ swayidle `-w before-sleep` (o wlmaker agora tem `ext-idle-notify`) | wlmaker patch 0009; `big-wm-lock --watch` | swayidle no wlmaker headless; VM (QEMU, S3 `deep`, `systemctl suspend` + `system_wakeup`): swaylock ativo ao retomar, XWayland continua parado | 🔧 na VM a virtio-vga não volta depois de retomar ("Display output is not active"), igual com o wlmaker antes desta etapa: validar em hardware real |
| S4 | Bloqueio com um menu (popup) aberto | ✅ | ✅ o bloqueio encerra as capturas (popup_done) e o teclado vai para o swaylock | wlmaker patches 0004 e 0005 | teste unitário; swaylock + PAM no wlmaker headless | ✅ (confirmar na VM) |
| S5 | Recuperar bloqueio se o locker morrer | — | ✅ outro locker assume o bloqueio abandonado | wlmaker patch 0003 | teste unitário; swaylock no wlmaker headless | ✅ (confirmar na VM) |
| S6 | Notificações | ✅ dunst | ✅ dunst | — | CI | ✅ |
| S7 | Clipboard e seleção primária | ✅ | ✅ | — | CI | ✅ |
| S7b | Histórico da área de transferência (Super+V) | ✅ janela `big-wm-clipboard` (busca sem acento/maiúscula, abas Histórico/Favoritos, menu do botão direito: Copiar, Adicionar aos favoritos/Remover dos favoritos Ctrl+D, Excluir; estrela clicável; acompanha o banco com a janela aberta; Limpar mantendo ou não os favoritos, Preferências: gravar, manter depois de reiniciar, limite, dias, tamanho); grava o dockapp wmcliphist (patch do big-dockapps 9: cada cópia vai ao banco, começa com o histórico salvo, cadeado = favorito, SIGUSR2 recarrega o menu) | ✅ a mesma janela e o mesmo banco; grava o `wl-paste --watch` pelo data-control do wlmaker (sem XWayland; residente só o wl-paste, 2,1 MiB) | `session/bin/big-wm-clipboard` (SQLite em `~/.local/share/big-wm/clipboard.db`, 0600; `persist=false`: em `$XDG_RUNTIME_DIR`); autostart `big-wm-wayland-clipboard`; big-dockapps `wmcliphist-big-wm-history.patch` | `tests/run.sh` (gravação, repetido, sensível/binário/vazio/grande, permissões, limite, limpar, banco corrompido, banco de versão mais nova intocado, sem persistência, gravação desligada); Xvfb com o wmcliphist do patch (histórico salvo no menu, cópia gravada, senha com `x-kde-passwordManagerHint` recusada com controle, SIGUSR2 depois de limpar); wlmaker com Xvfb (cópia gravada, `wl-copy --sensitive` recusada com controle, item escolhido volta pelo wl-copy); X11: item escolhido fica com o xsel depois que a janela fecha. Senha copiada como texto comum não tem como ser reconhecida (a janela diz isso) | ✅ (no X11 a gravação depende do dockapp wmcliphist aberto; a janela avisa quando ele não está) |
| S8 | Rede (nm-applet) | ✅ | ✅ pela bandeja | — | VM | ✅ |
| S9 | Polkit (senha de administrador) | ✅ | ✅ | autostart `big-wm-polkit` | — | 🔧 |
| S10 | Monitores | ✅ Big WM Display Resolution | ✅ Big WM Display Resolution (ARandR e wdisplays fora do padrão) | [display-resolution.md](display-resolution.md) | — | ✅ |
| S11 | Captura de tela e área (menu Captura de tela, Print, Shift+Print) | ✅ scrot (menu) e teclas do Window Maker | ✅ grim/slurp; o slurp não herda mais a entrada padrão do wlmaker (pelo menu ele esperava para sempre) | `big-wm-screenshot` | `tests/run.sh`; wlmaker headless: Área pelo menu raiz | ✅ |
| S12 | Captura de janela (menu, Alt+Print) | ✅ clique na janela (scrot) | 🔧 arrastar em volta da janela (slurp): o wlmaker não oferece `ext-foreign-toplevel-image-capture-source` nem a posição das janelas para o `grim -T` | `big-wm-screenshot window` | wlmaker headless | 🔧 P2 |
| S14 | Forçar o fechamento (Ctrl+Alt+Esc) | ✅ caveira do `xkill` | 🔧 lista das janelas (wlr-foreign-toplevel) com a ativa escolhida e confirmação; sem "clique para matar": o wlmaker não diz qual janela está sob o ponteiro nem o PID do cliente | `big-wm-kill` | Xvfb: Ctrl+Alt+Esc + clique encerrou o xterm; wlmaker headless: calculadora encerrada | 🔧 P2 |
| S13 | Compartilhar tela (portal ScreenCast) | ✅ | ❓ o portal wlr exige `linux-dmabuf` (GPU) | `wlmaker-portals.conf` | CI: SKIP sem GPU | ❓ |

## Desempenho

Sistema instalado na VM do benchmark (QEMU/KVM, virtio-gpu sem 3D,
1920×1080), 5 min depois do login, PSS mediana de 5 boots
([performance-benchmarks.md](performance-benchmarks.md#depois-da-etapa-d-wayland)):

| | X11 (linha de base) | Wayland antes da Etapa D | Wayland depois |
|---|---|---|---|
| PSS da sessão | 249 MiB (318 com o Xorg) | 353 MiB | 247 MiB |
| Gerenciador de janelas / compositor | wmaker 13,5 MiB + Xorg 68,8 | wlmaker 108,6 MiB (OpenGL ES no llvmpipe) | wlmaker 18,3 MiB (pixman: wlmaker patch 0100, sem 3D; menus 0101–0102) |
| Vigia do WPrefs | — | `big-wm-wprefs-sync --watch` 16,2 MiB | 0 (unidade `.path` do systemd) |
| Bandeja | snixembed 21,7 MiB | big-wm-tray 33,3 MiB | 32,1 MiB (Python + GTK 3) |
| XWayland | — | sob demanda (`--lazy_xwayland`, patch 0017): parado em todas as amostras | idem; com o primeiro app X11, 36,6 MiB; sai ~10 s depois do último cliente |

Repouso medido na VM do usuário (live, 2026-11-04): Wayland 0,03–0,04 % de
CPU e ~71 trocas de contexto/s; X11 0,14–0,16 % e 409–561/s, por causa dos
dockapps animados do X11 (G3). Na VM o Xwayland "sob demanda" sobe no login
porque o `spice-vdagent` (só em VM) conecta no `:0`.

O pixman desenha em *dumb buffers* do DRM, que o PSS não conta: Shmem
+7,8 MiB. Com GPU de verdade (sem llvmpipe) o wlmaker continua no OpenGL ES;
`WLR_RENDERER` escolhe à mão. Para baixar mais: uma bandeja nativa em C.

## ISO

| Cenário | Resultado | Evidência |
|---|---|---|
| Live BIOS e UEFI (smoke test), sessão X11 | ✅ | build-iso run 40385383947 |
| Instalação Calamares BIOS e UEFI, login X11 no instalado | ✅ | build-iso run 40385383947 (a falha da UEFI na 1ª tentativa foi download de artefato do GitHub; nova tentativa passou) |
| Login Wayland no sistema instalado (BIOS) | ✅ | VM, entrando pelo greeter |
| Login Wayland no sistema instalado (UEFI) | ❓ | pendente |
| Login Wayland no live, sessão "Big WindowMaker (Wayland)" do LightDM | ✅ | VM, ISO de 2026-11-03 (2026-11-04): wlmaker, wlmdock, dock com abas e Xwayland sob demanda |
| Login Wayland no live, sessão "livecdWayland" | ❌ na ISO de 2026-11-03 → 🔧 | o `startbiglive` terminava em `startbigwm` (X11) e voltava ao greeter; corrigido em biglinux-livecd 80168fa (ramo `feat/mestre-2026-11`, ainda não empacotado). Testado na VM com o script corrigido |
| Login Wayland repetido com o `systemd --user` ainda vivo | 🔧 | o dock com abas atrasava o login em ~5,6 s (5 de 9 logins); corrigido (A14 em [performance-decisions.md](performance-decisions.md)) |

### Novembro de 2026 (wlmaker 20)

| # | Recurso | X11 | Wayland | Onde | Como foi conferido |
|---|---|---|---|---|---|
| A1 | Appicons (ícone de cada aplicativo aberto, canto de baixo à esquerda) | ✅ Window Maker | ✅ `big-wm-appicons` desenha; o wlmaker trata o ponteiro como o Window Maker: menu Mostrar Aqui, Esconder/Mostrar, Executar, Colocar ícone..., Terminar; duplo clique (Shift: aqui; Ctrl: executar; Alt: esconder os outros); botão do meio executa; arrastar para o Dock, o Clip ou uma gaveta (fantasma, Esc cancela) vira lançador com o gtk-launch do .desktop; janelas XWayland também (foreign toplevel) — [appicons-dock-clip.md](appicons-dock-clip.md) | `tabbed-dock/src/ui/btd-appicons.c`; wlmaker `src/appicons.c`, `layer_panel.c`, `tile_drag.c`; wlmaker patch 0129 | Xvfb aninhado e VM instalada (07/11); laboratório aninhado (09/11): GTK 3/4, Qt 6, Chrome e VSCodium pelo XWayland, xterm, app sem .desktop |
| A1b | Ícone acoplado de aplicativo aberto: comando que funciona; duplo clique em aplicativo na bandeja | ✅ (Window Maker do Big WindowMaker: gtk-launch do .desktop; duplo clique roda o comando quando não há janela) | ✅ lançador com o gtk-launch do .desktop ou a linha de comando tratada | wmaker `src/appcommand.c`, `dock.c`; `session/lib/big-wm-dock-commands` (migração, uma vez) | `make check` do wmaker; `tests/run.sh`; Xvfb com controle no wmaker instalado |
| A2 | Info Panel (Sobre o Big WindowMaker) | ✅ duplo clique no ladrilho do Dock, `INFO_PANEL` | ✅ `big-wm-about` pelo duplo clique (`Dock.InfoCommand`, patch 0125) e Sessão > Sobre | `session/bin/big-wm-about` | Xvfb aninhado e VM instalada (07/11) |
| A3 | Menu raiz fixado (arrastar a barra de título), com o botão de fechar | ✅ | ✅ fica aberto depois de uma ação e de um clique fora; fecha no X (patch 0126) | `src/root_menu.c` | Xvfb aninhado (07/11) |
| A4 | Modo escuro sem sair da sessão | ✅ | ✅ janelas, menus, Clip, Dock e lançadores (o `wlmdock` recomeça), ladrilhos dos dockapps, appicons (patch 0128) | `big-wm-theme` → `big-wm-wprefs-sync` → SIGHUP | Xvfb aninhado (07/11) |
| A5 | Menus e dicas de programas sem janela-mãe (menu do wmcliphist) | ✅ | ✅ por cima de tudo, sem decoração, onde o programa os pôs; clique fora fecha (patch 0124) | `src/xwl_surface.c` | Xvfb aninhado (07/11) |

Limite conhecido: numa tela de 800 linhas o Dock do Wayland (com os lançadores
Terminal e Aplicativos, que o Dock do X11 não tem) passa da borda de baixo com
os 10 dockapps; os últimos (wmshutdown, olhos) ficam fora da tela.
