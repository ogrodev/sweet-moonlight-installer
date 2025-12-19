<#
.SYNOPSIS
    Automação de instalação e configuração do Moonlight para acesso remoto
.DESCRIPTION
    Script automatizado para configurar Moonlight nos computadores Windows 11.
    Detecta se é HOST (com GPU NVIDIA) ou CLIENT e instala os componentes apropriados.
.NOTES
    Requer privilégios de administrador
    Network ID ZeroTier: Solicitado ao usuário durante execução
#>

#Requires -RunAsAdministrator

# ============================================================================
# CONFIGURAÇÕES GLOBAIS
# ============================================================================

$ErrorActionPreference = "Continue"
$ProgressPreference = 'SilentlyContinue'  # Downloads mais rápidos

# URLs dos instaladores
$URLs = @{
    GeForceExperience = "https://us.download.nvidia.com/GFE/GFEClient/3.28.0.417/GeForce_Experience_v3.28.0.417.exe"
    ZeroTier = "https://download.zerotier.com/RELEASES/1.14.2/dist/ZeroTier%20One.msi"
    InternetHostingTool = "https://github.com/moonlight-stream/Internet-Streaming-Helper/releases/download/v5.6.1-r2/InternetHostingToolSetup-v5.6.1.exe"
    Moonlight = "https://github.com/moonlight-stream/moonlight-qt/releases/download/v6.1.0/MoonlightSetup-6.1.0.exe"
}

# Network ID do ZeroTier (será solicitado ao usuário)
$ZeroTierNetworkID = $null

# Pasta temporária para downloads
$TempFolder = Join-Path $env:TEMP "MoonlightSetup"

# Rastreamento de status
$Global:InstallStatus = @{}
$Global:Errors = @()
$Global:IsHost = $false

# ============================================================================
# FUNÇÕES AUXILIARES
# ============================================================================

function Write-Status {
    param(
        [string]$Message,
        [ValidateSet('Info', 'Success', 'Warning', 'Error')]
        [string]$Type = 'Info'
    )

    $colors = @{
        Info = 'Cyan'
        Success = 'Green'
        Warning = 'Yellow'
        Error = 'Red'
    }

    $symbols = @{
        Info = '[*]'
        Success = '[✓]'
        Warning = '[!]'
        Error = '[✗]'
    }

    Write-Host "$($symbols[$Type]) $Message" -ForegroundColor $colors[$Type]
}

function Test-NvidiaGPUQuiet {
    # Versão silenciosa da detecção de GPU (sem output)
    try {
        $gpu = Get-WmiObject Win32_VideoController | Where-Object { $_.Name -like "*NVIDIA*" }
        return ($null -ne $gpu)
    } catch {
        return $false
    }
}

function Show-MainMenu {
    param(
        [bool]$CanBeHost
    )

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  MOONLIGHT SETUP - MENU PRINCIPAL" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    $options = @()
    $optionNumber = 1

    if ($CanBeHost) {
        Write-Host "  [$optionNumber] Configurar como HOST (Receber conexões Moonlight)" -ForegroundColor Green
        $options += @{ Number = $optionNumber; Action = "HOST" }
        $optionNumber++
    } else {
        Write-Host "  [-] Configurar como HOST (Indisponível - GPU NVIDIA não detectada)" -ForegroundColor DarkGray
    }

    Write-Host "  [$optionNumber] Configurar como CLIENT apenas (Somente conectar em outros computadores)" -ForegroundColor Yellow
    $options += @{ Number = $optionNumber; Action = "CLIENT" }
    $optionNumber++

    Write-Host "  [$optionNumber] Desativar atualizações NVIDIA" -ForegroundColor Magenta
    $options += @{ Number = $optionNumber; Action = "DISABLE_UPDATES" }
    $optionNumber++

    Write-Host "  [$optionNumber] Entrar em uma nova rede ZeroTier" -ForegroundColor Cyan
    $options += @{ Number = $optionNumber; Action = "ZEROTIER_JOIN" }
    $optionNumber++

    Write-Host ""
    Write-Host "  [0] Sair" -ForegroundColor Red
    Write-Host ""

    do {
        $choice = Read-Host "Selecione uma opção"

        if ($choice -eq "0") {
            return "EXIT"
        }

        $selectedOption = $options | Where-Object { $_.Number -eq [int]$choice }

        if ($selectedOption) {
            return $selectedOption.Action
        } else {
            Write-Status "Opção inválida. Tente novamente." -Type Error
        }
    } while ($true)
}

function Disable-NvidiaUpdates {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  DESATIVANDO ATUALIZAÇÕES NVIDIA" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    $gfeUpdatePath = Join-Path $env:ProgramData "NVIDIA Corporation\Downloader\gfeupdate.json"
    $gfeUpdateDir = Split-Path $gfeUpdatePath -Parent

    try {
        # Criar diretório se não existir
        if (-not (Test-Path $gfeUpdateDir)) {
            New-Item -ItemType Directory -Path $gfeUpdateDir -Force | Out-Null
            Write-Status "Diretório criado: $gfeUpdateDir" -Type Info
        }

        # Remover atributo somente-leitura se o arquivo já existir
        if (Test-Path $gfeUpdatePath) {
            Set-ItemProperty -Path $gfeUpdatePath -Name IsReadOnly -Value $false -ErrorAction SilentlyContinue
            Write-Status "Atributo somente-leitura removido temporariamente" -Type Info
        }

        # Criar arquivo vazio (ou limpar conteúdo existente)
        Set-Content -Path $gfeUpdatePath -Value "" -Force
        Write-Status "Arquivo de atualização limpo" -Type Info

        # Definir como somente-leitura
        Set-ItemProperty -Path $gfeUpdatePath -Name IsReadOnly -Value $true

        Write-Status "Atualizações NVIDIA desativadas com sucesso!" -Type Success
        Write-Host ""
        Write-Host "  Arquivo bloqueado: $gfeUpdatePath" -ForegroundColor Gray
        Write-Host "  Status: Somente-leitura" -ForegroundColor Gray
        Write-Host ""

        return $true
    } catch {
        Write-Status "Erro ao desativar atualizações: $($_.Exception.Message)" -Type Error
        return $false
    }
}

function Get-ZeroTierNetworkID {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  CONFIGURAÇÃO ZEROTIER" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    Write-Status "Digite o Network ID do ZeroTier para conectar:" -Type Info
    Write-Host ""
    Write-Host "  O Network ID é um código de 16 caracteres hexadecimais." -ForegroundColor White
    Write-Host "  Exemplo: 41d49af6c23794a2" -ForegroundColor Gray
    Write-Host ""

    do {
        $networkID = Read-Host "Network ID"
        $networkID = $networkID.Trim()

        # Validar formato (16 caracteres hexadecimais)
        if ($networkID -match '^[a-fA-F0-9]{16}$') {
            Write-Status "Network ID válido: $networkID" -Type Success
            return $networkID.ToLower()
        } else {
            Write-Status "Formato inválido. O Network ID deve ter 16 caracteres hexadecimais." -Type Error
        }
    } while ($true)
}

function Test-Prerequisites {
    Write-Status "Verificando pré-requisitos..." -Type Info

    # Verificar Windows 11
    $osVersion = [System.Environment]::OSVersion.Version
    $buildNumber = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion").CurrentBuild

    if ($buildNumber -lt 22000) {
        Write-Status "Este script requer Windows 11 (Build 22000+). Build atual: $buildNumber" -Type Error
        return $false
    }

    Write-Status "Windows 11 detectado (Build $buildNumber)" -Type Success
    return $true
}

function Test-NvidiaGPU {
    Write-Status "Detectando GPU NVIDIA..." -Type Info

    try {
        $gpu = Get-WmiObject Win32_VideoController | Where-Object { $_.Name -like "*NVIDIA*" }

        if ($gpu) {
            Write-Status "GPU NVIDIA encontrada: $($gpu.Name)" -Type Success
            Write-Status "Modo: HOST (transmitirá streaming)" -Type Info
            return $true
        } else {
            Write-Status "GPU NVIDIA não encontrada" -Type Warning
            Write-Status "Modo: CLIENT (receberá streaming)" -Type Info
            return $false
        }
    } catch {
        Write-Status "Erro ao detectar GPU: $($_.Exception.Message)" -Type Error
        $Global:Errors += "Detecção de GPU: $($_.Exception.Message)"
        return $false
    }
}

function Test-ExistingInstallation {
    param(
        [string]$SoftwareName,
        [string]$RegistryPath,
        [string]$ExecutablePath
    )

    # Verificar no registro
    $installed = $false

    if ($RegistryPath) {
        $installed = Test-Path $RegistryPath
    }

    # Verificar executável
    if (-not $installed -and $ExecutablePath) {
        $installed = Test-Path $ExecutablePath
    }

    if ($installed) {
        Write-Status "$SoftwareName já está instalado" -Type Warning
        $response = Read-Host "Deseja reinstalar? (S/N)"

        if ($response -match '^[Ss]$') {
            Write-Status "Reinstalação confirmada" -Type Info
            return $false  # Não está "existente" para fins de pular instalação
        } else {
            Write-Status "Instalação pulada" -Type Info
            return $true  # Pular instalação
        }
    }

    return $false
}

function Get-Installer {
    param(
        [string]$Name,
        [string]$Url,
        [string]$FileName
    )

    $destination = Join-Path $TempFolder $FileName

    if (Test-Path $destination) {
        Write-Status "$Name já baixado" -Type Success
        return $destination
    }

    Write-Status "Baixando $Name..." -Type Info

    try {
        $maxAttempts = 3
        $attempt = 0
        $success = $false

        while ($attempt -lt $maxAttempts -and -not $success) {
            $attempt++
            try {
                Invoke-WebRequest -Uri $Url -OutFile $destination -UseBasicParsing -TimeoutSec 300

                # Validar arquivo baixado
                if (-not (Test-Path $destination)) {
                    throw "Arquivo não foi criado após download"
                }

                $fileInfo = Get-Item $destination
                if ($fileInfo.Length -lt 1KB) {
                    throw "Arquivo muito pequeno (possível HTML de erro). Tamanho: $($fileInfo.Length) bytes"
                }

                # Validar se é MSI (magic bytes: D0 CF 11 E0)
                if ($FileName -like "*.msi") {
                    $bytes = [System.IO.File]::ReadAllBytes($destination)
                    if ($bytes.Length -lt 4 -or $bytes[0] -ne 0xD0 -or $bytes[1] -ne 0xCF -or $bytes[2] -ne 0x11 -or $bytes[3] -ne 0xE0) {
                        throw "Arquivo não é um MSI válido (magic bytes incorretos)"
                    }
                }

                $success = $true
                Write-Status "$Name baixado com sucesso ($([math]::Round($fileInfo.Length/1MB, 2)) MB)" -Type Success
            } catch {
                if ($attempt -eq $maxAttempts) {
                    throw
                }
                Write-Status "Tentativa $attempt falhou: $($_.Exception.Message)" -Type Warning
                if (Test-Path $destination) {
                    Remove-Item $destination -Force -ErrorAction SilentlyContinue
                }
                Start-Sleep -Seconds 5
            }
        }

        return $destination
    } catch {
        Write-Status "Falha ao baixar $Name : $($_.Exception.Message)" -Type Error
        $Global:Errors += "Download $Name : $($_.Exception.Message)"
        return $null
    }
}

function Install-Software {
    param(
        [string]$Name,
        [string]$InstallerPath,
        [string]$Arguments
    )

    if (-not $InstallerPath -or -not (Test-Path $InstallerPath)) {
        Write-Status "Instalador não encontrado para $Name" -Type Error
        $Global:InstallStatus[$Name] = "Falhou (instalador ausente)"
        return $false
    }

    # Validar arquivo antes de instalar
    $fileInfo = Get-Item $InstallerPath
    Write-Status "Instalando $Name... ($([math]::Round($fileInfo.Length/1MB, 2)) MB)" -Type Info

    try {
        # Para arquivos MSI, usar msiexec explicitamente
        if ($InstallerPath -like "*.msi") {
            $process = Start-Process -FilePath "msiexec.exe" -ArgumentList "/i `"$InstallerPath`" $Arguments" -Wait -PassThru -NoNewWindow
        } else {
            $process = Start-Process -FilePath $InstallerPath -ArgumentList $Arguments -Wait -PassThru -NoNewWindow
        }

        if ($process.ExitCode -eq 0 -or $process.ExitCode -eq 3010) {
            Write-Status "$Name instalado com sucesso" -Type Success
            $Global:InstallStatus[$Name] = "Instalado"
            return $true
        } else {
            Write-Status "$Name falhou (Exit Code: $($process.ExitCode))" -Type Error
            $Global:InstallStatus[$Name] = "Falhou (código $($process.ExitCode))"

            # Adicionar informação de código de erro comum
            $errorMsg = switch ($process.ExitCode) {
                1603 { "Erro fatal durante instalação" }
                1619 { "Pacote de instalação não pode ser aberto" }
                1620 { "Pacote de instalação não pode ser aberto (não é MSI válido)" }
                1633 { "Plataforma incompatível" }
                default { "Código de erro: $($process.ExitCode)" }
            }

            $Global:Errors += "$Name instalação falhou - $errorMsg"
            return $false
        }
    } catch {
        Write-Status "Erro ao instalar $Name : $($_.Exception.Message)" -Type Error
        $Global:InstallStatus[$Name] = "Falhou (exceção)"
        $Global:Errors += "$Name : $($_.Exception.Message)"
        return $false
    }
}

function Join-ZeroTierNetwork {
    Write-Status "Configurando ZeroTier..." -Type Info

    # Tentar localizar o CLI do ZeroTier em diferentes locais possíveis
    $possiblePaths = @(
        "C:\Program Files (x86)\ZeroTier\One\zerotier-cli.bat",
        "C:\ProgramData\ZeroTier\One\zerotier-cli.bat",
        "C:\Program Files\ZeroTier\One\zerotier-cli.bat",
        "C:\Program Files (x86)\ZeroTier\One\zerotier-cli_x64.exe",
        "C:\ProgramData\ZeroTier\One\zerotier-cli_x64.exe",
        "C:\Program Files\ZeroTier\One\zerotier-cli_x64.exe"
    )

    $zerotierCLI = $null
    foreach ($path in $possiblePaths) {
        if (Test-Path $path) {
            $zerotierCLI = $path
            Write-Status "ZeroTier CLI encontrado: $zerotierCLI" -Type Info
            break
        }
    }

    if (-not $zerotierCLI) {
        Write-Status "ZeroTier CLI não encontrado em nenhum caminho conhecido" -Type Error

        # Tentar listar o que existe na pasta do ZeroTier
        $ztFolder = "C:\Program Files (x86)\ZeroTier\One"
        if (Test-Path $ztFolder) {
            $files = Get-ChildItem $ztFolder -Filter "*.exe" -ErrorAction SilentlyContinue
            Write-Status "Arquivos encontrados em $ztFolder : $($files.Name -join ', ')" -Type Info
        }

        $Global:Errors += "ZeroTier CLI não encontrado após instalação. Verifique a instalação."
        return $false
    }

    # Aguardar e iniciar serviço se necessário
    Write-Status "Verificando serviço ZeroTier..." -Type Info
    $timeout = 30
    $elapsed = 0

    while ($elapsed -lt $timeout) {
        $service = Get-Service -Name "ZeroTierOneService" -ErrorAction SilentlyContinue

        if ($service) {
            if ($service.Status -eq 'Running') {
                Write-Status "Serviço ZeroTier está rodando" -Type Success
                break
            } elseif ($service.Status -eq 'Stopped') {
                Write-Status "Tentando iniciar serviço ZeroTier..." -Type Info
                try {
                    Start-Service -Name "ZeroTierOneService" -ErrorAction Stop
                    Start-Sleep -Seconds 3
                } catch {
                    Write-Status "Erro ao iniciar serviço: $($_.Exception.Message)" -Type Warning
                }
            }
        } else {
            Write-Status "Serviço ZeroTier não encontrado, aguardando..." -Type Warning
        }

        Start-Sleep -Seconds 1
        $elapsed++
    }

    # Verificação final
    $service = Get-Service -Name "ZeroTierOneService" -ErrorAction SilentlyContinue
    if (-not $service -or $service.Status -ne 'Running') {
        Write-Status "Serviço ZeroTier não está rodando" -Type Error
        $Global:Errors += "Serviço ZeroTier não iniciou. Status: $($service.Status)"
        return $false
    }

    Start-Sleep -Seconds 5  # Aguardar estabilização

    try {
        Write-Status "Conectando à rede $Global:ZeroTierNetworkID..." -Type Info

        # Executar comando join
        $joinOutput = & $zerotierCLI join $Global:ZeroTierNetworkID 2>&1
        Write-Status "Resultado do join: $joinOutput" -Type Info

        Start-Sleep -Seconds 3

        # Verificar status
        Write-Status "Verificando conexão..." -Type Info
        $networks = & $zerotierCLI listnetworks 2>&1

        # Verificar se $networks não é null ou vazio
        if (-not $networks) {
            Write-Status "ZeroTier CLI não retornou resposta válida" -Type Warning
            $Global:Errors += "ZeroTier CLI não responde. Verifique se o serviço está rodando."
            return $false
        }

        # Converter para string se for array
        $networksString = if ($networks -is [array]) { $networks -join "`n" } else { $networks.ToString() }

        if ($networksString -match $Global:ZeroTierNetworkID) {
            Write-Status "Conectado à rede ZeroTier com sucesso" -Type Success

            # Obter ID do dispositivo
            $info = & $zerotierCLI info 2>&1

            if ($info) {
                $infoString = if ($info -is [array]) { $info -join "`n" } else { $info.ToString() }

                # Tentar diferentes padrões de ID
                if ($infoString -match '([a-f0-9]{10})') {
                    $deviceID = $matches[1]
                    Write-Status "ID do dispositivo ZeroTier: $deviceID" -Type Info
                    $Global:ZeroTierDeviceID = $deviceID
                } else {
                    Write-Status "Não foi possível extrair o ID do dispositivo" -Type Warning
                }
            }

            return $true
        } else {
            Write-Status "Falha ao verificar conexão ZeroTier" -Type Warning
            Write-Status "Output recebido: $networksString" -Type Info
            $Global:Errors += "Não foi possível confirmar conexão com rede ZeroTier"
            return $false
        }
    } catch {
        Write-Status "Erro ao configurar ZeroTier: $($_.Exception.Message)" -Type Error
        $Global:Errors += "Configuração ZeroTier: $($_.Exception.Message)"
        return $false
    }
}

function Open-ManualConfigInterfaces {
    Write-Status "`nAbrindo interfaces para configuração manual..." -Type Info

    Start-Sleep -Seconds 2

    if ($Global:IsHost) {
        # HOST: Abrir GeForce Experience
        try {
            $gfePath = "C:\Program Files\NVIDIA Corporation\NVIDIA GeForce Experience\NVIDIA GeForce Experience.exe"
            if (Test-Path $gfePath) {
                Start-Process $gfePath
                Write-Status "GeForce Experience aberto" -Type Success

                # Aguardar 5 segundos e bloquear atualizações do GFE
                Write-Status "Aguardando 5 segundos para bloquear atualizações..." -Type Info
                Start-Sleep -Seconds 5

                # Desativar atualizações NVIDIA
                Disable-NvidiaUpdates | Out-Null
            } else {
                Write-Status "GeForce Experience não encontrado no caminho padrão" -Type Warning
            }
        } catch {
            Write-Status "Erro ao abrir GeForce Experience" -Type Warning
        }
    } else {
        # CLIENT: Abrir Moonlight
        try {
            $moonlightPath = "C:\Program Files\Moonlight Game Streaming Project\Moonlight.exe"
            if (Test-Path $moonlightPath) {
                Start-Process $moonlightPath
                Write-Status "Moonlight aberto" -Type Success
            } else {
                Write-Status "Moonlight não encontrado no caminho padrão" -Type Warning
            }
        } catch {
            Write-Status "Erro ao abrir Moonlight" -Type Warning
        }
    }
}

function Show-FinalReport {
    Write-Host "`n" -NoNewline
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "     RELATÓRIO DE INSTALAÇÃO" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    Write-Host "Status dos Componentes:" -ForegroundColor White
    foreach ($component in $Global:InstallStatus.Keys) {
        $status = $Global:InstallStatus[$component]

        if ($status -eq "Instalado") {
            Write-Host "  ✓ $component : $status" -ForegroundColor Green
        } elseif ($status -eq "Pulado") {
            Write-Host "  ⏭ $component : $status" -ForegroundColor Yellow
        } else {
            Write-Host "  ✗ $component : $status" -ForegroundColor Red
        }
    }

    Write-Host ""

    if ($Global:Errors.Count -gt 0) {
        Write-Host "Erros Encontrados:" -ForegroundColor Red
        foreach ($error in $Global:Errors) {
            Write-Host "  • $error" -ForegroundColor Red
        }
        Write-Host ""
    }

    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "     PASSOS MANUAIS NECESSÁRIOS" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    Write-Host "1. ZEROTIER (Autorizar na máquina principal):" -ForegroundColor Yellow
    Write-Host "   • Acesse: https://my.zerotier.com (apenas na máquina principal)" -ForegroundColor White
    Write-Host "   • Faça login na sua conta" -ForegroundColor White
    Write-Host "   • Vá em 'Networks' e selecione sua rede" -ForegroundColor White
    Write-Host "   • Role até 'Members' e autorize TODOS os dispositivos listados" -ForegroundColor White

    if ($Global:ZeroTierDeviceID) {
        Write-Host "   • ID deste dispositivo: $($Global:ZeroTierDeviceID)" -ForegroundColor Cyan
    }

    Write-Host ""

    if ($Global:IsHost) {
        Write-Host "2. GEFORCE EXPERIENCE (Obrigatório para HOST):" -ForegroundColor Yellow
        Write-Host "   • Abra o GeForce Experience" -ForegroundColor White
        Write-Host "   • Faça login com sua conta NVIDIA" -ForegroundColor White
        Write-Host "   • Vá em Configurações (ícone de engrenagem)" -ForegroundColor White
        Write-Host "   • Aba 'SHIELD' → Ative 'GameStream'" -ForegroundColor White
        Write-Host "   • Clique em 'Adicionar' e navegue até:" -ForegroundColor White
        Write-Host "     C:\Windows\System32" -ForegroundColor Cyan
        Write-Host "   • Adicione mstsc.exe à lista de jogos" -ForegroundColor White
        Write-Host ""
    } else {
        Write-Host "2. MOONLIGHT (Testar conexão):" -ForegroundColor Yellow
        Write-Host "   • Abra o Moonlight" -ForegroundColor White
        Write-Host "   • O PC Host deve aparecer automaticamente" -ForegroundColor White
        Write-Host "   • Clique no PC Host e digite o PIN mostrado" -ForegroundColor White
        Write-Host "   • No PC Host, confirme o PIN no GeForce Experience" -ForegroundColor White
        Write-Host ""
    }

    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""
}

# ============================================================================
# EXECUÇÃO PRINCIPAL
# ============================================================================

function Install-HostMode {
    $Global:IsHost = $true

    # Solicitar Network ID do ZeroTier
    $Global:ZeroTierNetworkID = Get-ZeroTierNetworkID

    # Criar pasta temporária
    if (-not (Test-Path $TempFolder)) {
        New-Item -ItemType Directory -Path $TempFolder -Force | Out-Null
    }

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  VERIFICANDO INSTALAÇÕES EXISTENTES" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    # Verificar instalações existentes
    $skipZeroTier = Test-ExistingInstallation -SoftwareName "ZeroTier" `
        -ExecutablePath "C:\Program Files (x86)\ZeroTier\One\zerotier-one_x64.exe"

    $skipGeForce = Test-ExistingInstallation -SoftwareName "GeForce Experience" `
        -ExecutablePath "C:\Program Files\NVIDIA Corporation\NVIDIA GeForce Experience\NVIDIA GeForce Experience.exe"

    $skipHostingTool = Test-ExistingInstallation -SoftwareName "Internet Hosting Tool" `
        -RegistryPath "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\InternetHostingTool"

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  BAIXANDO INSTALADORES" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    # Download dos instaladores necessários
    $installers = @{}

    if (-not $skipZeroTier) {
        $installers['ZeroTier'] = Get-Installer -Name "ZeroTier" -Url $URLs.ZeroTier -FileName "ZeroTierOne.msi"
    }
    if (-not $skipGeForce) {
        $installers['GeForce'] = Get-Installer -Name "GeForce Experience" -Url $URLs.GeForceExperience -FileName "GeForceExperience.exe"
    }
    if (-not $skipHostingTool) {
        $installers['HostingTool'] = Get-Installer -Name "Internet Hosting Tool" -Url $URLs.InternetHostingTool -FileName "InternetHostingTool.exe"
    }

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  INSTALANDO SOFTWARE" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    # Instalações
    if ($skipZeroTier) {
        $Global:InstallStatus['ZeroTier'] = "Pulado"
    } elseif ($installers['ZeroTier']) {
        Install-Software -Name "ZeroTier" -InstallerPath $installers['ZeroTier'] -Arguments "/quiet /norestart"
    }

    if ($skipGeForce) {
        $Global:InstallStatus['GeForce Experience'] = "Pulado"
    } elseif ($installers['GeForce']) {
        Install-Software -Name "GeForce Experience" -InstallerPath $installers['GeForce'] -Arguments "/s"
    }

    if ($skipHostingTool) {
        $Global:InstallStatus['Internet Hosting Tool'] = "Pulado"
    } elseif ($installers['HostingTool']) {
        Install-Software -Name "Internet Hosting Tool" -InstallerPath $installers['HostingTool'] -Arguments "/quiet /norestart"
    }

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  CONFIGURAÇÃO AUTOMÁTICA" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    # Configurar ZeroTier
    if (-not $skipZeroTier -or (Get-Service -Name "ZeroTierOneService" -ErrorAction SilentlyContinue)) {
        Join-ZeroTierNetwork
    }

    # Abrir interfaces para configuração manual
    Open-ManualConfigInterfaces

    # Relatório final
    Show-FinalReport

    # Limpeza
    Write-Status "Limpando arquivos temporários..." -Type Info
    try {
        Remove-Item -Path $TempFolder -Recurse -Force -ErrorAction SilentlyContinue
    } catch {
        # Ignorar erros de limpeza
    }
}

function Install-ClientMode {
    $Global:IsHost = $false

    # Solicitar Network ID do ZeroTier
    $Global:ZeroTierNetworkID = Get-ZeroTierNetworkID

    # Criar pasta temporária
    if (-not (Test-Path $TempFolder)) {
        New-Item -ItemType Directory -Path $TempFolder -Force | Out-Null
    }

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  VERIFICANDO INSTALAÇÕES EXISTENTES" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    # Verificar instalações existentes
    $skipZeroTier = Test-ExistingInstallation -SoftwareName "ZeroTier" `
        -ExecutablePath "C:\Program Files (x86)\ZeroTier\One\zerotier-one_x64.exe"

    $skipMoonlight = Test-ExistingInstallation -SoftwareName "Moonlight" `
        -ExecutablePath "C:\Program Files\Moonlight Game Streaming Project\Moonlight.exe"

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  BAIXANDO INSTALADORES" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    # Download dos instaladores necessários
    $installers = @{}

    if (-not $skipZeroTier) {
        $installers['ZeroTier'] = Get-Installer -Name "ZeroTier" -Url $URLs.ZeroTier -FileName "ZeroTierOne.msi"
    }
    if (-not $skipMoonlight) {
        $installers['Moonlight'] = Get-Installer -Name "Moonlight" -Url $URLs.Moonlight -FileName "MoonlightSetup.exe"
    }

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  INSTALANDO SOFTWARE" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    # Instalações
    if ($skipZeroTier) {
        $Global:InstallStatus['ZeroTier'] = "Pulado"
    } elseif ($installers['ZeroTier']) {
        Install-Software -Name "ZeroTier" -InstallerPath $installers['ZeroTier'] -Arguments "/quiet /norestart"
    }

    if ($skipMoonlight) {
        $Global:InstallStatus['Moonlight'] = "Pulado"
    } elseif ($installers['Moonlight']) {
        Install-Software -Name "Moonlight" -InstallerPath $installers['Moonlight'] -Arguments "/S"
    }

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  CONFIGURAÇÃO AUTOMÁTICA" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    # Configurar ZeroTier
    if (-not $skipZeroTier -or (Get-Service -Name "ZeroTierOneService" -ErrorAction SilentlyContinue)) {
        Join-ZeroTierNetwork
    }

    # Abrir interfaces para configuração manual
    Open-ManualConfigInterfaces

    # Relatório final
    Show-FinalReport

    # Limpeza
    Write-Status "Limpando arquivos temporários..." -Type Info
    try {
        Remove-Item -Path $TempFolder -Recurse -Force -ErrorAction SilentlyContinue
    } catch {
        # Ignorar erros de limpeza
    }
}

function Join-NewZeroTierNetwork {
    # Verificar se ZeroTier está instalado
    $ztInstalled = Test-Path "C:\Program Files (x86)\ZeroTier\One\zerotier-one_x64.exe"

    if (-not $ztInstalled) {
        Write-Status "ZeroTier não está instalado neste computador." -Type Warning
        $response = Read-Host "Deseja instalar o ZeroTier agora? (S/N)"

        if ($response -match '^[Ss]$') {
            # Criar pasta temporária
            if (-not (Test-Path $TempFolder)) {
                New-Item -ItemType Directory -Path $TempFolder -Force | Out-Null
            }

            $installer = Get-Installer -Name "ZeroTier" -Url $URLs.ZeroTier -FileName "ZeroTierOne.msi"
            if ($installer) {
                Install-Software -Name "ZeroTier" -InstallerPath $installer -Arguments "/quiet /norestart"
            } else {
                Write-Status "Não foi possível baixar o ZeroTier." -Type Error
                return
            }
        } else {
            Write-Status "Operação cancelada." -Type Warning
            return
        }
    }

    # Solicitar Network ID
    $Global:ZeroTierNetworkID = Get-ZeroTierNetworkID

    # Conectar à rede
    Join-ZeroTierNetwork

    Write-Host ""
    Write-Status "Lembre-se de autorizar este dispositivo em https://my.zerotier.com" -Type Warning
    Write-Host ""
}

function Main {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  MOONLIGHT SETUP - AUTOMAÇÃO" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    # Pré-requisitos
    if (-not (Test-Prerequisites)) {
        Write-Status "Pré-requisitos não atendidos. Abortando." -Type Error
        Write-Host "Pressione qualquer tecla para sair..." -ForegroundColor Cyan
        $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        return
    }

    # Detectar GPU NVIDIA silenciosamente para determinar se pode ser HOST
    $canBeHost = Test-NvidiaGPUQuiet

    if ($canBeHost) {
        Write-Status "GPU NVIDIA detectada - modo HOST disponível" -Type Success
    } else {
        Write-Status "GPU NVIDIA não detectada - modo HOST indisponível" -Type Warning
    }

    # Loop do menu principal
    do {
        $choice = Show-MainMenu -CanBeHost $canBeHost

        switch ($choice) {
            "HOST" {
                Write-Status "Iniciando configuração como HOST..." -Type Info
                Install-HostMode
            }
            "CLIENT" {
                Write-Status "Iniciando configuração como CLIENT..." -Type Info
                Install-ClientMode
            }
            "DISABLE_UPDATES" {
                Disable-NvidiaUpdates
            }
            "ZEROTIER_JOIN" {
                Join-NewZeroTierNetwork
            }
            "EXIT" {
                Write-Status "Saindo..." -Type Info
                return
            }
        }

        Write-Host ""
        Write-Host "Pressione qualquer tecla para voltar ao menu..." -ForegroundColor Cyan
        $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")

    } while ($true)
}

# Executar script principal
Main
