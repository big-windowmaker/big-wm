# Temas de boot do Big WindowMaker

Os temas do GRUB e do Plymouth, no estilo do "Window Maker Live". O GRUB é cinza
chapado, com o título grande em Helvetica (Nimbus Sans), o logo do Big
WindowMaker à direita, o menu em fonte de terminal (Nimbus Mono PS) e a barra
de seleção azul-aço com sombra. O Plymouth segue o mesmo visual: o logo num
ladrilho do Dock, barra de progresso afundada e, para disco criptografado, um
painel de senha como os do Window Maker.

| Pacote | Conteúdo |
|---|---|
| `grub-theme-big-wm` | `/boot/grub/themes/big-wm` |
| `plymouth-theme-big-wm` | `/usr/share/plymouth/themes/big-wm` e os hooks do pacman `80-plymouth-theme-big-wm-*` |

Nada binário fica no repositório. No build:

- `grub/gerar.sh` monta o tema do GRUB a partir de `grub/theme.txt.in`: as
  fontes `.pf2` saem do `grub-mkfont` (URW Nimbus Sans Bold e Nimbus Mono PS
  Bold, do pacote `gsfonts`), o logo de `themes/logo/big-wm.svg` pelo
  `rsvg-convert` e as peças da barra de seleção e da rolagem do `pecas.py`;
- `plymouth/gerar.sh` copia `big-wm.plymouth` e `big-wm.script` e gera o logo
  e as imagens do ladrilho, da barra de título e das cores.

O mesmo `theme.txt` serve de 640x480 a 1920x1080. As fontes do GRUB têm
tamanho fixo e uma imagem esticada em porcentagem deforma, então o cabeçalho
(título e logo) tem tamanho fixo, cabe em 640x480 e fica centralizado; dica,
menu e rodapé são posicionados em porcentagem.

## Quem escolhe o tema

Os pacotes **não** trocam o tema de ninguém ao serem instalados: outras
edições (ou um usuário que só quer olhar) continuam com o tema que tinham.

Na edição Big WindowMaker, a escolha vem do `iso-profiles`
(`bigcommunity/wmaker/root-overlay`), que vai para o sistema instalado:

- `/etc/default/grub.d/big-wm-theme.cfg` com o `GRUB_THEME`. O
  `grub-mkconfig` lê os arquivos de `/etc/default/grub.d` **depois** do
  `/etc/default/grub`, então o hook do `grub-theme-community`, que reescreve o
  `GRUB_THEME` do `/etc/default/grub` a cada atualização do GRUB, não desfaz
  a escolha;
- `/etc/plymouth/plymouthd.conf` com `Theme=big-wm`; o Calamares gera o
  initramfs com ele. A edição não instala o `plymouth-theme-community`.

A ISO live usa a variante "live" do tema do GRUB (título "Big WindowMaker
Live" e textos traduzidos pelo próprio GRUB), gerada com
`make grub-theme-live DIR=...` e guardada no `iso-profiles` em
`bigcommunity/wmaker/live-overlay/usr/share/grub/themes/bigcommunity-live`.

## Escolher à mão

GRUB:

```sh
echo 'GRUB_THEME="/boot/grub/themes/big-wm/theme.txt"' | sudo tee /etc/default/grub.d/big-wm-theme.cfg
sudo grub-mkconfig -o /boot/grub/grub.cfg
```

O drop-in da edição também põe `GRUB_GFXMODE="1024x768,800x600,auto"`: com
o `auto` na frente (padrão do `/etc/default/grub`) o GRUB pode escolher
640x480 no BIOS. O tema funciona assim mesmo, mas fica mais perto da tela
original em 1024x768.

Para voltar ao tema anterior, apague `/etc/default/grub.d/big-wm-theme.cfg`
e rode o `grub-mkconfig` de novo.

Plymouth (o hook `plymouth` precisa estar no `HOOKS` do `/etc/mkinitcpio.conf`
e o boot precisa de `splash` na linha do kernel):

```sh
sudo plymouth-set-default-theme -R big-wm
```

Com o big-wm escolhido, os hooks `80-plymouth-theme-big-wm-*` o mantêm quando
outro pacote de tema tenta trocá-lo numa atualização (o
`plymouth-theme-community` roda `plymouth-set-default-theme -R community` a
cada atualização dele). Se o tema ativo era outro, os hooks não fazem nada.
Para voltar a outro tema: `sudo plymouth-set-default-theme -R <tema>`.

## Resolução do GRUB pelo monitor: `grub-resolucao`

O pacote `grub-theme-big-wm` traz o `grub-resolucao`, que ajusta a
resolução do menu do GRUB ao monitor:

    sudo grub-resolucao             # interativo: mostra e pede confirmação
    sudo grub-resolucao --auto      # detecta e configura
    grub-resolucao --listar         # monitores e sugestão; não muda nada
    sudo grub-resolucao --restaurar # volta à configuração anterior

A resolução nativa vem do EDID (o modo preferido do monitor; sem EDID, o
modo preferido do kernel). A lista gravada começa por ela e segue com até
dois modos menores da mesma proporção, 1024x768, 800x600 e `auto`: o GRUB
usa o primeiro que o firmware (UEFI GOP ou VBE do BIOS) oferecer, porque um
modo que o Linux aceita não é garantia de que o firmware o tenha. Com
vários monitores decide o painel do notebook (eDP/LVDS/DSI) ou, sem ele, o
menor monitor (o firmware costuma mostrar o mesmo modo em todos).
`GRUB_GFXPAYLOAD_LINUX=keep` só no UEFI e só se o administrador não definiu
outro valor no `/etc/default/grub`.

Tudo vai para `/etc/default/grub.d/zz-big-wm-resolucao.cfg`, lido pelo
`grub-mkconfig` depois do `/etc/default/grub` (que não é editado) e do
`big-wm-theme.cfg`. Antes de cada mudança fica um backup em
`/var/lib/big-wm/grub-resolucao/`; a escrita é atômica, uma execução por
vez; o `grub.cfg` gerado é conferido e, se a geração falhar, a configuração
anterior volta e o `grub.cfg` é gerado de novo. No sistema Live (com
`misobasedir`) nada é gravado. Registro em `/var/log/grub-resolucao.log` e
no journal.

No primeiro boot do sistema instalado, o `big-wm-grub-resolucao.service`
(habilitado na ISO) roda `grub-resolucao --auto` uma vez.

Códigos de saída: 0 ok, 1 uso, 2 permissão, 3 sem GRUB, 4 falha ao gerar o
`grub.cfg` (anterior restaurado), 5 sistema Live, 6 nada para restaurar.
