# Correções

## Sessão

| Onde | O que muda |
|---|---|
| Window Maker, patch 0044 (`packages/windowmaker`) | `NoWindowOverDock` tira a coluna do Dock e a do Clip de toda área; no WPrefs a opção se chama "Dock e Clip"; os diálogos do próprio dock também cabem na área livre |
| wlmaker, patch 0252 (`packages/wlmaker`) | reserva a coluna criada pelos ícones que não couberam no Clip |
| wlmaker, patch 0253 | o menu de uma janela abre dentro da área livre |
| wlmaker, patch 0254 | o teclado acoplado cobre os docks, e as alturas não se somam |
| big-wm | `NoWindowOverDock = YES` para usuário novo, e migração de quem não tinha escolhido |
| iso-profiles | `idle.conf` da sessão live sem bloqueio por tempo: no Wayland a tela travava por cima do instalador depois de dez minutos |

## Programas

| Projeto | O que muda |
|---|---|
| tabbed-dock | as preferências rolam e os textos quebram a linha; a barra de botões fica fora da rolagem |
| big-wm-display-resolution | as abas rolam e as Informações descem para baixo na tela estreita |
| biglinux-livecd | janelas do assistente e do Calamares cabem ao lado dos docks; com menos de 1024 pixels livres, a coluna de etapas fica com 100 pixels e o nome sob o ícone; aviso da senha em duas linhas; campos da frase-chave com a borda inteira |
| big-wm-fileviewer | as páginas das preferências e das propriedades rolam |
| big-wm-clock-calendar | o formulário do evento rola, com o aviso e os botões fora dele; Tab sai do campo Notas |
| big-keyboard | uma opção comprida encurta em vez de alargar a janela; com fonte grande a página rola; no Wayland, os programas X11 recebem a letra tocada |
| wmake-zones | textos quebram a linha; o editor encolhe e o painel lateral rola |
| big-wm-dockapp-center | a ficha do dockapp rola e os botões ficam |
| big-trust-alt | a janela encolhe até 360 pixels |
| big-wm | tela de bloqueio e configurações de ícone rolam; a central de notificações se posiciona pela largura real |
| big-recovery | nada: já rolava e já respeitava a área livre |
| keyboard-sun-microsystem-model-type-6 | nada: não tem janela |

## O que foi tentado e não serviu

- Coluna de etapas do Calamares fixa em 190 pixels: o mapa da página
  Localização tem 780 pixels fixos e os botões "Modificar…" saíam pela direita.
- Deixar o Calamares escolher entre 190 e 100: ele decide pela largura da tela,
  que no Wayland inclui os docks, e escolhia 190.
- Dar ao Calamares uma faixa de 100 a 190 pixels na folha de estilo: cabia na tela
  pequena, mas a coluna encolhia também em 1920×1080. A decisão ficou com o
  assistente, que abre logo antes e já recebeu da sessão a largura livre.
