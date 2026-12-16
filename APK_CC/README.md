# Turnero - Gestor de Turnos Multiplataforma

Sistema de turnos multiplataforma con sincronización en tiempo real mediante WebSocket. Permite conectar múltiples dispositivos (Kiosco, TV, Mostrador) en una red Wi-Fi local.

## Características

- ✅ **Sincronización en tiempo real**: Todos los dispositivos se actualizan instantáneamente
- ✅ **Configuración dinámica de IP**: Ingresa la IP del servidor al iniciar la app
- ✅ **Reconexión automática**: Tolerante a fallos de red Wi-Fi
- ✅ **Estado persistente**: El servidor mantiene el estado en memoria
- ✅ **Multiplataforma**: Misma APK para todos los dispositivos
- ✅ **Interfaz adaptativa**: Se ajusta a tablets, TVs y celulares

## Arquitectura

```
┌─────────────────┐     Wi-Fi Local     ┌─────────────────┐
│   Dispositivo   │◄──────────────────►│   Servidor      │
│   Android 1     │    WebSocket       │   Node.js       │
│   (Kiosco)      │                    │   (PC)          │
└─────────────────┘                    └─────────────────┘
         ▲                                       ▲
         │                                       │
         ▼                                       ▼
┌─────────────────┐                    ┌─────────────────┐
│   Dispositivo   │                    │   Estado Global │
│   Android 2     │                    │   - Turnos      │
│   (TV)          │                    │   - Kiosco      │
└─────────────────┘                    │   - Imágenes    │
         ▲                             │   - Colores     │
         │                             └─────────────────┘
         ▼
┌─────────────────┐
│   Dispositivo   │
│   Android 3     │
│   (Mostrador)   │
└─────────────────┘
```

## Instalación

### 1. Servidor Node.js (PC)

```bash
# Navegar a la carpeta del servidor
cd server

# Instalar dependencias
npm install

# Iniciar servidor
npm start
```

El servidor mostrará:
- URL HTTP: `http://localhost:8005`
- URL WebSocket: `ws://localhost:8005`
- **IP local para dispositivos**: `192.168.x.x:8005` (¡Anota esta IP!)

### 2. Aplicación Flutter (Dispositivos Android)

```bash
# Instalar dependencias
flutter pub get

# Ejecutar en modo desarrollo
flutter run

# O construir APK
flutter build apk --release
```

## Configuración de Red

### Primera Ejecución (Cada Dispositivo)

1. **Instalar la APK** en cada dispositivo Android
2. **Abrir la aplicación**
3. **Ingresar la IP del servidor** (ej: `192.168.1.10:8005`)
4. **Seleccionar el rol** del dispositivo:
   - **Kiosco**: Para que los clientes saquen turnos
   - **TV**: Para mostrar turnos en pantalla grande
   - **Mostrador**: Para que el carnicero llame turnos

### Cambiar Configuración

- **En la pantalla de selección de roles**: Toca "Cambiar configuración"
- **Restablecer IP**: Mantén presionado el título "SISTEMA DE TURNOS" por 2 segundos

## Protocolo WebSocket

### Eventos del Cliente → Servidor
- `ISSUE_NEW_TICKET`: Emitir nuevo turno
- `CALL_NEXT_TICKET`: Llamar siguiente turno
- `SET_CURRENT_TICKET`: Establecer turno manualmente
- `SET_KIOSK_ENABLED`: Habilitar/deshabilitar kiosco
- `UPDATE_PROMO_IMAGES`: Cambiar imágenes del carrusel
- `RESET_QUEUE`: Reiniciar todos los turnos
- `UPDATE_COLORS`: Actualizar tema de colores
- `PING`: Mantener conexión activa

### Eventos del Servidor → Cliente
- `FULL_STATE`: Estado completo al conectar
- `TICKET_ISSUED`: Nuevo turno emitido
- `TICKET_CALLED`: Turno llamado
- `TICKET_UPDATED`: Turno actualizado
- `KIOSK_STATUS_CHANGED`: Estado del kiosco cambiado
- `PROMO_IMAGES_UPDATED`: Imágenes actualizadas
- `QUEUE_RESET`: Cola reiniciada
- `COLORS_UPDATED`: Colores actualizados
- `PONG`: Respuesta a ping

## Solución de Problemas

### Los dispositivos no se conectan
1. Verifica que todos estén en la **misma red Wi-Fi**
2. Asegúrate de usar la **IP correcta** (no `localhost`)
3. Desactiva temporalmente el **firewall** de la PC para pruebas
4. Verifica que el **servidor esté ejecutándose** (`npm start`)

### Pérdida de sincronización
- La app **reconecta automáticamente** cada 5 segundos
- El servidor **mantiene el estado** en memoria
- Al reconectar, los dispositivos **reciben el estado actual**

### La IP no aparece en el servidor
- Asegúrate de que la PC esté **conectada por cable o Wi-Fi**
- En Windows, ejecuta `ipconfig` para ver las IPs
- En el servidor, busca la línea: `IP local para dispositivos:`

## Estructura del Proyecto

```
turnero/
├── lib/
│   ├── core/
│   │   ├── services/
│   │   │   ├── queue_manager.dart      # Gestión de turnos
│   │   │   ├── websocket_service.dart  # Conexión WebSocket
│   │   │   └── role_service.dart       # Gestión de roles
│   │   └── utils/
│   ├── features/
│   │   ├── ip_configuration/           # Configuración de IP
│   │   ├── role_selection/             # Selección de rol
│   │   ├── kiosk/                      # Pantalla de kiosco
│   │   ├── led_display/                # Pantalla de TV
│   │   └── control_panel/              # Panel de control
│   ├── theme/                          # Temas y colores
│   └── widgets/                        # Widgets reutilizables
├── server/
│   ├── server.js                       # Servidor Node.js
│   ├── package.json                    # Dependencias
│   └── README.md                       # Instrucciones servidor
└── pubspec.yaml                        # Dependencias Flutter
```

## Desarrollo

### Agregar nuevas funcionalidades
1. **En el servidor** (`server/server.js`):
   - Agregar nuevo caso en el switch de mensajes
   - Actualizar el estado global
   - Enviar broadcast a todos los clientes

2. **En la app Flutter**:
   - Agregar método en `WebSocketService`
   - Actualizar `QueueManager` si es necesario
   - Modificar la UI correspondiente

### Pruebas locales
```bash
# Servidor
cd server && npm start

# App (3 terminales diferentes)
flutter run -d emulator-5554  # Kiosco
flutter run -d emulator-5556  # TV  
flutter run -d emulator-5558  # Mostrador
```

## Licencia

Uso interno para Turnero - Gestor de Turnos Multiplataforma.
