# Login automático do sistema instalado

O instalador grava o nome da conta em `/etc/wdm/autologin`. No boot, o wdm entra
uma vez nessa conta, sem senha guardada em lugar nenhum.

## O caminho da escolha

| Etapa | Onde | O que faz |
|---|---|---|
| Caixa **Entrar automaticamente** | `usersq.qml` do perfil `bigwindowmaker` | Começa desmarcada. Marcada, avisa que qualquer pessoa com acesso físico ao computador entra na conta |
| Resumo | `summaryq.qml` | Mostra a conta e diz se o login automático está ligado ou desligado |
| `autoLoginUser` | módulo `users` do Calamares | Guarda o nome final da conta; vazio quando a caixa está desmarcada |
| `wdm-autologin` | `biglinux-livecd`, módulo do Calamares no lugar do `displaymanager` | Depois de a conta existir e antes de desmontar o disco, grava ou remove `/etc/wdm/autologin` |
| `wdmAutoLoginFile` | `wdm-config` do pacote `wdm` | Diz ao wdm qual arquivo ler |
| `/etc/pam.d/wdm-autologin` | pacote `wdm` | Serviço PAM só deste login |

O instalador não edita nenhum arquivo de pacote: `/etc/wdm/autologin` é dele, e
uma atualização do `wdm` não mexe nele.

## Quando o wdm entra sozinho

Todas as condições precisam valer; fora delas aparece a tela de login.

- `/etc/wdm/autologin` é um arquivo comum, do root, sem escrita para outros e com
  um só nome.
- A conta é local, com senha em `/etc/shadow`, tem UID de pessoa (1000 ou mais) e
  um shell de `/etc/shells`. Uma conta de diretório (LDAP) não entra sozinha.
- A conta não está bloqueada nem vencida, e `/etc/nologin` não existe.
- A tela é local, e é a primeira vez desde o boot. A marca fica em `/run/wdm` e
  some ao desligar.

Sair da sessão, reiniciar o `wdm.service` ou uma falha do wdm levam à tela de
login: não há segunda tentativa no mesmo boot, então não há laço.

A sessão é a última que a conta escolheu na tela do wdm. Sem escolha, é a padrão
da edição, `x11/big-wm`. A **Recuperação do sistema** nunca vira a sessão lembrada.
O instalador não pergunta a sessão.

## O que continua pedindo senha

Bloqueio da tela, `sudo`, login depois de sair e a criptografia do disco. O login
manual usa o serviço PAM `wdm`, que não mudou.

O **chaveiro** é aberto com a senha digitada no login. No login automático ela não
existe, e o chaveiro pede a senha dele no primeiro programa que precisar.

## Ligar e desligar depois

```bash
# ligar para a conta maria, a partir do próximo boot
echo maria | sudo tee /etc/wdm/autologin
# desligar
sudo rm /etc/wdm/autologin
```

Precisa do `wdm` 1.28-20 ou mais novo e da linha `DisplayManager._0.wdmAutoLoginFile`
em `/etc/wdm/wdm-config`. Quem editou esse arquivo recebe a versão nova em
`wdm-config.pacnew` e precisa copiar a linha de lá. O motivo de uma recusa fica em
`journalctl -u wdm`.

## Decisões

- **O wdm lê um arquivo, em vez de receber a senha.** Os recursos `wdmAutoLogin` e
  `wdmDefaultPasswd` exigem a senha em texto e ficaram só no live, onde ela é
  pública.
- **Um serviço PAM próprio, em vez de `nullok` ou de uma regra no serviço `wdm`.**
  Só o caminho do login automático deixa de pedir a senha; conta, limites, logind e
  sessão usam as mesmas regras do login manual.
- **A conta é verificada no boot, e não só na instalação.** Uma conta bloqueada ou
  apagada depois deixa de entrar sozinha.
- **Uma conta que o módulo recusa não interrompe a instalação.** O carregador de
  boot ainda não foi instalado nesse ponto; sem o arquivo, a tela de login aparece.
- **O LightDM continua instalado e desativado.** A lista de pacotes comum às edições
  o traz e o hook da tela de login de reserva pode usá-lo. O instalador não escreve
  mais na configuração dele.
