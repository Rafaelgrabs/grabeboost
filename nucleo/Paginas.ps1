# Páginas do app: só dados. Para criar uma página, acrescente um bloco. O menu, o topo e as seções saem daqui.
#   Icone: desenho em 24x24 (sintaxe de Path do WPF)    Apelidos: outros valores aceitos no campo Pagina dos ajustes
$script:Paginas = @(
    @{ Id = 'inicio'; Grupo = ''; Nome = 'Início'; Icone = 'M3,11 L12,3 L21,11 V21 H15 V15 H9 V21 H3 Z' }
    @{ Id = 'cs2'; Grupo = 'Jogar'; Nome = 'CS2'; Icone = 'M12,2 V7 M12,17 V22 M2,12 H7 M17,12 H22 M12,5 A7,7 0 1 0 12,19 A7,7 0 1 0 12,5 Z'
       Texto = 'Vídeo, inicialização e o que o FACEIT confere, num lugar só. Os ajustes do jogo só valem com o CS2 fechado: ele regrava as opções ao sair.' }
    @{ Id = 'jogos'; Grupo = 'Jogar'; Nome = 'Jogos'; Icone = 'M7,8 H17 A5,5 0 0 1 22,14 L21,18 L17,15 H7 L3,18 L2,14 A5,5 0 0 1 7,8 Z M7,10.500 V13.500 M5.500,12 H8.500 M16,12 H16.010'
       Texto = 'Ajustes que valem só para um executável. O resto do Windows continua igual.' }
    @{ Id = 'modojogo'; Grupo = 'Jogar'; Nome = 'Modo Jogo'; Icone = 'M13,2 L4,14 H11 L10,22 L19,10 H12 Z'
       Texto = 'Liga quando o jogo abre e devolve tudo quando ele fecha. O Grabe Boost precisa ficar aberto, minimizado ou na bandeja.' }
    @{ Id = 'tweaks'; Grupo = 'Otimizar'; Nome = 'Tweaks'; Apelidos = @('windows'); Icone = 'M4,7 H13 M18,7 H20 M4,17 H7 M12,17 H20 M15.500,4.500 V9.500 M9.500,14.500 V19.500'
       Texto = 'Os ajustes do Windows, separados por assunto. Desligar uma chave devolve o valor exato que estava antes. O que já estava ligado antes do app aparece como "Já estava assim" e não muda por aqui, porque o valor anterior não é conhecido.' }
    @{ Id = 'gpu'; Grupo = 'Otimizar'; Nome = 'Placa de vídeo'; Icone = 'M2,6 V20 M2,8 H22 V17 H2 M14,12.500 A2.500,2.500 0 1 0 9,12.500 A2.500,2.500 0 1 0 14,12.500 Z M6,17 V20 H14 V17'
       Texto = 'Energia, agendamento e perfil do driver. Itens Teste A/B não têm resposta única: ligue um por vez e meça na página CS2.' }
    @{ Id = 'hardware'; Grupo = 'Otimizar'; Nome = 'Hardware'; Icone = 'M7,7 H17 V17 H7 Z M10,3 V7 M14,3 V7 M10,17 V21 M14,17 V21 M3,10 H7 M3,14 H7 M17,10 H21 M17,14 H21'
       Texto = 'Energia, discos, interrupções e o que está ligado ao PC.' }
    @{ Id = 'bios'; Grupo = 'Otimizar'; Nome = 'BIOS'; Icone = 'M4,5 H20 V19 H4 Z M8,10 L10.500,12 L8,14 M13,15 H17'
       Texto = 'O app confere e explica. Quem muda é você, na tela da BIOS: gravar pelo Windows pode inutilizar a placa.' }
    @{ Id = 'limpeza'; Grupo = 'Cuidar'; Nome = 'Limpeza'; Icone = 'M4,7 H20 M9,7 V4 H15 V7 M6,7 L7,21 H17 L18,7 M10,11 V17 M14,11 V17'
       Texto = 'Libera espaço em disco; não aumenta FPS. Senhas, cookies e histórico dos navegadores não são tocados.' }
    @{ Id = 'drivers'; Grupo = 'Cuidar'; Nome = 'Drivers'; Icone = 'M12,3 V15 M7,10 L12,15 L17,10 M4,20 H20'
       Texto = 'O que está instalado, o que tem versão nova e como voltar atrás.' }
    @{ Id = 'apps'; Grupo = 'Cuidar'; Nome = 'Apps'; Apelidos = @('inicializacao'); Icone = 'M4,4 H11 V11 H4 Z M13,4 H20 V11 H13 Z M4,13 H11 V20 H4 Z M13,13 H20 V20 H13 Z'
       Texto = 'O que abre com o Windows, instalar e remover. Desligar aqui não desinstala: você ainda abre o programa quando quiser.' }
    @{ Id = 'utilitarios'; Grupo = 'Cuidar'; Nome = 'Utilitários'; Icone = 'M14,6 A4,4 0 0 1 19,3 L17,6 L19,8 L22,6 A4,4 0 0 1 16,11 L7,20 L4,17 L13,8 Z'
       Texto = 'DNS, reparos e atalhos do Windows.' }
    @{ Id = 'analise'; Grupo = 'Seu PC'; Nome = 'Análise de saúde'; Icone = 'M3,12 H7 L10,4 L14,20 L17,12 H21'
       Texto = 'O que precisa de atenção vem primeiro.' }
    @{ Id = 'backup'; Grupo = 'Seu PC'; Nome = 'Backup'; Apelidos = @('restaurar'); Icone = 'M4,12 A8,8 0 1 0 12,4 H5 M8,1 L5,4 L8,7 M12,8 V13 L15,15'
       Texto = 'Cada mudança guarda o valor que estava antes. Desfaça uma ou todas.' }
    @{ Id = 'config'; Grupo = 'Seu PC'; Nome = 'Configurações'; Icone = 'M12,9 A3,3 0 1 0 12,15 A3,3 0 1 0 12,9 Z M12,2 V6 M12,18 V22 M2,12 H6 M18,12 H22 M5,5 L8,8 M16,16 L19,19 M19,5 L16,8 M8,16 L5,19'
       Texto = 'Como o Grabe Boost se comporta: bandeja, início com o Windows e o que aparece nas páginas.' }
)
