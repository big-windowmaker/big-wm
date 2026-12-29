# Janelas em 1024×786 e 1024×768: plano

Objetivo: em uma tela de 1024×786 ou de 1024×768, no X11 e no Wayland, toda
janela abre inteira na área livre e com os botões finais visíveis, sem ficar
atrás do Dock, do Clip ou do Dock com Abas.

## Regras

1. Primeiro se decide de quem é o defeito. Área livre errada é da sessão
   (Window Maker, wlmaker). Conteúdo mínimo maior que a área livre é do
   programa. Nenhum programa desconta docks por conta própria.
2. Cada painel é contado uma vez. Não há medida de dock escrita no código.
3. Tela cheia, sobreposição, Rolagem, dock que se oculta e a opção de não
   reservar espaço continuam como a pessoa escolheu.
4. Em janela pequena, o corpo rola e a barra de ações fica fora da rolagem.
5. Nada de mudar a escala global, criar serviço que reposiciona janelas ou
   verificar algo em intervalos.

## Laboratório

Uma máquina virtual só para isto (`BigWM-Layout-1024`), com disco próprio,
instantâneos antes da instalação e antes dos testes, e um segundo disco vazio
para a sessão live. O sistema é o RC 3, atualizado para as versões publicadas
no [big-wm]; esse é o estado "antes". O "depois" são pacotes locais de teste,
feitos dos ramos `janelas-1024`.

Configuração: português do Brasil, escala de 100%, tema padrão e os docks do
usuário novo. As duas resoluções são modos reais da saída de vídeo. Nenhuma
captura foi esticada ou recortada.

## Etapas

1. Inventário e medição do estado publicado.
2. Correção da área livre nas duas sessões.
3. Correção dos programas que ainda não cabiam.
4. Repetição das medidas, uso por teclado, troca de resolução com janela aberta,
   variações (tema, fonte, idioma, teclado virtual) e telas maiores.
5. Sessão live, instalador e sessão de Recuperação.
