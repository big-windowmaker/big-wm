# Versões do big-wm

O que mudou para quem usa, da mais nova à mais antiga. Cada versão é uma tag
`vX.Y.Z`; até a 1.0.0 (26/11/2026) a versão era a data do build
(`AA.MM.DD-HHMM`).

## 1.7.1 (02/01/2027, RC 5)

- O XMMS ([big-xmms](https://github.com/big-windowmaker/big-xmms)) vem na ISO.
  As três janelas dele ficam sem a barra de título do Window Maker, encaixadas
  como a skin desenha, nas duas sessões.
- As músicas abrem no Big Audio Player; antes podiam abrir no mpv. Sem o Big
  Audio Player instalado, abrem no XMMS.

## 1.7.0 (02/01/2027)

- Traz o logo novo do Big WindowMaker no menu, no Sobre, nas telas de início,
  de login e de bloqueio, nos ícones e nas boas-vindas.
- O `fastfetch` mostra esse logo como imagem, ao lado de quatro seções em
  caixas (Sistema, Desktop, Hardware e Status) com barras de memória, swap e
  disco.
- O item de menu ou o atalho que você tirou não volta mais no login seguinte.
- No Wayland, **Forçar o fechamento** encerra o programa escolhido também
  quando ele é achado pelo D-Bus; antes o sinal podia ir para outro processo.
- No X11, as teclas de função (Copiar, Colar, Desfazer…) funcionam nos
  programas GTK 3 que as tratam sozinhos, como o Virt-Manager; antes elas
  travavam num laço.
- No X11, o bloqueio por inatividade que não abre (um menu aberto segura o
  teclado) é tentado de novo enquanto ninguém usa o computador. No Wayland, o
  `swayidle` que cai com a sessão aberta volta sozinho, e a suspensão continua bloqueando a tela. A
  falha do bloqueio ao suspender é avisada.
- O Super+V apertado duas vezes seguidas abre o histórico; antes não abria
  nada.
- Com o Não perturbe ligado, a notificação crítica que espera lugar na tela
  aparece quando outra fecha.
- O Executar mostra o erro de um comando legível e abre sem espaço vazio, e as
  janelas de configuração do Dock e do bloqueio avisam quando não conseguem
  gravar.
- No sistema instalado, o menu do GRUB continua no idioma do sistema depois do
  ajuste automático da resolução.

## 1.6.2 (30/12/2026)

- Corrige a colagem no terminal: um Ctrl+V ou um Insert apertado antes não põe
  mais `^[[200~` na frente do comando.
- No X11, o Colar do histórico (Super+V) funciona também nos terminais, e o
  Shift+Insert do XTerm cola o que foi copiado, não o que está selecionado.

## 1.6.1 (29/12/2026)

- Mostra os tipos de arquivo e os pedidos de senha no idioma do sistema também
  em português do Brasil, chinês e nos outros idiomas com região ou escrita.
- A primeira inicialização de um computador lento não deixa mais o pacman
  travado.
- Com o `wdm` 1.28-20, a opção **Entrar automaticamente** do instalador
  funciona ([login-automatico.md](login-automatico.md)).

## 1.6.0 (29/12/2026, RC 4)

- Cabe em telas de 1024×768: nenhuma janela abre atrás do Dock, do Clip ou do
  Dock com Abas, e os botões de cada janela ficam à vista
  ([janelas-1024](janelas-1024/05-resultado.md)).
- O menu raiz mostra o atalho de cada item, a Lupa das duas sessões é o
  `wmagnify`, e o Dock e o Clip do X11 têm a mesma ordem do Wayland.
- O Gerenciador de impressão abre as Configurações da impressão quando a
  página do CUPS está desligada.

## 1.5.0 (28/12/2026)

- Abre as pastas no [Big WM
  FileViewer](https://github.com/big-windowmaker/big-wm-fileviewer), com a
  prateleira, o caminho de ícones e as colunas do NeXTSTEP, no lugar do
  Thunar.
- No primeiro login depois da atualização, o lançador do Clip e o item do Dock
  com Abas de quem já usava passam para ele.

## 1.4.1 e 1.4.2 (24/12/2026, RC 3)

- Sugere o [`big-recovery`](https://github.com/big-windowmaker/big-recovery),
  que na tela de login oferece a **Recuperação do sistema**: ela conhece as
  duas sessões do Big WindowMaker e devolve ao padrão a tela, o Dock, o menu e
  as preferências de cada uma.
- Os balões de notificação respondem ao clique mesmo com o disco ocupado: o
  servidor não espera mais por ele ao guardar o histórico.
- No X11, a tela de bloqueio não fica mais piscando com o aviso "INCOMPATIBLE
  COMPOSITOR" ao acordar o monitor ou por cima de um vídeo em tela cheia.
- O AshyTerm não avisa mais, na primeira abertura, que a configuração estava
  corrompida.

## 1.4.0 (20/12/2026, RC 2)

- Traz o Narrador (Alt+V lê em voz alta o texto selecionado, com o BigLinux
  TTS, nas duas sessões) e não deixa um compositor de teste ou aninhado
  (wlmaker sem monitor, Xephyr) tomar nem encerrar os serviços da sessão em
  uso.
- Com o wlmaker `1:0.8.r96.g5576886-29`, trocar o Dock e o Clip de monitor
  guarda os dois lugares juntos, e a gaveta do Dock abre para o lado oposto ao
  da borda em que ele está.
- O teclado Sun Type 6 USB ganha as teclas de função por aplicativo e a lua
  que bloqueia a tela, e as teclas de volume e brilho mostram o valor na tela.

## 1.3.2 (15/12/2026)

- Deixa arrastar o Dock e o Clip na sessão Wayland, com tudo o que está
  acoplado, e os balões e menus da bandeja abrem ao lado deles onde estiverem
  (wlmaker `1:0.8.r96.g5576886-27` ou mais novo).

## 1.3.1 (13/12/2026, RC 1)

- Mostra no bloqueio do X11 o nome do layout de teclado traduzido, põe o ícone
  do programa nas janelas que já tinham atributos próprios sem ícone (o
  AshyTerm mostrava o cubo genérico) e tira a dica do sininho enquanto a
  central de notificações está aberta.

## 1.3.0 (12/12/2026)

- Traz os atalhos da Rolagem contínua na sessão Wayland (visão geral, abas e
  áreas de trabalho dinâmicas) e mostra no bloqueio do X11 o aviso de conta
  bloqueada por tentativas erradas.
- Também troca o `wmclock` pelo Relógio e Calendário (`big-wm-clock-calendar`)
  no Dock das duas sessões, põe o menu Recentes (aplicativos recentes,
  arquivos e pastas, mais usados) no menu raiz e deixa a área de transferência
  guardar imagens, arquivos e HTML, com modo privado e edição.

## 1.2.0 (07/12/2026)

- Deixa o bloqueio mais robusto (ignora controles virtuais como os do Sunshine
  e do Steam Input), protege as notificações e o histórico da área de
  transferência contra imagens, arquivos e erros que os travavam ou apagavam,
  põe aspas nos comandos dos menus e do Dock, não muda o picom nem o login de
  outros desktops, abre o AirPlay só para a rede local e tira IPs e números de
  série do "Relatar problema".

## 1.1.0 (01/12/2026)

- Traz a inatividade (`big-wm-idle`: vídeos, jogos e o controle mantêm a tela
  ligada; escurecer antes do bloqueio; monitor, bloqueio e suspensão com
  tempos próprios) e guarda o log da sessão Wayland que caiu em
  `~/.cache/big-wm-crash`.

## 1.0.1 (27/11/2026)

- Corrige os acentos do menu convertido do Window Maker na sessão Wayland
  ("SessÃ£o").
