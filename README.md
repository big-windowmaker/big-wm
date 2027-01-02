<p align="center">
  <img src="themes/logo/big-wm.svg" width="150" alt="Logo do Big WindowMaker">
</p>

<h1 align="center">Big WindowMaker</h1>

<p align="center">
  <b>O desktop Window Maker do BigLinux/BigCommunity.</b><br>
  A elegância do NeXTSTEP, a integração de um desktop atual e duas sessões:<br>
  X11 estável e Wayland nativo.
</p>

<p align="center">
  <a href="https://github.com/big-windowmaker/big-wm/actions/workflows/ci.yml"><img src="https://github.com/big-windowmaker/big-wm/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/vers%C3%A3o-1.7.0-informational" alt="Versão 1.7.0">
  <img src="https://img.shields.io/badge/licen%C3%A7a-GPL--2.0--or--later-blue" alt="Licença GPL-2.0-or-later">
  <img src="https://img.shields.io/badge/X11-est%C3%A1vel-2d85c6" alt="X11 estável">
  <img src="https://img.shields.io/badge/Wayland-experimental-orange" alt="Wayland experimental">
  <img src="https://img.shields.io/badge/arch-x86__64-555" alt="x86_64">
  <a href="https://github.com/big-windowmaker/build-iso/releases"><img src="https://img.shields.io/badge/ISO-RC%204-2d85c6" alt="ISO RC 4"></a>
</p>

<p align="center">
  <a href="#-capturas-de-tela">📸 Capturas</a> ·
  <a href="#-baixar-e-instalar">💿 Instalar</a> ·
  <a href="#-recursos">🧩 Recursos</a> ·
  <a href="#-atalhos-de-teclado">⚡ Atalhos</a> ·
  <a href="#-pacotes-e-dependências">📦 Pacotes</a> ·
  <a href="#-desenvolvimento">🔨 Desenvolvimento</a> ·
  <a href="#-contribuir">🤝 Contribuir</a> ·
  <a href="#-in-english">🌎 English</a>
</p>

<p align="center">
  <img src="docs/screenshots/rc1/x11-menu.png" alt="Sessão X11 do Big WindowMaker: menu raiz com Aplicativos e Internet abertos, terminal com o fastfetch mostrando Big WindowMaker, Window Maker 0.96.0 e o tema OneStepBack, o Dock à direita com o Relógio e Calendário, a bandeja, o volume, a música, CPU, memória, rede e a organização de janelas, o Clip à esquerda e o Dock com Abas embaixo" width="100%">
  <br><sub>Sessão X11 (Window Maker): menu raiz, Dock com os dockapps, Clip e o Dock com Abas. RC 1, 12/12/2026.</sub>
</p>

## 💡 Sobre

O Big WindowMaker leva o [Window Maker](https://www.windowmaker.org/), o
gerenciador de janelas no estilo NeXTSTEP, a um desktop completo para o dia a
dia: menu de aplicativos gerado sozinho, bandeja, notificações, bloqueio de
tela, captura de tela, histórico da área de transferência, relógio com
calendário, modo escuro, aplicativos GTK e Qt com a mesma aparência e uma
sessão Wayland com o compositor [wlmaker](https://github.com/phkaeser/wlmaker).

Ele não muda o Window Maker: chama o `/usr/bin/wmaker` como está e põe em
volta o que falta para um sistema atual (systemd `--user`, portais XDG, polkit,
autostart XDG), sem quebrar quem usa Plasma, XFCE ou GNOME na mesma máquina.

### ✨ Destaques

- **Duas sessões, a mesma cara.** Window Maker no X11 e wlmaker no Wayland,
  com o mesmo tema, papel de parede, menus, Dock e atalhos.
- **Pronto no primeiro login.** Dock com Relógio e Calendário, CPU,
  memória, rede, música, volume, desligar e bandeja; Clip com navegador,
  arquivos, terminal, aplicativos e organização de janelas; menu
  Aplicativos por categoria, traduzido; boas-vindas com tutorial.
- **Aparência NeXTSTEP em tudo.** Qt (QTStep), GTK 2/3/4 e libadwaita
  (OneStepBack + barra de título do Window Maker), Firefox (Netscape 4) e
  ícones redesenhados em SVG.
- **Modo claro e escuro** com um comando ou pelo menu Aparência.
- **Organização de janelas**: zonas de encaixe, mosaico automático e Rolagem,
  a faixa de colunas que rola
  ([wmake-zones](https://github.com/big-windowmaker/wmake-zones)).
- **Agenda no Dock**: hora, data e o próximo compromisso, com calendário
  local, ICS e CalDAV e lembretes pelas notificações.
- **Notificações que não roubam o foco**, com central de histórico, busca e
  Não perturbe.
- **Tela de bloqueio OPENSTEP** com teclado na tela e desbloqueio por um
  controle de videogame.
- **Leve.** O Window Maker em si ocupa cerca de 14 MB; a sessão inteira,
  ~250 MiB de PSS aos 5 minutos ([medições](docs/performance-benchmarks.md)).
- **Testado a cada mudança.** Testes estáticos, integração em contêiner com as
  duas sessões e a ISO instalada numa VM (BIOS e UEFI).

## 🧭 Sumário

- **[Guia do usuário](docs/guia-do-usuario.md)**: para quem usa o Big WindowMaker no dia a dia
- [📸 Capturas de tela](#-capturas-de-tela)
- [💿 Baixar e instalar](#-baixar-e-instalar)
- [🧩 Recursos](#-recursos)
  - [Sessões X11 e Wayland](#-sessões-x11-e-wayland)
  - [Dock, Clip e dockapps](#-dock-clip-e-dockapps)
  - [Dock com Abas](#-dock-com-abas)
  - [Organização de janelas (zonas, mosaico e Rolagem)](#-organização-de-janelas-zonas-mosaico-e-rolagem)
  - [Relógio e Calendário](#-relógio-e-calendário)
  - [Notificações](#-notificações)
  - [Modo claro e modo escuro](#-modo-claro-e-modo-escuro)
  - [Tela de bloqueio e teclado na tela](#-tela-de-bloqueio-e-teclado-na-tela)
  - [Área de transferência (Super+V)](#-área-de-transferência-superv)
  - [Menu Recentes](#-menu-recentes)
  - [Mais ferramentas da sessão](#-mais-ferramentas-da-sessão)
- [⚡ Atalhos de teclado](#-atalhos-de-teclado)
- [🔀 X11 × Wayland: o que muda](#-x11--wayland-o-que-muda)
- [📦 Pacotes e dependências](#-pacotes-e-dependências)
- [💻 Comandos](#-comandos)
- [🔍 Como funciona](#-como-funciona)
- [🔨 Desenvolvimento](#-desenvolvimento)
- [🤝 Contribuir](#-contribuir)
- [📚 Documentação](#-documentação)
- [🔗 Projetos relacionados](#-projetos-relacionados) · [🙏 Créditos](#-créditos) · [📜 Licença](#-licença)

---

## 📸 Capturas de tela

> Capturas de 12/12/2026 numa VM (QEMU/KVM, 1280×800; o GRUB em 1024×768) instalada pela ISO,
> com os pacotes do RC 1 e uma conta de teste.

<table>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/rc1/wayland-area-de-trabalho.png" alt="Sessão Wayland (wlmaker): menu raiz com o submenu Aplicativos, terminal com o fastfetch mostrando wlmaker (Wayland), o Dock e o Clip do wlmaker com os mesmos dockapps do X11 e o Dock com Abas embaixo"><br>
      <sub><b>Sessão Wayland (wlmaker)</b>: o mesmo menu, o Dock e o Clip nativos (<code>wlmdock</code>) e os dockapps do X11 pelo XWayland</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/rc1/x11-tema-escuro.png" alt="Modo escuro na sessão X11: terminal com o fastfetch mostrando o tema OneStepBack-Dark e os ícones escuros, o gerenciador de arquivos escuro e o Dock com Abas em cinza-escuro"><br>
      <sub><b>Modo escuro</b> (Aparência &gt; Tema escuro): Window Maker, GTK, ícones e Dock com Abas</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/rc1/x11-mosaico.png" alt="Mosaico automático do wmake-zones no X11: terminal com wmake-zones status (mode=tiling, autotile=on, layout=halves) ao lado de duas janelas do gerenciador de arquivos, uma sobre a outra"><br>
      <sub><b>Mosaico automático</b> do wmake-zones (Super+Shift+Z); o ladrilho Z M R no Dock mostra o modo</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/rc1/x11-bloqueio.png" alt="Tela de bloqueio no X11 sobre a área de trabalho desfocada: logo, grupo Sessão bloqueada com o usuário ana, a máquina big-windowmaker e o campo de senha, os grupos Data e Teclado (Português (Brasil)) e os botões Cancelar e Desbloquear"><br>
      <sub><b>Tela de bloqueio</b> (X11): o layout do teclado com o nome traduzido</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/rc1/x11-relogio-agenda.png" alt="Agenda do Relógio e Calendário aberta ao parar o ponteiro sobre o ladrilho do Dock: sábado, 12 de dezembro de 2026, o mês, o compromisso de agora (22:00 às 23:00) e o de mais tarde (Backup semanal às 23:30), com os botões Novo evento e Abrir calendário"><br>
      <sub><b>Relógio e Calendário</b>: o mês e a agenda do dia ao parar o ponteiro no Dock</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/rc1/x11-calendario-mes.png" alt="Calendário na vista Mês de dezembro de 2026: botões Hoje, Dia, Semana, Mês, Ano, Agenda e Novo evento, o mês pequeno e a lista de calendários à esquerda e os compromissos nos dias"><br>
      <sub><b>Calendário</b>: dia, semana, mês, ano e agenda; local, ICS e CalDAV</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/rc1/x11-central-notificacoes.png" alt="Central de notificações aberta no canto de cima: botão Não perturbe, Limpar, a busca e três notificações (Reunião da equipe, Sistema atualizado e Big WindowMaker RC 1)"><br>
      <sub><b>Central de notificações</b>: histórico, busca e Não perturbe (sininho na bandeja)</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/rc1/x11-area-de-transferencia.png" alt="Janela Área de transferência: Histórico de cópias, botão Modo privado, busca, filtro por tipo e a lista com texto, link e comando, cada um com a hora da cópia, e os botões Limpar, Preferências, Fechar e Copiar"><br>
      <sub><b>Área de transferência</b> (Super+V): histórico, busca, favoritos e modo privado</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/rc1/x11-busca.png" alt="Janela Buscar aplicativos com a busca term: categorias à esquerda e o Terminal Ashy à direita, com a dica Enter abre, setas escolhem, Esc fecha"><br>
      <sub><b>Buscar aplicativos</b> (Alt+Espaço): categorias, busca e Enter para abrir</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/rc1/wayland-bloqueio-teclado.png" alt="Tela de bloqueio escura na sessão Wayland: logo, Sessão bloqueada com o usuário e o campo de senha, Data, o botão Desbloquear e o teclado na tela ABNT2 aberto embaixo"><br>
      <sub><b>Bloqueio no Wayland</b> com o teclado na tela, no modo escuro</sub>
    </td>
  </tr>
</table>

<details>
<summary><b>Mais capturas</b>: área de trabalho, boas-vindas, Monitores, aplicativos com a mesma aparência e a ISO (clique para abrir)</summary>

<p align="center">
  <img src="docs/screenshots/rc1/x11-area-de-trabalho.png" width="640" alt="Sessão X11 com o terminal mostrando o fastfetch: Big WindowMaker, based on BigLinux, Window Maker 0.96.0 (X11), tema OneStepBack; Dock, Clip e Dock com Abas"><br>
  <sub><b>Área de trabalho X11</b> com o fastfetch</sub>
</p>

<p align="center">
  <img src="docs/screenshots/rc1/x11-boas-vindas.png" width="640" alt="Boas-vindas: Apresentando o Big WindowMaker, com a ilustração, quatro páginas (Bem-vindo, Primeiros Passos, Window Maker, Comunidade) e os ícones Um clássico, Menu principal, Janelas, Dock, Clip e Atalhos"><br>
  <sub><b>Boas-vindas</b>: o tutorial do primeiro login, com os atalhos reais da sessão</sub>
</p>

<p align="center">
  <img src="docs/screenshots/rc1/wayland-monitores.png" width="640" alt="Configurações > Monitores na sessão Wayland: perfil, o monitor desenhado em escala, resolução, frequência, escala e orientação à esquerda e as informações do monitor à direita (fabricante, modelo, conector, resolução nativa e atual, tamanho e ano)"><br>
  <sub><b>Configurações &gt; Monitores</b> (Big WM Display Resolution), abas Monitores e Inatividade</sub>
</p>

<p align="center">
  <img src="docs/screenshots/toolkits.png" alt="GTK 2, GTK 3, GTK 4, libadwaita, Qt 5 e Qt 6 com a aparência OpenStep" width="100%"><br>
  <sub><b>GTK 2, GTK 3, GTK 4, libadwaita, Qt 5 e Qt 6</b> com a barra de título do Window Maker (outubro de 2026)</sub>
</p>

Da ISO ao sistema instalado, na mesma VM:

<p align="center">
  <img src="docs/screenshots/rc1/iso-assistente-tema.png" alt="Assistente do modo live na etapa Escolha um estilo de tema: Tema claro e Tema escuro, e a opção Áudio JamesDSP" width="49%">
  <img src="docs/screenshots/rc1/iso-calamares-resumo.png" alt="Instalador Calamares do Big WindowMaker na etapa Revisão: localização, teclado e partições antes de instalar" width="49%">
  <img src="docs/screenshots/rc1/instalado-grub.png" alt="GRUB do sistema instalado no estilo da tela de boot do Window Maker, com as entradas Big WindowMaker Linux, Advanced options e UEFI firmware settings" width="49%">
  <img src="docs/screenshots/rc1/instalado-login.png" alt="Tela de login wdm do sistema instalado: Bem-vindo ao big-windowmaker, o usuário, a sessão Big WindowMaker (X11) e os botões Ajuda, Recomeçar e Entrar" width="49%">
</p>

</details>

---

## 💿 Baixar e instalar

### 📀 ISO (RC 4)

**Big WindowMaker RC 4** (*release candidate*, x86_64, BIOS e UEFI) fica nas
[releases do build-iso](https://github.com/big-windowmaker/build-iso/releases).
O passo a passo completo, com capturas de cada tela (baixar, conferir, gravar
no pendrive, iniciar e instalar), está no
[**guia de instalação**](https://github.com/big-windowmaker#-baixar-a-iso)
da organização. Em resumo:

1. **Baixe** as partes `.7z` da ISO e o `SHA256SUMS` para a mesma pasta (o
   GitHub limita cada arquivo a 2 GB).
2. **Junte e confira:**

   ```sh
   grep '\.7z\.' SHA256SUMS | sha256sum -c   # confere as partes; falha se faltar uma
   7z x big-windowmaker_*.iso.7z.001         # junta a ISO (pacote 7zip)
   grep '\.iso$' SHA256SUMS | sha256sum -c    # confere a .iso
   ```

3. **Grave no pendrive** com o balenaEtcher, o Rufus (modo Imagem DD), o
   Ventoy ou o `dd` (apaga o pendrive; confira o dispositivo com `lsblk`):

   ```sh
   iso=$(ls big-windowmaker_*.iso)
   sudo dd if="$iso" of=/dev/sdX bs=4M status=progress oflag=sync
   ```

4. **Inicie pelo pendrive.** O modo live entra direto na sessão "Big
   WindowMaker Live", sem tela de login: um assistente pergunta idioma,
   teclado e tema e abre a área de trabalho. O usuário do live é
   `bigwindowmaker`, senha `big` (para o `sudo` e se a sessão for
   encerrada). Detalhes: [docs/live-wdm-integration.md](docs/live-wdm-integration.md).
5. **Instale** pelo ícone do Calamares no Dock com Abas e reinicie. Na tela
   de login, escolha **Big WindowMaker** (X11) ou **Big WindowMaker
   (Wayland)** com F2.

Requisitos: processador x86_64, 2 GiB de memória (4 GiB recomendados),
20 GB de disco (40 GB recomendados) e um pendrive de 8 GB. Desligue o
Secure Boot: o GRUB da ISO não traz o *shim* assinado.

As senhas dos programas que usam o Secret Service (Wi-Fi do nm-applet,
Chromium e derivados, Big Remote Play) ficam no chaveiro GNOME Keyring,
aberto pela senha do login nas duas sessões; o Firefox guarda as dele no
próprio perfil, fora do chaveiro:
[docs/chaveiro.md](docs/chaveiro.md).

> [!NOTE]
> A **RC 4** é a candidata à versão final. Instale num computador com
> backup e relate os problemas em
> **Sessão > Relatar problema**. Quem já instalou recebe as correções pelo
> `sudo pacman -Syu`.

### 📦 Pacotes num sistema BigLinux/BigCommunity

O jeito recomendado é o repositório assinado
[`[big-wm]`](https://github.com/big-windowmaker/repo), que traz todos os
pacotes e as atualizações pelo `pacman -Syu`:

1. Confie na chave do repositório (confira a impressão digital antes de
   assinar):

   ```sh
   curl -fsSLO https://raw.githubusercontent.com/big-windowmaker/repo/main/keys/big-wm.asc
   gpg --show-keys big-wm.asc      # 2F36 D64F 633B BA80 052F  4893 4AF5 FC29 61C2 E4AF
   sudo pacman-key --add big-wm.asc
   sudo pacman-key --lsign-key 2F36D64F633BBA80052F48934AF5FC2961C2E4AF
   ```

2. Em `/etc/pacman.conf`, **antes** do primeiro repositório (`[core]`, ou
   `[biglinux-priority]` no BigLinux), acrescente:

   ```ini
   [big-wm]
   SigLevel = Required
   Server = https://github.com/big-windowmaker/repo/releases/download/$arch
   ```

3. Atualize e instale as sessões:

   ```sh
   sudo pacman -Syu big-wm-keyring big-wm-session big-wm-wayland big-wm-welcome big-recovery
   ```

   O `big-recovery` é opcional: acrescenta à tela de login a sessão
   **Recuperação do sistema**, para quando a área de trabalho não abre.

Depois, saia da sessão e escolha **Big WindowMaker** ou **Big WindowMaker
(Wayland)** na tela de login. Mais detalhes (e como voltar um pacote com
problema) no [README do repositório](https://github.com/big-windowmaker/repo#readme).

### 🔨 Compilar a partir do código

Para compilar a partir deste repositório, compile antes as dependências dos
outros repositórios da organização (ou instale-as do `[big-wm]`): Window
Maker, wlmaker, dockapps, temas retrô e gtk-nocsd
([packages](https://github.com/big-windowmaker/packages)), o Dock com Abas
([tabbed-dock](https://github.com/big-windowmaker/tabbed-dock)), a
organização de janelas ([wmake-zones](https://github.com/big-windowmaker/wmake-zones)),
os Monitores ([big-wm-display-resolution](https://github.com/big-windowmaker/big-wm-display-resolution))
e o Relógio e Calendário
([big-wm-clock-calendar](https://github.com/big-windowmaker/big-wm-clock-calendar)).

```sh
git clone https://github.com/big-windowmaker/big-wm.git
cd big-wm/pkgbuild
makepkg -si                       # compila, testa e instala os 11 pacotes
```

Para compilar a sua cópia local (com mudanças ainda não publicadas):

```sh
cd pkgbuild && BIGWM_SOURCE="git+file://$PWD/..#branch=main" makepkg -si
```

---

## 🧩 Recursos

### 🪟 Sessões X11 e Wayland

| | **Big WindowMaker** (X11, padrão) | **Big WindowMaker (Wayland)**, experimental |
|---|---|---|
| Gerenciador | Window Maker 0.96 (`wmaker`, chamado como está) | wlmaker, compositor Wayland nativo, com XWayland para aplicativos X11 |
| Início | `startbigwm` | `startbigwm-wayland` |
| Dock e Clip | os do Window Maker | os do wlmaker (`wlmdock`), com os mesmos lançadores; se o `wlmdock` cair, volta sozinho |
| Reiniciar | "Reiniciar o Window Maker" no menu | "Recarregar a configuração": o wlmaker relê tudo e o Dock, o Clip, os dockapps e os appicons que tinham caído voltam (o compositor não reinicia sem fechar a sessão) |
| Dockapps | nativos do Window Maker | os mesmos programas do X11 pelo XWayland (`big-wm-dockapps`) |
| Bandeja | `wmsystemtray` + `snixembed` | `big-wm-tray` (StatusNotifierItem), um dockapp como os outros |
| Ícones dos aplicativos abertos | appicons do Window Maker | `big-wm-appicons`, no canto de baixo à esquerda |
| Bloqueio | `xsecurelock` com os módulos do `big-wm-lockscreen` | `gtklock` com o layout e o teclado do Big WindowMaker |
| Captura de tela | Spectacle, se instalado; senão `scrot` | Spectacle (pelo `big-wm-kwin-screenshot`) ou `grim` + `slurp` |
| Preferências | WPrefs | WPrefs pelo XWayland; o `big-wm-wprefs-sync` leva ao wlmaker o que ele entende |

Na primeira entrada, o `big-wm-firstrun` aplica a configuração padrão na
conta (Dock, Clip, menus, tema, atalhos) sem sobrescrever o que o usuário já
mudou. As duas sessões rodam o autostart XDG pelo systemd `--user`.

### ⚓ Dock, Clip e dockapps

O **Dock** fica à direita, como no NeXTSTEP, com os dockapps do sistema; o
**Clip**, no alto à esquerda, guarda os lançadores e os dockapps da área de
trabalho. A ordem é a mesma nas duas sessões. No Dock, de cima para baixo:

| Dockapp | Função |
|---|---|
| `big-wm-clock-calendar` | Relógio e Calendário: hora, data, próximo compromisso, agenda e lembretes; abre o calendário (local, ICS e CalDAV). O `wmclock` volta com `/usr/lib/big-wm/big-wm-dock-clock --undo` |
| `wmcpuload`, `wmmemload`, `wmnet` | CPU, memória e rede |
| `wmusic` | controle de música (MPRIS) |
| `wmpulsemixer` | volume da saída e do microfone (PulseAudio/PipeWire) |
| `wmshutdown` | desligar e reiniciar, com confirmação |
| bandeja | `wmsystemtray` no X11, `big-wm-tray` no Wayland, com paginação |

E no Clip:

| Ícone | Função |
|---|---|
| `wmeyes` (X11), `wlmeyes` (Wayland) | os olhos que seguem o ponteiro |
| navegador, arquivos, terminal, aplicativos | lançadores; abrem os programas padrão |
| `wmcliphist` | histórico da área de transferência (os mesmos favoritos da janela do Super+V) |
| `wmake-zones` (X11), `wmake-zones-wl` (Wayland) | modo da organização de janelas (Zonas, Mosaico, Rolagem, desligado) |
| `big-wm-tabbed-dock-dockapp` | controlador do Dock com Abas: alinhamento, borda, monitor |

Numa conta que já existia, o Dock e o Clip do X11 passam a essa ordem no
próximo login se ainda estiverem como vieram; o que você arrumou fica como
está. No Wayland, soltar um ícone em cima de outro, no Dock ou no Clip, põe o
ícone ali e empurra os de baixo uma posição.

Nas duas sessões, segurar o primeiro quadrado do Dock ou o do Clip e arrastar
leva tudo o que está acoplado, também para outro monitor. O Clip fica onde for
solto; o Dock encosta no lado mais próximo. No Wayland, a posição volta no
próximo login, e **Restaurar lançadores padrão**, no menu de clique direito,
põe de volta só os que faltam: os que você acrescentou continuam lá.

Outros dockapps (calendário, bateria, clima, Wi-Fi, cubo 3D, discos...)
entram pela **Central de DockApps** (menu **Configurações**), que mostra cada
um funcionando, instala, põe no Dock ou no Clip e tira. Um dockapp acoplado no Dock ou no Clip volta no próximo login, nas duas sessões. Detalhes:
[docs/appicons-dock-clip.md](docs/appicons-dock-clip.md),
[docs/wayland-dockapps.md](docs/wayland-dockapps.md),
[docs/wayland-appicons.md](docs/wayland-appicons.md),
[docs/dockapps-audio/](docs/dockapps-audio/RELATORIO-FINAL.md).

### 📑 Dock com Abas

Dock horizontal inspirado no OPENSTEP 4.0 beta, em C + GTK 3, com abas
(Geral, Desenvolvimento, Documentos, Temporário e as suas). É nativo nas duas
sessões: janela dock com EWMH no Window Maker, layer-shell no wlmaker. Convive
com o Dock clássico ou o substitui, sem apagar a configuração dele. O
controlador no Dock troca alinhamento e borda; clique duplo abre as
Preferências (também em **Configurações > Preferências do Dock com Abas**).
Super+Alt+1…9 escolhem a aba. Repositório e pacote próprios:
[big-windowmaker/tabbed-dock](https://github.com/big-windowmaker/tabbed-dock).

### 🧱 Organização de janelas (zonas, mosaico e Rolagem)

O [wmake-zones](https://github.com/big-windowmaker/wmake-zones) junta zonas
de encaixe e mosaico automático ao Window Maker (serviço X11 de ~3 MiB que não
acorda em repouso) e ao wlmaker (dentro do próprio compositor), com os mesmos
atalhos. Arrastar uma janela mostra as regiões do layout, e soltar a encaixa
(Esc cancela); Super+Shift+Z liga o mosaico automático (master, colunas,
linhas, grade, BSP, espiral...). Fica em **Áreas de trabalho > Organização de
janelas**, em **Configurações > Organização de janelas** e no ladrilho do Dock
(as teclas Z, M e R escolhem o modo; um clique na tela dele troca o layout, o
algoritmo ou a largura da coluna). O mosaico acompanha os monitores, a área
útil e o Dock.

Super+Shift+R liga a **Rolagem**: as janelas viram colunas de uma faixa mais
larga que a tela, e abrir uma janela não redimensiona as outras. No Wayland a
faixa é contínua, como a do [niri](https://github.com/niri-wm/niri): colunas
que entram e saem pela borda, áreas de trabalho que aparecem quando precisam,
visão geral (Super+O), gestos de três e quatro dedos, abas numa coluna
(Super+W) e, se quiser, os monitores numa faixa só e os atalhos do niri
(Preferências > Rolagem). Cada modo guarda a sua organização.

### 📅 Relógio e Calendário

O [big-wm-clock-calendar](https://github.com/big-windowmaker/big-wm-clock-calendar)
fica no Dock das duas sessões, logo abaixo do ladrilho principal: hora, data
e o próximo compromisso, em cinco layouts (o clique ou a roda do mouse
troca). Parar o ponteiro sobre ele mostra o mês e a agenda do dia; o botão do
meio abre o calendário (`big-wm-calendar`), com as vistas Dia, Semana, Mês,
Ano e Agenda, eventos que se repetem e lembretes pelas notificações. Aceita
calendários locais, assinaturas ICS/WebCal e contas CalDAV; senhas e
endereços de assinatura ficam no chaveiro. O `wmclock` volta com
`/usr/lib/big-wm/big-wm-dock-clock --undo`.

### 🔔 Notificações

O `big-wm-notifications` (C, GTK 3) é o servidor de notificações das duas
sessões. Os balões aparecem sem tirar o foco nem fechar o menu aberto
(override-redirect no X11, layer-shell sem teclado no Wayland), três de cada
vez, e esperam enquanto o ponteiro está em cima. O sininho na bandeja conta
as notificações; o clique abre a central, com o histórico, a busca sem
acento e Limpar, e o botão do meio liga e desliga o Não perturbe. Clicar
numa notificação faz a ação padrão ou traz a janela do aplicativo.
Detalhes: [docs/notifications/](docs/notifications/02-arquitetura.md).

### 🌗 Modo claro e modo escuro

`big-wm-theme dark` (ou **Aparência > Tema escuro**) passa a aparência a um
NeXTSTEP em cinza-escuro: Window Maker, wlmaker, GTK (OneStepBack-Dark), Qt
(QTStepOpenStepDark), Dock com Abas, bandeja, notificações e as janelas do Big
WindowMaker. `big-wm-theme light` volta ao padrão. A escolha fica em
`~/.config/big-wm/theme` e vale nas duas sessões. Detalhes em
[docs/tema-claro-escuro.md](docs/tema-claro-escuro.md) e
[docs/aparencia.md](docs/aparencia.md).

### 🔒 Tela de bloqueio e teclado na tela

`big-wm-lock` (Super+L, menu Sessão, canto ativo e, quando ligado, por
inatividade ou suspensão) mostra a janela de sessão bloqueada no estilo
OPENSTEP sobre a área de trabalho desfocada (ou fundo preto, cinza, papel de
parede ou imagem). A captura bruta nunca vai para o disco; a senha é conferida
pelo PAM do sistema (`authproto_pam` do xsecurelock no X11, gtklock no
Wayland).

- **Senha em qualquer monitor:** o campo aparece em todos (X11 e Wayland) e a
  senha é uma só, levada para o monitor onde se digita, clica ou toca.
- **Caracteres da senha** à escolha: bolinhas (padrão), quadradinhos,
  pontinhos, asteriscos, interrogações, losangos ou nada.
- **Teclado na tela** (botão ⌨ no campo de senha, ou aberto sozinho com tela de
  toque): o mesmo do [big-keyboard](https://github.com/big-windowmaker/big-keyboard),
  nas duas sessões: ABNT2, US e US internacional, símbolos e emojis, Shift e
  AltGr de um toque ou travados, Caps, teclas mortas e repetição. No X11 é
  desenhado pelo próprio módulo; no Wayland é um módulo do gtklock, no mesmo
  processo, sem injetar eventos.
- **Controle de videogame** (Xbox, DualShock/DualSense, Steam Deck,
  genéricos): o direcional move o cursor pelas teclas e os analógicos apontam
  (os gatilhos apertam), A aperta, X apaga, Y é espaço, LB é Shift, RB troca o
  layout, Start desbloqueia, B fecha o teclado.
- **Configurações > Tela de bloqueio** (`big-wm-lock-settings`): fundo,
  desfoque, escurecimento, o que a janela mostra e os caracteres da senha, com
  prévia.
- **Inatividade** (Configurações > Monitores, aba Inatividade; arquivo
  `~/.config/big-wm/idle.conf`, o mesmo nas duas sessões): quando desligar o
  monitor, bloquear a tela e suspender o computador (cada um com o seu
  tempo, ou nunca), escurecer a tela aos poucos antes do primeiro deles (10 s
  a 1 min; mexer o mouse, digitar ou usar o controle traz o brilho de volta)
  e se a suspensão (menu, tampa, botão) bloqueia a tela. O `big-wm-idle`
  cuida de tudo isso (no Wayland o wlmaker bloqueia e o monitor fica
  ligado: no wlroots um monitor desligado é tratado como desconectado) e
  atende o
  `org.freedesktop.ScreenSaver`: enquanto a Steam, um jogo SDL, o Firefox, o
  Chromium, o VLC ou o mpv pedem, nada acontece; e o controle (joystick)
  conta como atividade por 30 s, para jogos em janela. Ao fim do pedido ou
  da atividade a contagem recomeça do zero. Na sessão live não há bloqueio
  automático.

Detalhes: [docs/aparencia.md](docs/aparencia.md) e
[docs/AUDITORIA-2026-11-BLOQUEIO-TECLADO-MOSAICO.md](docs/AUDITORIA-2026-11-BLOQUEIO-TECLADO-MOSAICO.md).

### 📋 Área de transferência (Super+V)

`big-wm-clipboard` guarda o que é copiado num banco SQLite em
`~/.local/share/big-wm/clipboard.db` (permissão 0600), com busca sem acento e
sem maiúscula, favoritos, limite de itens, retenção em dias, tamanho máximo,
pausa e a opção de não manter o histórico depois de reiniciar (o banco vai
para `$XDG_RUNTIME_DIR`). Ao lado do texto, cada cópia guarda a lista de
arquivos e o HTML que oferece, e uma imagem (com miniatura) quando não traz
texto, e os devolve como vieram. A janela ordena por coluna, filtra por tipo,
fixa itens, dá etiquetas, edita o texto (com desfazer), mostra a imagem, gera
o código QR e salva a imagem; o modo privado interrompe toda a gravação até
ser desligado. Não
grava conteúdo marcado como senha pelo gerenciador de senhas nem grande
demais. No X11 quem grava é o
dockapp `wmcliphist` (dependência do `big-wm-session`, no Dock por padrão);
se ele for fechado, a janela avisa. No Wayland, o `wl-paste --watch` pelo
data-control do wlmaker. Na janela, o botão direito do mouse num item abre
Copiar, Adicionar aos favoritos (ou Remover dos favoritos) e Excluir (sai do
histórico e dos favoritos); um clique na estrela também marca o favorito. O
`wmcliphist` mostra os mesmos favoritos (em vermelho, o cadeado dele) e a
janela aberta acompanha o que ele muda. O Ctrl+V sempre cola a última cópia, nunca um favorito. Detalhes:
[docs/clipboard-spectacle/](docs/clipboard-spectacle/README.md) e
[docs/clipboard-root-cause.md](docs/clipboard-root-cause.md).

No terminal, colar é **Ctrl+Shift+V** (no XTerm, **Shift+Insert**). Um Ctrl+V ou
um Insert apertado antes não faz nada no bash das duas sessões
(`/usr/share/big-wm/inputrc`): o padrão dele estragaria a colagem, com `^[[200~`
na frente do comando. O seu `~/.inputrc` vale por cima; se ele inclui o
`/etc/inputrc`, acrescente depois `"\e[2~": redraw-current-line`, ou o Insert
volta ao padrão. Num contêiner que herda as variáveis da sessão, `unset INPUTRC`
devolve o `~/.inputrc`. No X11, Ctrl+Enter na janela do histórico cola na janela
de antes, com o atalho que o programa dela usa.

### 🕘 Menu Recentes

Recentes, no menu raiz depois de Área de transferência, lista os aplicativos
abertos pelo menu e pelo Buscar aplicativos (guardados pelo `big-wm-launch`
em `~/.local/state/big-wm/recent-apps`, só para o usuário) e os arquivos e pastas do
`recently-used.xbel` do GTK: só os locais que ainda existem e nunca os
privados. Mais usados traz os aplicativos abertos mais de uma vez nas últimas
200 aberturas, do mais aberto ao menos. O menu é refeito a cada abertura e tem
a opção de deixar de lembrar.

### 🧰 Mais ferramentas da sessão

| Ferramenta | O que faz |
|---|---|
| **Buscar aplicativos** (`big-wm-launcher`) | Janela GTK com categorias e busca (Alt+Espaço); o rofi é usado quando há `~/.config/rofi/config.rasi` |
| **Boas-vindas** (`big-wm-welcome`) | "Apresentando o Big WindowMaker": tutorial do primeiro login com menu, janelas, Dock, Clip, atalhos reais e configurações ([docs/welcome.md](docs/welcome.md)) |
| **Monitores** (`big-wm-display-resolution`) | Configurações > Monitores nas duas sessões; restaura o layout no login e quando um monitor entra ou sai ([docs/display-resolution.md](docs/display-resolution.md)) |
| **Ampliação** | Ctrl+Alt+roda amplia a tela; no X11 pelo plugin do picom (`big-wm-zoom`), no Wayland pelo wlmaker ([docs/zoom-acessibilidade.md](docs/zoom-acessibilidade.md)) |
| **Localizar o ponteiro** (`big-wm-locate-pointer`) | Sacudir o mouse aumenta o ponteiro por um instante; no Wayland quem desenha é o próprio wlmaker ([docs/localizar-ponteiro.md](docs/localizar-ponteiro.md)) |
| **Efeitos visuais** (`big-wm-compositor`) | Configurações > Efeitos visuais liga e desliga o compositor do X11 (picom): sem sombras, transparências e ampliação, menos CPU em computadores antigos ([docs/performance/](docs/performance/README.md)) |
| **Forçar o fechamento** (Ctrl+Alt+Esc) | O ponteiro vira a caveira vermelha; clique na janela travada ([docs/cursor-caveira.md](docs/cursor-caveira.md)) |
| **Captura de tela** (`big-wm-screenshot`) | Tela, janela ou área em *Imagens/Capturas de tela*, com notificação; Spectacle quando instalado ([docs/spectacle-multimonitor.md](docs/spectacle-multimonitor.md)) |
| **Microfone na bandeja** (`big-wm-mic-tray`) | Silenciar e o filtro de ruído do BigLinux ([docs/systray-microfone.md](docs/systray-microfone.md)) |
| **HP, scrcpy e AirPlay** | `big-wm-hp`, `big-wm-scrcpy` e `big-wm-airplay`; o AirPlay abre as portas do UxPlay só para as redes locais e "Fechar as portas" as remove ([docs/aplicativos-hp-scrcpy-uxplay.md](docs/aplicativos-hp-scrcpy-uxplay.md)) |
| **Diagnóstico** (`big-wm-doctor`) | Confere a instalação e a sessão (Dock, Clip, dockapps, serviços, erros do journal); `--repair` conserta o que sabe |
| **Relatar problema** (menu, `big-wm-doctor --report`) | O diagnóstico mais o sistema (versões, GPU, monitores, travamentos, serviços com falha, erros do journal), sem nome de usuário, máquina, pastas, IPs ou e-mails, numa janela para conferir; "Abrir no GitHub" abre o formulário da issue preenchido. Nada é enviado sem o usuário. Quando a sessão Wayland cai e volta à tela de login, o log dela fica em `~/.cache/big-wm-crash` (os 5 últimos), para anexar à issue |
| **Tela de login de reserva** | Se uma atualização remove o wdm ou o lightdm habilitado, um hook do pacman habilita o próximo instalado (wdm, lightdm, sddm, gdm, lxdm); com outra tela de login ele só avisa |

---

## ⚡ Atalhos de teclado

Os atalhos vêm do menu raiz (`~/GNUstep/Defaults/WMRootMenu`), das teclas do
Window Maker e, no Wayland, do `~/.config/wlmaker/Config.plist`. Super é a
tecla do Windows (Mod4); Alt é Mod1. O menu raiz mostra, ao lado de cada
item, o atalho em uso.

| Ação | X11 (Window Maker) | Wayland (wlmaker) |
|---|---|---|
| Menu raiz | clique direito na área de trabalho, F12 | clique direito, F12, Ctrl+Esc |
| Buscar aplicativos | Alt+Espaço | Alt+Espaço, Super+Espaço |
| Executar... | Super+R | Super+R |
| Terminal | Ctrl+Alt+T | Ctrl+Alt+T, Super+Enter |
| Arquivos | Super+E | Super+E |
| Área de transferência | Super+V | Super+V |
| Bloquear a tela | Super+L | Super+L, Ctrl+Alt+L |
| Captura: tela / janela / área | Print / Alt+Print / Shift+Print | Print / Alt+Print / Shift+Print |
| Forçar o fechamento | Ctrl+Alt+Esc | Ctrl+Alt+Esc |
| Gerenciador de tarefas | Ctrl+Shift+Esc | Ctrl+Shift+Esc |
| Fechar a janela | Alt+F4 | Alt+F4 |
| Alternar janelas | Alt+Tab, Alt+Shift+Tab | Alt+Tab, Alt+Shift+Tab |
| Subir / descer a janela | Alt+↑ / Alt+↓ | Alt+↑ / Alt+↓ |
| Maximizar / tela cheia | — | Alt+F10 / Alt+F11 |
| Miniaturizar / ocultar | Alt+M / Alt+H | — |
| Lista de janelas / menu da janela | F11 / Ctrl+Esc | — |
| Área de trabalho anterior / seguinte | Ctrl+Alt+← / Ctrl+Alt+→ | Ctrl+Alt+← / Ctrl+Alt+→ |
| Ir para a área de trabalho N | Alt+1 … Alt+0 | — |
| Levar a janela para a área ao lado | — | Ctrl+Alt+Shift+← / → |
| Ampliar a tela / voltar ao normal | Ctrl+Alt+roda (com o picom) | Ctrl+Alt+roda / Ctrl+Alt+0 |
| Aba do Dock com Abas | Super+Alt+1…9, Super+Alt+PgUp/PgDn | Super+Alt+1…9, Super+Alt+PgUp/PgDn |
| Leitor de tela (Orca) liga/desliga | Super+Alt+S | Super+Alt+S (lê o que tem foco; os comandos da tecla Orca ainda não) |
| Narrador: lê o texto selecionado / para a leitura (BigLinux TTS) | Alt+V | Alt+V |
| Volume, mudo e brilho, com o valor na tela | teclas multimídia; Shift+volume ajusta o brilho | teclas multimídia; Shift+volume ajusta o brilho |
| Configurações > Monitores | Shift+mudo | Shift+mudo |
| Tocar, próxima e anterior | teclas multimídia (playerctl) | teclas multimídia (playerctl) |

**Sun Type 6 USB** e outros teclados com as teclas Help, Stop, Again, Props,
Undo, Front, Copy, Open, Paste, Find e Cut: cada uma faz a ação do
aplicativo em foco (Copy é Ctrl+C num editor e Ctrl+Shift+C num terminal, e
nunca interrompe o programa). Front alterna a janela entre a frente e o
fundo, Compose compõe acentos e a **lua bloqueia a tela**, como Super+L, sem
desligar o computador. A lua e a Compose só nele vêm no pacote opcional
`big-wm-sun-type6`: com o teclado conectado e sem o pacote, a sessão avisa e
oferece a instalação (no login e ao conectar o teclado). Para mudar o que
uma tecla faz num programa, crie
`~/.config/big-wm/app-keys.conf`; o padrão, comentado, está em
`/usr/share/big-wm/app-keys.conf`. `big-wm-keyboard` mostra se a lua está
protegida e `big-wm-keyboard undo` desfaz tudo na sua conta
([detalhes](docs/sun-type6/02-implementacao.md)).

**Organização de janelas** (wmake-zones, iguais nas duas sessões):

| Ação | Atalho |
|---|---|
| Escolher a zona pelo teclado | Super+Z |
| Mosaico automático liga/desliga | Super+Shift+Z |
| Próximo layout | Super+Ctrl+Z |
| Editor de zonas | Super+Alt+Z |
| Mover a janela para a zona ao lado | Super+Ctrl+setas |
| Trocar com a janela ao lado / focar a janela ao lado | Super+Shift+setas / Super+Alt+setas |
| Restaurar tamanho e posição / flutuar | Super+Ctrl+0 / Super+Ctrl+F |
| Promover a principal / aumentar / diminuir | Super+Ctrl+Enter / Super+Ctrl+= / Super+Ctrl+- |
| Desfazer / refazer | Super+Ctrl+Backspace / Super+Ctrl+Shift+Backspace |
| Mover / redimensionar de qualquer ponto da janela | Ctrl+Alt + arrastar com o botão esquerdo / direito |
| Rolagem | Super+Shift+R |
| Rolagem: primeira / última coluna, centralizar | Super+Ctrl+Home / End, Super+Ctrl+C |
| Rolagem: juntar à coluna da esquerda / separar | Super+Ctrl+[ / Super+Ctrl+] |

**Rolagem no Wayland** (além dos de cima):

| Ação | Atalho |
|---|---|
| Visão geral das áreas e colunas | Super+O |
| Coluna em abas / coluna na largura toda / tela cheia | Super+W / Super+F / Super+Shift+F |
| Área de trabalho acima / abaixo | Super+PgUp / Super+PgDn |
| Levar a coluna para a área acima / abaixo | Super+Ctrl+PgUp / Super+Ctrl+PgDn |
| Levar a coluna para uma área nova, acima / abaixo | Super+Ctrl+Shift+PgUp / PgDn |
| Ir para a área N / levar a coluna para a área N | Super+1…9 / Super+Ctrl+1…9 |

Os atalhos do X11 se mudam no WPrefs; no Wayland, o `big-wm-wprefs-sync`
leva ao wlmaker os que ele tem.

---

## 🔀 X11 × Wayland: o que muda

A sessão X11 é a padrão e a mais completa. A Wayland é experimental: o
wlmaker ainda não tem tudo o que o Window Maker tem. Limites conhecidos:

| Recurso | X11 | Wayland |
|---|---|---|
| Miniaturizar para a área de ícones, lista de janelas, ocultar aplicativo | ✅ | ❌ o wlmaker não tem; os appicons do `big-wm-appicons` mostram e escondem |
| Preferências do WPrefs | ✅ todas | ⚠️ parte: aparência, atalhos, teclado, mouse, foco e cantos ativos chegam ao wlmaker; o resto não tem equivalente ([lista](docs/wayland-parity.md#preferências-do-window-maker-wprefs-no-wayland)) |
| Ícones XEmbed antigos na bandeja (GtkStatusIcon) | ✅ | ❌ não existe XEmbed no Wayland; aplicativos com StatusNotifierItem aparecem |
| Métodos de entrada (IBus, Fcitx5) | ✅ | ❌ sem `text-input`/`input-method` no wlmaker |
| Gravar a tela pelo Spectacle | ✅ | ❌ precisa do KWin; a captura funciona |
| Compartilhar a tela pelo portal | ✅ | ⚠️ só com GPU (o portal wlr exige linux-dmabuf) |
| Localizar o ponteiro sacudindo o mouse | ✅ | ✅ |
| Login automático | ✅ | ✅ entra na última sessão escolhida |
| Rolagem | ⚠️ só colunas inteiras na tela | ✅ faixa contínua, visão geral, gestos, abas e monitores juntos |
| Dockapps, bandeja, Dock com Abas, zonas, mosaico, bloqueio, Super+V, modo escuro | ✅ | ✅ |

Comparação item a item, com evidências e pendências:
[docs/wayland-parity.md](docs/wayland-parity.md).

---

## 📦 Pacotes e dependências

O [`pkgbuild/PKGBUILD`](pkgbuild/PKGBUILD) gera onze pacotes. A versão vem da
última tag `vX.Y.Z` (`git describe`), com `epoch=1`: `1:1.0.0` na tag e
`1:1.0.0.r3.g1deee08` três commits depois. O mesmo commit gera sempre a mesma
versão. Até a 1.0.0 (26/11/2026), a versão era a data do build
(`AA.MM.DD-HHMM`). A 1.0.1 (27/11/2026) corrige os acentos do menu
convertido do Window Maker na sessão Wayland ("SessÃ£o"). A 1.1.0
(01/12/2026) traz a inatividade (`big-wm-idle`: vídeos, jogos e o controle
mantêm a tela ligada; escurecer antes do bloqueio; monitor, bloqueio e
suspensão com tempos próprios) e guarda o log da sessão Wayland que caiu em
`~/.cache/big-wm-crash`. A 1.2.0 (07/12/2026) deixa o bloqueio mais robusto
(ignora controles virtuais como os do Sunshine e do Steam Input), protege as
notificações e o histórico da área de transferência contra imagens, arquivos e
erros que os travavam ou apagavam, põe aspas nos comandos dos menus e do Dock,
não muda o picom nem o login de outros desktops, abre o AirPlay só para a rede
local e tira IPs e números de série do "Relatar problema". A 1.3.0
(11/12/2026) traz os atalhos da Rolagem contínua na sessão Wayland (visão
geral, abas e áreas de trabalho dinâmicas) e mostra no bloqueio do X11 o aviso
de conta bloqueada por tentativas erradas. Também troca o `wmclock` pelo
Relógio e Calendário (`big-wm-clock-calendar`) no Dock das duas sessões,
põe o menu Recentes (aplicativos recentes, arquivos e pastas, mais usados)
no menu raiz e deixa a área de transferência guardar imagens, arquivos e HTML,
com modo privado e edição. A 1.3.1 (RC 1) mostra no bloqueio do X11 o nome
do layout de teclado traduzido, põe o ícone do programa nas janelas que
já tinham atributos próprios sem ícone (o AshyTerm mostrava o cubo genérico)
e tira a dica do sininho enquanto a central de notificações está aberta.
A 1.3.2 (15/12/2026) deixa arrastar o Dock e o Clip na sessão Wayland, com
tudo o que está acoplado, e os balões e menus da bandeja abrem ao lado deles
onde estiverem (wlmaker `1:0.8.r96.g5576886-27` ou mais novo).
A 1.4.0 (RC 2, 20/12/2026) traz o Narrador (Alt+V lê em voz alta o texto
selecionado, com o BigLinux TTS, nas duas sessões) e não deixa um compositor
de teste ou aninhado (wlmaker sem monitor, Xephyr) tomar nem encerrar os
serviços da sessão em uso. Com o wlmaker `1:0.8.r96.g5576886-29`, trocar o
Dock e o Clip de monitor guarda os dois lugares juntos, e a gaveta do Dock
abre para o lado oposto ao da borda em que ele está. O teclado Sun Type 6
USB ganha as teclas de função por aplicativo e a lua que bloqueia a tela, e
as teclas de volume e brilho mostram o valor na tela.
A 1.4.2 (RC 3, 24/12/2026) sugere o
[`big-recovery`](https://github.com/big-windowmaker/big-recovery), que na tela
de login oferece a **Recuperação do sistema**: ela conhece as duas sessões do
Big WindowMaker e devolve ao padrão a tela, o Dock, o menu e as preferências de
cada uma. Os balões de notificação respondem ao clique mesmo com o disco ocupado:
o servidor não espera mais por ele ao guardar o histórico. No X11, a tela
de bloqueio não fica mais piscando com o aviso "INCOMPATIBLE COMPOSITOR" ao
acordar o monitor ou por cima de um vídeo em tela cheia. O AshyTerm não avisa
mais, na primeira abertura, que a configuração estava corrompida.
A 1.5.0 (27/12/2026) abre as pastas no
[Big WM FileViewer](https://github.com/big-windowmaker/big-wm-fileviewer), com
a prateleira, o caminho de ícones e as colunas do NeXTSTEP, no lugar do Thunar.
No primeiro login depois da atualização, o lançador do Clip e o item do Dock
com Abas de quem já usava passam para ele.
A 1.6.0 (RC 4, 29/12/2026) cabe em telas de 1024×768: nenhuma janela abre atrás
do Dock, do Clip ou do Dock com Abas, e os botões de cada janela ficam à vista
([docs/janelas-1024](docs/janelas-1024/05-resultado.md)). O menu raiz mostra o
atalho de cada item, a Lupa das duas sessões é o `wmagnify`, e o Dock e o Clip
do X11 têm a mesma ordem do Wayland. O Gerenciador de impressão abre as
Configurações da impressão quando a página do CUPS está desligada.
A 1.6.1 (29/12/2026) mostra os tipos de arquivo e os pedidos de senha no idioma
do sistema também em português do Brasil, chinês e nos outros idiomas com região
ou escrita. A primeira inicialização de um computador lento não deixa mais o
pacman travado. Com o `wdm` 1.28-20, a opção **Entrar automaticamente** do
instalador funciona ([docs/login-automatico.md](docs/login-automatico.md)).
A 1.6.2 (30/12/2026) corrige a colagem no terminal: um Ctrl+V ou um Insert
apertado antes não põe mais `^[[200~` na frente do comando. No X11, o Colar do
histórico (Super+V) funciona também nos terminais, e o Shift+Insert do XTerm cola
o que foi copiado, não o que está selecionado.
A 1.7.0 (02/01/2027) traz o logo novo do Big WindowMaker no menu, no Sobre, nas
telas de início, de login e de bloqueio, nos ícones e nas boas-vindas. O
`fastfetch` mostra esse logo como imagem, ao lado de quatro seções em caixas
(Sistema, Desktop, Hardware e Status) com barras de memória, swap e disco.

| Pacote | Arquitetura | Conteúdo |
|---|---|---|
| `big-wm-session` | x86_64 | Sessão **Big WindowMaker (X11)**, a padrão: `startbigwm`, configuração padrão do Window Maker, integração com o systemd, notificações, polkit, bandeja, bloqueio, captura de tela, área de transferência, menu de aplicativos e modo escuro |
| `big-wm-wayland` | x86_64 | Sessão **Big WindowMaker (Wayland)**, experimental, com o wlmaker, bandeja SNI, os dockapps do X11 pelo XWayland, appicons, painel Sobre, Spectacle e sincronização com o WPrefs |
| `big-wm-themes` | any | Logo, temas e estilos do Window Maker, tema de ícones `BigWindowMaker`, papéis de parede e emblemas das sessões |
| `big-wm-welcome` | any | Boas-vindas do primeiro login (Apresentando o Big WindowMaker), X11 e Wayland |
| `big-wm-notifications` | x86_64 | Notificações: balões que não tiram o foco, central com histórico, Não perturbe e sininho na bandeja (X11 e Wayland) |
| `big-wm-lockscreen` | x86_64 | **Tela de bloqueio OPENSTEP**: fundo desfocado, módulos `auth_big_wm` e `saver_big_wm` do xsecurelock, teclado na tela do gtklock e o controle de videogame; `big-wm-idle` (vídeos, jogos e controle mantêm a tela ligada) |
| `big-wm-locate-pointer` | x86_64 | Sacudir o mouse aumenta o ponteiro (no Wayland, o daemon só grava a configuração e o wlmaker desenha); `big-wm-xkill` e o cursor da caveira |
| `big-wm-zoom` | x86_64 | Ampliação da tela com Ctrl+Alt+roda na sessão X11 (plugin do picom 13) |
| `big-wm-name` | any | Nome do sistema: "Big WindowMaker, based on BigLinux" no os-release, no lsb-release e no console, no lugar do `bigcommunity-name`; ao remover, devolve os nomes da base |
| `grub-theme-big-wm` | any | Tema do GRUB no estilo da tela de boot do Window Maker ([themes/boot](themes/boot/README.md)) |
| `plymouth-theme-big-wm` | any | Tema do Plymouth no estilo do Window Maker |

Pacotes de outros repositórios da organização usados aqui: `windowmaker`,
`wlmaker`, os dockapps e os temas retrô
([packages](https://github.com/big-windowmaker/packages)), `big-wm-tabbed-dock`
([tabbed-dock](https://github.com/big-windowmaker/tabbed-dock)), `wmake-zones`
([wmake-zones](https://github.com/big-windowmaker/wmake-zones)) e
`big-wm-display-resolution`
([big-wm-display-resolution](https://github.com/big-windowmaker/big-wm-display-resolution)).

<details>
<summary><b>Dependências de cada pacote</b> (clique para abrir)</summary>

### Build e testes

| Uso | Pacotes |
|---|---|
| Geral | `git` `python` `desktop-file-utils` `gettext` |
| Ícones e logo (PNG a partir dos SVG) | `librsvg` |
| Binários em C (locate-pointer, xkill, zoom, lockscreen, teclado do gtklock) | `libx11` `libxi` `libxfixes` `libxext` `libxcursor` `libxrandr` `libxres` `cairo` `gdk-pixbuf2` `fontconfig` `systemd-libs` `gtk3` `libxcb` `xcb-util-keysyms` `libev` `pixman` |
| Fontes `.pf2` do tema do GRUB | `grub` `freetype2` `gsfonts` |
| Testes (`check()`) | `shellcheck` `xdg-utils` `python-gobject` `python-cairo` `gtk-layer-shell` |

### `big-wm-session`

| Função | Pacotes |
|---|---|
| Window Maker, temas e organização | `windowmaker>=1:0.96.0.r130.g558e67f-32` `big-wm-themes` `wmake-zones>=0.6.0` `big-wm-tabbed-dock>=1:0.2.0` `big-wm-display-resolution` `big-wm-locate-pointer` |
| Sessão e systemd `--user` | `bash` `dbus` `systemd` `xdg-utils` `xdg-user-dirs` `xorg-setxkbmap` `xorg-xrdb` `xorg-xrandr` `gettext` |
| Portais, terminal e tema ao vivo | `xdg-desktop-portal-gtk` `xdg-terminal-exec` `xterm` (reserva) `xsettingsd` |
| Notificações, polkit e bandeja | `big-wm-notifications` `dunst` (reserva) `libnotify` `polkit-gnome` `snixembed` `libdbusmenu-glib` `json-glib` (o `big-wm-mic-tray`, em C) |
| Chaveiro (Secret Service) | `gnome-keyring` |
| Bloqueio | `big-wm-lockscreen` `xsecurelock` `xss-lock` `i3lock` (reserva) |
| Captura de tela, Ctrl+Alt+Esc e área de transferência | `scrot` `xorg-xkill` `xsel` `wmcliphist>=20260412-16` `sqlite` |
| Teclas de função por aplicativo no X11 | `xdotool` |
| Scripts Python | `python` `python-gobject` `python-cairo` `gtk3` `gdk-pixbuf2>=2.44` `pango` `libx11` |
| Modo claro/escuro e aparência NeXTSTEP | `glib2` `gtk-nocsd` `kvantum` `qtstep-kvantum` `onestepback-gtk-theme` `retrothemes-firefox` |
| Dockapps padrão | `big-wm-clock-calendar` `wmclock` `wmsystemtray>=20260412-8` `wmix` `wmcpuload` `wmmemload` `wmnet` `wmpulsemixer>=0.2.2-1` `wmusic>=20260412-10` `playerctl` |
| Central de DockApps | `big-wm-dockapp-center` `big-wm-dockapp-catalog` |
| Som e fontes dos dockapps | `alsa-lib` `alsa-utils` `xorg-fonts-misc` `xorg-mkfontscale` |

Opcionais: `big-recovery` (Recuperação do sistema na tela de login),
`tts-biglinux` (Narrador), `rofi`, `spectacle`, `xfce4-taskmanager`, `picom`, `big-wm-fileviewer`,
`firefox`, `ashyterm`, `kvantum-qt5`, `indicator-sound-switcher`,
`network-manager-applet`, `blueman`, `wireplumber`,
`bigsound`, `fastfetch`, `wdm`,
`lightdm-slick-greeter`, `xorg-xwininfo`, `big-video-player`, `bigcam`,
`qrencode` (código QR da Área de transferência), `gtksourceview4` (cores de
sintaxe ao editar um item), `brightnessctl` (brilho do notebook), `ddcutil`
(brilho do monitor externo), `xorg-xinput` (tecla Compose só no Sun Type 6),
`python-pyqt5` (HPLIP), `scrcpy`, `uxplay`, `avahi`, os programas do menu
**Configurações** (`pavucontrol`, `nm-connection-editor`,
`system-config-printer`, `cups`, `biglinux-driver-manager`, `pamac-gtk`,
`big-system-config`; ver [docs/menu-configuracoes.md](docs/menu-configuracoes.md))
e os dockapps da **Central de DockApps** (`wmcalclock`,
`wmbattery`, `wmweather`, `wmcube`, `wmwifi`, `pclock`...).

### `big-wm-wayland`

| Função | Pacotes |
|---|---|
| Compositor e sessão | `big-wm-session` `wlmaker>=1:0.8.r96.g5576886-35` `xorg-xwayland` `bash` |
| Papel de parede, bloqueio e inatividade | `swaybg` `gtklock` (5 ou mais novo: o módulo do teclado é da versão 5) `swaylock` (reserva) `swayidle` |
| Portal, captura de tela e área de transferência | `xdg-desktop-portal-wlr` `grim` `slurp` `wl-clipboard` |
| Bandeja e Sobre (Python); Spectacle (`big-wm-kwin-screenshot`, em C, GIO) | `python` `python-gobject` `python-cairo` `gtk3` `gtk-layer-shell` `libdbusmenu-gtk3` `glib2` `gdk-pixbuf2` `pango` |
| Sincronização com o WPrefs | `libxkbcommon` |

Opcionais: `playerctl` (teclas de mídia) e `xorg-xprop` (Ctrl+Alt+Esc em
janelas do XWayland).

### Demais pacotes

| Pacote | Dependências |
|---|---|
| `big-wm-themes` | `hicolor-icon-theme` |
| `big-wm-welcome` | `python` `python-gobject` `python-cairo` `gtk3` `glib2` `gdk-pixbuf2` `librsvg` `xdg-utils` `big-wm-session` |
| `big-wm-lockscreen` | `glibc` `libx11` `libxext` `libxi` `libxrandr` `cairo` `pango` `harfbuzz` `gdk-pixbuf2` `glycin` `glib2` `fontconfig` `hicolor-icon-theme` `gtk3` `at-spi2-core` `zlib` `systemd-libs` `libxss` `wayland` |
| `big-wm-locate-pointer` | `glibc` `libx11` `libxi` `libxfixes` `libxext` `libxcursor` `libxrandr` `libxres` |
| `big-wm-zoom` | `glibc` `libxcb` `xcb-util-keysyms` `libev` `pixman` `picom>=13` `big-wm-session` (mesma versão) |
| `big-wm-name` | `bash` `sed` `grep` |
| `grub-theme-big-wm` | `grub` `bash` `coreutils` `util-linux` `findutils` |
| `plymouth-theme-big-wm` | `plymouth` `gsfonts` `bash` |

</details>

---

## 💻 Comandos

Todos ficam em `/usr/bin` e servem às duas sessões, salvo quando indicado.

| Comando | O que faz |
|---|---|
| `big-wm-theme light\|dark\|get\|apply` | Modo claro ou escuro de toda a aparência. A escolha fica em `~/.config/big-wm/theme` |
| `big-wm-firstrun x11\|wayland` | Aplica a configuração padrão na conta, sem sobrescrever nada do usuário |
| `big-wm-firstrun --reset x11\|wayland` | Guarda a configuração atual em `*.bak-<data>` e aplica os padrões de novo |
| `big-wm-wallpaper ARQUIVO` | Troca o papel de parede (`wmsetbg` no X11, `swaybg` no Wayland) e guarda a escolha |
| `big-wm-screenshot full\|window\|area` | Captura de tela em *Imagens/Capturas de tela*, com notificação |
| `big-wm-lock` | Bloqueia a tela (xsecurelock no X11, gtklock no Wayland; i3lock e swaylock de reserva) e avisa se não conseguir |
| `big-wm-lock-settings` | Configurações > Tela de bloqueio, com prévia |
| `big-wm-clipboard` | Histórico da área de transferência (Super+V); `--clear`, `--dump`, `--private on\|off\|toggle\|status`, `--watch` (Wayland) |
| `big-wm-launcher apps\|run` | Buscar aplicativos e Executar |
| `big-wm-open browser\|files\|terminal\|apps\|run\|music\|clipboard\|taskmanager\|preferences` | Abre o aplicativo padrão do usuário para cada função |
| `big-wm-media volume up\|down`, `mute`, `brightness up\|down` | Teclas de volume e brilho: passos de 5%, com o valor na tela. Brilho do monitor em foco, pelo `brightnessctl` (notebook) ou `ddcutil` (DDC/CI) |
| `big-wm-keyboard [status\|apply\|undo\|reload]` | Teclas especiais (Sun Type 6 USB e multimídia) na conta: estado, pôr, tirar e reler |
| `big-wm-kill` | Força o fechamento de um aplicativo travado (Ctrl+Alt+Esc) |
| `big-wm-appmenu` | Gera o menu Aplicativos por categoria (`--dockapps`, `--icons`, `--icon-themes`, `--wallpapers`) e o Recentes (`--recent`, `--recent-clear`, `--recent-remember on\|off`) |
| `big-wm-launch ID [ARQUIVO...]` | Abre um aplicativo pelo `.desktop` e o guarda em Recentes |
| `big-wm-session-ctl start\|stop` | Liga e desliga a integração da sessão com o systemd `--user` |
| `big-wm-doctor [--json] [--repair]` | Diagnóstico da instalação e da sessão |
| `big-wm-doctor --report [--print]` | Relatório para uma issue, sem dados pessoais, salvo em `~/.cache/big-wm/relatorios/` (`--print`: no terminal, sem janela) |
| `big-wm-dock-reset` | X11: traz o Dock de volta para um lugar visível |
| `big-wm-zoom in\|out\|reset` | Ampliação da tela por comando (menu Aparência) |
| `big-wm-wprefs-sync [--watch]` | Wayland: leva ao wlmaker o que foi configurado no WPrefs |
| `big-wm-dockapps` | Wayland: inicia os dockapps (`~/.config/big-wm/dockapps` troca a lista) |
| `big-wm-about` | Wayland: painel Sobre o Big WindowMaker (duplo clique no ladrilho principal do Dock) |
| `big-wm-appicons` | Wayland: ícones dos aplicativos abertos no canto de baixo à esquerda |
| `big-wm-kwin-screenshot` | Wayland: interface de captura do KWin para o Spectacle, com grim e slurp |

### Iniciar programas junto com a sessão

Crie um arquivo `.desktop` em `~/.config/autostart/`: vale nas duas sessões e
é o que os aplicativos usam. O script clássico
`~/GNUstep/Library/WindowMaker/autostart` também funciona na sessão X11, mas o
Big WindowMaker não instala um por padrão.

---

## 🔍 Como funciona

```mermaid
flowchart LR
  DM[wdm ou LightDM] --> X[startbigwm] --> WM[wmaker]
  DM --> W[startbigwm-wayland] --> WL["wlmaker --start_xwayland"]
  X & W --> FR[big-wm-firstrun<br/>padrões em ~/GNUstep<br/>ou ~/.config/wlmaker]
  X & W --> SC[big-wm-session-ctl]
  SC --> T[big-wm-session.target<br/>systemd --user]
  T --> GS[graphical-session.target]
  T --> AS[xdg-desktop-autostart.target]
  AS --> P[polkit-gnome]
  AS --> N["big-wm-notifications (big-wm-notifyd)"]
  AS --> TR["snixembed (X11)"]
  AS --> L["big-wm-lock --watch<br/>xss-lock + xsecurelock (X11)<br/>swayidle + gtklock (Wayland)"]
  AS --> WD["wlmdock (Dock e Clip), big-wm-tray,<br/>dockapps, appicons e Super+V (Wayland)"]
  AS --> APPS[autostart dos aplicativos]
```

1. A tela de login inicia `startbigwm` (X11) ou `startbigwm-wayland`.
2. `big-wm-firstrun` aplica os padrões que ainda faltam na conta e reaplica o
   modo claro/escuro guardado.
3. `big-wm-session-ctl` exporta o ambiente gráfico para o systemd `--user` e
   ativa `big-wm-session.target`, que puxa `graphical-session.target` e o
   autostart XDG.
4. Os serviços da sessão sobem como unidades do systemd: notificações,
   polkit, bandeja, bloqueio e, no Wayland, Dock, Clip, dockapps e o
   histórico da área de transferência.
5. Drop-ins em `/usr/lib/systemd/user/*.d/big-wm.conf` cortam, só nas sessões
   Big WindowMaker, applets que lá não servem (Bluetooth sem adaptador,
   impressora sem fila, seletor de som duplicado).

### Princípios

- **Nenhum binário de outro pacote é alterado.** O `/usr/bin/wmaker` é chamado como está.
- **Nada em `/etc/skel`.** A configuração padrão é aplicada no primeiro login,
  inclusive em contas que já existiam.
- **Convive com Plasma, XFCE e GNOME.** Todo autostart instalado aqui tem
  `OnlyShowIn=WindowMaker;` e/ou `wlmaker;`; os testes garantem isso e também
  que nada é instalado fora dos caminhos do projeto.
- **Instalar não muda o sistema.** Os pacotes da sessão não têm scripts de
  instalação e nenhum hook instala pacotes. Os hooks agem em casos precisos: o
  do `big-wm-name` mantém o nome do sistema (e o devolve ao remover), o
  `big-wm-display-manager` troca o wdm ou o lightdm removido por outra tela
  de login só quando o boot cairia no console, o `big-wm-language-tags` deixa
  os tipos de arquivo e os pedidos de senha no idioma do sistema, e o
  `big-wm-blender-hip` só avisa como instalar o `hip-runtime-amd` para o
  Blender usar a GPU AMD. A
  exceção é o initramfs: os hooks e o `.install` do Plymouth o refazem, só
  para manter o tema `big-wm` que já estava escolhido ou voltar ao padrão ao
  removê-lo.
- **Leve.** Em VM o GTK 4 desenha por software e serviços sem hardware não
  sobem. Números e decisões em [docs/memoria.md](docs/memoria.md) e
  [docs/performance-decisions.md](docs/performance-decisions.md).
- **No idioma do usuário.** Window Maker, WPrefs, wlmaker, wmake-zones e as
  ferramentas em português do Brasil e inglês ([docs/i18n/](docs/i18n/RELATORIO-FINAL.md)).

### Onde cada coisa fica

| Caminho | Conteúdo |
|---|---|
| `/usr/bin/startbigwm`, `/usr/bin/big-wm-*` | Início das sessões e utilitários |
| `/usr/lib/big-wm/` | Bibliotecas e auxiliares dos scripts |
| `/usr/share/big-wm/` | Padrões do Window Maker (`GNUstep/Defaults`), do wlmaker, dunst, rofi, picom, bloqueio e fastfetch |
| `/usr/share/xsessions/big-wm.desktop` | Sessão X11 |
| `/usr/share/wayland-sessions/big-wm-wayland.desktop` | Sessão Wayland |
| `/usr/lib/systemd/user/big-wm-session.target` | Alvo da sessão no systemd `--user` |
| `/etc/xdg/autostart/big-wm-*.desktop` | Serviços da sessão (só nas sessões Big WindowMaker) |
| `/etc/xdg/{windowmaker,wlmaker}-mimeapps.list` | Aplicativos padrão de cada sessão |
| `/usr/share/WindowMaker/{Themes,Styles,Icons}` | Temas, estilos e ícones do Window Maker |
| `/usr/share/icons/BigWindowMaker/` | Tema de ícones XDG |
| `/usr/share/backgrounds/big-wm/` | Papéis de parede |
| `~/.config/big-wm/` | Escolhas do usuário: tema, papel de parede, bloqueio, área de transferência, dockapps |

### Medições de memória

Sistema instalado em VM (4 GiB), mediana de 5 boots, 600 s depois do login
e de 40 janelas abertas e fechadas, rodada de 23/11/2026 ([metodologia e números](docs/performance/2026-11-23-memoria/11-resultados-finais.md)):

| Métrica | X11 | Wayland |
|---|---|---|
| PSS da sessão (processos do usuário) | 289 MiB | 334 MiB |
| PSS de todos os processos | 502 MiB | 442 MiB |
| "Usada" (MemTotal − MemAvailable; inclui ~465 MiB de reserva do kernel) | 998 MiB | 1004 MiB |

Os compositores usam o malloc da glibc: cinco alocadores alternativos
(mimalloc, jemalloc, tcmalloc, snmalloc e Scudo) foram medidos e todos ocupam mais
([comparativo](docs/performance/2026-11-23-memoria/01-comparativo-alocadores.md)).

---

## 🔨 Desenvolvimento

```sh
make check                       # testes estáticos (tests/run.sh)
make install DESTDIR=/tmp/teste  # instalação de teste
cd pkgbuild && BIGWM_SOURCE="git+file://$PWD/..#branch=main" makepkg   # pacotes locais
```

Cada alvo do `Makefile` corresponde a um pacote: `install-session`,
`install-wayland`, `install-themes`, `install-welcome`, `install-lockscreen`,
`install-locate-pointer`, `install-zoom`, `install-name`,
`install-grub-theme` e `install-plymouth-theme`. Traduções: `make pot`,
`make update-po` e `make mo`.

### Estrutura do repositório

```text
big-wm/
├── session/       scripts de sessão, utilitários, autostart, unidades do systemd
│                  e os binários em C (bloqueio, locate-pointer, xkill, zoom)
├── data/          padrões do Window Maker e do wlmaker, dunst, rofi, picom,
│                  bloqueio, fastfetch, hooks do pacman e aplicativos padrão
├── themes/        logo, temas, estilos, ícones SVG, papéis de parede e temas de boot
├── welcome/       boas-vindas (Python + GTK 3)
├── po/            traduções (catálogo big-wm)
├── tests/         testes estáticos, de integração e de desempenho
├── docs/          documentação técnica e capturas de tela
└── pkgbuild/      PKGBUILD e scripts .install
```

### Testes

| Nível | Onde | O que cobre |
|---|---|---|
| Estáticos | [`tests/run.sh`](tests/run.sh) | shellcheck, plists do Window Maker e do wlmaker, `.desktop`, `big-wm-firstrun` e as migrações, `big-wm-theme`, `big-wm-appmenu`, área de transferência, bloqueio e controle, zoom, locate-pointer, condições de autostart, `big-wm-wprefs-sync`, traduções e boas-vindas |
| Integração | [`tests/integration/`](tests/integration/) | Os pacotes reais num contêiner Manjaro com as duas sessões: Dock, dockapps, bandeja, menus no ponteiro, bloqueio com o teclado |
| Desempenho | [`tests/perf/`](tests/perf/) | Memória e tempo de login no sistema instalado, em VM libvirt |
| ISO | [build-iso](https://github.com/big-windowmaker/build-iso) | Boot, instalação pelo Calamares e login, BIOS e UEFI |
| Dock com Abas, zonas, Monitores | repositórios próprios | `meson test` em cada um |

O CI ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) roda os testes
estáticos, monta os pacotes, passa o `namcap` e roda a integração com as duas
sessões. Os testes de integração precisam dos pacotes de
[big-windowmaker/packages](https://github.com/big-windowmaker/packages) e rodam
num contêiner Manjaro descartável:

```sh
podman run --rm -v "$PWD/tests/integration:/t:ro" -v "$PWD/pacotes:/pkgs:ro" \
  -v "$PWD/resultado:/out" docker.io/manjarolinux/base bash /t/session-test.sh /pkgs /out
```

Para testar a sessão Wayland à mão sem sair da sua: [docs/wayland-test-lab.md](docs/wayland-test-lab.md).

## 🤝 Contribuir

- **Problemas:** use **menu raiz → Sessão → Relatar problema**: ele monta o relatório sem
  dados pessoais e abre a [issue](https://github.com/big-windowmaker/big-wm/issues)
  já preenchida; descreva o que fez, o que esperava e o que aconteceu e, se
  puder, anexe uma captura. Sem a sessão gráfica: `big-wm-doctor --report
  --print`. Problemas da ISO vão no
  [build-iso](https://github.com/big-windowmaker/build-iso/issues).
- **Código:** um *pull request* por assunto, com `make check` passando e um
  teste de regressão do que foi corrigido; o CI roda os testes estáticos, o
  pacote, o `namcap` e a integração com as duas sessões.
- **Tradução:** `po/` (catálogo `big-wm`) e `welcome/po/`; os termos seguem o
  glossário de [docs/i18n/](docs/i18n/11-glossario-pt-br.md).
- **Segurança:** não abra issue pública; veja a
  [política de segurança](https://github.com/big-windowmaker/.github/blob/main/SECURITY.md).

Guia completo: [CONTRIBUTING](https://github.com/big-windowmaker/.github/blob/main/CONTRIBUTING.md).

## 📚 Documentação

Índice completo, separando o que é para usuários, o que é técnico e os
relatórios datados: [docs/README.md](docs/README.md).

| Documento | Assunto |
|---|---|
| [docs/guia-do-usuario.md](docs/guia-do-usuario.md) | **Guia do usuário**: primeiros passos, atalhos essenciais, Dock e Clip, janelas, aparência, bloqueio, atualizações, relatar problema, perguntas frequentes |
| [docs/aparencia.md](docs/aparencia.md) | Aparência retrô dos aplicativos, modo escuro, bloqueio, Flatpak, Firefox, ícones |
| [docs/tema-claro-escuro.md](docs/tema-claro-escuro.md) | Como o modo claro/escuro troca cada componente |
| [docs/wayland-parity.md](docs/wayland-parity.md) | Paridade entre as sessões X11 e Wayland, item a item |
| [docs/appicons-dock-clip.md](docs/appicons-dock-clip.md) | Dock, Clip e appicons nas duas sessões |
| [docs/wayland-dockapps.md](docs/wayland-dockapps.md) | Os dockapps do X11 no Wayland |
| [docs/clipboard-spectacle/](docs/clipboard-spectacle/README.md) | Área de transferência e Spectacle |
| [docs/welcome.md](docs/welcome.md) | Boas-vindas (`big-wm-welcome`) |
| [docs/menu-configuracoes.md](docs/menu-configuracoes.md) | Menu Configurações, Lupa e ampliação, migração dos menus |
| [docs/aplicativos-padrao.md](docs/aplicativos-padrao.md) | Aplicativos padrão e limpeza do menu Aplicativos |
| [docs/display-resolution.md](docs/display-resolution.md) | Monitores e hotplug |
| [docs/live-wdm-integration.md](docs/live-wdm-integration.md) | Sessão live pelo wdm |
| [docs/i18n/](docs/i18n/RELATORIO-FINAL.md) | Tradução pt_BR e glossário |
| [docs/wayland-test-lab.md](docs/wayland-test-lab.md) | Laboratório de testes da sessão Wayland |
| [docs/memoria.md](docs/memoria.md), [docs/performance-benchmarks.md](docs/performance-benchmarks.md) | Memória e desempenho |
| [docs/AUDITORIA_GERAL.md](docs/AUDITORIA_GERAL.md), [docs/RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md) | Estado da publicação e checklist com reversão |
| [themes/boot/](themes/boot/README.md), [themes/icons/](themes/icons/README.md) | Temas de boot e tema de ícones |

## 🔗 Projetos relacionados

| Repositório | Conteúdo |
|---|---|
| [big-windowmaker/tabbed-dock](https://github.com/big-windowmaker/tabbed-dock) | Dock horizontal com abas e o controlador no Dock (X11 e Wayland) |
| [big-windowmaker/wmake-zones](https://github.com/big-windowmaker/wmake-zones) | Zonas de encaixe, mosaico automático e Rolagem (X11 e Wayland) |
| [big-windowmaker/big-wm-display-resolution](https://github.com/big-windowmaker/big-wm-display-resolution) | Configurações > Monitores (X11 e Wayland) |
| [big-windowmaker/big-wm-fileviewer](https://github.com/big-windowmaker/big-wm-fileviewer) | Gerenciador de arquivos: o File Viewer do NeXTSTEP sobre o código do Thunar (X11 e Wayland) |
| [big-windowmaker/packages](https://github.com/big-windowmaker/packages) | PKGBUILDs do Window Maker, wlmaker, dockapps, temas retrô e gtk-nocsd, com os patches |
| [big-windowmaker/build-iso](https://github.com/big-windowmaker/build-iso) | Pipeline da ISO e testes de instalação em VM |
| [big-windowmaker/iso-profiles](https://github.com/big-windowmaker/iso-profiles) | Perfil da edição (fork do big-comm/iso-profiles) |
| [big-windowmaker/biglinux-livecd](https://github.com/big-windowmaker/biglinux-livecd) | Sessão live e instalador (fork do biglinux/biglinux-livecd) |
| [big-windowmaker/wmaker](https://github.com/big-windowmaker/wmaker) · [window-maker/wmaker](https://github.com/window-maker/wmaker) | Window Maker: fork e upstream (os patches do Big WindowMaker ficam no `packages`) |
| [big-windowmaker/wlmaker](https://github.com/big-windowmaker/wlmaker) · [phkaeser/wlmaker](https://github.com/phkaeser/wlmaker) | wlmaker: fork e upstream (idem) |

## 🙏 Créditos

### Mantenedores do Big WindowMaker

- **Rafael Ruscher** — <rruscher@gmail.com>
- **Barnabé Di Kartola** — <barnabedikartola@gmail.com>

O Big WindowMaker integra, empacota e corrige; os autores e mantenedores do
Window Maker, do wlmaker e dos demais projetos continuam sendo os deles (ver
[`CREDITS.md`](CREDITS.md) e os PKGBUILDs do
[packages](https://github.com/big-windowmaker/packages)).

### Agradecimentos especiais

- **Alfredo Kojima** — pelo desenvolvimento original do
  [Window Maker](https://www.windowmaker.org/) e pelo legado que inspirou
  este projeto.
- **Philipp Kaeser** — pelo [wlmaker](https://github.com/phkaeser/wlmaker) e
  pelo trabalho de levar a inspiração do Window Maker ao Wayland.
- **Bruno Gonçalves** — pelo [BigLinux](https://www.biglinux.com.br/) e por
  suas contribuições ao ecossistema Linux.
- **Tales A. Mendonça** — pelas contribuições ao desenvolvimento e
  fortalecimento da [BigCommunity](https://communitybig.org).

### Uma homenagem

O NeXTSTEP, da NeXT (1989), e a especificação OPENSTEP que veio dele (1994)
trouxeram o Dock, os menus destacáveis, as miniaturas e o visual cinza com
relevo que ainda reconhecemos. O Window Maker, começado por Alfredo Kojima
em 1997 e mantido desde então por muitas mãos, levou essa experiência ao
X11 como software livre, junto do GNUstep; o wlmaker a traz ao Wayland. O
Big WindowMaker existe para que esse jeito simples e elegante de usar o
computador continue à mão no dia a dia.

## 📜 Licença

GPL-2.0-or-later. O módulo do teclado na tela do gtklock
(`session/lockscreen/gtklock-keyboard.c`) é GPL-3.0-or-later, como o gtklock.
Veja [`LICENSE`](LICENSE) e, para os créditos de temas, ícones, fontes e
papéis de parede, [`CREDITS.md`](CREDITS.md).

## 🌎 In English

**Big WindowMaker** is the Window Maker desktop of BigLinux/BigCommunity: the
NeXTSTEP-style window manager with what a current desktop needs around it
(generated application menu, tray, OPENSTEP screen lock with an
on-screen keyboard, screenshots, clipboard history on Super+V, a clock with calendar and
reminders in the Dock, a notification center, window zones,
tiling and a scrolling strip of columns, dark mode, GTK and Qt apps with one look), in two sessions: **X11**
with Window Maker (stable) and **Wayland** with the
[wlmaker](https://github.com/phkaeser/wlmaker) compositor (experimental; see
[X11 × Wayland](#-x11--wayland-o-que-muda) for what it still lacks). It runs
`/usr/bin/wmaker` unchanged and does not break Plasma, XFCE or GNOME on the
same machine.

- Try it: the RC 4 (release candidate) ISO from
  [build-iso releases](https://github.com/big-windowmaker/build-iso/releases),
  or, on a BigLinux/BigCommunity system, install it from the signed `[big-wm]`
  pacman repository ([big-windowmaker/repo](https://github.com/big-windowmaker/repo#ativar))
  or build the packages ([Baixar e instalar](#-baixar-e-instalar)).
- Build and test: `make check` and `tests/run.sh` (see
  [Desenvolvimento](#-desenvolvimento)); report problems in the
  [issues](https://github.com/big-windowmaker/big-wm/issues).
- Maintainers: Rafael Ruscher <rruscher@gmail.com> and Barnabé Di Kartola
  <barnabedikartola@gmail.com>. Special thanks to Alfredo Kojima (Window
  Maker), Philipp Kaeser (wlmaker), Bruno Gonçalves (BigLinux) and Tales A.
  Mendonça (BigCommunity).
- License: GPL-2.0-or-later.
