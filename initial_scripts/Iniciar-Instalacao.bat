@echo off
:: ============================================================================
:: Executa o instalador do Moonlight automaticamente em PowerShell 7
:: Instala PowerShell 7 e Windows Terminal se não estiverem presentes
:: ============================================================================

setlocal enabledelayedexpansion

:: Verifica se está rodando como administrador
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Este script precisa ser executado como Administrador.
    echo Solicitando elevacao de privilegios...
    powershell -NoProfile -Command "Start-Process '%~f0' -Verb RunAs"
    exit /b
)

echo Verificando instalacoes...
echo.

:: Verifica PowerShell 7 (múltiplas localizações possíveis)
set "PS7_PATH="
set "PS7_INSTALLED=0"

:: Método 1: Verifica se pwsh está no PATH
where pwsh.exe >nul 2>&1
if %errorlevel% equ 0 (
    for /f "delims=" %%i in ('where pwsh.exe') do set "PS7_PATH=%%i"

    :: Obtém versão do PowerShell
    for /f "tokens=*" %%v in ('pwsh.exe -NoProfile -Command "$PSVersionTable.PSVersion.ToString()"') do set "PS7_VERSION=%%v"

    echo [OK] PowerShell !PS7_VERSION! encontrado no PATH
    set "PS7_INSTALLED=1"
    goto :ps7_found
)

:: Método 2: Verifica localizações comuns
set "COMMON_PATHS=C:\Program Files\PowerShell\7\pwsh.exe;C:\Program Files\PowerShell\pwsh.exe;%LOCALAPPDATA%\Microsoft\WindowsApps\pwsh.exe"

for %%p in ("%COMMON_PATHS:;=" "%") do (
    if exist %%p (
        set "PS7_PATH=%%~p"

        :: Obtém versão do PowerShell
        for /f "tokens=*" %%v in ('%%~p -NoProfile -Command "$PSVersionTable.PSVersion.ToString()"') do set "PS7_VERSION=%%v"

        echo [OK] PowerShell !PS7_VERSION! encontrado: %%~p
        set "PS7_INSTALLED=1"
        goto :ps7_found
    )
)

:: Método 3: Busca em subpastas de versões (7.0, 7.1, 7.2, etc)
for /d %%d in ("C:\Program Files\PowerShell\7*") do (
    if exist "%%d\pwsh.exe" (
        set "PS7_PATH=%%d\pwsh.exe"

        :: Obtém versão do PowerShell
        for /f "tokens=*" %%v in ('"%%d\pwsh.exe" -NoProfile -Command "$PSVersionTable.PSVersion.ToString()"') do set "PS7_VERSION=%%v"

        echo [OK] PowerShell !PS7_VERSION! encontrado: %%d\pwsh.exe
        set "PS7_INSTALLED=1"
        goto :ps7_found
    )
)

:: Se chegou aqui, PowerShell 7 não foi encontrado
echo [!] PowerShell 7 nao encontrado em localizacoes comuns
echo.

:: Verifica se winget está disponível
where winget.exe >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERRO] winget nao encontrado. Tentando metodo alternativo...
    goto :install_ps7_manual
)

echo Instalando PowerShell 7 via winget...
echo Por favor, aguarde. Isso pode levar alguns minutos...
echo.

:: Instala via winget (mostra progresso)
winget install --id Microsoft.PowerShell --silent --accept-source-agreements --accept-package-agreements

:: Verifica se o comando winget teve sucesso
if %errorlevel% neq 0 (
    echo.
    echo [AVISO] Instalacao via winget falhou. Tentando metodo alternativo...
    goto :install_ps7_manual
)

:: Aguarda 5 segundos para instalação completar
echo.
echo Aguardando conclusao da instalacao...
timeout /t 5 /nobreak >nul

:: Tenta encontrar novamente após instalação
where pwsh.exe >nul 2>&1
if %errorlevel% equ 0 (
    for /f "delims=" %%i in ('where pwsh.exe') do set "PS7_PATH=%%i"
    echo [OK] PowerShell 7 instalado e encontrado
    set "PS7_INSTALLED=1"
    goto :ps7_found
)

:: Tenta localizações comuns novamente
for %%p in ("%COMMON_PATHS:;=" "%") do (
    if exist %%p (
        set "PS7_PATH=%%~p"
        echo [OK] PowerShell 7 instalado: %%~p
        set "PS7_INSTALLED=1"
        goto :ps7_found
    )
)

:: Última tentativa: busca em subpastas de versões
for /d %%d in ("C:\Program Files\PowerShell\7*") do (
    if exist "%%d\pwsh.exe" (
        set "PS7_PATH=%%d\pwsh.exe"
        echo [OK] PowerShell 7 instalado: %%d\pwsh.exe
        set "PS7_INSTALLED=1"
        goto :ps7_found
    )
)

echo [AVISO] PowerShell 7 foi instalado mas requer reiniciar o terminal
echo Por favor, feche esta janela e execute o script novamente
pause
exit /b 1

:install_ps7_manual
echo.
echo ========================================
echo INSTALACAO MANUAL NECESSARIA
echo ========================================
echo.
echo PowerShell 7 precisa ser instalado manualmente.
echo.
echo Opcoes:
echo 1. Baixe do site oficial: https://aka.ms/powershell-release?tag=stable
echo 2. Instale via Microsoft Store (busque por "PowerShell")
echo 3. Use o Windows Package Manager (winget) manualmente
echo.
echo Apos a instalacao, execute este script novamente.
echo.
pause
exit /b 1

:ps7_found

echo.

:: Verifica Windows Terminal
set "WT_FOUND=0"

where wt.exe >nul 2>&1
if %errorlevel% equ 0 (
    echo [OK] Windows Terminal encontrado
    set "WT_FOUND=1"
) else (
    echo [!] Windows Terminal nao encontrado

    :: Verifica se winget está disponível antes de tentar instalar
    where winget.exe >nul 2>&1
    if %errorlevel% equ 0 (
        echo Instalando Windows Terminal via winget...
        echo.

        :: Instala via winget (mostra progresso)
        winget install --id Microsoft.WindowsTerminal --silent --accept-source-agreements --accept-package-agreements

        :: Aguarda instalação
        timeout /t 3 /nobreak >nul

        where wt.exe >nul 2>&1
        if %errorlevel% equ 0 (
            echo [OK] Windows Terminal instalado com sucesso
            set "WT_FOUND=1"
        ) else (
            echo [AVISO] Windows Terminal nao foi encontrado apos instalacao
            echo Continuando com terminal padrao...
            set "WT_FOUND=0"
        )
    ) else (
        echo [AVISO] winget nao disponivel, pulando instalacao do Windows Terminal
        echo Continuando com terminal padrao...
        set "WT_FOUND=0"
    )
)

echo.
echo Executando instalador do Moonlight...
echo.

:: Define o diretório do script
set "SCRIPT_DIR=%~dp0"

:: Verifica se o Install-Moonlight.ps1 existe
if not exist "%SCRIPT_DIR%Install-Moonlight.ps1" (
    echo [ERRO] Arquivo Install-Moonlight.ps1 nao encontrado em:
    echo %SCRIPT_DIR%
    echo.
    echo Verifique se o arquivo existe no mesmo diretorio deste script.
    pause
    exit /b 1
)

:: Cria um script temporário que executa o instalador
set "TEMP_SCRIPT=%TEMP%\moonlight-run.ps1"
(
echo Clear-Host
echo Write-Host '========================================' -ForegroundColor Cyan
echo Write-Host '  Instalador do Moonlight Streaming' -ForegroundColor Green
echo Write-Host '========================================' -ForegroundColor Cyan
echo Write-Host ''
echo Write-Host "Executando instalacao..." -ForegroundColor Yellow
echo Write-Host ''
echo ^& '.\Install-Moonlight.ps1'
echo Write-Host ''
echo Write-Host '========================================' -ForegroundColor Cyan
echo Write-Host 'Pressione qualquer tecla para sair...' -ForegroundColor White
echo $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown'^)
) > "%TEMP_SCRIPT%"

:: Abre com Windows Terminal se disponível, senão usa o terminal padrão
if %WT_FOUND% equ 1 (
    :: Windows Terminal disponível
    echo Iniciando com Windows Terminal...
    start "" wt.exe --title "Moonlight Installer" -- "%PS7_PATH%" -NoProfile -ExecutionPolicy Bypass -WorkingDirectory "%SCRIPT_DIR%" -File "%TEMP_SCRIPT%"
) else (
    :: Fallback para terminal padrão do PowerShell 7
    echo Iniciando com terminal padrao...
    start "" "%PS7_PATH%" -NoProfile -ExecutionPolicy Bypass -WorkingDirectory "%SCRIPT_DIR%" -File "%TEMP_SCRIPT%"
)

echo Instalador iniciado!
echo.
echo Aguarde a conclusao da instalacao no terminal aberto.
timeout /t 3 >nul
exit
