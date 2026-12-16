@echo off
REM ==============================================================================
REM Script de Instalación de Servicio de Windows con NSSM
REM Autor: Antigravity - Ingeniero Senior Retail
REM ==============================================================================

:: Verificar privilegios de administrador (NSSM los requiere para crear servicios)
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
set "DISPLAY_NAME=TurneroKLK - Servidor Unificado"
set "DESCRIPTION=Servicio de Windows para TurneroKLK (Web, APK y SQL Server opcional)"

REM Ruta por defecto del ejecutable de NSSM
set "NSSM_EXE=nssm.exe"

REM Ruta detectada o por defecto de Node.exe
set "NODE_EXE=C:\Program Files\nodejs\node.exe"

REM Directorio de la aplicacion (directorio actual del script)
set "APP_DIR=%~dp0"
:: Remover la barra invertida del final de la ruta si existe
if "%APP_DIR:~-1%"=="\" set "APP_DIR=%APP_DIR:~0,-1%"

set "APP_SCRIPT=server.js"
set "LOGS_DIR=%APP_DIR%\logs"

echo.
echo [+] Iniciando proceso de instalacion del servicio...
echo.

REM Validar si Node.exe existe en la ruta por defecto
if not exist "%NODE_EXE%" (
    echo [!] Node.exe no se encontro en: %NODE_EXE%
    echo [+] Buscando Node en el PATH del sistema...
    where node.exe >nul 2>nul
    if %errorlevel% equ 0 (
        for /f "tokens=*" %%i in ('where node.exe') do set "NODE_EXE=%%i"
    ) else (
        echo ERROR: Node.js no esta instalado o no se encuentra en el PATH.
        pause
        exit /b 1
    )
)
echo [+] Node.exe detectado en: %NODE_EXE%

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
echo [+] NSSM detectado en: %NSSM_EXE%

REM Crear el directorio de logs si no existe
if not exist "%LOGS_DIR%" (
    echo [+] Creando directorio de logs: %LOGS_DIR%
    mkdir "%LOGS_DIR%"
)

REM ==========================================
REM INSTALACIÓN Y CONFIGURACIÓN CON NSSM
REM ==========================================

echo.
echo [+] Instalando el servicio de Windows: %SERVICE_NAME%
"%NSSM_EXE%" install "%SERVICE_NAME%" "%NODE_EXE%" "%APP_SCRIPT%"
if %errorlevel% neq 0 (
    echo [!] El servicio ya existe o hubo un error al crearlo.
    echo [+] Intentando re-configurar el servicio existente...
)

echo [+] Configurando directorio de trabajo: %APP_DIR%
"%NSSM_EXE%" set "%SERVICE_NAME%" AppDirectory "%APP_DIR%"

echo [+] Configurando nombres y descripciones...
"%NSSM_EXE%" set "%SERVICE_NAME%" DisplayName "%DISPLAY_NAME%"
"%NSSM_EXE%" set "%SERVICE_NAME%" Description "%DESCRIPTION%"
"%NSSM_EXE%" set "%SERVICE_NAME%" Start SERVICE_AUTO_START

echo [+] Configurando salida de logs (Salida y Errores)...
"%NSSM_EXE%" set "%SERVICE_NAME%" AppStdout "%LOGS_DIR%\stdout.log"
"%NSSM_EXE%" set "%SERVICE_NAME%" AppStderr "%LOGS_DIR%\stderr.log"

echo [+] Configurando rotacion automatica de logs (Max 10MB por archivo)...
"%NSSM_EXE%" set "%SERVICE_NAME%" AppRotateFiles 1
"%NSSM_EXE%" set "%SERVICE_NAME%" AppRotateOnline 1
"%NSSM_EXE%" set "%SERVICE_NAME%" AppRotateBytes 10485760

echo.
echo [+] Iniciando el servicio: %SERVICE_NAME%
"%NSSM_EXE%" start "%SERVICE_NAME%"

if %errorlevel% equ 0 (
    echo.
    echo ==============================================================================
    echo  SERVICIO INSTALADO E INICIADO CON EXITO
    echo ==============================================================================
    echo  - Nombre del Servicio: %SERVICE_NAME%
    echo  - Ruta de Logs: %LOGS_DIR%
    echo  - Si el servicio se detiene, NSSM lo reiniciara de forma automatica.
    echo ==============================================================================
) else (
    echo.
    echo [!] El servicio se instalo pero no pudo iniciarse automaticamente.
    echo [+] Intente iniciarlo manualmente desde la consola de Servicios de Windows (services.msc).
)
echo.
pause
