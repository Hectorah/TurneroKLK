@echo off
setlocal EnableDelayedExpansion
title TurneroKLK - Administracion del Servicio

set "SERVICE_NAME=TurneroKLK"
set "APP_DIR=%~dp0"
if "%APP_DIR:~-1%"=="\" set "APP_DIR=%APP_DIR:~0,-1%"
set "NSSM_EXE=%APP_DIR%\nssm.exe"

set "SERVER_PORT=8005"
if exist "%APP_DIR%\.env" (
    for /f "usebackq tokens=1,2 delims==" %%a in ("%APP_DIR%\.env") do (
        if /I "%%a"=="PORT" (
            if not "%%b"=="" set "SERVER_PORT=%%b"
        )
    )
)
set "SERVER_PORT=%SERVER_PORT: =%"

:menu
cls
echo ============================================================================
echo  TURNEROKLK - ESTADO Y CONTROL DEL SERVICIO
echo ============================================================================
echo.
sc query "%SERVICE_NAME%" | findstr /I "STATE"
if %errorlevel% neq 0 (
    echo  Estado: El servicio "%SERVICE_NAME%" NO esta instalado.
)
echo.
echo  1. Verificar salud HTTP ^(http://localhost:%SERVER_PORT%/status^) y ver IPs
echo  2. Reiniciar servicio ^(requiere Administrador^)
echo  3. Detener servicio ^(requiere Administrador^)
echo  4. Iniciar servicio ^(requiere Administrador^)
echo  5. Ver ultimas 30 lineas de logs ^(stdout / stderr^)
echo  6. Abrir TurneroKLK Web en el navegador
echo  7. Salir
echo.
set /p "OPC=Seleccione una opcion (1-7): "

if "%OPC%"=="1" goto :check_http
if "%OPC%"=="2" goto :restart_svc
if "%OPC%"=="3" goto :stop_svc
if "%OPC%"=="4" goto :start_svc
if "%OPC%"=="5" goto :view_logs
if "%OPC%"=="6" goto :open_web
if "%OPC%"=="7" exit /b 0
goto :menu

:check_http
echo.
powershell -NoProfile -Command "try { $r = Invoke-RestMethod -Uri 'http://localhost:%SERVER_PORT%/status' -TimeoutSec 5; $r | ConvertTo-Json -Depth 3 } catch { Write-Host 'ERROR: No responde http://localhost:%SERVER_PORT%/status' -ForegroundColor Red }"
echo.
echo IPs locales para conectar dispositivos:
powershell -NoProfile -Command "Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } | ForEach-Object { Write-Host ('  -> ' + $_.IPAddress + ':%SERVER_PORT%') }"
echo.
pause
goto :menu

:restart_svc
echo.
"%NSSM_EXE%" restart "%SERVICE_NAME%"
pause
goto :menu

:stop_svc
echo.
"%NSSM_EXE%" stop "%SERVICE_NAME%"
pause
goto :menu

:start_svc
echo.
"%NSSM_EXE%" start "%SERVICE_NAME%"
pause
goto :menu

:view_logs
echo.
echo --- Ultimas lineas de logs\stdout.log ---
if exist "%APP_DIR%\logs\stdout.log" (
    powershell -NoProfile -Command "Get-Content '%APP_DIR%\logs\stdout.log' -Tail 20"
) else (
    echo (Sin stdout.log aun)
)
echo.
echo --- Ultimas lineas de logs\stderr.log ---
if exist "%APP_DIR%\logs\stderr.log" (
    powershell -NoProfile -Command "Get-Content '%APP_DIR%\logs\stderr.log' -Tail 20"
) else (
    echo (Sin stderr.log aun)
)
echo.
pause
goto :menu

:open_web
start "" "http://localhost:%SERVER_PORT%"
goto :menu
