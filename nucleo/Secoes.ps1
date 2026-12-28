# Do catálogo e das leituras para a tela. Só monta dados: quem lê e grava é o motor, no trabalhador de segundo plano.
$PaginaPorId = @{}; foreach ($p in $script:Paginas) { $PaginaPorId[$p.Id] = $p.Id; foreach ($k in $p.Apelidos) { $PaginaPorId[$k] = $p.Id } }
function Get-PaginaDe($a, [string]$sobra) { $p = $PaginaPorId[[string]$a.Pagina]; if ($p) { return $p }; return $sobra }
function Get-AjustesDe([string]$pagina) { return @($script:Catalogo | Where-Object { (Get-PaginaDe $_ 'tweaks') -eq $pagina }) }
# Estas têm seção própria, com prévia ou com o resultado aberto na página.
$AcoesFora = 'mn-limpar', 'mn-registro', 'cs2-checklist'
$ModoDosEstados = @{ ok = 'ok', $Menta, 'Certo'; atencao = 'alerta', $Ambar, 'Atenção'; falha = 'alerta', $Risco, 'Corrigir'; problema = 'alerta', $Risco, 'Problema'; info = 'info', $Gelo, 'Para saber'; desconhecido = 'info', $Fraco, 'Não consegui ler'; 'nao-se-aplica' = 'info', $Fraco, 'Não se aplica' }
function New-PecaEstado([string]$nome, [string]$texto, [string]$estado, [string]$valor, [string]$extra) {
    $m = $ModoDosEstados[$estado]; if (-not $m) { $m = $ModoDosEstados.info }; if (-not $valor) { $valor = $m[2] }
    return New-Peca @{ Nome = $nome; Texto = $texto; Extra = $extra; Marca = $m[0]; Valor = $valor; ValorCor = $m[1] }
}
function Test-Pode([string]$id) { return [bool]($script:Motor.Admin -and -not $script:Mudando.ContainsKey($id)) }

# Leituras feitas quando a página abre. Enquanto não chegam, a seção diz o que está lendo; se falham, diz por quê.
function Get-Extra([string]$chave) { $x = $script:Extra[$chave]; if ($x -and $x.Estado -eq 'ok') { return , $x.Dados }; return $null }
function Get-SecaoExtra([string]$chave, [string]$nome, [scriptblock]$monta, $h = @{}) {
    $x = $script:Extra[$chave]; if (-not $x) { return }
    if ($x.Estado -eq 'lendo') { return New-Secao "x:$chave" $nome @(New-Peca @{ Nome = 'Lendo...'; Texto = [string]$TextoExtra[$chave] }) }
    if ($x.Estado -eq 'erro') { return New-Secao "x:$chave" $nome @(New-PecaEstado 'Não consegui ler' $x.Erro 'desconhecido' ' ') }
    $itens = @(& $monta $x.Dados | Where-Object { $_ })
    if (-not $itens.Count) { $itens = @(New-Peca @{ Nome = 'Nada por aqui'; Texto = [string]$h.Vazio }) }
    $h = $h.Clone(); $h.Remove('Vazio'); return New-Secao "x:$chave" $nome $itens $h
}
$TextoExtra = @{ cs2 = 'Procurando a Steam, sua conta e as opções do jogo.'; perif = 'Mouse, teclado e rede.'; bios = 'Perguntando ao Windows o que a BIOS deixou ligado.'; saude = 'Discos, quedas, erros de hardware, antivírus e atualizações.'; drivers = 'O Windows leva alguns segundos para listar os drivers.'; fundo = 'Serviços, tarefas agendadas e a pasta Inicializar.'; programas = 'Lendo a lista de programas instalados.'; inicio = 'Vendo se o app abre com o Windows.'; nvidia = 'Perguntando ao site da NVIDIA.'; pontos = 'Perguntando ao Windows.' }

# Recomendados que não vêm ligados de fábrica: se já estão ligados, foi alguém que ligou. Os outros podem ser só o padrão do Windows.
$TogsComuns = 'gravacao', 'p2p', 'janela', 'mouse', 'rede', 'modoenergia'
function ConvertTo-PecaAjuste($a, $b, [switch]$SemSelo) {
    $e = $script:Estados[$a.Id]; if (-not $e) { return }
    $selo = if ($a.Risco -eq 'arriscado') { @('Arriscado', $Risco) } elseif ($a.Risco -eq 'atencao') { @('Atenção', $Ambar) } elseif ($a.Rec) { @('Recomendado', $Menta) } else { @($script:Selos[$a.Selo][0], $Fraco) }
    $h = @{ Id = $a.Id; Nome = $a.Nome; Texto = [string]$a.Texto; Aviso = [string]$script:Avisos[$a.Id]; Selo = $(if ($SemSelo) { '' } else { $selo[0] }); SeloCor = $selo[1]; ValorCor = $Fraco }
    if ($a.Jogo -and $h.Nome.StartsWith("$($a.Jogo): ")) { $h.Nome = $h.Nome.Substring($a.Jogo.Length + 2); $h.Nome = $h.Nome.Substring(0, 1).ToUpper() + $h.Nome.Substring(1) }   # o jogo já é o título da seção
    if ($e -eq 'lendo') { $h.Valor = 'Lendo'; return New-Peca $h }
    if ($e -eq 'indisponivel') { $h.Valor = 'Não se aplica'; $h.Aviso = ''; return New-Peca $h }
    $meu = $b.Contains($a.Id); $on = $e -eq 'ligado'; $vai = $script:Mudando.ContainsKey($a.Id)
    $h.Tipo = 'chave'; $h.Ligado = $on; $h.Ocupado = $vai
    if ($a.AoVivo) {
        # Aqui a chave é a escolha. Se está valendo mesmo, quem diz é a última passada do Modo Jogo.
        $h.Pode = Test-Pode $a.Id; $falha = $script:Passo.Falhas[$a.Id]
        if ($falha) { $h.Aviso = "Não entrou agora: $falha" }
        if ($vai) { $h.Valor = 'Salvando' } elseif ($script:Passo.Ligados -contains $a.Id) { $h.Valor = 'Valendo agora'; $h.ValorCor = $Menta }
        return New-Peca $h
    }
    $h.Pode = (Test-Pode $a.Id) -and ($meu -or -not $on)
    if ($vai) { $h.Valor = 'Conferindo' }
    elseif ($on -and -not $meu) {
        $h.Valor = 'Já estava assim'
        if ($a.Id -eq 'gpu-plano' -and $script:Togs.Plano) { $h.Valor = 'Ligado pelo TogsBoost'; $h.Aviso = 'O plano em uso é o do TogsBoost, também feito do Desempenho Máximo. O Grabe Boost não consegue desfazer: volte por lá.' }
        elseif ($script:Togs.Mexeu -and ($a.Id -in $TogsComuns -or (-not $a.Rec -and @($a.Ops | Where-Object { $null -eq $_.D -or "$($_.D)" -ne "$($_.V)" }).Count))) { $h.Valor = 'Já estava ligado'; $h.Aviso = (@($h.Aviso, 'Provavelmente pelo TogsBoost. O Grabe Boost não tem o valor de antes, então não consegue desfazer: volte por lá.') | Where-Object { $_ }) -join ' ' }
    }
    elseif ($on -and $a.Reinicio -and $script:Dados.Boot -and [datetime]$b[$a.Id].data -gt $script:Dados.Boot) { $h.Valor = 'Reinicie para valer'; $h.ValorCor = $Ambar }
    return New-Peca $h
}
function ConvertTo-PecaAcao($a) {
    $vai = $script:Mudando.ContainsKey($a.Id)
    return New-Peca @{ Id = $a.Id; Tipo = 'acao'; Nome = $a.Nome; Texto = [string]$a.Texto; Acao = $(if ($vai) { 'Rodando' } elseif ($a.Botao) { [string]$a.Botao } else { 'Executar' }); Pode = Test-Pode $a.Id; Valor = [string]$script:Medidas[$a.Id]; ValorCor = $Fraco }
}
# Seções de uma página: ajustes e ações agrupados pelo campo Grupo, na ordem em que aparecem no catálogo.
function Get-SecoesDados([string]$pagina, $b, [scriptblock]$filtro) {
    $g = [ordered]@{}
    if (-not $filtro) {
        foreach ($a in $script:Acoes) {
            if ($AcoesFora -contains $a.Id -or (Get-PaginaDe $a 'utilitarios') -ne $pagina) { continue }
            $n = if ($a.Grupo) { [string]$a.Grupo } else { 'Ferramentas' }
            if (-not $g.Contains($n)) { $g[$n] = New-Object Collections.ArrayList }; [void]$g[$n].Add((ConvertTo-PecaAcao $a))
        }
    }
    $aj = [ordered]@{}
    foreach ($a in Get-AjustesDe $pagina) {
        if ($filtro -and -not (& $filtro $a)) { continue }
        $p = ConvertTo-PecaAjuste $a $b; if (-not $p) { continue }
        $n = if ($a.Grupo) { [string]$a.Grupo } elseif ($pagina -eq 'cs2') { 'Vídeo' } elseif ($a.Categoria) { [string]$a.Categoria } else { 'Ajustes' }
        if (-not $aj.Contains($n)) { $aj[$n] = New-Object Collections.ArrayList }; [void]$aj[$n].Add($p)
    }
    # Num grupo misto, as chaves vêm antes dos botões.
    $ordem = @($aj.Keys) + @($g.Keys | Where-Object { -not $aj.Contains($_) }); if ($pagina -eq 'cs2') { $ordem = @($g.Keys) + @($aj.Keys | Where-Object { -not $g.Contains($_) }) }
    foreach ($n in $ordem) { New-Secao "g:$n" $n (@($aj[$n]) + @($g[$n])) }
}

function Test-X3dDuplo([string]$cpu) { return $cpu -match '\b(7900X3D|7950X3D|9900X3D|9950X3D2?|7945HX3D|9955HX3D)\b' }
function Get-Analise($d) {
    if ($null -ne $d.Bar1) {
        if ($d.Bar1 -gt 256) { @{ Nota = 1; Nome = 'Resizable BAR ligado'; Texto = "O processador enxerga $($d.Bar1) MB da placa de vídeo de uma vez." } }
        elseif ("$($d.Gpu)" -match 'RTX [345]\d\d\d') { @{ Nota = 0; Curto = 'Resizable BAR'; Nome = 'Resizable BAR está desligado'; Texto = "Sua $($d.Gpu -replace 'NVIDIA GeForce ', '') aceita. Costuma render alguns por cento em parte dos jogos. No CS2 é neutro: no teste que achei a média ficou igual, e o 1% low foi 6% melhor com ele desligado. O passo a passo está em BIOS." } }
    }
    $xmp = if ($d.PlacaMarca -and $d.Cpu -match 'Intel') { 'XMP' } else { 'XMP, DOCP ou EXPO' }
    if ($d.RamVel -and $d.RamNominal) {
        if ($d.RamVel -lt $d.RamNominal) { @{ Nota = 0; Curto = 'Perfil da memória'; Nome = "Memória a $($d.RamVel) de $($d.RamNominal) MT/s"; Texto = $(if ($d.Notebook) { 'Está abaixo do que os pentes informam. Em notebook, quase sempre é o limite do aparelho.' } else { "O perfil $xmp parece desligado na BIOS. No CS2, que depende do processador, a memória faz diferença." }) } }
        elseif ($d.RamVel -lt 2933 -and -not $d.Notebook) { @{ Nota = 2; Nome = "Memória a $($d.RamVel) MT/s"; Texto = "$($d.RamGB) GB. É o que os pentes informam. Se a caixa promete mais, ligue o perfil $xmp na BIOS." } }
        else { @{ Nota = 1; Nome = "Memória a $($d.RamVel) MT/s"; Texto = "$($d.RamGB) GB em $(Format-Plural $d.RamPentes 'pente' 'pentes'), na velocidade que eles informam." } }
    }
    if ($d.RamGB -and $d.RamGB -lt 12) { @{ Nota = 2; Nome = "$($d.RamGB) GB de memória é pouco para o CS2"; Texto = 'A Valve pede 8 GB no mínimo, e o Windows usa uma parte. Feche o navegador antes de jogar. Passar para 16 GB é a troca que mais ajudaria.' } }
    if ($d.RamPentes -eq 1) { @{ Nota = 0; Curto = 'Canal duplo'; Nome = 'Só um pente de memória'; Texto = 'Dois pentes iguais ativam o canal duplo, que costuma render bastante em jogos.' } }
    if (-not $d.Hz) { }
    elseif ($d.HzMax -and $d.Hz -lt $d.HzMax) { @{ Nota = 0; Curto = "Monitor em $($d.HzMax) Hz"; Nome = "Monitor em $($d.Hz) Hz, mas aceita $($d.HzMax) Hz"; Texto = 'Mude em Configurações > Sistema > Tela, nas opções avançadas.' } }
    else { @{ Nota = 1; Nome = "Monitor em $($d.Hz) Hz"; Texto = 'É o máximo que ele informa nesta resolução.' } }
    if (-not $d.Uefi) { @{ Nota = 0; Curto = 'Modo UEFI'; Nome = 'Windows instalado no modo antigo (Legacy)'; Texto = 'O FACEIT exige Secure Boot, que só existe no modo UEFI. Converter o disco pede cuidado: faça backup antes.' } }
    elseif ($d.SecureBoot -and $d.Tpm -ne $false) { @{ Nota = 1; Nome = 'Secure Boot ligado'; Texto = $(if ($d.Tpm) { 'TPM ligado também. ' } else { '' }) + 'O FACEIT exige Secure Boot e TPM: não desligue na BIOS.' } }
    else { @{ Nota = 0; Curto = 'TPM e Secure Boot'; Nome = 'TPM ou Secure Boot desligado'; Texto = 'O FACEIT exige os dois desde novembro de 2025.' } }
    if ($d.Hvci) { @{ Nota = 1; Nome = 'Integridade da Memória ligada'; Texto = 'Deixe assim. Num teste com CS2, desligar rendeu só 1,6% de média, e o FACEIT pode exigi-la da sua conta.' } }
    if ($d.Trim) { @{ Nota = 1; Nome = 'TRIM ativo nos SSDs'; Texto = $d.Disco } } else { @{ Nota = 0; Curto = 'TRIM do SSD'; Nome = 'TRIM desativado'; Texto = 'O SSD perde velocidade com o tempo sem ele.' } }
    if ($d.LivrePct -lt 15) { @{ Nota = 0; Curto = 'Espaço no disco C:'; Nome = "Disco C: com só $($d.LivrePct)% livre"; Texto = 'SSD muito cheio fica mais lento. Veja a página Limpeza.' } }
    else { @{ Nota = 1; Nome = "Disco C: com $($d.LivreGB) GB livres"; Texto = "$($d.LivrePct)% do disco." } }
    if ($d.Notebook) { @{ Nota = 2; Nome = 'Notebook: jogue na tomada'; Texto = 'Na bateria, o processador e a placa de vídeo trabalham limitados. No programa do fabricante, use o modo de desempenho ao jogar.' } }
    if ($d.Build -and [int]$d.Build -lt 22000) { @{ Nota = 2; Nome = 'Windows 10'; Texto = $(if ([int]$d.Build -ge 19045) { 'O FACEIT só aceita a versão 22H2, a sua, com as atualizações estendidas (ESU).' } else { 'O FACEIT só aceita a versão 22H2, e a sua é mais antiga. Atualize pelo Windows Update.' }) + ' Os ajustes que só existem no Windows 11 aparecem como "Não se aplica".' } }
    if ("$($d.Cpu)" -match 'X3D') { @{ Nota = 1; Nome = 'Processador com 3D V-Cache'; Texto = 'É o tipo que melhor roda o CS2.' + $(if (Test-X3dDuplo $d.Cpu) { ' O seu tem dois blocos de núcleos e precisa da Game Bar para pôr o jogo no certo: não a remova.' } else { '' }) } }
    elseif ("$($d.Cpu)" -match 'Ryzen \d (5\d00G?|4\d00G?)(?!\w)' -and $d.Cpu -match '5500|5600G|5700G|4\d00') { @{ Nota = 2; Nome = 'Seu limite no CS2 é o processador'; Texto = 'Este modelo tem bem menos cache L3 que um Ryzen 5 5600, e o CS2 depende muito de cache. Muitas placas AM4 aceitam um Ryzen com 3D V-Cache, com a BIOS atualizada: é a troca que mais subiria seu FPS. Confira a lista de processadores no site da sua placa.' } }
    if ($d.Pesados.Count) { @{ Nota = 2; Nome = 'Programas pesados abertos agora'; Texto = (@($d.Pesados | ForEach-Object { "$($_.Nome) ($(Format-Tamanho ([long]$_.MB * 1MB)))" }) -join ', ') + '. Fechar o que não usa antes de jogar libera processador.' } }
}

function Get-ItensBios($d) {
    $amd = "$($d.Cpu)" -match 'AMD|Ryzen'; $giga = "$($d.PlacaMarca)" -match 'Gigabyte'   # só os menus da Gigabyte foram conferidos; nas outras, o app diz o nome da opção
    $semBar = $null -eq $d.Bar1; $rebar = $d.Bar1 -gt 256; $aceita = "$($d.Gpu)" -match 'RTX [345]\d\d\d|Arc'; $xmp = -not $d.RamNominal -or $d.RamVel -ge $d.RamNominal
    $dia = @('Em dia', $Menta); $lig = @('Ligar', $Ambar); $ver = @('Confira', $Gelo)
    $perfil = if ($amd) { 'XMP, DOCP ou EXPO' } else { 'XMP' }; $virt = if ($amd) { 'SVM e IOMMU' } else { 'VT-x e VT-d' }; $tpm = if ($amd) { 'fTPM' } else { 'PTT' }
    $itens = @(
        @('Resizable BAR', 'Dá ao processador acesso à memória inteira da placa de vídeo. Ganho em parte dos jogos, neutro no CS2.', $(if (-not $rebar) { $(if ($giga -and $amd) { "1. Settings > IO Ports > Above 4G Decoding: Enabled`n2. No mesmo lugar, Re-Size BAR Support: Auto`n3. Salve com F10. Se a tela não ligar, limpe o CMOS para voltar ao padrão." } else { "Procure Above 4G Decoding e Re-Size BAR Support, e ligue os dois. O caminho está no manual da sua placa.`nSalve com F10. Se a tela não ligar, limpe o CMOS para voltar ao padrão." }) }), $(if ($rebar) { $dia } elseif ($semBar -or -not $aceita) { $ver } else { $lig }), 'E7F4'),
        @("Perfil de memória ($perfil)", 'Faz a memória rodar na velocidade anunciada em vez da básica.', $(if (-not $xmp) { $(if ($giga) { 'Tweaker > Extreme Memory Profile (X.M.P.): Profile 1' } else { "Procure $perfil e escolha o Profile 1." }) }), $(if (-not $d.RamNominal) { $ver } elseif ($xmp) { $dia } else { $lig }), 'E964'),
        @("CSM desligado, Secure Boot e $tpm ligados", 'O FACEIT exige Secure Boot e TPM. Não mexa nestes três.', $null, $(if ($d.SecureBoot) { $dia } else { $lig }), 'E72E'),
        @($virt, 'São a base do VBS, que o FACEIT cobra de parte das contas. Guias de "FPS máximo" mandam desligar: para jogar FACEIT, não.', $(if ($giga -and $amd) { 'SVM: Tweaker > Advanced CPU Settings. IOMMU: Settings > Miscellaneous, em Auto ou Enabled.' }), @('Deixe ligado', $Gelo), 'EA18')
    )
    if ($d.Notebook) { $itens = @($itens | Where-Object { $_[0] -notlike 'Perfil*' }) }
    elseif ($amd) {
        $itens += , @('PBO e Curve Optimizer', 'Opcional e avançado. Reduz a voltagem para o processador segurar clocks mais altos. Ganho pequeno e varia por peça; valor agressivo causa travamentos. Nem todo Ryzen aceita. A AMD não cobre danos por PBO na garantia.', "1. $(if ($giga) { 'Settings > AMD Overclocking > ' })Precision Boost Overdrive: Advanced`n2. Curve Optimizer: All Cores, Negative, 10`n3. Teste com CoreCycler ou OCCT por algumas horas. Reiniciou ou travou: volte para 5 ou desligue.", @('Opcional', $Gelo), 'EC4A')
        $itens += , @('Global C-State e Power Supply Idle', 'Desligar C-States pode até reduzir o turbo de um núcleo, que é o que o CS2 mais usa.', $null, @('Deixe em Auto', $Gelo), 'E945')
    }
    else { $itens += , @('C-States', 'Desligar pode até reduzir o turbo de um núcleo, que é o que o CS2 mais usa.', $null, @('Deixe em Auto', $Gelo), 'E945') }
    $itens += , @('Atualização da BIOS', "Você está na $($d.Bios). Isso não dá FPS: atualize por segurança, se houver problema ou se o FACEIT reclamar do TPM.", 'Baixe só do site do fabricante, para o modelo e a revisão exatos: arquivo errado pode inutilizar a placa. Não desligue o PC durante a gravação.', @('Opcional', $Gelo), 'E895')
    foreach ($i in $itens) {
        $marca = if ($i[3][0] -eq 'Em dia') { 'ok' } elseif ($i[3][0] -eq 'Ligar') { 'alerta' } else { 'info' }
        New-Peca @{ Nome = $i[0]; Texto = $i[1]; Extra = [string]$i[2]; Valor = $i[3][0]; ValorCor = $i[3][1]; Marca = $marca }
    }
}

# Um número só para o Início e a Análise: recomendados ligados + itens do PC em ordem.
function Get-Resumo {
    $d = $script:Dados; if (-not $d -or -not $script:Estados.Count) { return $null }
    $sa = Get-Extra 'saude'
    $an = @(Get-Analise $d) + @(foreach ($s in $sa) { if ($s) { @{ Nota = $(switch ($s.Estado) { 'ok' { 1 } 'desconhecido' { 2 } default { 0 } }); Curto = $s.Nome; Nome = $s.Nome; Texto = "$($s.Resumo) $($s.Dica)".Trim() } } })
    $rec = @($script:Catalogo | Where-Object { $_.Rec -and $script:Estados[$_.Id] -in 'ligado', 'desligado' })
    $pend = @($rec | Where-Object { $script:Estados[$_.Id] -eq 'desligado' }); $aval = @($an | Where-Object { $_.Nota -lt 2 }); $ruins = @($aval | Where-Object { $_.Nota -eq 0 })
    return @{ Analise = $an; Pend = $pend; Ruins = $ruins; Total = $rec.Count + $aval.Count; Ok = $rec.Count + $aval.Count - $pend.Count - $ruins.Count }
}

function Get-SecoesInicio($b) {
    $r = Get-Resumo; if (-not $r) { return }
    if ($r.Pend.Count) { New-Secao 'falta' 'O que falta ligar' @($r.Pend | Select-Object -First 6 | ForEach-Object { ConvertTo-PecaAjuste $_ $b -SemSelo }) @{ Nota = $(if ($r.Pend.Count -gt 6) { "Os 6 primeiros de $($r.Pend.Count). Tudo volta atrás em Backup." } else { 'Tudo volta atrás em Backup.' }) } }
    $ir = { param($id, $nome, $texto) New-Peca @{ Id = "ir:$id"; Tipo = 'acao'; Nome = $nome; Texto = $texto; Acao = 'Abrir' } }
    $abrem = @($script:Inicio | Where-Object { $_.Ativo }).Count; $lixo = 0L; foreach ($c in $script:Listas.Limpeza) { if ($c.Padrao) { $lixo += [long]$script:Tamanhos[$c.Id] } }
    $cs = @($r.Pend | Where-Object { (Get-PaginaDe $_ 'tweaks') -eq 'cs2' }).Count
    New-Secao 'atalhos' 'Direto ao ponto' @(
        (& $ir 'cs2' 'CS2' $(if ($cs) { "$(Format-Plural $cs 'recomendado' 'recomendados') para ligar" } else { 'Recomendados em dia' }))
        (& $ir 'modojogo' 'Modo Jogo' $(if (-not $script:Mj.Ativo) { 'Desligado' } elseif ($script:Passo.Jogo) { "Valendo em $($script:Passo.Jogo)" } else { 'Ligado, esperando um jogo abrir' }))
        (& $ir 'analise' 'Análise de saúde' "$($r.Ok) de $($r.Total) itens em dia")
        (& $ir 'limpeza' 'Limpeza' $(if ($lixo -gt 1MB) { "$(Format-Tamanho $lixo) para liberar" } elseif ($script:Tamanhos.Count) { 'Nada para limpar' } else { 'Calculando' }))
        (& $ir 'apps' 'Apps' $(if ($abrem) { "$(Format-Plural $abrem 'programa abre' 'programas abrem') com o Windows" } else { 'Nada abre sozinho' }))
        (& $ir 'backup' 'Backup' $(if ($b.Count) { Format-Plural $b.Count 'mudança guardada' 'mudanças guardadas' } else { 'Nada foi mudado ainda' }))
    ) @{ Minimo = 300 }
}
function Get-SecoesAnalise {
    $r = Get-Resumo; if (-not $r) { return }; $d = $script:Dados
    $rot = 'atencao', 'ok', 'info'; $peca = { param($x) New-PecaEstado $x.Nome ([string]$x.Texto) $rot[$x.Nota] }
    if ($r.Ruins.Count) { New-Secao 'ruim' 'Precisa de atenção' @($r.Ruins | ForEach-Object { & $peca $_ }) }
    $saber = @($r.Analise | Where-Object { $_.Nota -eq 2 }); if ($saber.Count) { New-Secao 'saber' 'Para saber' @($saber | ForEach-Object { & $peca $_ }) }
    if ($script:Extra.saude.Estado -ne 'ok') { Get-SecaoExtra 'saude' 'Histórico do Windows' { } }
    New-Secao 'bom' 'Em dia' @($r.Analise | Where-Object { $_.Nota -eq 1 } | ForEach-Object { & $peca $_ }) @{ Acao2 = 'Analisar de novo' }
    $sp = @(@('Processador', $d.Cpu), @('Placa de vídeo', $d.Gpu), @('Memória', "$($d.RamGB) GB a $($d.RamVel) MT/s"), @('Tela', "$($d.Tela) a $($d.Hz) Hz"), @('Placa-mãe', "$($d.Placa), BIOS $($d.Bios)"), @('Driver de vídeo', $d.Driver), @('Sistema', "$($d.So) ($($d.Build))"), @('Discos', $d.Disco))
    New-Secao 'pc' 'Seu PC' @($sp | Where-Object { $_[1] } | ForEach-Object { New-Peca @{ Nome = [string]$_[1]; Texto = $_[0] } }) @{ Minimo = 260 }
}

# ---------- CS2 ----------
function Get-SecoesCs2($b) {
    $c = Get-Extra 'cs2'
    Get-SecaoExtra 'cs2' 'Pronto para jogar no FACEIT?' { param($c) foreach ($i in $c.Checklist) { New-PecaEstado $i.Nome $i.Detalhe $i.Estado } } @{ Acao2 = 'Conferir de novo'; Nota = 'Só leitura: o app confere e não muda nada aqui.' }
    if ($c -and @($c.Contas).Count -gt 1) {
        New-Secao 'contas' 'Conta Steam' @(foreach ($k in $c.Contas) {
            $usa = $k.Id -eq $c.Conta
            New-Peca @{ Id = "conta:$($k.Id)"; Tipo = $(if ($usa) { 'leitura' } else { 'acao' }); Nome = $(if ($k.Nome) { [string]$k.Nome } else { "Conta $($k.Id)" }); Texto = $(if ($k.TemVideo) { 'Tem opções de vídeo do CS2 neste PC.' } else { 'Ainda não abriu o CS2 neste PC.' }); Acao = 'Usar esta'; Valor = $(if ($usa) { 'Em uso' } else { '' }); ValorCor = $Menta; Pode = Test-Pode "conta:$($k.Id)" }
        }) @{ Nota = 'Vídeo e opções de inicialização valem para a conta em uso.' }
    }
    Get-SecoesDados 'cs2' $b
    if ($c -and $c.Launch) {
        $l = $c.Launch
        New-Secao 'launch' 'Suas opções de inicialização hoje' @(
            (New-Peca @{ Nome = $(if ($l.Atual) { 'O que está na Steam' } else { 'Nenhuma opção de inicialização' }); Texto = $(if (-not $l.Atual) { 'O CS2 não precisa de nenhuma.' } elseif ($l.PrecisaLimpar) { 'O ajuste acima troca pelo texto limpo.' } else { 'Nada de antigo ou perigoso aqui.' }); Extra = $(if ($l.PrecisaLimpar) { "Hoje: $($l.Atual)`nDepois: $(if ($l.Limpo) { $l.Limpo } else { '(vazio)' })" } else { [string]$l.Atual }) })
            foreach ($i in $l.Achados) { New-PecaEstado $i.Trecho $i.Motivo $(if ($i.Acao -eq 'remover') { 'atencao' } else { 'info' }) $(if ($i.Acao -eq 'remover') { 'Sai' } else { 'Fica' }) }
        )
    }
    Get-SecoesSync
    if ($script:Listas.PresetFora) { New-Secao 'fora1' 'Por que não está no 1 clique' @($script:Listas.PresetFora | ForEach-Object { New-Peca @{ Nome = $_.Nome; Texto = $_.Motivo } }) }
}
function Get-SecoesSync {
    $nv = "$($script:Dados.Gpu)" -match 'NVIDIA'; $hz = [int]$script:Dados.Hz; if (-not $hz) { $hz = 144 }
    $teto = [int]($hz - $hz * $hz / 3600)   # onde o Reflex segura o FPS com G-Sync e V-Sync ligados
    New-Secao 'sync' 'Sincronia: escolha um caminho' @(
        $(if ($nv) { New-Peca @{ Nome = 'Se o monitor tem G-Sync ou FreeSync: G-Sync + V-Sync + Reflex'; Texto = "É o que a Valve recomenda: sem imagem cortada e com baixa latência. O FPS fica um pouco abaixo dos Hz do monitor (perto de $teto em $hz Hz), e isso é de propósito."; Extra = 'Ligue o G-Sync no painel da NVIDIA, depois V-Sync e Reflex nas opções de vídeo do CS2. Reinicie o jogo.'; Valor = 'Mais suave'; ValorCor = $Menta } }
        else { New-Peca @{ Nome = 'Se o monitor tem FreeSync ou VRR: sincronia ligada e FPS abaixo dos Hz'; Texto = "Sem imagem cortada. Fixe o FPS um pouco abaixo dos Hz do monitor, perto de $teto em $hz Hz, para a sincronia não sair de ação."; Extra = 'Ligue o FreeSync ou o VRR no programa da sua placa de vídeo e use fps_max no CS2.'; Valor = 'Mais suave'; ValorCor = $Menta } })
        (New-Peca @{ Nome = 'Se não tem, ou se prefere FPS máximo: tudo livre'; Texto = "V-Sync desligado$(if ($nv) { ' e Reflex ligado' }). É o menor atraso possível, com alguma imagem cortada."; Extra = 'Se o FPS oscila muito, fixe fps_max num valor que o PC segure sempre. Mude antes de entrar no servidor: conectado, o CS2 não aceita.'; Valor = 'Mais FPS'; ValorCor = $Menta })
    )
}

# ---------- Jogos e Modo Jogo ----------
function Get-SecoesJogos($b) {
    New-Secao 'novo' 'Seus jogos' @(New-Peca @{ Id = 'jogo:novo'; Tipo = 'acao'; Nome = 'Falta algum jogo?'; Texto = 'O app procura na Steam e em outras lojas. Se um jogo não apareceu, escolha o executável dele.'; Acao = 'Adicionar jogo'; Pode = Test-Pode 'jogo:novo' })
    Get-SecoesDados 'jogos' $b
}
function Get-SecoesModoJogo($b) {
    $on = [bool]$script:Mj.Ativo
    $txt = if (-not $on) { 'Desligado: abrir um jogo não muda nada.' } elseif ($script:Passo.Jogo) { "$($script:Passo.Jogo) aberto: $(Format-Plural @($script:Passo.Ligados).Count 'ajuste valendo' 'ajustes valendo')." } else { 'Esperando um jogo abrir. Quando fechar, tudo volta ao que era.' }
    $i = Get-Extra 'inicio'
    $falta = if (-not $on) { '' } elseif ($i -and -not $i.Ligado) { 'O app não está abrindo com o Windows. Depois de reiniciar, abra o Grabe Boost antes de jogar.' } elseif (-not $script:Tela.bandeja) { 'Fechar a janela encerra o app, e o Modo Jogo para. Minimize, ou ligue a bandeja em Configurações.' } else { '' }
    if ($script:Togs.Instalado) { New-Secao 'togs' 'Você também tem o TogsBoost' @(New-PecaEstado 'Use o Modo Jogo de um só' 'Os dois mexem nas mesmas opções quando o jogo abre e fecha. Com os dois ligados, um pode guardar como original o valor que o outro pôs. Escolha um e desligue o outro.' 'atencao') }
    New-Secao 'geral' 'Chave geral' @(
        (New-Peca @{ Id = 'mj:ativo'; Tipo = 'chave'; Nome = 'Usar o Modo Jogo'; Texto = $txt; Aviso = $falta; Ligado = $on; Ocupado = $script:Mudando.ContainsKey('mj:ativo'); Pode = Test-Pode 'mj:ativo'; Valor = $(if ($script:Passo.Jogo) { 'Valendo agora' } else { '' }); ValorCor = $Menta })
        (New-Peca @{ Id = 'mj:ram'; Tipo = 'chave'; Nome = 'Limpar a RAM sozinho'; Texto = "Só quando passa de $([int]$script:Mj.RamUsoMinimo)% de uso, a cada $([int]$script:Mj.RamMinutos) minutos, e nunca com jogo aberto."; Aviso = 'Não espere ganho: o Windows usa a memória livre como cache.'; Ligado = [bool]$script:Mj.RamAgendada; Ocupado = $script:Mudando.ContainsKey('mj:ram'); Pode = Test-Pode 'mj:ram' })
        (Get-PecaInicio)
    )
    Get-SecoesDados 'modojogo' $b | ForEach-Object { if ($_.Id -eq 'g:Durante o jogo') { $_.Nota = 'Aqui a chave é a sua escolha. O ajuste só vale com um jogo aberto e a chave geral ligada.' }; $_ }
}

# ---------- Placa de vídeo, hardware e BIOS ----------
function Get-SecoesNvidia {
    if ("$($script:Dados.Gpu)" -notmatch 'NVIDIA') { return }
    New-Secao 'nvidia' 'No NVIDIA App ou Painel de Controle NVIDIA' @(
        (New-Peca @{ Nome = 'Tamanho do cache de shader: 10 GB ou mais'; Texto = 'Cache pequeno enche, apaga o que é antigo e as travadinhas voltam.'; Valor = 'Recomendado'; ValorCor = $Menta })
        (New-Peca @{ Nome = 'Modo de baixa latência: Desligado'; Texto = 'Com o Reflex ligado no jogo, o do driver não soma nada.'; Valor = 'Recomendado'; ValorCor = $Menta })
        (New-Peca @{ Nome = 'Gerenciamento de energia: Desempenho máximo, só para o cs2.exe'; Texto = 'Impede a placa de baixar o clock, porque o CS2 quase não a usa em resolução baixa. Compare o 1% low antes e depois.'; Valor = 'Teste A/B'; ValorCor = $Ambar })
    ) @{ Nota = 'Guia para quem prefere mudar à mão, em vez de usar um dos perfis acima.' }
}
function Get-SecoesPerifericos {
    Get-SecaoExtra 'perif' 'Ligado ao PC' { param($l) foreach ($i in $l) { New-Peca @{ Nome = $i.Nome; Texto = (@($i.Tipo, $i.Fabricante | Where-Object { $_ }) -join ', '); Valor = $i.Detalhe; ValorCor = $Gelo } } } @{ Minimo = 300; Vazio = 'O Windows não listou nenhum dispositivo.' }
}
function Get-SecoesBios {
    $d = $script:Dados; if (-not $d) { return }
    $meus = @(Get-ItensBios $d); $passo = @{ rebar = $meus[0].Extra; ram = [string](@($meus | Where-Object { $_.Nome -like 'Perfil*' })[0].Extra) }
    Get-SecaoExtra 'bios' 'O que o app leu' { param($l) foreach ($i in $l) { New-PecaEstado $i.Nome $i.Texto $i.Situacao $i.Valor ([string]$passo[$i.Id]) } } @{ Nota = "$($d.Placa), versão $($d.Bios). Só leitura." }
    New-Secao 'bios' 'Decida com calma' @($meus | Where-Object { $_.Nome -notlike 'Resizable*' -and $_.Nome -notlike 'Perfil*' -and $_.Nome -notlike 'CSM*' }) @{ Acao = 'Reiniciar na BIOS'; Pode = [bool]($script:Motor.Admin -and $d.Uefi); Nota = 'Os nomes dos menus podem variar conforme a versão.' }
    if ($script:Listas.BiosPassos) { $n = 0; New-Secao 'passos' 'Antes de mexer' @(foreach ($t in $script:Listas.BiosPassos) { $n++; New-Peca @{ Nome = "Passo $n"; Texto = $t } }) }
    $cons = @{ deixe = @('Deixe como está', $Gelo); opcional = @('Opcional', $Menta); evite = @('Evite mudar', $Risco) }
    foreach ($g in @($script:Listas.BiosGuia | ForEach-Object { $_.Grupo } | Select-Object -Unique)) {
        New-Secao "guia:$g" "Guia: $g" @($script:Listas.BiosGuia | Where-Object { $_.Grupo -eq $g } | ForEach-Object { New-Peca @{ Nome = $_.Nome; Texto = $_.Texto; Valor = $cons[$_.Conselho][0]; ValorCor = $cons[$_.Conselho][1] } })
    }
}

# ---------- Limpeza ----------
function Get-SecoesLimpeza {
    $marcar = { param($pre, $c, $padrao, $valor)
        $id = "${pre}:$($c.Id)"; if (-not $script:Marcados.ContainsKey($id)) { $script:Marcados[$id] = [bool]$padrao }
        New-Peca @{ Id = $id; Tipo = 'marcar'; Nome = $c.Nome; Texto = $c.Texto; Ligado = $script:Marcados[$id]; Valor = $valor; ValorCor = $Gelo } }
    New-Secao 'arquivos' 'Arquivos' @(foreach ($c in $script:Listas.Limpeza) { & $marcar 'limpar' $c $c.Padrao $(if ($script:Tamanhos.ContainsKey($c.Id)) { Format-Tamanho $script:Tamanhos[$c.Id] } else { '...' }) }) @{ Nota = 'Marque, veja a lista e só então confirme. O que foi apagado não volta.'; Acao = 'Ver e limpar'; Acao2 = 'Calcular de novo'; Pode = Test-Pode 'mn-limpar' }
    if ($script:Listas.Registro) {
        New-Secao 'registro' 'Registro' @(foreach ($c in $script:Listas.Registro) { & $marcar 'reg' $c $false '' }) @{ Nota = 'Não aumenta o FPS: chaves velhas não pesam. Tudo começa desmarcado e o que sair fica num backup em Backup.'; Acao = 'Ver e limpar'; Pode = Test-Pode 'mn-registro' }
    }
    if ($script:Listas.Limpeza.Count) { New-Secao 'bleach' 'Outro limpador' @(New-Peca @{ Id = 'app:bleach'; Tipo = 'acao'; Nome = 'BleachBit'; Texto = 'Programa livre de limpeza, mais agressivo. O app baixa do site oficial, confere a assinatura e mostra quem assinou antes de abrir.'; Acao = 'Baixar e abrir'; Pode = Test-Pode 'app:bleach' }) }
}

# ---------- Drivers ----------
function Get-SecoesDrivers($b) {
    $n = $script:Extra.novos
    $itens = if (-not $n) { New-Peca @{ Nome = 'Ainda não procurei'; Texto = 'A busca usa o Windows Update e pode levar alguns minutos.' } }
    elseif ($n.Estado -eq 'lendo') { New-Peca @{ Nome = 'Procurando no Windows Update...'; Texto = 'Pode levar alguns minutos.' } }
    elseif ($n.Estado -eq 'erro') { New-PecaEstado 'A busca falhou' $n.Erro 'desconhecido' ' ' }
    elseif (-not @($n.Dados).Count) { New-PecaEstado 'Nenhum driver novo' 'O Windows Update não tem nada mais recente para este PC.' 'ok' }
    else {
        foreach ($u in $n.Dados) {
            $k = "driver:$($u.Id)|$($u.Revisao)"; $data = ''; if ($u.Data) { $data = ", de $(([datetime]$u.Data).ToString('dd/MM/yyyy'))" }
            New-Peca @{ Id = $k; Tipo = 'acao'; Nome = $u.Titulo; Texto = "$($u.Fabricante)$data. O driver atual é copiado antes."; Aviso = $(if ("$($u.Fabricante) $($u.Titulo)" -match 'NVIDIA') { 'Para jogar, o driver do site da NVIDIA costuma ser mais novo que este.' } else { '' }); Acao = $(if ($u.Ignorado) { 'Mostrar' } else { 'Instalar' }); Acao2 = $(if ($u.Ignorado) { '' } else { 'Ignorar' }); Valor = $(if ($u.Ignorado) { 'Ignorado' } else { '' }); ValorCor = $Fraco; Pode = Test-Pode $k }
        }
    }
    if ("$($script:Dados.Gpu)" -match '^NVIDIA ') {
        $v = $script:Extra.nvidia
        $peca = if (-not $v) { New-Peca @{ Nome = 'Ainda não conferi'; Texto = "Instalado: $($script:Dados.Driver). O app pergunta ao site da NVIDIA qual é o mais novo para a sua placa e não envia nada além do modelo." } }
        elseif ($v.Estado -eq 'lendo') { New-Peca @{ Nome = 'Conferindo...'; Texto = [string]$TextoExtra.nvidia } }
        elseif ($v.Estado -eq 'erro') { New-PecaEstado 'Não deu para conferir' $v.Erro 'desconhecido' ' ' }
        else {
            $o = $v.Dados.N; $nome = @{ novo = "Versão $($o.Nova) disponível"; emdia = 'Driver em dia' }[$o.Estado]; if (-not $nome) { $nome = 'Não deu para conferir' }
            $cor = @{ novo = 'atencao'; emdia = 'ok' }[$o.Estado]; if (-not $cor) { $cor = 'desconhecido' }
            $x = New-PecaEstado $nome "$($o.Texto)$(if ($o.Data) { " Saiu em $($o.Data.ToString('dd/MM/yyyy'))." })" $cor $(if ($o.Estado -eq 'novo') { 'Novo' } else { '' })
            $x.Id = 'nv:pagina'; $x.Tipo = 'acao'; $x.Acao = 'Abrir página da NVIDIA'; $x.Pode = -not $script:Mudando.ContainsKey('nv:pagina'); $x
        }
        New-Secao 'nvidia' 'Direto da NVIDIA' @($peca) @{ Acao = 'Conferir no site'; Pode = [bool]($v.Estado -ne 'lendo'); Nota = 'O app só mostra e abre a página. Baixar e instalar é com você.' }
    }
    New-Secao 'novos' 'Pelo Windows Update' @($itens) @{ Acao = 'Procurar'; Pode = [bool]($n.Estado -ne 'lendo') }
    $x = Get-Extra 'drivers'
    if ($x -and @($x.Historico).Count) {
        New-Secao 'histdrv' 'Instalados pelo Grabe Boost' @(foreach ($r in $x.Historico) { New-Peca @{ Id = "histdriver:$($r.Id)"; Tipo = $(if ($r.Desfeito) { 'leitura' } else { 'acao' }); Nome = $r.Titulo; Texto = "Em $(([datetime]$r.Data).ToString('dd/MM/yyyy HH:mm')). Antes: $(@($r.Antes | ForEach-Object { $_.Versao } | Select-Object -Unique) -join ', ')"; Acao = 'Voltar o anterior'; Valor = $(if ($r.Desfeito) { 'Desfeito' } else { '' }); ValorCor = $Fraco; Pode = Test-Pode "histdriver:$($r.Id)" } })
    }
    Get-SecoesDados 'drivers' $b
    Get-SecaoExtra 'drivers' 'Instalados' { param($x) foreach ($i in $x.Drivers) { New-Peca @{ Nome = $i.Dispositivo; Texto = "$($i.Fabricante)$(if ($i.Data) { ", de $(([datetime]$i.Data).ToString('dd/MM/yyyy'))" })"; Aviso = $(if (-not $i.Assinado) { 'Sem assinatura digital.' } else { '' }); Valor = $i.Versao; ValorCor = $Gelo } } } @{ Nota = 'Só os de fabricantes. Os genéricos do Windows ficam de fora.'; Vazio = 'O Windows não listou drivers de fabricantes.' }
}

# ---------- Apps ----------
function Get-SecoesInicializacao {
    New-Secao 'inicializacao' 'Abrem com o Windows' @(foreach ($i in $script:Inicio) {
        $vai = $script:Mudando.ContainsKey($i.Ajuste.Id)
        New-Peca @{ Id = $i.Ajuste.Id; Tipo = 'chave'; Nome = $i.Nome; Texto = $i.Comando; Ligado = $i.Ativo; Ocupado = $vai; Pode = [bool]($script:Motor.Admin -and -not $vai); Imagem = Get-IconeExe $i.Comando }
    }) @{ Nota = 'Ligado = abre junto com o Windows. Apps da Microsoft Store ficam no Gerenciador de Tarefas.' }
}

function Get-SecoesFundo($b) {
    $nomes = @{ servico = 'Serviço'; tarefa = 'Tarefa agendada'; pasta = 'Pasta Inicializar' }
    Get-SecaoExtra 'fundo' 'Também ligam sozinhos' { param($l)
        foreach ($i in $l) {
            $id = $i.Ajuste.Id
            New-Peca @{ Id = "fundo:$id"; Tipo = 'chave'; Nome = $i.Nome; Texto = (@($nomes[$i.Tipo], $i.Fabricante | Where-Object { $_ }) -join ', '); Ligado = [bool]$i.Ativo; Ocupado = $script:Mudando.ContainsKey($id); Pode = Test-Pode $id; Valor = $(if ($i.Rodando) { 'Rodando' } else { '' }); ValorCor = $Fraco }
        }
        foreach ($k in $b.Keys) {
            if ($k -notmatch '^mn-(servico|tarefa):' -or @($l | Where-Object { $_.Ajuste.Id -eq $k }).Count) { continue }
            New-Peca @{ Id = "fundo:$k"; Tipo = 'chave'; Nome = $k.Substring($k.IndexOf(':') + 1); Texto = "$($nomes[$Matches[1]]). Desligado pelo Grabe Boost."; Ligado = $false; Ocupado = $script:Mudando.ContainsKey($k); Pode = Test-Pode $k }
        }
    } @{ Nota = 'Muitos são atualizadores: com eles desligados, atualize o programa por conta própria. Drivers, anti-cheat e antivírus não aparecem.'; Vazio = 'Nenhum serviço ou tarefa de outros programas.' }
}
function Get-SecoesProgramas {
    if ($script:Sobras) {
        $s = $script:Sobras
        if ($s.Previa) {
            $it = @(foreach ($i in $s.Previa.Itens) { $id = "sobra:$($i.Caminho)"; if (-not $script:Marcados.ContainsKey($id)) { $script:Marcados[$id] = $false }; New-Peca @{ Id = $id; Tipo = 'marcar'; Nome = $i.Caminho; Texto = $(if ($i.Tipo -eq 'registro') { 'Chave do registro' } else { 'Pasta' }); Ligado = $script:Marcados[$id]; Valor = $(if ($i.Bytes) { Format-Tamanho $i.Bytes } else { '' }); ValorCor = $Gelo } })
            if (-not $it.Count) { $it = @(New-PecaEstado 'Nenhuma sobra encontrada' '' 'ok') }
            New-Secao 'sobras' "Sobras de $($s.Programa.Nome)" $it @{ Acao = $(if ($s.Previa.Itens.Count) { 'Mover para a quarentena' } else { '' }); Nota = 'Confira antes de marcar: configurações e jogos salvos podem estar aqui. Nada é apagado direto.'; Pode = Test-Pode 'sobras' }
        }
        else { New-Secao 'sobras' "Sobras de $($s.Programa.Nome)" @(New-Peca @{ Nome = 'Terminou o desinstalador?'; Texto = 'Então procure o que ele deixou para trás.' }) @{ Acao = 'Procurar sobras'; Pode = Test-Pode 'sobras' } }
    }
    $q = Get-Extra 'quarentena'
    if (@($q | Where-Object { $_ }).Count) { New-Secao 'quarentena' 'Quarentena' @(foreach ($i in $q) { New-Peca @{ Id = "quar:$($i.Id)"; Tipo = 'acao'; Nome = $i.Programa; Texto = "$(Format-Plural @($i.Itens).Count 'pasta guardada' 'pastas guardadas') em $(([datetime]$i.Data).ToString('dd/MM/yyyy HH:mm'))."; Acao = 'Devolver'; Acao2 = 'Apagar de vez'; Pode = Test-Pode "quar:$($i.Id)" } }) }
    if ($script:Listas.Loja) {
        New-Secao 'loja' 'Instalar' @($script:Listas.Loja | ForEach-Object { New-Peca @{ Id = "loja:$($_.Id)"; Tipo = 'acao'; Nome = $_.Nome; Texto = $_.Id; Acao = $(if ($script:Mudando.ContainsKey("loja:$($_.Id)")) { 'Instalando' } else { 'Instalar' }); Pode = Test-Pode "loja:$($_.Id)" } }) @{ Minimo = 280; Acao2 = 'Buscar outro'; Nota = 'Pelo winget, o instalador oficial da Microsoft.' }
    }
    Get-SecaoExtra 'programas' 'Programas instalados' { param($l) foreach ($p in $l) { New-Peca @{ Id = "prog:$($p.Chave)"; Tipo = 'acao'; Nome = $p.Nome; Texto = (@($p.Fabricante, $p.Versao | Where-Object { $_ }) -join ', '); Valor = $(if ($p.Bytes) { Format-Tamanho $p.Bytes } else { '' }); ValorCor = $Fraco; Acao = 'Desinstalar'; Pode = Test-Pode "prog:$($p.Chave)" } } } @{ Nota = 'Abre o desinstalador do próprio programa.'; Vazio = 'Nenhum programa com desinstalador.' }
}

# ---------- Utilitários, Backup e Configurações ----------
function Get-SecoesUtilitarios($b) {
    foreach ($s in @(Get-SecoesDados 'utilitarios' $b)) {
        if ($s.Id -eq 'g:DNS') { $s.Acao2 = 'Usar outro DNS'; $s.Acao = 'Medir velocidade'; $s.Nota = 'Muda só o tempo para achar endereços. Não baixa o ping dentro da partida.'; $s.Pode = Test-Pode 'dns' }
        $s
        if ($s.Id -eq 'g:DNS' -and $script:DnsMedido) { New-Secao 'dnsres' 'Resultado da medição' @($script:DnsMedido | ForEach-Object { New-Peca @{ Nome = $_.Nome; Texto = "$($_.Servidor)$(if ($_.Falhas) { ", $(Format-Plural $_.Falhas 'falha' 'falhas')" })"; Valor = $(if ($null -ne $_.Ms) { "$($_.Ms) ms" } else { 'Sem resposta' }); ValorCor = $Gelo } }) @{ Minimo = 220 } }
    }
}
function Get-SecoesBackup($b) {
    if ($b.Count) {
        New-Secao 'feitos' 'Feito pelo Grabe Boost' @(foreach ($k in $b.Keys) {
            $r = $b[$k]; $vai = $script:Mudando.ContainsKey($k); $vivo = $k -like 'mj-*' -and $script:Passo.Ligados -contains $k
            $antes = @($r.ops | ForEach-Object { if ($_.existia) { if (([string]$_.valor).Length -gt 40) { 'valor salvo' } else { $_.valor } } else { 'não existia' } } | Select-Object -Unique) -join ', '
            New-Peca @{ Id = "volta:$k"; Tipo = $(if ($vivo) { 'leitura' } else { 'acao' }); Nome = $r.nome; Texto = $(if ($vivo) { 'Modo Jogo: volta sozinho quando o jogo fechar.' } else { "Mudado em $(([datetime]$r.data).ToString('dd/MM/yyyy HH:mm')). Antes: $antes" }); Acao = $(if ($vai) { 'Desfazendo' } else { 'Desfazer' }); Pode = Test-Pode $k }
        }) @{ Acao = 'Desfazer tudo'; Pode = [bool]$script:Motor.Admin }
    }
    else { New-Secao 'nada' 'Feito pelo Grabe Boost' @(New-Peca @{ Nome = 'Nada foi mudado ainda'; Texto = 'Quando você ligar um ajuste, ele aparece aqui com o valor de antes.' }) }
    Get-SecoesDados 'backup' $b
    Get-SecoesHistorico
    Get-SecaoExtra 'pontos' 'Pontos de restauração do Windows' { param($x) foreach ($i in $x.Pontos) { New-Peca @{ Nome = $i.Nome; Texto = "$(([datetime]$i.Data).ToString('dd/MM/yyyy HH:mm'))" } } } @{ Vazio = 'O Windows não tem nenhum. Crie um acima antes de testar coisas novas.' }
    $x = Get-Extra 'pontos'
    if ($x -and @($x.Registro).Count) { New-Secao 'regbk' 'Backups do registro' @(foreach ($f in $x.Registro) { New-Peca @{ Id = "regbk:$($f.Caminho)"; Tipo = 'acao'; Nome = $f.Nome; Texto = "Feito em $($f.Data)"; Acao = 'Restaurar'; Pode = Test-Pode "regbk:$($f.Caminho)" } }) }
}
function Get-PecaInicio {
    $x = $script:Extra.inicio; $h = @{ Id = 'res:inicio'; Tipo = 'chave'; Nome = 'Abrir com o Windows'; Texto = 'Abre escondido na bandeja quando você entra no Windows, sem pedir permissão toda vez. Assim o Modo Jogo funciona sozinho.' }
    if (-not $x -or $x.Estado -eq 'lendo') { $h.Tipo = 'leitura'; $h.Valor = 'Lendo'; $h.ValorCor = $Fraco; return New-Peca $h }
    if ($x.Estado -eq 'erro') { $h.Tipo = 'leitura'; $h.Valor = 'Não consegui ler'; $h.ValorCor = $Fraco; $h.Aviso = $x.Erro; return New-Peca $h }
    $d = $x.Dados; $h.Ligado = [bool]$d.Ligado; $h.Ocupado = $script:Mudando.ContainsKey('res:inicio'); $h.Pode = Test-Pode 'res:inicio'
    if ($d.OutraConta) { $h.Pode = $d.Ligado -and $h.Pode; $h.Aviso = 'Sua conta do Windows não é administradora, então o Windows pediria a senha a cada login.' }
    New-Peca $h
    if ($d.Nova) { return New-Peca @{ Nome = 'O app que abre com o Windows é mais novo que este'; Texto = "Você abriu uma versão antiga. Para usar a nova, saia desta e abra a de $($d.Pasta)." } }
    if ($d.Desatualizado) { New-Peca @{ Id = 'res:atualizar'; Tipo = 'acao'; Nome = 'A cópia que abre com o Windows é diferente desta'; Texto = "Ela fica em $($d.Pasta). Atualize para as duas ficarem iguais."; Acao = 'Atualizar'; Pode = Test-Pode 'res:inicio' } }
}
$TiposHistorico = @{ ligar = 'Ligado'; desfazer = 'Desfeito'; limpeza = 'Limpeza'; driver = 'Driver'; programa = 'Programa'; jogo = 'Modo Jogo'; acao = 'Ação' }
function Get-SecoesHistorico {
    $l = @(Read-Historico 60)
    if (-not $l.Count) { return New-Secao 'historico' 'Histórico' @(New-Peca @{ Nome = 'Nada registrado ainda'; Texto = 'Cada ajuste, limpeza, driver e partida com Modo Jogo aparece aqui, com o resultado.' }) }
    New-Secao 'historico' 'Histórico' @(foreach ($i in $l) {
        $t = $TiposHistorico[$i.Tipo]; if (-not $t) { $t = 'Ação' }
        New-Peca @{ Nome = $i.Nome; Texto = "$($i.Data.ToString('dd/MM/yyyy HH:mm'))$(if ($i.Detalhe) { ". $($i.Detalhe)" })"; Valor = $(if ($i.Ok) { $t } else { 'Falhou' }); ValorCor = $(if ($i.Ok) { $Fraco } else { $Risco }); Marca = $(if ($i.Ok) { 'ok' } else { 'alerta' }) }
    }) @{ Acao2 = ''; Acao = 'Limpar histórico'; Nota = 'Os 60 mais recentes dos últimos 30 dias. Fica só neste PC.' }
}
function Get-SecoesConfig {
    New-Secao 'app' 'App' @(
        (New-Peca @{ Id = 'cfg:bandeja'; Tipo = 'chave'; Nome = 'Fechar a janela manda para a bandeja'; Texto = 'O app continua aberto ao lado do relógio, com o Modo Jogo funcionando. Para fechar de vez, clique no ícone com o botão direito e escolha Sair.'; Ligado = $script:Tela.bandeja })
        (Get-PecaInicio)
        (New-Peca @{ Nome = 'Ponto de restauração antes de mudar'; Texto = 'Sempre. Sem um ponto do Windows das últimas 24 horas, o app não muda nada. Desfazer nunca depende disso.'; Valor = 'Obrigatório'; ValorCor = $Menta })
        (New-Peca @{ Id = 'cfg:arriscados'; Tipo = 'chave'; Nome = 'Mostrar ajustes arriscados em Tweaks'; Texto = 'Eles nunca entram nos recomendados.'; Ligado = $script:Tela.arriscados })
        (New-Peca @{ Id = 'app:atalho'; Tipo = 'acao'; Nome = 'Atalho na área de trabalho'; Texto = 'Abre o Grabe Boost pelo ícone, sem terminal.'; Acao = 'Criar' })
        (New-Peca @{ Nome = "Versão $Versao"; Texto = 'Ao abrir uma versão mais nova, a cópia que inicia com o Windows é atualizada junto.' })
        (New-Peca @{ Nome = 'Módulos carregados'; Texto = $(if ($script:Listas.Modulos) { $script:Listas.Modulos -join ', ' } else { 'Nenhum além do básico' }); Aviso = $(if ($script:Listas.Erros) { "Avisos: $($script:Listas.Erros -join '; ')" } else { '' }); Valor = "$($script:Catalogo.Count) ajustes"; ValorCor = $Fraco })
    )
    New-Secao 'mitos' 'Não espere milagre' @($script:Mitos | ForEach-Object { New-Peca @{ Nome = $_[0]; Texto = $_[1]; Valor = $_[2]; ValorCor = $(if ($_[2] -eq 'Deixe ligado') { $Menta } else { $Ambar }) } }) @{ Nota = 'Ajustes populares que rendem pouco, nada, ou atrapalham no seu caso.' }
}

$script:Filtro = 'Todos'
function Test-Filtro($a) {
    if (-not $script:Tela.arriscados -and $a.Risco -eq 'arriscado' -and $script:Estados[$a.Id] -ne 'ligado') { return $false }
    $q = $ui.cxBusca.Text.Trim(); if ($q -and "$($a.Nome) $($a.Texto) $($a.Grupo) $($a.Curto)".IndexOf($q, [StringComparison]::CurrentCultureIgnoreCase) -lt 0) { return $false }
    switch ($script:Filtro) { 'Recomendados' { return [bool]$a.Rec } 'Ligados' { return $script:Estados[$a.Id] -eq 'ligado' } 'Atencao' { return $a.Risco -eq 'atencao' } 'Arriscados' { return $a.Risco -eq 'arriscado' } }
    return $true
}
function Get-Secoes([string]$p) {
    if (-not $script:Estados.Count -and $p -ne 'config') { return }
    $b = Read-Backup
    switch ($p) {
        'inicio'      { Get-SecoesInicio $b }
        'cs2'         { Get-SecoesCs2 $b }
        'jogos'       { Get-SecoesJogos $b }
        'modojogo'    { Get-SecoesModoJogo $b }
        'tweaks'      { Get-SecoesDados $p $b { param($a) Test-Filtro $a } }
        'gpu'         { Get-SecoesDados $p $b; Get-SecoesNvidia }
        'hardware'    { Get-SecoesDados $p $b; Get-SecoesPerifericos }
        'bios'        { Get-SecoesBios; Get-SecoesDados $p $b }
        'limpeza'     { Get-SecoesLimpeza; Get-SecoesDados $p $b }
        'drivers'     { Get-SecoesDrivers $b }
        'apps'        { if ($script:Inicio.Count) { Get-SecoesInicializacao }; Get-SecoesFundo $b; Get-SecoesDados $p $b; Get-SecoesProgramas }
        'utilitarios' { Get-SecoesUtilitarios $b }
        'analise'     { Get-SecoesAnalise; Get-SecoesDados $p $b }
        'backup'      { Get-SecoesBackup $b }
        'config'      { Get-SecoesDados $p $b; Get-SecoesConfig }
        default       { Get-SecoesDados $p $b }
    }
}
function Get-Numero([string]$p) {
    switch ($p) {
        'analise'  { $r = Get-Resumo; if ($r) { return "$($r.Ok) de $($r.Total)", 'itens em dia' }; return '', '' }
        'bios'     { $l = Get-Extra 'bios'; if ($l) { $n = @($l | Where-Object { $_.Situacao -eq 'atencao' }).Count; return "$n", $(if ($n -eq 1) { 'item pede atenção' } else { 'itens pedem atenção' }) }; return '', '' }
        'limpeza'  { if (-not $script:Tamanhos.Count) { return '', '' }; $s = 0L; foreach ($k in $script:Tamanhos.Keys) { if ($script:Marcados["limpar:$k"]) { $s += [long]$script:Tamanhos[$k] } }; return (Format-Tamanho $s), 'marcados' }
        'apps'     { $n = @($script:Inicio | Where-Object { $_.Ativo }).Count; return "$n", $(if ($n -eq 1) { 'abre com o Windows' } else { 'abrem com o Windows' }) }
        'backup'   { $n = (Read-Backup).Count; return "$n", $(if ($n -eq 1) { 'mudança guardada' } else { 'mudanças guardadas' }) }
        'drivers'  { $x = Get-Extra 'drivers'; if ($x) { return "$(@($x.Drivers).Count)", 'de fabricantes' }; return '', '' }
        'modojogo' { return $(if ($script:Mj.Ativo) { 'Ligado' } else { 'Desligado' }), $(if ($script:Passo.Jogo) { [string]$script:Passo.Jogo } else { 'chave geral' }) }
        'hardware' { return '', '' }
        'utilitarios' { return '', '' }
    }
    $l = @(Get-AjustesDe $p | Where-Object { $script:Estados[$_.Id] -in 'ligado', 'desligado' })
    if ($l.Count) { return "$(@($l | Where-Object { $script:Estados[$_.Id] -eq 'ligado' }).Count) de $($l.Count)", 'ligados' }
    return '', ''
}
