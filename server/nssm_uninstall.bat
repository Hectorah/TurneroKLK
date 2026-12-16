@echo off
REM ==============================================================================
REM Script de Desinstalación de Servicio de Windows con NSSM
REM Autor: Antigravity - Ingeniero Senior Retail
REM ==============================================================================

:: Verificar privilegios de administrador
openfiles >nul 2>&1
if %errorlevel% neq 0 (
    echo ============================================================
    echo ERROR: Este script debe ejecutarse como ADMINISTRADOR.
    echo Por favor, haz clic derecho sobre el archivo y selecciona
    echo "Ejecutar como administrador".
    echo ============================================================
    pause
    exit /b 1
)

REM ==========================================
REM CONFIGURACIÓN DEL SERVICIO
REM ==========================================
set "SERVICE_NAME=TurneroKLK"

REM Ruta por defecto del ejecutable de NSSM
set "NSSM_EXE=nssm.exe"

REM Directorio de la aplicacion
set "APP_DIR=%~dp0"
if "%APP_DIR:~-1%"=="\" set "APP_DIR=%APP_DIR:~0,-1%"

REM Validar existencia de NSSM.exe
where %NSSM_EXE% >nul 2>nul
if %errorlevel% neq 0 (
    if not exist "%APP_DIR%\nssm.exe" (
        echo [!] No se encontro nssm.exe en el PATH ni en la carpeta actual.
        set /p "NSSM_EXE=Por favor, ingresa la ruta completa a nssm.exe (ej. C:\Herramientas\nssm.exe): "
    ) else (
        set "NSSM_EXE=%APP_DIR%\nssm.exe"
    )
)

REM Verificar si la ruta ingresada o detectada es valida
if not exist "%NSSM_EXE%" (
    echo ERROR: El ejecutable de NSSM no existe en la ruta especificada: %NSSM_EXE%
    pause
    exit /b 1
)

echo.
echo [+] Deteniendo el servicio %SERVICE_NAME%...
"%NSSM_EXE%" stop "%SERVICE_NAME%"

echo.
echo [+] Eliminando el servicio %SERVICE_NAME% de Windows...
"%NSSM_EXE%" remove "%SERVICE_NAME%" confirm

echo.
echo ============================================================
echo Servicio "%SERVICE_NAME%" detenido y desinstalado con exito.
echo ============================================================
echo.
pause
