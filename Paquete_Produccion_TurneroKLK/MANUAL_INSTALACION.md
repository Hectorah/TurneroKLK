# Manual de Instalación en Producción — TurneroKLK

Este paquete contiene todo lo necesario (compilado y listo para usar) para instalar **TurneroKLK** como **Servicio de Windows** permanente en el equipo servidor, operar la interfaz **Web** y desplegar la aplicación **Android (.apk)** en kioscos, televisores/visores LED y teléfonos/tablets de mostrador.

---

## 1. Contenido del Paquete

- `APK/TurneroKLK.apk`: Aplicación Android compilada en modo producción (`release`).
- `Servidor/`: Servidor unificado Node.js (HTTP + WebSocket + bundle Web compilado en `public/` + dependencias `node_modules/` + `nssm.exe` para servicio de Windows).
  - `1_Instalar_Servicio.bat`: Instalador automático en 1 clic como Servicio de Windows (`TurneroKLK`).
  - `2_Estado_y_Reinicio.bat`: Utilidad para comprobar estado, ver IPs locales, consultar logs o reiniciar el servicio.
  - `3_Desinstalar_Servicio.bat`: Desinstalador limpio del servicio y regla de Firewall.
  - `.env` / `.env.example`: Archivo de parametrización por cliente.
- `MANUAL_INSTALACION.md` y `LEEME_PRIMERO.txt`: Guías de instalación y operación.

---

## 2. Requisitos del Equipo Servidor (Windows)

1. **Sistema Operativo**: Windows 10, Windows 11 o Windows Server 2016+.
2. **Node.js LTS (v18 o superior)**: descargar e instalar desde [nodejs.org](https://nodejs.org/) (si no está instalado todavía en el equipo destino).
3. **Red Local estable**: Se recomienda asignar una **IP estática** al equipo servidor en el router o en Windows para que las tablets/TV/teléfonos no pierdan la conexión si cambia la IP tras un reinicio eléctrico.
4. **Permisos de Administrador** en Windows para registrar el servicio y abrir el puerto en el Firewall.

---

## 3. Instalación del Servidor como Servicio de Windows

1. Copie la carpeta `Servidor` a una ruta fija del equipo destino, por ejemplo:
   `C:\TurneroKLK\Servidor`
   *(Evite carpetas temporales como Escritorio o Descargas para que no se borre o mueva por accidente).*
2. Revise el archivo `C:\TurneroKLK\Servidor\.env` con el Bloc de Notas si desea ajustar parámetros iniciales antes de arrancar:
   - `PORT=8005` (puerto TCP HTTP/WebSocket).
   - `APP_TITLE` y `STORE_NAME` (título y nombre visible del comercio).
   - `PRIMARY_COLOR` (color principal hexadecimal sin `#`, ej. `4F46E5`).
   - `ENABLE_SCREEN_*` y `ENABLE_*` (habilitación de pantallas y módulos como `ENABLE_TURNO_RAPIDO=false`).
   - `DB_ENABLED=false` (cambiar a `true` y completar `SQL_SERVER`, `SQL_DATABASE`, `SQL_USER`, `SQL_PASSWORD` si se integrará con SQL Server / KLKPOS).
3. Haga **clic derecho** sobre **`1_Instalar_Servicio.bat`** y seleccione **"Ejecutar como administrador"**.

### ¿Qué hace automáticamente `1_Instalar_Servicio.bat`?
- Crea `.env` desde `.env.example` si no existe.
- Verifica `Node.js` y dependencias (`node_modules`).
- Registra el servicio **`TurneroKLK`** mediante `NSSM` con:
  - **Inicio automático** al encender Windows (`SERVICE_AUTO_START`).
  - **Reinicio automático** en 3 segundos ante cualquier caída inesperada (`AppExit Default Restart`).
  - **Rotación automática de logs** en `Servidor\logs\stdout.log` y `stderr.log` (máximo 10 MB por archivo).
- Crea la regla de entrada en el **Firewall de Windows** para el puerto configurado (`8005` TCP) para permitir conexiones desde la red local.
- Inicia el servicio y verifica `http://localhost:8005/status`.
- Imprime en pantalla la **IP local exacta** del equipo (ej. `192.168.1.50:8005`) para conectarse desde los demás dispositivos.

---

## 4. Validación Rápida tras Instalar el Servicio

1. En el mismo servidor, abra el navegador e ingrese a:
   `http://localhost:8005`
   También puede verificar la API de salud en:
   `http://localhost:8005/status` (debe responder `"status": "online"`).
2. Desde otro PC o tablet en la misma red Wi-Fi / LAN, abra:
   `http://<IP_DEL_SERVIDOR>:8005`
   Si no carga desde otro equipo, confirme que la red Windows esté en perfil **Privada** y no **Pública**, o ejecute `2_Estado_y_Reinicio.bat` -> opción `1`.

---

## 5. Instalación del APK en Dispositivos Android

1. Copie el archivo **`APK/TurneroKLK.apk`** al teléfono, tablet o Android TV.
2. Ábralo e instálelo (si Android solicita permiso, active *"Permitir desde esta fuente"*).
3. Al abrir la app por primera vez:
   - Ingrese la **IP del servidor** (ej. `192.168.1.50`) y el **Puerto** (`8005`), luego presione **Conectar**.
   - Seleccione el **Rol del dispositivo**:
     - **Kiosco Digital**: pantalla táctil para clientes (soporta cédula, validación API/SQL y turno rápido parametrizable).
     - **Visor LED**: pantalla TV de llamados con vitrina de productos y colores por área.
     - **Panel de Control / Mostrador**: operación de llamados, creación de áreas/mostradores, gestión multimedia y parametrización del sistema.
     - **Publicidad** / **Estadísticas en Vivo** / **Seguimiento Detallado** / **Seguimiento por Pedido**.

> **Nota para salir de modos de pantalla dedicada en Android:**
> - En **Kiosco Digital**, **Visor LED** o **Estadísticas en Vivo**: realice **3 toques seguidos (triple tap)** sobre el logotipo del encabezado para volver a la selección de rol.
> - En **Panel de Control**, **Publicidad** y **Seguimiento**: use los **gestos o botón Atrás** propios del teléfono.
> - En **Selección de Rol**: mantenga presionado (**pulsación larga**) el logotipo superior para restablecer la IP del servidor.

---

## 6. Mantenimiento y Respaldo en Producción

- **Reiniciar o ver logs**: ejecute `2_Estado_y_Reinicio.bat`.
- **Respaldar configuración, áreas, productos y medios**: guarde periódicamente el archivo `Servidor\store_state.json`, `Servidor\.env` y la carpeta `Servidor\uploads\`.
- **Cambiar configuración en caliente**: casi todos los parámetros (pantallas visibles, módulos, color principal, áreas, mostradores, vitrina y publicidad) pueden editarse directamente desde el **Panel de Control → Sistema** sin reiniciar el servicio.
- **Desinstalar el servicio**: ejecute `3_Desinstalar_Servicio.bat` como **Administrador**.
