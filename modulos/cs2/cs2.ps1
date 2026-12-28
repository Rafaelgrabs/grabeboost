# Grabe Boost - frente CS2 (Fase 3). Windows PowerShell 5.1.
# Carregar depois de Motor.ps1 e Catalogo.ps1. Só define funções e dados: não lê nem muda nada no sistema.
# Backup, conferência e desfazer são do motor. Aqui ficam detecção, auditoria, checklist, cache e preset.

# ============================================================ Dados

# Textos do diff visual.
$script:Cs2VideoRotulos = @{
    'setting.mat_vsync'                 = @{ Nome = 'V-Sync'; Valores = @{ '0' = 'Desligado'; '1' = 'Ligado' } }
    'setting.msaa_samples'              = @{ Nome = 'Antisserrilhado MSAA'; Valores = @{ '0' = 'Desligado'; '2' = '2x'; '4' = '4x'; '8' = '8x' } }
    'setting.r_csgo_cmaa_enable'        = @{ Nome = 'Antisserrilhado CMAA2'; Valores = @{ '0' = 'Desligado'; '1' = 'Ligado' } }
    'setting.videocfg_shadow_quality'   = @{ Nome = 'Qualidade das sombras'; Valores = @{ '0' = 'Baixa'; '1' = 'Média'; '2' = 'Alta'; '3' = 'Muito alta' } }
    'setting.videocfg_dynamic_shadows'  = @{ Nome = 'Sombras dinâmicas'; Valores = @{ '0' = 'Só do sol'; '1' = 'Todas' } }
    'setting.videocfg_texture_detail'   = @{ Nome = 'Detalhe de modelos e texturas'; Valores = @{ '0' = 'Baixo'; '1' = 'Médio'; '2' = 'Alto' } }
    'setting.r_texturefilteringquality' = @{ Nome = 'Filtro de textura'; Valores = @{ '0' = 'Bilinear'; '1' = 'Trilinear'; '2' = 'Anisotrópico 2x'; '3' = 'Anisotrópico 4x'; '4' = 'Anisotrópico 8x'; '5' = 'Anisotrópico 16x' } }
    'setting.shaderquality'             = @{ Nome = 'Detalhe de shader'; Valores = @{ '0' = 'Baixo'; '1' = 'Alto' } }
    'setting.videocfg_particle_detail'  = @{ Nome = 'Detalhe de partículas'; Valores = @{ '0' = 'Baixo'; '1' = 'Médio'; '2' = 'Alto'; '3' = 'Muito alto' } }
    'setting.videocfg_ao_detail'        = @{ Nome = 'Oclusão de ambiente'; Valores = @{ '0' = 'Desligada'; '2' = 'Média'; '3' = 'Alta' } }
    'setting.videocfg_hdr_detail'       = @{ Nome = 'HDR'; Valores = @{ '-1' = 'Qualidade'; '3' = 'Desempenho' } }
    'setting.videocfg_fsr_detail'       = @{ Nome = 'FidelityFX (FSR)'; Valores = @{ '0' = 'Desligado' } }
    'setting.r_low_latency'             = @{ Nome = 'NVIDIA Reflex'; Valores = @{ '0' = 'Desligado'; '1' = 'Ligado'; '2' = 'Ligado + Boost' } }
}

# Auditor de Launch Options. Acao: remover = entra na limpeza; avisar = só mostra, nunca remove.
$script:Cs2FlagsConhecidas = @{
    '-high'                       = @{ Valor = $false; Acao = 'remover'; Motivo = 'Pede prioridade Alta para o jogo. Não há ganho comprovado no CS2 e pode tirar tempo de áudio, mouse e anti-cheat.' }
    '-threads'                    = @{ Valor = $true; Acao = 'remover'; Motivo = 'Dica do CS:GO. O CS2 já divide o trabalho entre os núcleos, e fixar um número pode piorar.' }
    '-tickrate'                   = @{ Valor = $true; Acao = 'remover'; Motivo = 'Não faz nada no CS2, que usa sub-tick.' }
    '-d3d9ex'                     = @{ Valor = $false; Acao = 'remover'; Motivo = 'Era do DirectX 9 do CS:GO. O CS2 não usa DirectX 9.' }
    '-novid'                      = @{ Valor = $false; Acao = 'remover'; Motivo = 'Pulava o vídeo de abertura do CS:GO. Jogadores relatam que parou de funcionar no CS2.' }
    '+mat_queue_mode'             = @{ Valor = $true; Acao = 'remover'; Motivo = 'Esse comando não existe mais no CS2.' }
    '+cl_forcepreload'            = @{ Valor = $true; Acao = 'remover'; Motivo = 'Esse comando não existe mais no CS2.' }
    '-allow_third_party_software' = @{ Valor = $false; Acao = 'avisar'; Motivo = 'Deixa outros programas entrarem no jogo e pode afetar seu Fator de Confiança. Tire se você não usa isso para gravar.' }
    '-untrusted'                  = @{ Valor = $false; Acao = 'avisar'; Motivo = 'Desliga o modo confiável e pode afetar seu Fator de Confiança.' }
    '-insecure'                   = @{ Valor = $false; Acao = 'avisar'; Motivo = 'Desliga o VAC: você não entra em servidores protegidos.' }
}

# ============================================================ Acesso ao sistema (trocado nos testes)

function Test-Cs2SteamAberta { return (@(Get-Process -ErrorAction Stop | Where-Object { $_.ProcessName -eq 'steam' }).Count -gt 0) }

function Get-Cs2Cim {
    param([string]$Classe, [string]$Espaco = 'root/cimv2')
    return @(Get-CimInstance -Namespace $Espaco -ClassName $Classe -ErrorAction Stop)
}

# Três leituras da Microsoft sobre a atestação do TPM. Cada uma devolve $null quando não há resposta.
function Get-Cs2TpmEvento {
    # Windows 11 24H2 em diante: a cada inicialização o Windows registra se a atestação deve funcionar.
    $cs2E = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-TPM-WMI'; Id = 1041 } -MaxEvents 1 -ErrorAction SilentlyContinue)
    if ($cs2E.Count -eq 0) { return $null }
    return [pscustomobject]@{ Data = $cs2E[0].TimeCreated; Texto = [string]$cs2E[0].Message }
}

function Get-Cs2TpmFerramenta {
    $cs2Exe = Join-Path ([Environment]::SystemDirectory) 'tpmtool.exe'
    if (-not (Test-Path -LiteralPath $cs2Exe)) { return $null }
    return ((& $cs2Exe getdeviceinformation 2>$null) -join "`n")
}

function Get-Cs2TpmInformacao {
    # Bits de Win32_Tpm::IsReadyInformation, com o que falta para o TPM ficar pronto.
    $cs2T = @(Get-Cs2Cim 'Win32_Tpm' 'root/cimv2/Security/MicrosoftTpm')
    if ($cs2T.Count -eq 0) { return $null }
    $cs2R = Invoke-CimMethod -InputObject $cs2T[0] -MethodName 'IsReadyInformation' -ErrorAction Stop
    if ($null -eq $cs2R.Information) { return $null }
    return [long]$cs2R.Information
}

function Get-Cs2TpmAtestacao {
    # Devolve ok, atencao, falha ou desconhecido. Um "não" de qualquer leitura vence. Só um "sim" claro vira ok.
    $cs2Sim = $false; $cs2Talvez = $false; $cs2Nao = $false
    try {
        $cs2E = Get-Cs2TpmEvento; $cs2Boot = $script:Motor.Pc.Boot
        # Evento de uma inicialização antiga não vale para agora.
        if ($cs2E -and -not ($cs2Boot -and $cs2E.Data -lt ([datetime]$cs2Boot).AddMinutes(-10))) {
            if ($cs2E.Texto -match '(?i)\bnot attestable\b') { $cs2Nao = $true }
            elseif ($cs2E.Texto -match '(?i)\bpossibly attestable\b') { $cs2Talvez = $true }
            elseif ($cs2E.Texto -match '(?i)\battestable\b') { $cs2Sim = $true }
        }
    } catch { Write-Verbose "$_" }
    try {
        $cs2F = [string](Get-Cs2TpmFerramenta)
        if ($cs2F -match '(?im)^\W*(Ready For|Is Capable For) Attestation\s*:\s*False\b') { $cs2Nao = $true }
        elseif ($cs2F -match '(?im)^\W*Ready For Attestation\s*:\s*True\b') { $cs2Sim = $true }
    } catch { Write-Verbose "$_" }
    try {
        $cs2B = Get-Cs2TpmInformacao
        if ($null -ne $cs2B -and ($cs2B -band 0x01000000)) { $cs2Nao = $true }   # falha conhecida que afeta a atestação
        elseif ($null -ne $cs2B -and ($cs2B -band 0x000C0000)) { $cs2Talvez = $true }   # sem certificado EK ou sem registro de inicialização
    } catch { Write-Verbose "$_" }
    if ($cs2Nao) { return 'falha' }
    if ($cs2Talvez) { return 'atencao' }
    if ($cs2Sim) { return 'ok' }
    return 'desconhecido'
}

function Get-Cs2TcpModelos {
    return @(Get-NetTCPSetting -ErrorAction Stop |
            Where-Object { $_.SettingName -ne 'Automatic' } |
            ForEach-Object { [pscustomobject]@{ Nome = [string]$_.SettingName; Provedor = [string]$_.CongestionProvider } })
}

function Test-Cs2GameBarInstalada {
    # Pelo SID do dono do PC: o app pode estar elevado com outra conta.
    return (@(Get-AppxPackage -Name 'Microsoft.XboxGamingOverlay' -User $script:Motor.Sid -ErrorAction Stop).Count -gt 0)
}

function Get-Cs2MonitorHz {
    # Hz atual e o máximo que o monitor principal aceita na resolução atual da área de trabalho.
    if (-not ('GrabeBoostCs2.Tela' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace GrabeBoostCs2 {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public ushort dmSpecVersion; public ushort dmDriverVersion; public ushort dmSize; public ushort dmDriverExtra;
        public uint dmFields; public int dmPositionX; public int dmPositionY;
        public uint dmDisplayOrientation; public uint dmDisplayFixedOutput;
        public short dmColor; public short dmDuplex; public short dmYResolution; public short dmTTOption; public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public ushort dmLogPixels; public uint dmBitsPerPel; public uint dmPelsWidth; public uint dmPelsHeight;
        public uint dmDisplayFlags; public uint dmDisplayFrequency;
        public uint dmICMMethod; public uint dmICMIntent; public uint dmMediaType; public uint dmDitherType;
        public uint dmReserved1; public uint dmReserved2; public uint dmPanningWidth; public uint dmPanningHeight;
    }
    public static class Tela {
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        static extern bool EnumDisplaySettingsW(string device, int mode, ref DEVMODE dm);
        static DEVMODE Novo() { DEVMODE d = new DEVMODE(); d.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE)); return d; }
        public static int[] Ler() {
            DEVMODE atual = Novo();
            if (!EnumDisplaySettingsW(null, -1, ref atual)) throw new InvalidOperationException("O Windows não informou o modo do monitor.");
            uint maior = atual.dmDisplayFrequency;
            DEVMODE m = Novo();
            for (int i = 0; EnumDisplaySettingsW(null, i, ref m); i++) {
                if (m.dmPelsWidth == atual.dmPelsWidth && m.dmPelsHeight == atual.dmPelsHeight && m.dmDisplayFrequency > maior) maior = m.dmDisplayFrequency;
            }
            return new int[] { (int)atual.dmDisplayFrequency, (int)maior, (int)atual.dmPelsWidth, (int)atual.dmPelsHeight };
        }
    }
}
'@
    }
    $cs2Modo = [GrabeBoostCs2.Tela]::Ler()
    return [pscustomobject]@{ Atual = $cs2Modo[0]; Maximo = $cs2Modo[1]; Largura = $cs2Modo[2]; Altura = $cs2Modo[3] }
}

# ============================================================ Leitura e edição de arquivos VDF (Steam)

function Read-Cs2Texto {
    # Lê em UTF-8 estrito. Se houver byte inválido, dá erro em vez de estragar o arquivo ao regravar.
    param([string]$Caminho)
    $cs2Bytes = [IO.File]::ReadAllBytes($Caminho)
    $cs2Bom = ($cs2Bytes.Length -ge 3 -and $cs2Bytes[0] -eq 0xEF -and $cs2Bytes[1] -eq 0xBB -and $cs2Bytes[2] -eq 0xBF)
    $cs2Pulo = 0
    if ($cs2Bom) { $cs2Pulo = 3 }
    $cs2Utf8 = New-Object Text.UTF8Encoding($false, $true)
    return [pscustomobject]@{
        Texto = $cs2Utf8.GetString($cs2Bytes, $cs2Pulo, $cs2Bytes.Length - $cs2Pulo)
        Bom   = $cs2Bom
    }
}

function Write-Cs2Texto {
    # Grava num arquivo temporário ao lado, troca de uma vez e confere o resultado.
    param([string]$Caminho, [string]$Texto, [bool]$Bom)
    $cs2Temp = $Caminho + '.grabeboost.tmp'
    $cs2Atributos = [IO.File]::GetAttributes($Caminho)
    $cs2SoLeitura = (($cs2Atributos -band [IO.FileAttributes]::ReadOnly) -ne 0)
    try {
        [IO.File]::WriteAllText($cs2Temp, $Texto, (New-Object Text.UTF8Encoding($Bom)))
        if ($cs2SoLeitura) { [IO.File]::SetAttributes($Caminho, ($cs2Atributos -band (-bnot [IO.FileAttributes]::ReadOnly))) }
        [IO.File]::Replace($cs2Temp, $Caminho, [NullString]::Value)
    }
    finally {
        if ([IO.File]::Exists($cs2Temp)) { [IO.File]::Delete($cs2Temp) }
        if ($cs2SoLeitura) { [IO.File]::SetAttributes($Caminho, $cs2Atributos) }
    }
    if ((Read-Cs2Texto $Caminho).Texto -cne $Texto) { throw "A gravação não foi confirmada em: $Caminho" }
}

function ConvertFrom-Cs2VdfTexto {
    param([string]$Bruto)
    return [regex]::Replace($Bruto, '\\(.)', {
            param($m)
            switch -CaseSensitive ($m.Groups[1].Value) { 'n' { "`n" } 't' { "`t" } default { $_ } }
        })
}

function ConvertTo-Cs2VdfTexto {
    param([string]$Valor)
    return $Valor.Replace('\', '\\').Replace('"', '\"').Replace("`n", '\n').Replace("`t", '\t')
}

# O localconfig.vdf real leva segundos para interpretar no 5.1. Guarda os últimos arquivos lidos: só relê se o texto mudou.
$script:Cs2VdfCache = New-Object 'Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal)
function Get-Cs2Vdf {
    param([string]$Texto)
    $cs2Pronto = $null
    if ($script:Cs2VdfCache.TryGetValue($Texto, [ref]$cs2Pronto)) { return $cs2Pronto }
    $cs2Pronto = ConvertFrom-Cs2Vdf $Texto
    if ($script:Cs2VdfCache.Count -ge 16) { $script:Cs2VdfCache.Clear() }
    $script:Cs2VdfCache[$Texto] = $cs2Pronto
    return $cs2Pronto
}

function ConvertFrom-Cs2Vdf {
    # Devolve Valores e Blocos, por caminho sem a raiz ("Software/Valve/..."). Guarda a posição
    # de cada valor, para editar só aquele trecho e manter o resto do arquivo idêntico.
    param([string]$Texto)
    $cs2Valores = New-Object 'Collections.Generic.Dictionary[string,object]' ([StringComparer]::OrdinalIgnoreCase)
    $cs2Blocos = New-Object 'Collections.Generic.Dictionary[string,object]' ([StringComparer]::OrdinalIgnoreCase)
    $cs2Pilha = New-Object 'Collections.Generic.List[string]'
    $cs2Chave = $null
    $cs2TemRaiz = $false
    $cs2Regex = New-Object regex('//[^\r\n]*|"((?:[^"\\]|\\[\s\S])*)"|[{}]|\[[^\]\r\n]*\]|[^\s{}"]+')
    $cs2Fim = 0
    foreach ($cs2T in $cs2Regex.Matches($Texto)) {
        if ($Texto.Substring($cs2Fim, $cs2T.Index - $cs2Fim).Trim() -ne '') { throw 'Arquivo VDF inválido: aspas sem par.' }
        $cs2Fim = $cs2T.Index + $cs2T.Length
        $cs2V = $cs2T.Value
        if ($cs2V.StartsWith('//') -or $cs2V.StartsWith('[')) { continue }
        if ($cs2V -eq '{') {
            if ($null -eq $cs2Chave) { throw 'Arquivo VDF inválido: bloco sem nome.' }
            $cs2Pilha.Add($cs2Chave)
            $cs2Chave = $null
            $cs2TemRaiz = $true
            $cs2Nome = (@($cs2Pilha) | Select-Object -Skip 1) -join '/'
            if (-not $cs2Blocos.ContainsKey($cs2Nome)) { $cs2Blocos[$cs2Nome] = $cs2Fim }
            continue
        }
        if ($cs2V -eq '}') {
            if ($null -ne $cs2Chave -or $cs2Pilha.Count -eq 0) { throw 'Arquivo VDF inválido: chave fechada fora do lugar.' }
            $cs2Pilha.RemoveAt($cs2Pilha.Count - 1)
            continue
        }
        $cs2ComAspas = $cs2T.Groups[1].Success
        $cs2Bruto = $cs2V
        $cs2Inicio = $cs2T.Index
        if ($cs2ComAspas) { $cs2Bruto = $cs2T.Groups[1].Value; $cs2Inicio++ }
        if ($null -eq $cs2Chave) { $cs2Chave = ConvertFrom-Cs2VdfTexto $cs2Bruto; continue }
        $cs2Partes = @(@($cs2Pilha) | Select-Object -Skip 1) + $cs2Chave
        $cs2Nome = $cs2Partes -join '/'
        if ($cs2Valores.ContainsKey($cs2Nome)) { $cs2Valores[$cs2Nome].Repetido = $true }
        else {
            $cs2Valores[$cs2Nome] = [pscustomobject]@{
                Valor = (ConvertFrom-Cs2VdfTexto $cs2Bruto); Bruto = $cs2Bruto
                Inicio = $cs2Inicio; Tamanho = $cs2Bruto.Length; Aspas = $cs2ComAspas; Repetido = $false
            }
        }
        $cs2Chave = $null
    }
    if ($Texto.Substring($cs2Fim).Trim() -ne '' -or $cs2Pilha.Count -ne 0 -or $null -ne $cs2Chave -or -not $cs2TemRaiz) {
        throw 'Arquivo VDF inválido ou incompleto.'
    }
    return [pscustomobject]@{ Valores = $cs2Valores; Blocos = $cs2Blocos }
}

function Edit-Cs2VdfTexto {
    # Mudancas: caminho -> texto bruto (já com os escapes do VDF). Chave ausente é criada no bloco pai.
    param([string]$Texto, [Collections.IDictionary]$Mudancas)
    $cs2Vdf = Get-Cs2Vdf $Texto
    $cs2Edicoes = @()
    foreach ($cs2Nome in @($Mudancas.Keys)) {
        $cs2Bruto = [string]$Mudancas[$cs2Nome]
        if ($cs2Vdf.Valores.ContainsKey($cs2Nome)) {
            $cs2E = $cs2Vdf.Valores[$cs2Nome]
            if ($cs2E.Repetido) { throw "A chave $cs2Nome aparece mais de uma vez; não vou adivinhar qual vale." }
            if (-not $cs2E.Aspas) { $cs2Bruto = '"' + $cs2Bruto + '"' }
            $cs2Edicoes += [pscustomobject]@{ Inicio = $cs2E.Inicio; Tamanho = $cs2E.Tamanho; Novo = $cs2Bruto }
            continue
        }
        $cs2Corte = $cs2Nome.LastIndexOf('/')
        $cs2Pai = ''
        if ($cs2Corte -ge 0) { $cs2Pai = $cs2Nome.Substring(0, $cs2Corte) }
        if (-not $cs2Vdf.Blocos.ContainsKey($cs2Pai)) { throw "O bloco $cs2Pai não existe mais no arquivo." }
        $cs2Quebra = "`n"
        if ($Texto.Contains("`r`n")) { $cs2Quebra = "`r`n" }
        $cs2Nivel = 1
        if ($cs2Pai -ne '') { $cs2Nivel = $cs2Pai.Split('/').Count + 1 }
        $cs2Linha = $cs2Quebra + ("`t" * $cs2Nivel) + '"' + $cs2Nome.Substring($cs2Corte + 1) + '"' + "`t`t" + '"' + $cs2Bruto + '"'
        $cs2Edicoes += [pscustomobject]@{ Inicio = $cs2Vdf.Blocos[$cs2Pai]; Tamanho = 0; Novo = $cs2Linha }
    }
    foreach ($cs2E in @($cs2Edicoes | Sort-Object Inicio -Descending)) {
        $Texto = $Texto.Remove($cs2E.Inicio, $cs2E.Tamanho).Insert($cs2E.Inicio, $cs2E.Novo)
    }
    return $Texto
}

# ============================================================ Detector de CS2 e contas Steam

function Get-Cs2PastaSteam {
    $cs2Candidatas = @(
        (Read-Reg 'HKCU:\Software\Valve\Steam' 'SteamPath'),
        (Read-Reg 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam' 'InstallPath'),
        (Read-Reg 'HKLM:\SOFTWARE\Valve\Steam' 'InstallPath')
    )
    foreach ($cs2P in $cs2Candidatas) {
        if ([string]::IsNullOrWhiteSpace($cs2P)) { continue }
        if ([IO.Directory]::Exists($cs2P)) { return [IO.Path]::GetFullPath($cs2P) }
    }
    return $null
}

function Get-Cs2Bibliotecas {
    param([string]$Steam)
    $cs2Lista = @($Steam)
    $cs2Arquivo = [IO.Path]::Combine($Steam, 'steamapps', 'libraryfolders.vdf')
    if ([IO.File]::Exists($cs2Arquivo)) {
        $cs2Vdf = Get-Cs2Vdf (Read-Cs2Texto $cs2Arquivo).Texto
        foreach ($cs2Nome in @($cs2Vdf.Valores.Keys)) {
            # Formato atual "0/path"; no formato antigo o caminho era o próprio valor de "1".
            if ($cs2Nome -match '^\d+(/path)?$') {
                $cs2P = $cs2Vdf.Valores[$cs2Nome].Valor
                if ([IO.Directory]::Exists($cs2P)) { $cs2Lista += [IO.Path]::GetFullPath($cs2P) }
            }
        }
    }
    return @($cs2Lista | Sort-Object -Unique)
}

function Get-Cs2Instalacao {
    param([string]$Steam)
    foreach ($cs2Bib in @(Get-Cs2Bibliotecas $Steam)) {
        $cs2Manifesto = [IO.Path]::Combine($cs2Bib, 'steamapps', 'appmanifest_730.acf')
        if (-not [IO.File]::Exists($cs2Manifesto)) { continue }
        $cs2Pasta = 'Counter-Strike Global Offensive'
        $cs2Vdf = Get-Cs2Vdf (Read-Cs2Texto $cs2Manifesto).Texto
        if ($cs2Vdf.Valores.ContainsKey('installdir')) { $cs2Pasta = $cs2Vdf.Valores['installdir'].Valor }
        $cs2Exe = [IO.Path]::Combine($cs2Bib, 'steamapps', 'common', $cs2Pasta, 'game', 'bin', 'win64', 'cs2.exe')
        if ([IO.File]::Exists($cs2Exe)) { return [pscustomobject]@{ Exe = $cs2Exe; Biblioteca = $cs2Bib } }
    }
    return $null
}

function Get-Cs2Contas {
    param([string]$Steam = (Get-Cs2PastaSteam))
    if (-not $Steam) { return @() }
    $cs2Userdata = [IO.Path]::Combine($Steam, 'userdata')
    if (-not [IO.Directory]::Exists($cs2Userdata)) { return @() }

    $cs2Nomes = @{}
    $cs2Recente = ''
    $cs2Login = [IO.Path]::Combine($Steam, 'config', 'loginusers.vdf')
    if ([IO.File]::Exists($cs2Login)) {
        try {
            $cs2Vdf = Get-Cs2Vdf (Read-Cs2Texto $cs2Login).Texto
            foreach ($cs2Nome in @($cs2Vdf.Valores.Keys)) {
                if ($cs2Nome -notmatch '^(\d{17})/(PersonaName|MostRecent)$') { continue }
                $cs2Campo = $Matches[2]
                $cs2Id = [string]([int64]$Matches[1] - 76561197960265728)
                if ($cs2Campo -eq 'PersonaName') { $cs2Nomes[$cs2Id] = $cs2Vdf.Valores[$cs2Nome].Valor }
                elseif ($cs2Vdf.Valores[$cs2Nome].Valor -eq '1') { $cs2Recente = $cs2Id }
            }
        }
        catch { Write-Verbose "loginusers.vdf ilegível: $_" }
    }
    $cs2Ativa = [string](Read-Reg 'HKCU:\Software\Valve\Steam\ActiveProcess' 'ActiveUser')
    if ($cs2Ativa -and $cs2Ativa -ne '0') { $cs2Recente = $cs2Ativa }

    $cs2Contas = foreach ($cs2Dir in [IO.Directory]::GetDirectories($cs2Userdata)) {
        $cs2Id = [IO.Path]::GetFileName($cs2Dir)
        if ($cs2Id -notmatch '^[1-9]\d*$') { continue }
        $cs2Local = [IO.Path]::Combine($cs2Dir, 'config', 'localconfig.vdf')
        $cs2Video = [IO.Path]::Combine($cs2Dir, '730', 'local', 'cfg', 'cs2_video.txt')
        $cs2Persona = $cs2Nomes[$cs2Id]
        if (-not $cs2Persona -and [IO.File]::Exists($cs2Local)) {
            try {
                $cs2Vdf = Get-Cs2Vdf (Read-Cs2Texto $cs2Local).Texto
                if ($cs2Vdf.Valores.ContainsKey('friends/PersonaName')) { $cs2Persona = $cs2Vdf.Valores['friends/PersonaName'].Valor }
            }
            catch { Write-Verbose "localconfig.vdf ilegível na conta ${cs2Id}: $_" }
        }
        if (-not $cs2Persona) { $cs2Persona = "Conta $cs2Id" }
        [pscustomobject]@{
            Id          = $cs2Id
            PersonaName = $cs2Persona
            Recente     = ($cs2Id -eq $cs2Recente)
            TemCs2      = [IO.Directory]::Exists([IO.Path]::Combine($cs2Dir, '730', 'local', 'cfg'))
            Video       = $cs2Video
            TemVideo    = [IO.File]::Exists($cs2Video)
            LocalConfig = $cs2Local
        }
    }
    return @($cs2Contas | Sort-Object @{ Expression = 'Recente'; Descending = $true }, @{ Expression = 'TemCs2'; Descending = $true }, PersonaName)
}

function Get-Cs2Deteccao {
    # Tudo que a tela do CS2 precisa numa chamada só. Conta = Id da conta em uso, ou $null se for preciso escolher.
    $cs2Steam = Get-Cs2PastaSteam
    $cs2Inst = $null
    $cs2Lista = @()
    $cs2Conta = $null
    if ($cs2Steam) {
        $cs2Inst = Get-Cs2Instalacao $cs2Steam
        $cs2Lista = @(Get-Cs2Contas $cs2Steam)
        try { $cs2Conta = (Get-Cs2ContaAlvo).Id } catch { Write-Verbose "$_" }
    }
    return [pscustomobject]@{
        Steam       = $cs2Steam
        Instalado   = ($null -ne $cs2Inst)
        Exe         = $(if ($cs2Inst) { $cs2Inst.Exe })
        Biblioteca  = $(if ($cs2Inst) { $cs2Inst.Biblioteca })
        Cs2Aberto   = (Test-Cs2Aberto)
        SteamAberta = (Test-Cs2SteamAberta)
        Contas      = $cs2Lista
        Conta       = $cs2Conta
    }
}

# Conta escolhida na tela nesta execução. Vazio = automática.
$script:Cs2ContaEscolhida = ''

function Set-Cs2Conta {
    # O motor grava no arquivo apontado por Motor.VideoCs2; trocar de conta troca esse arquivo.
    param([string]$Id)
    $cs2C = @(Get-Cs2Contas | Where-Object { $_.Id -eq $Id })
    if ($cs2C.Count -eq 0) { throw "Conta Steam não encontrada: $Id" }
    $script:Cs2ContaEscolhida = $Id
    $script:Motor.VideoCs2 = $(if ($cs2C[0].TemVideo) { $cs2C[0].Video } else { $null })
}

function Get-Cs2ContaAlvo {
    # Ordem: a escolhida na tela, a dona do cs2_video.txt que o motor está usando, a última que entrou na Steam.
    $cs2Lista = @(Get-Cs2Contas)
    if ($cs2Lista.Count -eq 0) { throw 'Nenhuma conta Steam encontrada neste PC.' }
    $cs2Id = $script:Cs2ContaEscolhida
    if (-not $cs2Id -and (([string]$script:Motor.VideoCs2) -replace '\\', '/') -match '/userdata/(\d+)/730/') { $cs2Id = $Matches[1] }
    if ($cs2Id) { $cs2Lista = @($cs2Lista | Where-Object { $_.Id -eq $cs2Id }) }
    elseif ($cs2Lista.Count -gt 1) { $cs2Lista = @($cs2Lista | Where-Object { $_.Recente }) }
    if ($cs2Lista.Count -eq 0) { throw 'Não deu para saber qual é a sua conta Steam. Escolha a conta na página CS2.' }
    return $cs2Lista[0]
}

# ============================================================ cs2_video.txt

function Test-Cs2TemOpcoes {
    # O preset só fica disponível se o arquivo tiver todas as opções dele (o motor não cria opção que falta).
    param([string]$Id)
    if (-not $script:Motor.VideoCs2 -or -not [IO.File]::Exists($script:Motor.VideoCs2)) { return $false }
    foreach ($cs2O in @(Expand-Ops (Find-Ajuste $Id))) { if ($null -eq (Read-Op $cs2O)) { return $false } }
    return $true
}

function Get-Cs2VideoDiff {
    # Uma linha por opção do ajuste, para mostrar antes de aplicar. Mudou = $false quando já está certo.
    param([string]$Id)
    foreach ($cs2O in @(Expand-Ops (Find-Ajuste $Id))) {
        $cs2Antes = Read-Op $cs2O
        $cs2Certo = Test-Op $cs2O
        $cs2Depois = $(if ($cs2Certo) { $cs2Antes } else { [string]$cs2O.V })
        [pscustomobject]@{
            Chave = $cs2O.N; Nome = $script:Cs2VideoRotulos[$cs2O.N].Nome
            Antes = (Get-Cs2VideoTexto $cs2O.N $cs2Antes); Depois = (Get-Cs2VideoTexto $cs2O.N $cs2Depois); Mudou = (-not $cs2Certo)
        }
    }
}

function Get-Cs2VideoTexto {
    param([string]$Nome, [string]$Valor)
    $cs2R = $script:Cs2VideoRotulos[$Nome]
    if ($cs2R -and $cs2R.Valores.ContainsKey($Valor)) { return $cs2R.Valores[$Valor] }
    if ($Nome -eq 'setting.videocfg_fsr_detail') { return "Ligado (nível $Valor)" }
    return $Valor
}

function Get-Cs2VideoAvisos {
    'Resolução, proporção, Hz e modo de tela não mudam.'
    'Se você joga com G-Sync e V-Sync ligados de propósito, este preset desliga o V-Sync do jogo.'
}

function Undo-Cs2Video {
    # Botão "Restaurar vídeo": desfaz tudo que o Grabe Boost mudou no cs2_video.txt, do mais novo para o mais antigo.
    $cs2B = Read-Backup
    $cs2Ids = @(foreach ($cs2K in $cs2B.Keys) { if (@($cs2B[$cs2K].ops | Where-Object { $_.chave -like 'Cs2|*' }).Count) { $cs2K } })
    if ($cs2Ids.Count -eq 0) { return 'O Grabe Boost não tem nenhuma mudança sua de vídeo para desfazer.' }
    [array]::Reverse($cs2Ids)
    $cs2Feitos = @()
    foreach ($cs2K in $cs2Ids) {
        $cs2A = Find-Ajuste $cs2K
        if (-not $cs2A) { throw "O ajuste $cs2K está no backup, mas não existe mais no app." }
        Disable-Ajuste $cs2A
        $cs2Feitos += $cs2A.Nome
    }
    return "Vídeo do CS2 de volta ao que era. Desfeito: $($cs2Feitos -join ', ')."
}

# ============================================================ Launch Options

function Get-Cs2LaunchAuditoria {
    # Analisa o texto das Launch Options. Limpo mantém todo o resto igual, inclusive aspas e %command%.
    param([string]$Texto)
    $cs2Tokens = @([regex]::Matches($Texto, '(?:"[^"]*"?|[^\s"])+'))
    $cs2Achados = @()
    $cs2Cortes = @()
    for ($cs2N = 0; $cs2N -lt $cs2Tokens.Count; $cs2N++) {
        $cs2T = $cs2Tokens[$cs2N]
        $cs2Flag = $script:Cs2FlagsConhecidas[$cs2T.Value]
        if ($null -eq $cs2Flag) { continue }
        $cs2Fim = $cs2T.Index + $cs2T.Length
        if ($cs2Flag.Valor -and ($cs2N + 1) -lt $cs2Tokens.Count -and $cs2Tokens[$cs2N + 1].Value -match '^"?-?\d+"?$') {
            $cs2N++
            $cs2Fim = $cs2Tokens[$cs2N].Index + $cs2Tokens[$cs2N].Length
        }
        $cs2Achados += [pscustomobject]@{
            Trecho = $Texto.Substring($cs2T.Index, $cs2Fim - $cs2T.Index); Acao = $cs2Flag.Acao; Motivo = $cs2Flag.Motivo
        }
        if ($cs2Flag.Acao -eq 'remover') { $cs2Cortes += , @($cs2T.Index, $cs2Fim) }
    }
    $cs2Limpo = $Texto
    for ($cs2N = $cs2Cortes.Count - 1; $cs2N -ge 0; $cs2N--) {
        $cs2De = $cs2Cortes[$cs2N][0]
        $cs2Ate = $cs2Cortes[$cs2N][1]
        while ($cs2Ate -lt $cs2Limpo.Length -and [char]::IsWhiteSpace($cs2Limpo[$cs2Ate])) { $cs2Ate++ }
        $cs2Limpo = $cs2Limpo.Remove($cs2De, $cs2Ate - $cs2De)
    }
    if ($cs2Cortes.Count -gt 0) { $cs2Limpo = $cs2Limpo.TrimEnd() }
    return [pscustomobject]@{
        Atual = $Texto; Limpo = $cs2Limpo; Achados = $cs2Achados; PrecisaLimpar = ($cs2Cortes.Count -gt 0)
    }
}

$script:Cs2ChaveLaunch = 'Software/Valve/Steam/apps/730/LaunchOptions'

function Get-Cs2LaunchBruto {
    # Texto como está no arquivo. $null quando a conta não tem Launch Options para o CS2.
    param([string]$Arquivo)
    if (-not [IO.File]::Exists($Arquivo)) { throw 'As configurações desta conta Steam não foram encontradas.' }
    $cs2Vdf = Get-Cs2Vdf (Read-Cs2Texto $Arquivo).Texto
    if (-not $cs2Vdf.Valores.ContainsKey($script:Cs2ChaveLaunch)) { return $null }
    return $cs2Vdf.Valores[$script:Cs2ChaveLaunch].Bruto
}

function Get-Cs2LaunchOptions {
    # Auditoria da conta em uso, para a tela e o checklist.
    $cs2Bruto = Get-Cs2LaunchBruto (Get-Cs2ContaAlvo).LocalConfig
    if ($null -eq $cs2Bruto) { return (Get-Cs2LaunchAuditoria '') }
    return (Get-Cs2LaunchAuditoria (ConvertFrom-Cs2VdfTexto $cs2Bruto))
}

function Read-Cs2LaunchOp {
    # 'limpas', ou a conta e o texto exato. A conta vai junto para o desfazer nunca gravar na conta errada.
    $cs2Conta = Get-Cs2ContaAlvo
    if (-not (Get-Cs2LaunchOptions).PrecisaLimpar) { return 'limpas' }
    return (ConvertTo-Json ([ordered]@{ conta = $cs2Conta.Id; bruto = [string](Get-Cs2LaunchBruto $cs2Conta.LocalConfig) }) -Compress)
}

function Write-Cs2LaunchOp {
    param([string]$Valor)
    if (Test-Cs2Aberto) { throw 'Feche o CS2 antes de mudar isto.' }
    if (Test-Cs2SteamAberta) { throw 'Feche a Steam antes (Steam > Sair). Com ela aberta, a mudança seria perdida.' }
    if ($Valor -eq 'limpas') {
        $cs2Conta = Get-Cs2ContaAlvo
        $cs2Guardado = (Read-Backup)['cs2-launch-options']
        if ($cs2Guardado -and $cs2Guardado.ops[0].valor -like '{*') {
            # O motor guarda um original só. Limpar uma segunda conta perderia as opções dela.
            $cs2Dona = (ConvertFrom-Json $cs2Guardado.ops[0].valor).conta
            if ($cs2Dona -ne $cs2Conta.Id) { throw 'Este ajuste já está ligado em outra conta Steam. Desfaça lá antes de usar nesta.' }
        }
        $cs2Novo = ConvertTo-Cs2VdfTexto (Get-Cs2LaunchOptions).Limpo
    }
    else {
        $cs2E = ConvertFrom-Json $Valor
        $cs2Conta = @(Get-Cs2Contas | Where-Object { $_.Id -eq $cs2E.conta })[0]
        if (-not $cs2Conta) { throw 'A conta Steam em que isto foi mudado não está mais neste PC.' }
        $cs2Novo = [string]$cs2E.bruto
    }
    $cs2Lido = Read-Cs2Texto $cs2Conta.LocalConfig
    $cs2Texto = Edit-Cs2VdfTexto $cs2Lido.Texto @{ $script:Cs2ChaveLaunch = $cs2Novo }
    if ($cs2Texto -cne $cs2Lido.Texto) { Write-Cs2Texto $cs2Conta.LocalConfig $cs2Texto $cs2Lido.Bom }
}

# ============================================================ Shader cache

function Get-Cs2CachePastas {
    $cs2L = $script:Motor.Local
    [IO.Path]::Combine($cs2L, 'D3DSCache')
    foreach ($cs2S in 'DXCache', 'GLCache') { [IO.Path]::Combine($cs2L, 'NVIDIA', $cs2S) }
    foreach ($cs2S in 'DxCache', 'DxcCache', 'VkCache') { [IO.Path]::Combine($cs2L, 'AMD', $cs2S) }
    # Local usado pelos drivers NVIDIA mais novos.
    [IO.Path]::Combine($script:Motor.Perfil, 'AppData', 'LocalLow', 'NVIDIA', 'PerDriverVersion', 'DXCache')
    if ($env:ProgramData) { [IO.Path]::Combine($env:ProgramData, 'NVIDIA Corporation', 'NV_Cache') }
    $cs2Steam = Get-Cs2PastaSteam
    if ($cs2Steam) { foreach ($cs2Bib in @(Get-Cs2Bibliotecas $cs2Steam)) { [IO.Path]::Combine($cs2Bib, 'steamapps', 'shadercache', '730') } }
}

function Format-Cs2Tamanho {
    param([int64]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N1} GB' -f ($Bytes / 1GB)) }
    return ('{0:N0} MB' -f ($Bytes / 1MB))
}

function Measure-Cs2Shader {
    $cs2Soma = [int64]0
    foreach ($cs2P in @(Get-Cs2CachePastas)) { foreach ($cs2A in @(Get-ArquivosLimpeza $cs2P 0)) { if ($cs2A) { $cs2Soma += $cs2A.Length } } }
    return $cs2Soma
}

function Clear-Cs2Shader {
    # Get-ArquivosLimpeza é do motor e não entra em atalhos de pasta. Arquivo em uso é pulado e contado.
    if (Test-Cs2Aberto) { throw 'Feche o CS2 antes de limpar o cache.' }
    $cs2Soma = [int64]0
    $cs2Presos = 0
    foreach ($cs2P in @(Get-Cs2CachePastas)) {
        foreach ($cs2A in @(Get-ArquivosLimpeza $cs2P 0)) {
            if (-not $cs2A) { continue }
            $cs2Tam = $cs2A.Length
            try { $cs2A.Delete(); $cs2Soma += $cs2Tam } catch { $cs2Presos++ }
        }
    }
    return [pscustomobject]@{ Bytes = $cs2Soma; Presos = $cs2Presos }
}

# ============================================================ Checklist "Pronto para CS2 / FACEIT"

function Test-Cs2X3dDuplo {
    # Ryzen X3D com dois CCDs, que dependem da Game Bar para usar o cache 3D no jogo.
    param([string]$Cpu)
    return ($Cpu -match '\b(7900X3D|7950X3D|9900X3D|9950X3D2?|7945HX3D|9955HX3D)\b')
}

function Get-Cs2Cpu {
    return [string](@(Get-Cs2Cim 'Win32_Processor')[0].Name)
}

$script:Cs2ChecklistItens = @(
    @{ Id = 'tpm'; Nome = 'TPM 2.0'; Ler = {
            $cs2Tpm = @(Get-Cs2Cim 'Win32_Tpm' 'root/cimv2/Security/MicrosoftTpm')
            if ($cs2Tpm.Count -eq 0) { return @('falha', 'Nenhum TPM ativo. Ligue o fTPM (AMD) ou PTT (Intel) na BIOS. O FACEIT exige.') }
            if (-not $cs2Tpm[0].IsEnabled_InitialValue) { return @('falha', 'O TPM existe, mas está desligado. Ligue na BIOS.') }
            if ([string]$cs2Tpm[0].SpecVersion -notmatch '^2\.0') { return @('falha', "O TPM é da versão $($cs2Tpm[0].SpecVersion). O FACEIT exige a 2.0.") }
            return @('ok', 'TPM 2.0 ligado.')
        }
    }
    @{ Id = 'tpm-atestacao'; Nome = 'Atestação do TPM'; Ler = {
            $cs2Tpm = @(Get-Cs2Cim 'Win32_Tpm' 'root/cimv2/Security/MicrosoftTpm')
            if ($cs2Tpm.Count -eq 0) { return @('falha', 'Sem TPM ativo, não há atestação. O FACEIT exige.') }
            $cs2V = [string]$cs2Tpm[0].ManufacturerVersion
            $cs2Fw = ''
            if ($cs2V -and $cs2V -ne 'Not Supported') { $cs2Fw = " Firmware do TPM: $cs2V." }
            # O suporte do FACEIT cita os TPM da AMD com versão 3.*.0.* como caso resolvido por BIOS nova.
            $cs2Dica = 'Atualize a BIOS pelo site do fabricante da placa-mãe.'
            if ($cs2V -match '^3\.\d+\.0\.') { $cs2Dica = 'O FACEIT diz que esta versão de firmware da AMD costuma se resolver com uma BIOS mais nova.' }
            switch (Get-Cs2TpmAtestacao) {
                'ok' { return @('ok', "O Windows diz que o TPM está pronto para atestação.$cs2Fw") }
                'falha' { return @('falha', "O TPM não está pronto para atestação, e o FACEIT pode recusar a entrada. $cs2Dica$cs2Fw") }
                'atencao' { return @('atencao', "O Windows achou um problema que pode atrapalhar a atestação. Reinicie o PC. Se continuar: $cs2Dica$cs2Fw") }
            }
            return @('desconhecido', "O Windows não deu uma resposta clara. Veja em Segurança do Windows > Segurança do dispositivo > Detalhes do processador de segurança, na linha Atestado.$cs2Fw")
        }
    }
    @{ Id = 'secure-boot'; Nome = 'Secure Boot'; Ler = {
            $cs2V = Read-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' 'UEFISecureBootEnabled'
            if ($null -eq $cs2V) { return @('desconhecido', 'O Windows não informou. Isso costuma indicar boot no modo antigo (Legacy/CSM).') }
            if ([int]$cs2V -eq 1) { return @('ok', 'Secure Boot ligado.') }
            return @('falha', 'Secure Boot desligado. Ligue na BIOS. O FACEIT exige.')
        }
    }
    @{ Id = 'vbs-iommu'; Nome = 'VBS e IOMMU'; Ler = {
            $cs2G = @(Get-Cs2Cim 'Win32_DeviceGuard' 'root/Microsoft/Windows/DeviceGuard')
            if ($cs2G.Count -eq 0) { return @('desconhecido', 'O Windows não informou.') }
            $cs2Vbs = ([int]$cs2G[0].VirtualizationBasedSecurityStatus -eq 2)
            $cs2Dma = (@($cs2G[0].AvailableSecurityProperties) -contains 3)
            if ($cs2Vbs -and $cs2Dma) { return @('ok', 'VBS em execução e proteção de DMA (IOMMU) disponível.') }
            $cs2Falta = @()
            if (-not $cs2Vbs) { $cs2Falta += 'VBS não está em execução' }
            if (-not $cs2Dma) { $cs2Falta += 'IOMMU não foi detectado' }
            return @('atencao', (($cs2Falta -join ' e ') + '. O FACEIT está cobrando isso aos poucos; se ele pedir, ligue SVM/VT-x e IOMMU na BIOS.'))
        }
    }
    @{ Id = 'hvci'; Nome = 'Integridade da Memória (HVCI)'; Ler = {
            $cs2G = @(Get-Cs2Cim 'Win32_DeviceGuard' 'root/Microsoft/Windows/DeviceGuard')
            if ($cs2G.Count -eq 0) { return @('desconhecido', 'O Windows não informou.') }
            if (@($cs2G[0].SecurityServicesRunning) -contains 2) { return @('ok', 'Ligada.') }
            return @('atencao', 'Desligada. O FACEIT não lista isso como exigência, mas ligar protege mais o PC e ativa o VBS.')
        }
    }
    @{ Id = 'windows'; Nome = 'Versão do Windows'; Ler = {
            $cs2Build = [int](Read-Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'CurrentBuildNumber')
            if ($cs2Build -ge 22000) { return @('ok', "Windows 11 (compilação $cs2Build).") }
            if ($cs2Build -ge 19045) { return @('atencao', 'Windows 10 22H2. O FACEIT só aceita com as atualizações estendidas (ESU), e só até outubro de 2027.') }
            if ($cs2Build -gt 0) { return @('falha', "Windows antigo demais para o FACEIT (compilação $cs2Build).") }
            return @('desconhecido', 'A versão não foi identificada.')
        }
    }
    @{ Id = 'monitor'; Nome = 'Monitor no Hz máximo'; Ler = {
            $cs2M = Get-Cs2MonitorHz
            if ($cs2M.Atual -ge ($cs2M.Maximo - 1)) { return @('ok', "$($cs2M.Atual) Hz em $($cs2M.Largura)x$($cs2M.Altura).") }
            return @('falha', "Está em $($cs2M.Atual) Hz e aceita $($cs2M.Maximo) Hz em $($cs2M.Largura)x$($cs2M.Altura).")
        }
    }
    @{ Id = 'mouse'; Nome = 'Aceleração do mouse desligada'; Ler = {
            $cs2V = Read-Reg 'HKCU:\Control Panel\Mouse' 'MouseSpeed'
            if ($null -eq $cs2V) { return @('desconhecido', 'O Windows não informou.') }
            if ([string]$cs2V -eq '0') { return @('ok', 'Aceleração desligada.') }
            return @('atencao', 'Aceleração ligada. A mira do CS2 usa a leitura direta do mouse, mas o Windows e outros jogos são afetados.')
        }
    }
    @{ Id = 'gamebar-x3d'; Nome = 'Game Bar no Ryzen X3D'; Ler = {
            $cs2Cpu = Get-Cs2Cpu
            if (-not $cs2Cpu) { return @('desconhecido', 'O processador não foi identificado.') }
            if (-not (Test-Cs2X3dDuplo $cs2Cpu)) { return @('nao-se-aplica', 'Seu processador não depende da Game Bar.') }
            if (Test-Cs2GameBarInstalada) { return @('ok', 'Game Bar instalada. Não remova: ela põe o jogo nos núcleos com cache 3D.') }
            return @('falha', 'A Game Bar foi removida. Reinstale pela Microsoft Store para o jogo usar os núcleos com cache 3D.')
        }
    }
    @{ Id = 'tcp'; Nome = 'TCP sem BBR2'; Ler = {
            $cs2Tcp = @(Get-Cs2TcpModelos)
            if ($cs2Tcp.Count -eq 0) { return @('desconhecido', 'O Windows não informou.') }
            $cs2Ruins = @($cs2Tcp | Where-Object { $_.Provedor -match '^BBR' } | ForEach-Object { $_.Nome })
            if ($cs2Ruins.Count -gt 0) { return @('falha', "BBR2 ativo em: $($cs2Ruins -join ', '). Ele pode travar a Steam. Volte para CUBIC.") }
            return @('ok', 'BBR2 não está em uso.')
        }
    }
    @{ Id = 'launch-options'; Nome = 'Launch Options limpas'; Ler = {
            $cs2Aud = Get-Cs2LaunchOptions
            if (@($cs2Aud.Achados).Count -eq 0) { return @('ok', 'Nenhuma opção antiga ou arriscada.') }
            return @('atencao', ('Revise: ' + ((@($cs2Aud.Achados) | ForEach-Object { $_.Trecho }) -join ', ') + '.'))
        }
    }
)

function Get-Cs2Checklist {
    # Só leitura. Estado: ok | atencao | falha | desconhecido | nao-se-aplica. Erro de leitura nunca vira ok.
    foreach ($cs2Item in $script:Cs2ChecklistItens) {
        try {
            $cs2R = @(& $cs2Item.Ler)
            if ($cs2R.Count -ne 2) { throw 'Leitura incompleta.' }
        }
        catch { $cs2R = @('desconhecido', "Não consegui ler: $($_.Exception.Message)") }
        [pscustomobject]@{ Id = $cs2Item.Id; Nome = $cs2Item.Nome; Estado = $cs2R[0]; Detalhe = $cs2R[1] }
    }
}

# ============================================================ Preset "CS2 Seguro (1 Clique)"

# Ids do catálogo. Quando outra frente entregar um ajuste que caiba aqui, é só acrescentar o Id.
$script:Cs2PresetIds = @('modojogo', 'janela', 'mouse', 'gravacao', 'p2p', 'modoenergia', 'cs2fsr', 'cs2reflex', 'cs2-launch-options')

# Nos Ryzen X3D de dois CCDs, o Windows depende da Game Bar e de núcleos estacionados para escolher onde o jogo roda.
$script:Cs2PresetForaX3d = @('gravacao', 'modoenergia')

# Fora de propósito. A tela pode mostrar em "Por que não está aqui?".
$script:Cs2PresetFora = @(
    @{ Nome = 'Presets de vídeo'; Motivo = 'Mudam a aparência do jogo, então você escolhe à parte, vendo o antes e depois.' }
    @{ Nome = 'Limpar shader cache'; Motivo = 'Causa travadinhas até o cache ser refeito. Use só se o jogo estiver com problema.' }
    @{ Nome = 'Integridade da Memória'; Motivo = 'Desligar reduz a segurança e pode atrapalhar no FACEIT.' }
    @{ Nome = 'Remover a Game Bar'; Motivo = 'Quebra o cache 3D nos Ryzen X3D de dois CCDs.' }
    @{ Nome = 'HAGS e plano Alto desempenho'; Motivo = 'O resultado varia de PC para PC. Teste um por vez e meça.' }
    @{ Nome = 'Economia da placa de rede'; Motivo = 'Derruba a internet por alguns segundos ao aplicar. Ligue à parte, fora de partida.' }
    @{ Nome = 'Compressão de memória e SysMain'; Motivo = 'Desligar pode causar travadinhas em PCs com até 16 GB de RAM.' }
    @{ Nome = 'Ajustes de TCP'; Motivo = 'O CS2 joga por UDP.' }
)

function Get-Cs2PresetSeguro {
    # Ids para este PC. Se o processador não puder ser lido, trata como X3D de dois CCDs.
    $cs2Duplo = $true
    try { $cs2Cpu = Get-Cs2Cpu; if ($cs2Cpu) { $cs2Duplo = Test-Cs2X3dDuplo $cs2Cpu } } catch { Write-Verbose "$_" }
    return @($script:Cs2PresetIds | Where-Object { -not ($cs2Duplo -and $script:Cs2PresetForaX3d -contains $_) })
}

function Invoke-Cs2PresetSeguro {
    # Cada ajuste é independente: se um falhar, o motor volta só aquele e os outros seguem.
    $cs2Feitos = @()
    $cs2Ja = 0
    $cs2Erros = @()
    foreach ($cs2Id in @(Get-Cs2PresetSeguro)) {
        $cs2A = Find-Ajuste $cs2Id
        if (-not $cs2A) { continue }
        $cs2Estado = Get-EstadoAjuste $cs2A
        if ($cs2Estado -eq 'ligado') { $cs2Ja++; continue }
        if ($cs2Estado -eq 'indisponivel') { continue }
        try { Enable-Ajuste $cs2A; $cs2Feitos += $cs2A.Nome } catch { $cs2Erros += "$($cs2A.Nome): $($_.Exception.Message)" }
    }
    $cs2Texto = @()
    if ($cs2Feitos.Count) { $cs2Texto += "Ligado agora: $($cs2Feitos -join ', ')." }
    if ($cs2Ja) { $cs2Texto += "Já estavam certos: $cs2Ja." }
    if ($cs2Erros.Count) { $cs2Texto += "Não entraram:`n$($cs2Erros -join "`n")" }
    if (-not $cs2Texto.Count) { $cs2Texto += 'Nenhum destes ajustes se aplica a este PC.' }
    if ($cs2Erros.Count -and -not $cs2Feitos.Count) { throw ($cs2Texto -join "`n") }
    return ($cs2Texto -join "`n")
}

# ============================================================ O que o motor carrega

$script:ModuloCs2 = @{
    Ajustes = @(
        # Substitui o cs2reflex do Catalogo.ps1: igual, mas só aparece com placa NVIDIA.
        @{ Id = 'cs2reflex'; Grupo = 'Vídeo'; Icone = 'E916'; Curto = 'Reflex'; Pagina = 'cs2'; Selo = 'funciona'; Rec = $true; Risco = 'seguro'; FechaCs2 = $true; Nome = 'NVIDIA Reflex'
            Texto = 'Reduz o atraso entre o clique e a tela. Não aumenta FPS. Se você já usa Ligado + Boost, fica como está.'
            Requisitos = { param($pc) -not $pc.Gpu -or $pc.Gpu -match 'NVIDIA|GeForce' }
            Ops = @(@{ T = 'Cs2'; N = 'setting.r_low_latency'; V = '1'; Min = 1 }) }
        @{ Id = 'cs2-video-pro'; Grupo = 'Vídeo'; Icone = 'E7FC'; Curto = 'Vídeo Pro'; Pagina = 'cs2'; Selo = 'gosto'; Rec = $false; Risco = 'seguro'; FechaCs2 = $true; Nome = 'Vídeo: Competitivo Pro'
            Texto = 'Deixa inimigos e sombras nítidos e corta os efeitos que só custam FPS. Desliga V-Sync e FSR.'
            Requisitos = { Test-Cs2TemOpcoes 'cs2-video-pro' }
            Avisos = { Get-Cs2VideoAvisos }
            Ops = @(
                @{ T = 'Cs2'; N = 'setting.mat_vsync'; V = '0' }
                @{ T = 'Cs2'; N = 'setting.msaa_samples'; V = '4'; Min = 4 }
                @{ T = 'Cs2'; N = 'setting.r_csgo_cmaa_enable'; V = '0' }
                @{ T = 'Cs2'; N = 'setting.videocfg_shadow_quality'; V = '2' }
                @{ T = 'Cs2'; N = 'setting.videocfg_dynamic_shadows'; V = '1' }
                @{ T = 'Cs2'; N = 'setting.videocfg_texture_detail'; V = '0' }
                @{ T = 'Cs2'; N = 'setting.r_texturefilteringquality'; V = '3' }
                @{ T = 'Cs2'; N = 'setting.shaderquality'; V = '0' }
                @{ T = 'Cs2'; N = 'setting.videocfg_particle_detail'; V = '0' }
                @{ T = 'Cs2'; N = 'setting.videocfg_ao_detail'; V = '0' }
                @{ T = 'Cs2'; N = 'setting.videocfg_hdr_detail'; V = '-1' }
                @{ T = 'Cs2'; N = 'setting.videocfg_fsr_detail'; V = '0' }) }
        @{ Id = 'cs2-video-modesto'; Grupo = 'Vídeo'; Icone = 'E950'; Curto = 'Vídeo Modesto'; Pagina = 'cs2'; Selo = 'gosto'; Rec = $false; Risco = 'seguro'; FechaCs2 = $true; Nome = 'Vídeo: PC Modesto'
            Texto = 'Tudo no mínimo que ainda mostra as sombras dos inimigos, para placas de vídeo fracas. Não mexe no FSR.'
            Requisitos = { Test-Cs2TemOpcoes 'cs2-video-modesto' }
            Avisos = { Get-Cs2VideoAvisos }
            Ops = @(
                @{ T = 'Cs2'; N = 'setting.mat_vsync'; V = '0' }
                @{ T = 'Cs2'; N = 'setting.msaa_samples'; V = '2' }
                @{ T = 'Cs2'; N = 'setting.r_csgo_cmaa_enable'; V = '0' }
                @{ T = 'Cs2'; N = 'setting.videocfg_shadow_quality'; V = '0' }
                @{ T = 'Cs2'; N = 'setting.videocfg_dynamic_shadows'; V = '1' }
                @{ T = 'Cs2'; N = 'setting.videocfg_texture_detail'; V = '0' }
                @{ T = 'Cs2'; N = 'setting.r_texturefilteringquality'; V = '1' }
                @{ T = 'Cs2'; N = 'setting.shaderquality'; V = '0' }
                @{ T = 'Cs2'; N = 'setting.videocfg_particle_detail'; V = '0' }
                @{ T = 'Cs2'; N = 'setting.videocfg_ao_detail'; V = '0' }
                @{ T = 'Cs2'; N = 'setting.videocfg_hdr_detail'; V = '3' }) }
        @{ Id = 'cs2-launch-options'; Grupo = 'Launch Options'; Icone = 'E756'; Curto = 'Launch Options'; Pagina = 'cs2'; Selo = 'pequeno'; Rec = $true; Risco = 'seguro'; FechaCs2 = $true; Nome = 'Limpar opções de inicialização antigas'
            Texto = 'Tira opções da época do CS:GO, como -high, -threads, -tickrate e -novid. As outras ficam como estão. Não espere mais FPS: evita efeito ruim e deixa limpo.'
            Requisitos = { [IO.File]::Exists((Get-Cs2ContaAlvo).LocalConfig) }
            Avisos = { 'Feche a Steam antes (Steam > Sair). Com ela aberta, a mudança seria perdida.' }
            Ops = @(@{ T = 'Func'; P = 'steam-localconfig'; N = 'LaunchOptions do CS2'; V = 'limpas'
                    Ler = { param($o) Read-Cs2LaunchOp }; Gravar = { param($o, $valor) Write-Cs2LaunchOp $valor } }) }
    )
    Acoes   = @(
        @{ Id = 'cs2-preset-seguro'; Grupo = 'Comece por aqui'; Icone = 'E735'; Pagina = 'cs2'; Irreversivel = $false; FechaCs2 = $true; Nome = 'CS2 Seguro (1 clique)'
            Texto = 'Liga de uma vez só os ajustes seguros e reversíveis. Não mexe em BIOS, segurança nem na Game Bar. Para voltar, desligue cada um ou use Restaurar.'
            Executar = { Invoke-Cs2PresetSeguro } }
        @{ Id = 'cs2-checklist'; Grupo = 'Comece por aqui'; Icone = 'E9D5'; Pagina = 'cs2'; Irreversivel = $false; FechaCs2 = $false; Nome = 'Pronto para CS2 / FACEIT'
            Texto = 'Confere TPM, Secure Boot, monitor, mouse, rede e opções de inicialização. Só lê.'
            Executar = {
                $cs2Marcas = @{ ok = 'OK'; atencao = 'ATENÇÃO'; falha = 'CORRIGIR'; desconhecido = 'NÃO SEI'; 'nao-se-aplica' = 'NÃO SE APLICA' }
                (@(Get-Cs2Checklist) | ForEach-Object { "[$($cs2Marcas[$_.Estado])] $($_.Nome): $($_.Detalhe)" }) -join "`n"
            } }
        @{ Id = 'cs2-video-restaurar'; Grupo = 'Vídeo'; Icone = 'E777'; Pagina = 'cs2'; Irreversivel = $false; FechaCs2 = $true; Nome = 'Restaurar vídeo do CS2'
            Texto = 'Desfaz tudo que o Grabe Boost mudou no vídeo do jogo. A resolução de agora fica.'
            Executar = { Undo-Cs2Video } }
        @{ Id = 'cs2-shader'; Grupo = 'Manutenção'; Icone = 'E9F5'; Pagina = 'cs2'; Irreversivel = $true; FechaCs2 = $true; Nome = 'Limpar shader cache'
            Texto = 'Não limpe por rotina: todos os jogos refazem o cache e travam nas primeiras partidas. Use se houver falha gráfica ou travamento ao abrir.'
            Medir = { Format-Cs2Tamanho (Measure-Cs2Shader) }
            Executar = {
                $cs2R = Clear-Cs2Shader
                $cs2T = "Liberados $(Format-Cs2Tamanho $cs2R.Bytes)."
                if ($cs2R.Presos) { $cs2T += " $($cs2R.Presos) arquivos estavam em uso e ficaram." }
                $cs2T
            } }
    )
}
