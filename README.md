# Sunshine On Demand

Abra o Sunshine pelo menu Iniciar quando quiser usar o Moonlight como segunda tela. O launcher ativa um monitor virtual, mantém o monitor físico como principal e inicia o Sunshine. Quando o Sunshine encerra, o launcher desativa o monitor virtual, evitando que o mouse escape para essa tela. O serviço fica em modo **Manual** durante a instalação do launcher.

## Requisitos

- Windows 11, com um monitor físico ativo e acesso de administrador.
- [Sunshine para Windows](https://github.com/LizardByte/Sunshine/releases), instalado no caminho padrão com o serviço `SunshineService`. A versão testada foi `2026.914.233613`.
- [Virtual Display Driver](https://github.com/VirtualDrivers/Virtual-Display-Driver) já instalado, com um único monitor virtual. Esta versão do launcher reconhece o adaptador do MikeTheTech com monitor `MTT1337` (testado com o driver `11.30.4.434`).
- [Moonlight](https://moonlight-stream.org/) na TV ou no dispositivo cliente, inicialmente na mesma rede do PC.

## Instalar

1. Abra o Sunshine uma vez, conclua a configuração inicial do painel e encerre pelo ícone da bandeja em **Quit**.
2. Clone este repositório ou extraia o ZIP em **Code → Download ZIP**. Se o Windows bloquear os scripts do ZIP, revise o código e desbloqueie o ZIP em **Propriedades** antes de extrair novamente.
3. Abra o PowerShell como administrador na pasta extraída, usando a mesma conta que vai abrir o Sunshine, e execute:

   ```powershell
   .\Install.ps1
   ```

O instalador inicia brevemente o Sunshine para identificar a tela virtual e encerra o serviço antes de terminar. Use o novo atalho **Sunshine On Demand** no menu Iniciar para iniciar a transmissão. O atalho original do Sunshine continua disponível.

Se você já conhece o identificador do monitor virtual listado no log do Sunshine, pode pular a descoberta automática com `-DisplayId`. Informe o GUID de `device_id` do monitor `MTT1337`.

## Conectar com o Moonlight

1. No PC, abra **Sunshine On Demand** no menu Iniciar e aguarde alguns segundos.
2. Na TV, abra o Moonlight e selecione o PC. Se ele não aparecer, adicione manualmente o endereço IP local do PC.
3. No primeiro pareamento, digite o PIN mostrado pelo Moonlight na seção **PIN** do [painel local do Sunshine](https://localhost:47990/). Um cliente já pareado pode seguir direto para **Desktop**.
4. Abra **Desktop** no Moonlight. Para que o Sunshine ajuste a resolução a partir das preferências do cliente, deixe **Optimize game settings** ativo no Moonlight. Comece com 1080p a 60 FPS se a TV e o driver oferecerem esse modo.
5. Para liberar o mouse da área extra, encerre o Sunshine com **Quit** no ícone da bandeja do Windows. Fechar a página do painel ou desconectar só o cliente mantém o serviço disponível para uma nova conexão.

Se a tela virtual sobrar após um desligamento forçado do PC ou do launcher, abra **Sunshine On Demand** de novo e encerre o Sunshine por **Quit**. Se o host não iniciar, consulte `last-error.txt` em `%ProgramFiles%\SunshineOnDemand`, o log do Sunshine e a tarefa `SunshineOnDemand` no Agendador.

## Desinstalar

Encerre o Sunshine, aguarde a tela virtual sumir e execute em um PowerShell como administrador:

```powershell
& "$env:ProgramFiles\SunshineOnDemand\Uninstall.ps1"
```

O desinstalador remove o atalho e a tarefa, restaura o estado anterior do adaptador e devolve a configuração de início do serviço se ela ainda estiver em Manual. As opções de captura alteradas pelo instalador são restauradas quando o valor aplicado continua presente. Sunshine, Moonlight, o driver e os pareamentos ficam instalados.

Projeto independente, desenvolvido com auxílio do Codex. Consulte a [documentação do Sunshine](https://docs.lizardbyte.dev/projects/sunshine/v2026.914.233613/md_docs_2configuration.html) e o [guia do Moonlight](https://github.com/moonlight-stream/moonlight-docs/wiki/Setup-Guide) para configurar seus respectivos aplicativos.

## Sobre o projeto

<img src="assets/retrato.jpg" alt="Retrato de uma pessoa sorrindo, de óculos e camisa azul clara" width="140">
