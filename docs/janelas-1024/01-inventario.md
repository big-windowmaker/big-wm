# Inventário

Coluna "Antes": o que a versão publicada fazia em 1024×768 no X11. Em
1024×786 as mesmas janelas falhavam, com 18 pixels a menos de invasão embaixo.

| Projeto | Telas medidas | Antes |
|---|---|---|
| tabbed-dock | preferências | 1123 px de largura: 64 atrás do Clip e 163 atrás do Dock |
| big-wm-display-resolution | janela, Inatividade, Sobre, Salvar perfil, confirmação de 15 s | 55 px atrás do Clip e 55 atrás do Dock |
| biglinux-livecd e Calamares | assistente, manutenção, instalação mínima, dicas, oito etapas, particionamento manual e seus diálogos | janela na largura toda da tela, por cima do Clip e do Dock |
| big-wm-fileviewer | janela, cinco abas de preferências, propriedades, renomear, conflito | janela 53 px atrás de cada lado; preferências 101 px para dentro do Dock com Abas |
| big-wm-clock-calendar | calendário, novo evento, importar, exportar, contas, menu, balão | calendário 40 px atrás do Clip e 66 atrás do Dock |
| big-keyboard | nove páginas de configurações, teclado flutuante e acoplado | 53 px atrás de cada lado |
| wmake-zones | nove páginas de preferências, editor, Sobre | preferências 39 e 38 px atrás dos lados |
| big-wm-dockapp-center | janela, detalhes, mapa, menu, configurar, desinstalar | cabia |
| big-trust-alt | janela, procurar, escolher arquivo, menu, preferências, histórico, Sobre | cabia sem o teclado virtual |
| big-recovery | janela na sessão comum e na sessão própria | 53 px atrás de cada lado na sessão comum; inteira na própria |
| keyboard-sun-microsystem-model-type-6 | nenhuma | não tem janela: o comando de sugestão imprime no terminal |

Telas do próprio big-wm, também medidas: boas-vindas, Sobre, área de
transferência, lançador, tela de bloqueio, configurações de ícone e de
dockapp, relatar problema, sair, AirPlay, scrcpy, WPrefs, executar e central de
notificações. Falhavam a tela de bloqueio (1148 × 692) e, no X11, a central de
notificações em português (35 px sobre o Dock).

No Wayland as janelas nasciam na área certa, mas cinco programas tinham o
mínimo maior que ela e o que sobrava era desenhado atrás dos docks:
preferências do Dock com Abas, configurações do teclado, preferências do
wmake-zones, preferências do FileViewer e tela de bloqueio.

Na sessão live em Wayland havia mais um defeito, sem relação com o tamanho da
tela: depois de dez minutos sem uso o wlmaker bloqueava a sessão durante a
instalação. No X11 a live já desligava esse bloqueio.
