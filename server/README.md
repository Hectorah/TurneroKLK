# Servidor WebSocket para Sistema de Turnos Carnicería

Servidor Node.js con WebSocket para sincronización en tiempo real de dispositivos Android en red local.

## Requisitos

- Node.js 16 o superior
- npm o pnpm

## Instalación

1. Navegar a la carpeta `server/`:
   ```bash
   cd server
   ```

2. Instalar dependencias:
   ```bash
   npm install
   # o
   pnpm install
   ```

## Ejecución

```bash
npm start
# o
node server.js
```

El servidor mostrará:
- URL HTTP: http://localhost:8005
- URL WebSocket: ws://localhost:8005
- IP local para dispositivos: 192.168.x.x:8005

## Endpoints

### WebSocket (ws://localhost:8005)

El servidor acepta los siguientes mensajes:

#### Eventos del Cliente → Servidor:
- `ISSUE_NEW_TICKET`: Emitir nuevo turno
- `CALL_NEXT_TICKET`: Llamar siguiente turno
- `SET_CURRENT_TICKET`: Establecer turno actual manualmente
- `SET_KIOSK_ENABLED`: Habilitar/deshabilitar kiosco
- `UPDATE_PROMO_IMAGES`: Actualizar imágenes promocionales
- `RESET_QUEUE`: Reiniciar cola de turnos
- `UPDATE_COLORS`: Actualizar paleta de colores
- `PING`: Mantener conexión activa

#### Eventos del Servidor → Cliente:
- `FULL_STATE`: Estado completo al conectar
- `TICKET_ISSUED`: Nuevo turno emitido
- `TICKET_CALLED`: Turno llamado
- `TICKET_UPDATED`: Turno actualizado
- `KIOSK_STATUS_CHANGED`: Estado del kiosco cambiado
- `PROMO_IMAGES_UPDATED`: Imágenes promocionales actualizadas
- `QUEUE_RESET`: Cola reiniciada
- `COLORS_UPDATED`: Colores actualizados
- `PONG`: Respuesta a ping

### HTTP (http://localhost:8005)

- `GET /status`: Verificar estado del servidor y clientes conectados

## Estado en Memoria

El servidor mantiene en memoria:
- `currentTicket`: Turno actual en atención
- `lastTicket`: Último turno emitido
- `kioskEnabled`: Estado del kiosco
- `promoImages`: URLs de imágenes promocionales
- `colorsMap`: Paleta de colores personalizada
- `connectedClients`: Clientes WebSocket conectados

## Configuración de Red

1. Ejecutar el servidor en tu PC
2. Anotar la IP local que muestra el servidor
3. En cada dispositivo Android, ingresar la IP en formato: `192.168.x.x:8005`
4. Todos los dispositivos deben estar en la misma red Wi-Fi

## Solución de Problemas

### El servidor no inicia
- Verificar que el puerto 8005 no esté en uso
- Reinstalar dependencias: `npm install`

### Los dispositivos no se conectan
- Verificar que todos estén en la misma red Wi-Fi
- Desactivar firewall temporalmente para pruebas
- Verificar que la IP sea correcta (no usar localhost)

### Pérdida de conexión
- El servidor reconecta automáticamente cada 5 segundos
- Los dispositivos envían ping cada 30 segundos

## Licencia

Uso interno para sistema de turnos carnicería.