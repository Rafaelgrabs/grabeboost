<div align="center">

<img src="docs/icone.png" width="112" alt="Ícone do Grabe Boost">

# Grabe Boost

**Otimizador de PC para Windows, feito para quem joga CS2.**<br>
Explica cada ajuste, guarda o valor que estava antes e devolve tudo quando você quiser.

![Windows](https://img.shields.io/badge/Windows-10%20e%2011-0078D4)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1-5391FE)
![Interface](https://img.shields.io/badge/interface-WPF-FF5A3C)
![Status](https://img.shields.io/badge/status-em%20teste-FFB454)
[![Licença](https://img.shields.io/badge/licen%C3%A7a-MIT-3EE0A1)](LICENSE)

[Novidades](#novidades) · [Instalar](#instalar) · [O que ele faz](#o-que-ele-faz) · [Segurança](#segurança) · [Estado do projeto](#estado-do-projeto) · [Perguntas](#perguntas-frequentes)

<img src="docs/telas/inicio.png" width="900" alt="Tela inicial do Grabe Boost, com os ajustes recomendados que faltam ligar">

</div>

> [!WARNING]
> O projeto está em teste. A gravação real dos ajustes ainda não foi confirmada num Windows de verdade. Comece por um ajuste só e confira se ele volta. Os detalhes estão em [Estado do projeto](#estado-do-projeto).

## Novidades

### 28/12/2026 · Feito para qualquer PC (versão 2026.12.28.3)

- **Textos para todo mundo.** As dicas não supõem mais um processador, uma placa ou uma resolução. O que aparece sobre o seu PC é lido na hora, nele mesmo.
- **BIOS sem marca.** O guia diz o nome de cada opção, e não o caminho de menu de um fabricante só. O caminho está no manual da sua placa.
- **Processador.** A Análise de saúde mostra o modelo do seu PC e explica por que ele costuma ser o limite no CS2.
- **Menos texto.** Saiu de Configurações a lista de mitos, e saíram os avisos sobre outros programas.
- **O que já estava ligado** aparece como "Já estava assim" e não muda pelo app, porque o valor anterior não é conhecido.

> [!NOTE]
> Se a versão que você baixou antes estiver na bandeja, clique no ícone dela com o botão direito e escolha **Sair** antes de abrir esta.

<img src="docs/telas/config.png" width="900" alt="Página Configurações, com a bandeja e o Abrir com o Windows ligados e o número da versão">

<details>
<summary><b>28/12/2026 · Abre sozinho com o Windows (versão 2026.12.28.2)</b></summary>
<br>

- **Início automático já ligado.** Na primeira abertura como administrador, o app liga **Abrir com o Windows** e a bandeja, porque o Modo Jogo só funciona com ele aberto. Um aviso conta isso uma vez e traz o botão **Desligar**.
- **A sua escolha fica.** Se você desligar, nenhuma versão nova liga de novo.
- **A cópia se atualiza.** Ao abrir uma versão mais nova, a cópia que inicia com o Windows é trocada por ela. Uma pasta antiga não substitui uma cópia mais nova.
- **O Modo Jogo avisa.** Se o início automático estiver desligado, a página diz que você precisa abrir o app antes de jogar. O Modo Jogo em si continua desligado até você ligar.

</details>

<details>
<summary><b>28/12/2026 · Windows 10</b></summary>
<br>

- **Funciona a partir do Windows 10 2004.** A versão recomendada no Windows 10 é a 22H2. Em versões mais antigas, o app avisa e não abre, porque faltam comandos do Windows que ele usa. Desfazer continua permitido.
- **Cada Windows com a sua chave.** Notícias e interesses, que no Windows 11 virou Widgets, e a busca do Bing usam o caminho certo em cada versão. Dá para desfazer mesmo depois de atualizar do 10 para o 11.
- **O que só existe no 11 fica marcado.** Esses ajustes aparecem como "Não se aplica".
- **Remover apps** agora inclui a Cortana e o Print 3D.
- **Conferência com menos dados pessoais.** O `Conferir.cmd` troca o nome da conta e o do PC nos resultados.

<img src="docs/telas/windows10.png" width="900" alt="Página Análise de saúde num Windows 10 de exemplo, com o aviso sobre a versão que o FACEIT aceita">

</details>

<details>
<summary><b>28/12/2026 · Mais proteção e Modo Jogo sozinho</b></summary>
<br>

- **Ponto de restauração obrigatório.** Antes de ligar um ajuste, o app confere se há um ponto do Windows das últimas 24 horas e cria um se faltar. Sem ele, nenhum ajuste é ligado. Desfazer continua livre.
- **Bandeja e Abrir com o Windows.** O app pode ficar ao lado do relógio e abrir junto com o Windows, para o Modo Jogo funcionar sem você lembrar. Nesta versão, as duas opções começavam desligadas.
- **Histórico de 30 dias.** A página Backup mostra o que foi ligado, desfeito e limpo, com data e resultado. Fica só no seu PC.
- **Atestação do TPM.** O checklist do FACEIT agora confere também se o TPM está pronto para ela.
- **Driver direto da NVIDIA.** O app consulta a versão mais nova para a sua placa e abre a página oficial. Baixar e instalar é com você.
- **Dicas conforme o seu PC.** Os textos mudam para Intel, AMD, notebook, Ryzen X3D, pouca memória e Windows 10.

<img src="docs/telas/backup.png" width="900" alt="Página Backup, com os pontos de restauração e o histórico do que foi feito">

</details>

<details>
<summary><b>28/12/2026 · Primeira publicação</b></summary>
<br>

- Mais de 120 ajustes com selo, backup do valor original e desfazer.
- Páginas de CS2, Modo Jogo, placa de vídeo, guia de BIOS, limpeza, drivers, apps e análise de saúde.
- Lançador `GrabeBoost.exe`, testes automáticos e código aberto com licença MIT.

</details>

## Por que ele existe

Muito otimizador promete FPS e não diz o que mudou. O Grabe Boost segue outras regras:

- **Diz o que esperar.** Cada ajuste tem um selo: *Funciona*, *Ganho pequeno*, *Teste A/B* ou *Preferência*.
- **Guarda antes de mudar.** O valor original de cada ajuste vai para um backup, e desligar a chave devolve esse valor.
- **Exige um ponto de restauração.** Antes de ligar um ajuste, o app procura um ponto do Windows das últimas 24 horas. Se não achar, cria um. Se não conseguir, não muda nada.
- **Confere depois de mudar.** A chave só aparece ligada quando o app relê o Windows e confirma.
- **Não empurra risco.** Os ajustes arriscados pedem confirmação e nunca entram nos recomendados.
- **Serve para qualquer PC.** O app lê o hardware de cada um, e o que não serve ao seu aparece como "Não se aplica".

## O que ele faz

São mais de 120 ajustes, organizados em 15 páginas.

| Página | O que você encontra |
|---|---|
| **Início** | Os recomendados que faltam, botão para aplicar todos e uso de processador, memória e placa de vídeo |
| **CS2** | Presets de vídeo, Reflex, FSR, limpeza das opções de inicialização, checklist do FACEIT e comparação de medições de FPS |
| **Jogos** | Ajustes que valem só para o executável de um jogo |
| **Modo Jogo** | Liga ajustes quando o jogo abre e devolve tudo quando ele fecha |
| **Tweaks** | Entrada e vídeo, energia e sistema, rede, privacidade, aparência e Explorer |
| **Placa de vídeo** | Agendamento por hardware (HAGS), planos de energia e perfis do driver NVIDIA com e sem G-SYNC |
| **Hardware** | Energia, discos, interrupções (MSI) e periféricos |
| **BIOS** | Leitura do estado atual e guia de 38 opções. O app não grava nada na BIOS |
| **Limpeza** | Arquivos temporários e registro, sempre com a lista na tela antes de apagar |
| **Drivers** | Versões instaladas, consulta da versão mais nova no site da NVIDIA, busca no Windows Update e volta ao driver anterior |
| **Apps** | O que abre com o Windows, instalar pelo winget e remover programas com as sobras |
| **Utilitários** | Troca e medição de DNS, reparos de rede, áudio, Bluetooth, SFC e DISM |
| **Análise de saúde** | Discos, memória, monitor, segurança e erros recentes, com o que pede atenção primeiro |
| **Backup** | Desfazer um ajuste ou todos, histórico dos últimos 30 dias, pontos de restauração e backups do registro |
| **Configurações** | Abrir com o Windows, bandeja, ajustes arriscados, atalho e versão do app |

### CS2

O checklist confere TPM, atestação do TPM, Secure Boot, VBS e IOMMU, que o FACEIT cobra. Ele só lê, e o que o Windows não responde com clareza aparece como desconhecido. Os presets de vídeo mostram o antes e o depois de cada opção e não mexem em resolução, proporção nem taxa de atualização.

<img src="docs/telas/cs2.png" width="900" alt="Página CS2, com o checklist do FACEIT e o botão CS2 Seguro">

### Conforme o seu PC

As dicas mudam com o que o app encontra: Intel ou AMD, notebook, Ryzen X3D, pouca memória, Windows 10 ou placa que não é NVIDIA.

### Modo Jogo

A chave geral começa desligada. Você escolhe os ajustes, e eles só valem com um jogo aberto. Se o app fechar no meio da partida por uma queda, ele desfaz o que ficou ligado na próxima vez que abrir. O Grabe Boost precisa ficar aberto, minimizado ou na bandeja. Se você usa outro otimizador com modo de jogo, deixe só um ligado.

Por isso o app liga **Abrir com o Windows** na primeira abertura como administrador e avisa na hora. Ele passa a abrir escondido na bandeja, ao lado do relógio, sem pedir permissão a cada vez. Para isso, cria uma tarefa agendada com permissão de administrador e uma cópia do app em `C:\Program Files\GrabeBoost`, onde só administradores podem mexer. Você pode desligar no próprio aviso, na página Modo Jogo ou em Configurações.

<img src="docs/telas/modojogo.png" width="900" alt="Página Modo Jogo, com a chave geral e os ajustes que valem durante o jogo">

<details>
<summary><b>Ver mais telas</b>: Tweaks, Limpeza e BIOS</summary>
<br>

<img src="docs/telas/tweaks.png" width="900" alt="Página Tweaks, com busca, filtros e selos em cada ajuste">
<br><br>
<img src="docs/telas/limpeza.png" width="900" alt="Página Limpeza, com o tamanho de cada item">
<br><br>
<img src="docs/telas/bios.png" width="900" alt="Página BIOS, com as leituras e o passo a passo">

</details>

<sub>As telas usam um PC de exemplo, com dados inventados.</sub>

## Instalar

**Você precisa de:** Windows 11 ou Windows 10 a partir da versão 2004 (de preferência a 22H2), permissão de administrador e o PowerShell 5.1, que já vem no Windows. Para ver a sua versão, aperte `Win + R` e digite `winver`.

1. Clique em **Code > Download ZIP** no topo desta página.
2. Clique com o botão direito no ZIP, abra **Propriedades**, marque **Desbloquear** se a opção aparecer e confirme.
3. Extraia a pasta inteira para um lugar fixo. O `.exe` precisa dos outros arquivos ao lado dele.
4. Abra o **`GrabeBoost.exe`** e aceite o pedido de administrador. Se você recusar, o app abre em modo leitura.
5. Leia o aviso sobre abrir com o Windows. Escolha **Entendi** para manter ou **Desligar** se não quiser.

Para ter um ícone na área de trabalho, abra `Criar atalho.cmd`.

> [!NOTE]
> O `GrabeBoost.exe` não tem assinatura digital, então o Windows pode mostrar "O Windows protegeu o computador". Ele só abre o `GrabeBoost.ps1`, e o código dele está em [`lancador/GrabeBoost.cs`](lancador/GrabeBoost.cs). Se preferir não usar o `.exe`, abra o `GrabeBoost.cmd`, que faz a mesma coisa.

### Primeiro uso

1. Feche o CS2. Ele regrava as próprias opções ao sair.
2. Em **Tweaks**, ligue só "Desligar gravação do Game Bar". Na primeira mudança, o app pode levar até um minuto criando o ponto de restauração. Se a Proteção do Sistema estiver desligada, ele pergunta se pode ligar.
3. Desligue a mesma chave e veja se ela volta.
4. Deu certo? No **Início**, use **Otimizar agora** para aplicar os recomendados. A internet pode cair por alguns segundos.
5. Reinicie o PC. Alguns ajustes só valem depois disso.

### Vai ajudar a testar?

1. Antes de ligar qualquer ajuste, abra `Conferir.cmd` e aceite o pedido de administrador. Ele não liga nenhum ajuste e leva alguns minutos.
2. Quando aparecer "Pronto", os resultados estarão em `testes\resultado.txt` e `testes\resultado-leitura.txt`.
3. Mande os dois arquivos em conversa particular para quem pediu o teste.
4. Só então siga o **Primeiro uso** acima e anote o que não voltou ao normal.

> [!IMPORTANT]
> Nunca poste esses arquivos numa issue ou em outro lugar público. O nome da conta e o do PC são trocados, mas eles ainda descrevem suas peças, seus programas e seus ajustes.

### Desfazer e remover

- **Um ajuste:** desligue a chave ou use a página **Backup**.
- **Tudo:** use **Desfazer tudo** em **Backup**, ou abra `Desfazer tudo.cmd` com o app fechado. Se ele estiver na bandeja, clique no ícone com o botão direito e escolha **Sair**. Desfazer não depende de ponto de restauração.
- **Remover o app:** desligue **Abrir com o Windows** (isso remove a tarefa agendada), desfaça tudo, reinicie e só então apague a pasta do app, `C:\Program Files\GrabeBoost` se ainda existir, e `C:\ProgramData\GrabeBoost`. O backup fica em `C:\ProgramData\GrabeBoost`: sem essa pasta, não há como desfazer pelo app.

## Segurança

| O app faz | O app não faz |
|---|---|
| Guarda o valor original antes de cada ajuste | Gravar na BIOS |
| Só muda ajustes com um ponto de restauração recente | Religar o início com o Windows depois que você desligar |
| Liga o início com o Windows na primeira abertura e avisa | |
| Mostra a lista antes de limpar arquivos ou registro | Tocar em senhas, cookies ou histórico dos navegadores |
| Faz um backup `.reg` antes de limpar o registro | Alterar os arquivos de programa do CS2: só opções de vídeo, opções de inicialização na Steam e cache de shaders |
| Pede confirmação nos ajustes arriscados | Coletar ou enviar dados de uso |

**Quando ele usa a internet:** para consultar o driver no site da NVIDIA, buscar drivers no Windows Update, instalar programas pelo winget, baixar o Visual C++ da Microsoft ou o BleachBit e medir servidores de DNS.

O histórico fica só no seu PC.

**O que não volta por completo:**

- Arquivos apagados na Limpeza.
- Configurações e dados dos apps que você remover.
- Pontos de restauração que o Windows apagar por causa do limite de espaço.
- Ajustes que já estavam ligados antes do Grabe Boost, por você ou por outro programa. O app só desfaz o que ele mesmo mudou.

> [!CAUTION]
> Alguns ajustes arriscados reduzem a proteção do PC, como desligar a Integridade da Memória ou a proteção em tempo real do antivírus. O FACEIT pode exigir a primeira. Leia o aviso de cada um antes de ligar.

## Estado do projeto

| Item | Situação |
|---|---|
| Testes automáticos com registro e sistema simulados | ✅ 1.577 verificações passaram |
| Cliques na janela com um PC de exemplo | ✅ 75 verificações passaram em cada modo, Windows 10 e 11 simulados |
| Conferência só de leitura num Windows 11 real | ✅ Sem falhas, numa versão anterior a esta |
| Abrir esta versão e o `.exe` num Windows real | ⏳ Falta confirmar |
| Qualquer uso num Windows 10 real | ⏳ Falta confirmar |
| Ligar e desfazer ajustes num Windows real | ⏳ Falta confirmar |
| Abrir sozinho depois de reiniciar um Windows real | ⏳ Falta confirmar |
| Ponto de restauração e bandeja num Windows real | ⏳ Falta confirmar |
| Consulta do driver NVIDIA e atestação do TPM num Windows real | ⏳ Falta confirmar |
| Modo Jogo com o CS2 e o FACEIT abertos | ⏳ Falta confirmar |
| Ganho de FPS | ⏳ Nenhuma medição feita |

Por isso este README não promete número de FPS. Para medir no seu PC, a página **CS2** compara o antes e o depois a partir da linha `[VProf] FPS` do console do jogo.

## Perguntas frequentes

<details>
<summary><b>Quanto FPS eu vou ganhar?</b></summary>
<br>
Não dá para prometer. No CS2 o limite costuma ser o processador, e a maioria dos ajustes muda pouco. Meça antes e depois, ligando um ajuste por vez.
</details>

<details>
<summary><b>Posso tomar ban por usar?</b></summary>
<br>
O app não mexe na memória nem nos arquivos de programa do CS2, e deixa de alterar o processo do jogo quando encontra um anti-cheat aberto. Mesmo assim, o uso junto com o FACEIT ainda não foi testado, e não há garantia de nenhum anti-cheat.
</details>

<details>
<summary><b>Por que ele não desliga VBS, TPM ou Secure Boot?</b></summary>
<br>
O FACEIT exige TPM e Secure Boot, e cobra VBS e IOMMU de parte dos jogadores. Desligar pode impedir você de jogar.
</details>

<details>
<summary><b>Funciona com placa AMD ou Intel?</b></summary>
<br>
A maior parte dos ajustes não depende da placa de vídeo. Os perfis de driver e o Reflex são só para NVIDIA, e o que não serve ao seu PC aparece como "Não se aplica".
</details>

<details>
<summary><b>O antivírus reclamou. O que faço?</b></summary>
<br>
Programas sem assinatura que mudam o registro costumam gerar alerta. Não desligue o antivírus: leia o código, que está todo aqui, e use só se confiar.
</details>

## Para quem quer mexer no código

```text
GrabeBoost.ps1      janela e fila de tarefas
GrabeBoost.exe      lançador com ícone (código em lancador/)
nucleo/             motor de backup, catálogo de ajustes, páginas, desenho da tela e início com o Windows
modulos/            cs2, tweaks, modojogo, gpu e manutencao, cada um com seus testes
recursos/           ícone e criador de atalho
testes/             testes do motor, do conjunto e da janela
PESQUISA.md         fontes de parte dos ajustes e o que ficou de fora
```

Um ajuste é um bloco de dados com nome, texto, selo e as operações que ele faz. O motor cuida de guardar, aplicar, conferir e desfazer. Para criar um, copie um bloco de [`nucleo/Catalogo.ps1`](nucleo/Catalogo.ps1).

**Rodar os testes:** abra `Conferir.cmd`. Ele testa com dados simulados, lê o estado do seu PC sem mudar os ajustes, consulta o driver no site da NVIDIA e grava o resultado em `testes\resultado.txt` e `testes\resultado-leitura.txt`.

Esses dois arquivos descrevem o seu PC: não os poste em público.

Achou um problema? [Abra uma issue](https://github.com/Rafaelgrabs/grabeboost/issues) com a versão do Windows, o ajuste e o que aconteceu.

## Fontes e licença

O [`PESQUISA.md`](PESQUISA.md) reúne as fontes consultadas, com o grau de confiança de cada uma. Parte dos valores vem de conhecimento geral sobre o Windows e não foi conferida página por página.

O código usa a [licença MIT](LICENSE): você pode usar, modificar e distribuir, desde que mantenha o aviso de autoria. O programa é oferecido sem garantia.

<sub>Projeto independente, sem ligação com Valve, FACEIT, NVIDIA, AMD ou Microsoft. Os nomes citados pertencem aos seus donos.</sub>
