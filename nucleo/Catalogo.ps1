# Catálogo: só dados. Para criar um ajuste, copie um bloco e troque os campos.
#   Selo: funciona | pequeno | testar | gosto
#   Rec:  entra no botão "Aplicar recomendados"
#   Ops:  T=tipo  P=caminho  N=nome  K=tipo do registro  V=valor desejado  D=valor que o Windows assume se não existir

$script:Selos = @{
    funciona = @('Funciona', '#3EE0A1'); pequeno = @('Ganho pequeno', '#7DBBFF')
    testar   = @('Teste A/B', '#FFB454'); gosto   = @('Preferência', '#B4B9CC')
}

# Alto desempenho, Desempenho Máximo e as cópias dele feitas por este app e pelo TogsBoost
$script:PlanosFortes = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c', 'e9a42b02-d5df-448d-aa00-03f14749eb61', 'b0057b00-57ca-4d3a-9a11-6d6575626f6f', '99999999-9999-9999-9999-999999999999'

#   RecSe: recomendado só se este bloco, que recebe os dados do PC, disser que sim
$script:Catalogo = @(
    # ----- Windows -----
    @{ Id = 'gravacao'; Icone = 'E714'; Curto = 'Gravação em segundo plano'; Pagina = 'windows'; Selo = 'funciona'; Rec = $true; Nome = 'Desligar gravação do Game Bar'
       Texto = 'Impede o Windows de capturar o jogo em segundo plano. Só dá ganho se a captura estava ativa. ShadowPlay e Medal continuam funcionando.'
       Ops = @(
           @{ T = 'Reg'; P = 'HKCU:\System\GameConfigStore'; N = 'GameDVR_Enabled'; K = 'DWord'; V = 0; D = 1 }
           @{ T = 'Reg'; P = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'; N = 'AppCaptureEnabled'; K = 'DWord'; V = 0; D = 1 }
           @{ T = 'Reg'; P = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'; N = 'HistoricalCaptureEnabled'; K = 'DWord'; V = 0; D = 0 }) }
    @{ Id = 'p2p'; Icone = 'E898'; Curto = 'Upload do Windows Update'; Pagina = 'windows'; Selo = 'funciona'; Rec = $true; Nome = 'Não enviar atualizações para outros PCs'
       Texto = 'O Windows pode usar seu upload para distribuir atualizações, o que atrapalha o ping. Depois disto, Configurações mostra "gerenciado pela organização" nessa opção: é normal.'
       Ops = @(@{ T = 'Reg'; P = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization'; N = 'DODownloadMode'; K = 'DWord'; V = 0 }) }
    @{ Id = 'janela'; Icone = 'E7C4'; Curto = 'Jogos em janela'; Pagina = 'windows'; Selo = 'funciona'; Rec = $true; Nome = 'Otimizações para jogos em janela'
       Texto = 'Reduz a latência de jogos DirectX 10 e 11 em janela ou janela sem borda, segundo a Microsoft. Em tela cheia não muda nada. Só existe no Windows 11.'
       Requisitos = { param($pc) Test-Win11 $pc }
       Ops = @(@{ T = 'Dx'; P = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'; N = 'SwapEffectUpgradeEnable'; V = 1 }) }
    @{ Id = 'modojogo'; Icone = 'E7FC'; Curto = 'Modo de Jogo'; Pagina = 'windows'; Selo = 'pequeno'; Rec = $true; Nome = 'Modo de Jogo'
       Texto = 'Segura o Windows Update e tarefas de fundo enquanto você joga. Já vem ligado de fábrica.'
       Ops = @(@{ T = 'Reg'; P = 'HKCU:\Software\Microsoft\GameBar'; N = 'AutoGameModeEnabled'; K = 'DWord'; V = 1; D = 1 }) }
    @{ Id = 'mouse'; Icone = 'E962'; Curto = 'Aceleração do mouse'; Pagina = 'windows'; Selo = 'gosto'; Rec = $true; Nome = 'Desligar aceleração do mouse'
       Texto = 'O cursor anda sempre a mesma distância para o mesmo movimento. O CS2 lê o mouse direto, então isto vale para o Windows e jogos antigos.'
       Ops = @(
           @{ T = 'Reg'; P = 'HKCU:\Control Panel\Mouse'; N = 'MouseSpeed'; K = 'String'; V = '0'; D = '1' }
           @{ T = 'Reg'; P = 'HKCU:\Control Panel\Mouse'; N = 'MouseThreshold1'; K = 'String'; V = '0'; D = '6' }
           @{ T = 'Reg'; P = 'HKCU:\Control Panel\Mouse'; N = 'MouseThreshold2'; K = 'String'; V = '0'; D = '10' }) }
    @{ Id = 'widgets'; Icone = 'ECA5'; Curto = 'Widgets'; Pagina = 'windows'; Selo = 'gosto'; Rec = $false; Reinicio = $true; Nome = 'Remover o painel de Widgets'
       Texto = 'Encerra os processos de notícias e clima que ficam abertos. Libera um pouco de memória. Vale após reiniciar.'
       Ops = @(
           @{ T = 'Reg'; P = 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh'; N = 'AllowNewsAndInterests'; K = 'DWord'; V = 0; D = 1; Win = 11 }
           @{ T = 'Reg'; P = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds'; N = 'EnableFeeds'; K = 'DWord'; V = 0; D = 1; Win = 10 }) }
    @{ Id = 'transparencia'; Icone = 'E706'; Curto = 'Transparência'; Pagina = 'windows'; Selo = 'gosto'; Rec = $false; Nome = 'Desligar transparência das janelas'
       Texto = 'Deixa a área de trabalho mais leve. Não muda o FPS em tela cheia.'
       Ops = @(@{ T = 'Reg'; P = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; N = 'EnableTransparency'; K = 'DWord'; V = 0; D = 1 }) }
    @{ Id = 'inicializacaorapida'; Icone = 'E916'; Curto = 'Inicialização Rápida'; Pagina = 'windows'; Selo = 'gosto'; Rec = $false; Nome = 'Desligar Inicialização Rápida'
       Texto = 'Faz "Desligar" encerrar o Windows por completo, o que evita drivers presos em estado ruim. O PC liga alguns segundos mais devagar.'
       Ops = @(@{ T = 'Reg'; P = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power'; N = 'HiberbootEnabled'; K = 'DWord'; V = 0; D = 1 }) }

    # ----- Hardware -----
    @{ Id = 'modoenergia'; Icone = 'E945'; Curto = 'Modo de energia'; Pagina = 'hardware'; Selo = 'pequeno'; Rec = $true; Nome = 'Modo de energia: Melhor desempenho'
       Texto = 'Mantém o plano Equilibrado e só pede ao Windows para priorizar desempenho.'
       # Nos planos de desempenho o Windows ignora este modo: não há o que ligar.
       Requisitos = { (Read-PlanoAtivo) -notin $script:PlanosFortes }
       RecSe = { param($pc) -not $pc.Notebook }
       Ops = @(@{ T = 'Modo'; P = 'overlay'; N = 'ativo'; V = 'ded574b5-45a0-4f42-8737-46345c09c238' }) }
    @{ Id = 'rede'; Icone = 'E839'; Curto = 'Economia da rede'; Pagina = 'hardware'; Selo = 'pequeno'; Rec = $true; FechaCs2 = $true; Nome = 'Desligar economia de energia da placa de rede'
       Texto = 'Evita que o link adormeça e acorde (EEE, Green Ethernet e Power Saving). Ajuda na estabilidade; não baixa o ping médio. A internet cai por alguns segundos ao aplicar.'
       Ops = @(@{ T = 'Nic'; N = '*EEE'; V = 0 }, @{ T = 'Nic'; N = 'EnableGreenEthernet'; V = 0 }, @{ T = 'Nic'; N = 'PowerSavingMode'; V = 0 }) }
    @{ Id = 'hagsoff'; Icone = 'E9F5'; Curto = 'HAGS'; Pagina = 'hardware'; Selo = 'testar'; Rec = $false; Reinicio = $true; Nome = 'Desligar agendamento de GPU por hardware (HAGS)'
       Texto = 'As fontes se contradizem: há quem ganhe estabilidade no CS2 e quem perca. O DLSS Frame Generation precisa dele ligado. Meça antes e depois. Vale após reiniciar.'
       Ops = @(@{ T = 'Reg'; P = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'; N = 'HwSchMode'; K = 'DWord'; V = 1 }) }
    @{ Id = 'plano'; Icone = 'EC4A'; Curto = 'Plano de energia'; Pagina = 'hardware'; Selo = 'testar'; Rec = $false; Nome = 'Plano Alto desempenho'
       Texto = 'Impede núcleos de dormirem. Os testes que achei mostram pouca ou nenhuma diferença em jogos, com mais consumo parado.'
       Ops = @(@{ T = 'Plano'; P = 'esquema'; N = 'ativo'; V = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' }) }
    @{ Id = 'usb'; Icone = 'E88E'; Curto = 'USB'; Pagina = 'hardware'; Selo = 'testar'; Rec = $false; Nome = 'Desligar suspensão seletiva de USB'
       Texto = 'Use se mouse, teclado ou headset falham ou demoram a responder. Sem esse sintoma, não espere diferença.'
       Ops = @(@{ T = 'Energia'; P = '2a737441-1930-4402-8d77-b2bebba308a3'; N = '48e6b7a6-50f5-4782-a5d4-53bb8f07e226'; V = 0 }) }
    @{ Id = 'aspm'; Icone = 'E950'; Curto = 'PCI Express'; Pagina = 'hardware'; Selo = 'testar'; Rec = $false; Nome = 'Desligar economia de energia do PCI Express'
       Texto = 'Mantém o caminho entre CPU e placa de vídeo sempre acordado. Efeito em jogos não medido nas fontes que li.'
       Ops = @(@{ T = 'Energia'; P = '501a4d13-42af-4429-9fd1-a8218c268e20'; N = 'ee12f906-d277-404b-b6da-e5fa1a576df5'; V = 0 }) }

    # ----- CS2 -----
    @{ Id = 'cs2fsr'; Icone = 'E7B3'; Curto = 'FSR do CS2'; Pagina = 'cs2'; Selo = 'funciona'; Rec = $true; FechaCs2 = $true; Nome = 'Desligar o FSR'
       Texto = 'O FSR reduz a resolução interna para aliviar a placa de vídeo. Em resolução baixa, como 1280x960, quem costuma limitar o FPS é o processador, então ele só borra os inimigos.'
       Ops = @(@{ T = 'Cs2'; N = 'setting.videocfg_fsr_detail'; V = '0' }) }
    @{ Id = 'cs2reflex'; Icone = 'E916'; Curto = 'Reflex'; Pagina = 'cs2'; Selo = 'funciona'; Rec = $true; FechaCs2 = $true; Nome = 'NVIDIA Reflex'
       Texto = 'Reduz o atraso entre o clique e a tela. Não aumenta FPS.'
       Ops = @(@{ T = 'Cs2'; N = 'setting.r_low_latency'; V = '1'; Min = 1 }) }
    @{ Id = 'cs2msaa'; Icone = 'E91B'; Curto = 'MSAA'; Pagina = 'cs2'; Selo = 'testar'; Rec = $false; FechaCs2 = $true; Nome = 'MSAA 4x'
       Texto = 'Bordas mais limpas para enxergar inimigos de longe. Não aumenta FPS: aproveita a sobra da placa de vídeo, se houver. Meça e desfaça se o 1% low cair.'
       Ops = @(@{ T = 'Cs2'; N = 'setting.msaa_samples'; V = '4'; Min = 4 }) }
)

# O que ficou de fora de propósito
$script:Mitos = @(
    , @('Desligar Integridade da Memória (HVCI/VBS)', 'Num teste com CS2 o ganho foi de 1,6% no FPS médio, e o 1% low até piorou. É uma proteção real do Windows, e o FACEIT pode exigi-la da sua conta.', 'Deixe ligado')
    , @('Desligar SVM, IOMMU, TPM ou Secure Boot na BIOS', 'O FACEIT exige TPM e Secure Boot de todos, e IOMMU e VBS de parte dos jogadores. Desligar pode impedir você de jogar.', 'Deixe ligado')
    , @('SystemResponsiveness = 0', 'A documentação da Microsoft diz que valores abaixo de 10 voltam para 20, que é o padrão. O ajuste mais copiado da internet não faz nada.', 'Mito')
    , @('Win32PrioritySeparation 26 ou 2A', 'O valor "26" equivale ao que o Windows já usa em PCs. Não achei nenhuma medição mostrando ganho em jogos.', 'Mito')
    , @('NetworkThrottlingIndex e TcpAckFrequency (Nagle)', 'O primeiro só afeta transferências grandes. O segundo só vale para TCP, e o CS2 usa UDP nas partidas. O Modo Jogo tem o primeiro, mas não espere ganho no CS2.', 'Não serve ao CS2')
    , @('Programas de timer 0,5 ms, HPET e bcdedit', 'Desde 2020 o timer do Windows é por programa: um app externo não muda o do jogo. Os comandos de bcdedit podem piorar a estabilidade. O Modo Jogo tem o timer como opção, desligada de início.', 'Não espere ganho')
    , @('Limpador de RAM', 'Memória "ocupada" pelo cache acelera o PC. Esvaziar obriga o jogo a ler do disco de novo. O app tem um limpador para quem quer testar, e ele não roda com jogo aberto.', 'Pode piorar')
    , @('Limpador de registro', 'Chaves velhas não gastam FPS, e apagar a errada quebra programas. O app tem um limpador com backup para quem quer usar, e ele mostra a lista antes.', 'Não espere ganho')
    , @('Limpar cache de shaders toda semana', 'Causa justamente as travadinhas que se quer evitar, porque o jogo recompila tudo.', 'Pode piorar')
    , @('-high, -threads, -tickrate 128, -novid', 'Não ajudam no CS2. O melhor é deixar as opções de inicialização vazias.', 'Mito')
    , @('Moderação de interrupção da rede desligada', 'Troca microssegundos de rede por mais trabalho no processador, que costuma ser o limite no CS2.', 'Não vale aqui')
    , @('Mudar a BIOS pelo Windows', 'Gravar opções de BIOS por programa, sem ferramenta oficial do fabricante para isso, pode deixar a placa sem ligar. Aqui a BIOS é um guia: você muda, o app confere.', 'Risco alto')
)
