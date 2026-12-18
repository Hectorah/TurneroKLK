@echo off
setlocal EnableDelayedExpansion
title TurneroKLK - Instalador de Servicio de Windows

:: Verificar privilegios de Administrador
openfiles >nul 2>&1
if %errorlevel% neq 0 (
    echo ============================================================================
    echo  ERROR: Debe ejecutar este instalador como ADMINISTRADOR.
    echo  Haga clic derecho sobre "1_Instalar_Servicio.bat" y seleccione:
    echo  "Ejecutar como administrador"
    echo ============================================================================
    pause
    exit /b 1
)

set "SERVICE_NAME=TurneroKLK"
set "DISPLAY_NAME=TurneroKLK - Servidor Unificado"
set "DESCRIPTION=Servicio Windows de TurneroKLK (Web, Kiosco, Visor LED y WebSocket)"

set "APP_DIR=%~dp0"
if "%APP_DIR:~-1%"=="\" set "APP_DIR=%APP_DIR:~0,-1%"
set "LOGS_DIR=%APP_DIR%\logs"
set "UPLOADS_DIR=%APP_DIR%\uploads"
set "NSSM_EXE=%APP_DIR%\nssm.exe"
set "NODE_EXE=C:\Program Files\nodejs\node.exe"

echo.
echo ============================================================================
echo  INSTALACION DE SERVICIO DE PRODUCCION - TURNEROKLK
echo ============================================================================
echo.

:: 1. Crear .env desde .env.example si no existe
if not exist "%APP_DIR%\.env" (
    if exist "%APP_DIR%\.env.example" (
        echo [+] Creando archivo .env inicial desde .env.example...
        copy /Y "%APP_DIR%\.env.example" "%APP_DIR%\.env" >nul
    ) else (
        echo [!] ADVERTENCIA: No se encontro .env ni .env.example.
    )
)

:: 2. Leer PORT desde .env (por defecto 8005)
set "SERVER_PORT=8005"
if exist "%APP_DIR%\.env" (
    for /f "usebackq tokens=1,2 delims==" %%a in ("%APP_DIR%\.env") do (
        if /I "%%a"=="PORT" (
            if not "%%b"=="" set "SERVER_PORT=%%b"
        )
    )
)
set "SERVER_PORT=%SERVER_PORT: =%"
echo [+] Puerto configurado: %SERVER_PORT%

:: 3. Verificar Node.js
if not exist "%NODE_EXE%" (
    where node.exe >nul 2>nul
    if %errorlevel% equ 0 (
        for /f "tokens=*" %%i in ('where node.exe') do (
            set "NODE_EXE=%%i"
            goto :node_found
        )
    ) else (
        echo.
        echo ERROR: Node.js no esta instalado en el equipo.
        echo Instale Node.js LTS ^(18 o superior^) desde https://nodejs.org/
        echo Luego vuelva a ejecutar este instalador.
        echo.
        pause
        exit /b 1
    )
)
:node_found
echo [+] Node.exe: %NODE_EXE%

:: 4. Verificar NSSM y node_modules
if not exist "%NSSM_EXE%" (
    echo ERROR: No se encontro nssm.exe en %APP_DIR%
    pause
    exit /b 1
)
if not exist "%APP_DIR%\node_modules" (
    echo [+] Instalando dependencias de Node.js...
    pushd "%APP_DIR%"
    call npm install --omit=dev
    if !errorlevel! neq 0 (
        popd
        echo ERROR: Fallo npm install. Verifique conexion o copie node_modules.
        pause
        exit /b 1
    )
    popd
)

if not exist "%LOGS_DIR%" mkdir "%LOGS_DIR%"
if not exist "%UPLOADS_DIR%" mkdir "%UPLOADS_DIR%"

:: 5. Si el servicio ya existia, detenerlo y limpiarlo para reinstalacion limpia
sc query "%SERVICE_NAME%" >nul 2>&1
if %errorlevel% equ 0 (
    echo [+] Servicio previo detectado. Deteniendo y actualizando configuracion...
    "%NSSM_EXE%" stop "%SERVICE_NAME%" >nul 2>&1
    timeout /t 2 /nobreak >nul
    "%NSSM_EXE%" remove "%SERVICE_NAME%" confirm >nul 2>&1
    timeout /t 1 /nobreak >nul
)

:: 6. Instalar servicio con NSSM y politicas de auto-recuperacion
echo [+] Registrando servicio de Windows "%SERVICE_NAME%"...
"%NSSM_EXE%" install "%SERVICE_NAME%" "%NODE_EXE%" "server.js"
if %errorlevel% neq 0 (
    echo ERROR: No se pudo registrar el servicio con NSSM.
    pause
    exit /b 1
)

"%NSSM_EXE%" set "%SERVICE_NAME%" AppDirectory "%APP_DIR%"
"%NSSM_EXE%" set "%SERVICE_NAME%" DisplayName "%DISPLAY_NAME%"
"%NSSM_EXE%" set "%SERVICE_NAME%" Description "%DESCRIPTION%"
"%NSSM_EXE%" set "%SERVICE_NAME%" Start SERVICE_AUTO_START
"%NSSM_EXE%" set "%SERVICE_NAME%" AppStdout "%LOGS_DIR%\stdout.log"
"%NSSM_EXE%" set "%SERVICE_NAME%" AppStderr "%LOGS_DIR%\stderr.log"
"%NSSM_EXE%" set "%SERVICE_NAME%" AppRotateFiles 1
"%NSSM_EXE%" set "%SERVICE_NAME%" AppRotateOnline 1
"%NSSM_EXE%" set "%SERVICE_NAME%" AppRotateBytes 10485760
"%NSSM_EXE%" set "%SERVICE_NAME%" AppExit Default Restart
"%NSSM_EXE%" set "%SERVICE_NAME%" AppThrottle 1500
"%NSSM_EXE%" set "%SERVICE_NAME%" AppRestartDelay 3000

:: 7. Abrir puerto TCP en el Firewall de Windows para conexion de tablets, TV y APKs
echo [+] Configurando regla de Firewall de Windows ^(Puerto TCP %SERVER_PORT%^)...
netsh advfirewall firewall delete rule name="%SERVICE_NAME%" >nul 2>&1
netsh advfirewall firewall add rule name="%SERVICE_NAME%" dir=in action=allow protocol=TCP localport=%SERVER_PORT% >nul 2>&1

:: 8. Iniciar el servicio
echo [+] Iniciando servicio %SERVICE_NAME%...
"%NSSM_EXE%" start "%SERVICE_NAME%"
timeout /t 3 /nobreak >nul

echo.
echo [+] Verificando respuesta local en http://localhost:%SERVER_PORT%/status ...
powershell -NoProfile -Command "try { $r = Invoke-RestMethod -Uri 'http://localhost:%SERVER_PORT%/status' -TimeoutSec 5; Write-Host ('[OK] Servidor en linea: ' + $r.appTitle + ' (Estado: ' + $r.status + ')') -ForegroundColor Green } catch { Write-Host '[!] No respondio aun, revise logs\stderr.log si persiste.' -ForegroundColor Yellow }"

echo.
echo [+] Direcciones IP locales disponibles para conectar APKs y navegadores:
powershell -NoProfile -Command "Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } | ForEach-Object { Write-Host ('    -> http://' + $_.IPAddress + ':%SERVER_PORT%   (En APK ingrese IP: ' + $_.IPAddress + '  Puerto: %SERVER_PORT%)') }"

echo.
echo ============================================================================
echo  INSTALACION COMPLETA
echo  - El servicio arrancara automaticamente cada vez que encienda el PC.
echo  - Para revisar estado o reiniciar use: 2_Estado_y_Reinicio.bat
echo ============================================================================
echo.
pause
