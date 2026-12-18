@echo off
title TurneroKLK - Desinstalar Servicio

openfiles >nul 2>&1
if %errorlevel% neq 0 (
    echo ============================================================================
    echo  ERROR: Ejecute este archivo como ADMINISTRADOR.
    echo ============================================================================
    pause
    exit /b 1
)

set "SERVICE_NAME=TurneroKLK"
set "APP_DIR=%~dp0"
if "%APP_DIR:~-1%"=="\" set "APP_DIR=%APP_DIR:~0,-1%"
set "NSSM_EXE=%APP_DIR%\nssm.exe"

echo.
echo [+] Deteniendo servicio %SERVICE_NAME%...
"%NSSM_EXE%" stop "%SERVICE_NAME%" >nul 2>&1
timeout /t 2 /nobreak >nul

echo [+] Eliminando servicio %SERVICE_NAME%...
"%NSSM_EXE%" remove "%SERVICE_NAME%" confirm

echo [+] Eliminando regla de Firewall...
netsh advfirewall firewall delete rule name="%SERVICE_NAME%" >nul 2>&1

echo.
echo Servicio "%SERVICE_NAME%" desinstalado correctamente.
echo.
pause
