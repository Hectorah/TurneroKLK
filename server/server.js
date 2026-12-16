const express = require('express');
const WebSocket = require('ws');
const http = require('http');
const os = require('os');
const path = require('path');
const fs = require('fs');
const multer = require('multer');

const { envConfig } = require('./config/env');
const dbService = require('./services/dbService');
const queueService = require('./services/queueService');

const PORT = envConfig.port;
const app = express();
const server = http.createServer(app);
const wss = new WebSocket.Server({ server });

const connectedClients = new Set();

// Crear carpeta de uploads si no existe
const UPLOADS_DIR = path.join(__dirname, 'uploads');
if (!fs.existsSync(UPLOADS_DIR)) {
  fs.mkdirSync(UPLOADS_DIR, { recursive: true });
}

// Configuración de Multer para subida de archivos
const storage = multer.diskStorage({
  destination: (req, file, cb) => cb(null, UPLOADS_DIR),
  filename: (req, file, cb) => {
    const uniqueSuffix = `${Date.now()}-${Math.round(Math.random() * 1e9)}`;
    const ext = path.extname(file.originalname);
    cb(null, uniqueSuffix + ext);
  },
});

const upload = multer({
  storage,
  limits: { fileSize: 150 * 1024 * 1024 },
  fileFilter: (req, file, cb) => {
    const allowedExtensions = /\.(jpeg|jpg|png|gif|webp|mp4|webm)$/i;
    const isImageOrVideoMime =
      file.mimetype &&
      (file.mimetype.startsWith('image/') || file.mimetype.startsWith('video/'));
    const isAllowedExt = allowedExtensions.test(file.originalname);

    if (isImageOrVideoMime || isAllowedExt) {
      cb(null, true);
    } else {
      cb(new Error(`Tipo de archivo no soportado: ${file.mimetype} (${file.originalname})`));
    }
  },
});

// Middleware CORS
app.use((req, res, next) => {
  res.header('Access-Control-Allow-Origin', envConfig.corsOrigin || '*');
  res.header('Access-Control-Allow-Methods', 'GET, PUT, POST, DELETE, OPTIONS');
  res.header('Access-Control-Allow-Headers', 'Content-Type, Authorization, X-Admin-Pin');
  if (req.method === 'OPTIONS') {
    return res.sendStatus(200);
  }
  next();
});

app.use(express.json());

// Servir archivos subidos
app.use(
  '/uploads',
  express.static(UPLOADS_DIR, {
    setHeaders: (res, filePath) => {
      const ext = path.extname(filePath).toLowerCase();
      const mimeTypes = {
        '.jpg': 'image/jpeg',
        '.jpeg': 'image/jpeg',
        '.png': 'image/png',
        '.gif': 'image/gif',
        '.webp': 'image/webp',
        '.mp4': 'video/mp4',
        '.webm': 'video/webm',
      };
      if (mimeTypes[ext]) {
        res.setHeader('Content-Type', mimeTypes[ext]);
      }
      res.setHeader('Cache-Control', 'public, max-age=3600');
    },
  })
);

// Detección de compilado web de Flutter
const FLUTTER_WEB_CANDIDATES = [
  path.join(__dirname, 'public'),
  path.join(__dirname, 'web'),
  path.join(__dirname, 'build', 'web'),
  path.join(__dirname, '../APK_CC/build/web'),
  path.join(__dirname, '../build/web'),
];

let FLUTTER_WEB_PATH = path.join(__dirname, 'public');
for (const candidate of FLUTTER_WEB_CANDIDATES) {
  if (fs.existsSync(path.join(candidate, 'index.html'))) {
    FLUTTER_WEB_PATH = candidate;
    break;
  }
}

if (fs.existsSync(path.join(FLUTTER_WEB_PATH, 'index.html'))) {
  console.log(`✅ Sirviendo Flutter Web desde: ${FLUTTER_WEB_PATH}`);
} else {
  console.log('⚠️  No se encontró index.html de Flutter Web aún. Ejecuta "flutter build web".');
}

function getLocalIP() {
  const interfaces = os.networkInterfaces();
  for (const name of Object.keys(interfaces)) {
    for (const iface of interfaces[name]) {
      if (iface.family === 'IPv4' && !iface.internal) {
        return iface.address;
      }
    }
  }
  return '127.0.0.1';
}

function getBaseUrl(req) {
  const host = req.headers.host || `${getLocalIP()}:${PORT}`;
  return `http://${host}`;
}

function broadcast(message) {
  const payload = JSON.stringify(message);
  connectedClients.forEach((client) => {
    if (client.readyState === WebSocket.OPEN) {
      client.send(payload);
    }
  });
}

function sendTo(ws, message) {
  if (ws.readyState === WebSocket.OPEN) {
    ws.send(JSON.stringify(message));
  }
}

function validateAdminPin(providedPin) {
  const requiredPin = queueService.state.systemConfig?.adminPin || '';
  if (!requiredPin) return true;
  return String(providedPin || '') === String(requiredPin);
}

// ==========================================
// API REST — Productos y Logo (Vitrina)
// ==========================================

app.get('/api/productos', (req, res) => {
  res.json({ success: true, data: queueService.state.productos });
});

app.put('/api/productos/update/:id', upload.single('imagen'), (req, res) => {
  try {
    const id = parseInt(req.params.id, 10);
    const idx = queueService.state.productos.findIndex((p) => p.id === id);
    if (idx === -1) {
      return res.status(404).json({ success: false, error: 'Producto no encontrado' });
    }

    const { tag, nombre, descripcion, precio, areaId } = req.body;
    if (tag !== undefined) queueService.state.productos[idx].tag = tag;
    if (nombre !== undefined) queueService.state.productos[idx].nombre = nombre;
    if (descripcion !== undefined) queueService.state.productos[idx].descripcion = descripcion;
    if (precio !== undefined) queueService.state.productos[idx].precio = precio;
    if (areaId !== undefined) queueService.state.productos[idx].areaId = areaId;

    if (req.file) {
      const oldUrl = queueService.state.productos[idx].imagenUrl;
      if (oldUrl && oldUrl.includes('/uploads/')) {
        const oldPath = path.join(UPLOADS_DIR, path.basename(oldUrl));
        if (fs.existsSync(oldPath)) fs.unlinkSync(oldPath);
      }
      queueService.state.productos[idx].imagenUrl = `/uploads/${req.file.filename}`;
    }

    queueService.saveState();
    broadcast({
      type: 'PRODUCTOS_UPDATED',
      data: { productos: queueService.state.productos },
    });

    res.json({ success: true, data: queueService.state.productos[idx] });
  } catch (error) {
    console.error('Error actualizando producto:', error);
    res.status(500).json({ success: false, error: error.message });
  }
});

app.get('/api/logo', (req, res) => {
  res.json({ success: true, data: { logoUrl: queueService.state.storeLogo } });
});

app.post('/api/logo/update', upload.single('logo'), (req, res) => {
  try {
    if (!req.file) {
      return res.status(400).json({ success: false, error: 'No se envió ninguna imagen' });
    }

    const oldLogo = queueService.state.storeLogo;
    if (oldLogo && oldLogo.includes('/uploads/')) {
      const oldPath = path.join(UPLOADS_DIR, path.basename(oldLogo));
      if (fs.existsSync(oldPath)) fs.unlinkSync(oldPath);
    }

    queueService.state.storeLogo = `/uploads/${req.file.filename}`;
    queueService.saveState();

    broadcast({
      type: 'LOGO_UPDATED',
      data: { logoUrl: queueService.state.storeLogo },
    });

    res.json({ success: true, data: { logoUrl: queueService.state.storeLogo } });
  } catch (error) {
    console.error('Error actualizando logo:', error);
    res.status(500).json({ success: false, error: error.message });
  }
});

app.post('/api/publicidad/upload', upload.single('imagen'), (req, res) => {
  try {
    if (!req.file) {
      return res.status(400).json({ success: false, error: 'No se envió ninguna imagen o video' });
    }
    const imageUrl = `/uploads/${req.file.filename}`;
    res.json({ success: true, data: { imageUrl } });
  } catch (error) {
    console.error('Error subiendo archivo de publicidad:', error);
    res.status(500).json({ success: false, error: error.message });
  }
});

// ==========================================
// API REST — Configuración, Métricas y SQL
// ==========================================

app.get('/api/config', (req, res) => {
  const safeConfig = { ...queueService.state.systemConfig };
  const hasPin = Boolean(safeConfig.adminPin);
  delete safeConfig.adminPin;
  res.json({
    success: true,
    data: {
      systemConfig: safeConfig,
      hasAdminPin: hasPin,
      colorsMap: queueService.state.colorsMap,
      dbEnabled: envConfig.db.enabled,
    },
  });
});

app.put('/api/config', (req, res) => {
  const pin = req.headers['x-admin-pin'] || req.body?.adminPin;
  if (!validateAdminPin(pin)) {
    return res.status(403).json({ success: false, error: 'PIN de administrador incorrecto' });
  }

  const updated = queueService.updateSystemConfig(req.body?.systemConfig || req.body || {});
  broadcast({ type: 'SYSTEM_CONFIG_UPDATED', data: { systemConfig: updated } });
  res.json({ success: true, data: updated });
});

app.post('/api/config/reset', (req, res) => {
  const pin = req.headers['x-admin-pin'] || req.body?.adminPin;
  if (!validateAdminPin(pin)) {
    return res.status(403).json({ success: false, error: 'PIN de administrador incorrecto' });
  }

  const reset = queueService.resetSystemConfigToEnv();
  broadcast({ type: 'SYSTEM_CONFIG_UPDATED', data: { systemConfig: reset } });
  res.json({ success: true, data: reset });
});

app.post('/api/config/verify-pin', (req, res) => {
  const valid = validateAdminPin(req.body?.pin);
  res.json({ success: valid, valid });
});

app.get('/api/estadisticas', (req, res) => {
  res.json({ success: true, data: queueService.getEstadisticas() });
});

app.get('/api/mostradores', (req, res) => {
  res.json({
    success: true,
    mostradores: queueService.state.mostradores.filter((m) => m.activo),
  });
});

app.get('/api/clientes/buscar/:cedula', async (req, res) => {
  const { cedula } = req.params;
  try {
    if (envConfig.db.enabled) {
      const cliente = await dbService.buscarClientePorCedula(cedula);
      if (cliente && cliente.NomCliente) {
        return res.json({
          success: true,
          found: true,
          source: 'sql',
          data: {
            cedula: cliente.RifCliente || cedula,
            nombre: cliente.NomCliente.toUpperCase(),
          },
        });
      }
    }
    res.json({ success: true, found: false, source: envConfig.db.enabled ? 'sql' : 'local', data: null });
  } catch (err) {
    res.status(500).json({ success: false, error: err.message });
  }
});

app.get('/api/seguimiento/detallado', async (req, res) => {
  const fecha = req.query.fecha || null;
  try {
    if (envConfig.db.enabled) {
      const rows = await dbService.obtenerSeguimientoDetallado(fecha);
      return res.json({ success: true, source: 'sql', data: rows || [] });
    }
    return res.json({ success: true, ...queueService.getLocalSeguimientoDetallado() });
  } catch (err) {
    console.error('[API] /api/seguimiento/detallado error:', err.message);
    res.status(500).json({
      success: false,
      error: err.message,
      fallback: queueService.getLocalSeguimientoDetallado(),
    });
  }
});

app.get('/api/seguimiento/pedidos', async (req, res) => {
  const fecha = req.query.fecha || null;
  try {
    if (envConfig.db.enabled) {
      const rows = await dbService.obtenerSeguimientoPorPedido(fecha);
      return res.json({ success: true, source: 'sql', data: rows || [] });
    }
    return res.json({ success: true, ...queueService.getLocalSeguimientoPedidos() });
  } catch (err) {
    console.error('[API] /api/seguimiento/pedidos error:', err.message);
    res.status(500).json({
      success: false,
      error: err.message,
      fallback: queueService.getLocalSeguimientoPedidos(),
    });
  }
});

app.get('/status', (req, res) => {
  res.json({
    status: 'online',
    appTitle: queueService.state.systemConfig?.appTitle || 'TurneroKLK',
    connectedClients: connectedClients.size,
    dbEnabled: envConfig.db.enabled,
    storeState: {
      areas: queueService.state.areas,
      mostradoresActivos: queueService.state.mostradores.filter((m) => m.activo).length,
      colaLength: queueService.state.colaClientes.length,
      pausado: queueService.state.pausado,
      productosCount: queueService.state.productos.length,
      hasLogo: Boolean(queueService.state.storeLogo),
    },
  });
});

app.get('/api/diagnostico', async (req, res) => {
  const baseUrl = getBaseUrl(req);
  const dbStatus = await dbService.testConnection();
  const uploadsExists = fs.existsSync(UPLOADS_DIR);
  const flutterIndexExists = fs.existsSync(path.join(FLUTTER_WEB_PATH, 'index.html'));

  res.json({
    diagnostico: 'TurneroKLK - Diagnóstico del servidor',
    baseUrlDetectada: baseUrl,
    timestamp: new Date().toISOString(),
    servidor: {
      puerto: PORT,
      ipLocal: getLocalIP(),
      uploadsDir: UPLOADS_DIR,
      uploadsExists,
      flutterWebDir: FLUTTER_WEB_PATH,
      flutterIndexExiste: flutterIndexExists,
    },
    database: dbStatus,
    systemConfig: queueService.state.systemConfig,
    estadisticas: queueService.getEstadisticas(),
  });
});

// Middleware de errores
app.use((err, req, res, next) => {
  if (err instanceof multer.MulterError) {
    return res.status(400).json({ success: false, error: `Error de subida: ${err.message}` });
  }
  if (err) {
    return res.status(400).json({ success: false, error: err.message });
  }
  next();
});

// SPA Routing para Flutter Web
app.get('*', (req, res, next) => {
  if (
    req.path.startsWith('/api/') ||
    req.path.startsWith('/uploads/') ||
    req.path.startsWith('/status')
  ) {
    return next();
  }

  if (fs.existsSync(FLUTTER_WEB_PATH)) {
    const requestedPath = path.join(FLUTTER_WEB_PATH, req.path);
    if (fs.existsSync(requestedPath) && fs.statSync(requestedPath).isFile()) {
      return res.sendFile(requestedPath);
    }
    const indexPath = path.join(FLUTTER_WEB_PATH, 'index.html');
    if (fs.existsSync(indexPath)) {
      return res.sendFile(indexPath);
    }
  }

  res.status(404).send('Compila Flutter Web primero ("flutter build web") y colócalo en server/public/.');
});

// ==========================================
// WebSocket — Manejo en tiempo real
// ==========================================

wss.on('connection', (ws) => {
  connectedClients.add(ws);
  console.log(`Cliente WS conectado (total: ${connectedClients.size})`);

  sendTo(ws, {
    type: 'FULL_STATE',
    data: queueService.getFullStatePayload(),
  });

  ws.on('message', async (rawMessage) => {
    try {
      const data = JSON.parse(rawMessage.toString());
      const payload = data.data || {};

      switch (data.type) {
        case 'ISSUE_NEW_TICKET': {
          try {
            const areaId = payload.areaId || (queueService.state.areas[0]?.id ?? 'general');
            const { area, itemCola } = queueService.issueNewTicket({
              areaId,
              cedula: payload.cedula || null,
              nombre: payload.nombre || null,
              rapido: Boolean(payload.rapido),
            });

            broadcast({
              type: 'TICKET_ISSUED',
              data: {
                areaId: area.id,
                lastTicket: area.lastTicket,
                ticket: itemCola,
              },
            });
            broadcast({
              type: 'QUEUE_UPDATED',
              data: { colaClientes: queueService.state.colaClientes },
            });
            broadcast({
              type: 'STATS_UPDATED',
              data: { estadisticas: queueService.getEstadisticas() },
            });

            // Enriquecer nombre desde SQL Server en segundo plano si se envió cédula sin nombre
            if (payload.cedula && !payload.nombre && envConfig.db.enabled) {
              dbService
                .buscarClientePorCedula(payload.cedula)
                .then((dbCli) => {
                  if (dbCli && dbCli.NomCliente) {
                    const upperName = dbCli.NomCliente.toUpperCase();
                    itemCola.nombre = upperName;
                    const displayCard = `${payload.cedula} - ${upperName}`;
                    queueService.ticketIdCards.set(itemCola.numero, displayCard);
                    queueService.saveState();

                    broadcast({
                      type: 'TICKET_ID_CARD_SET',
                      data: { ticketNumber: itemCola.numero, idCard: displayCard },
                    });
                    broadcast({
                      type: 'QUEUE_UPDATED',
                      data: { colaClientes: queueService.state.colaClientes },
                    });
                  }
                })
                .catch(() => {});
            }
          } catch (err) {
            sendTo(ws, { type: 'ERROR_OPERATION', data: { mensaje: err.message } });
          }
          break;
        }

        case 'CALL_NEXT_TICKET': {
          try {
            const areaId = payload.areaId || (queueService.state.areas[0]?.id ?? 'general');
            const { area, turno } = queueService.callNextTicket({
              areaId,
              mostrador: payload.mostrador || null,
              ticketId: payload.ticketId || null,
            });

            broadcast({
              type: 'TICKET_CALLED',
              data: {
                areaId: area.id,
                currentTicket: area.currentTicket,
                currentMostrador: area.currentMostrador,
                turno,
                historialLlamados: queueService.state.historialLlamados.slice(0, 10),
              },
            });
            broadcast({
              type: 'QUEUE_UPDATED',
              data: { colaClientes: queueService.state.colaClientes },
            });
            broadcast({
              type: 'STATS_UPDATED',
              data: { estadisticas: queueService.getEstadisticas() },
            });
          } catch (err) {
            sendTo(ws, { type: 'ERROR_OPERATION', data: { mensaje: err.message } });
          }
          break;
        }

        case 'RECALL_TICKET': {
          const areaId = payload.areaId || (queueService.state.areas[0]?.id ?? 'general');
          const area = queueService.state.areas.find((a) => a.id === areaId);
          const turno = queueService.turnoActualPorArea.get(areaId);
          if (area && area.currentTicket > 0) {
            broadcast({
              type: 'TICKET_RECALLED',
              data: {
                areaId: area.id,
                currentTicket: area.currentTicket,
                mostrador: payload.mostrador || turno?.mostrador || null,
                turno: turno || null,
              },
            });
          }
          break;
        }

        case 'FINISH_TICKET': {
          const areaId = payload.areaId || (queueService.state.areas[0]?.id ?? 'general');
          const resFinish = queueService.finishTicket({
            areaId,
            mostrador: payload.mostrador || null,
          });
          broadcast({ type: 'TICKET_FINISHED', data: resFinish });
          broadcast({
            type: 'STATS_UPDATED',
            data: { estadisticas: queueService.getEstadisticas() },
          });
          break;
        }

        case 'SKIP_TICKET': {
          try {
            const areaId = payload.areaId || (queueService.state.areas[0]?.id ?? 'general');
            const skipped = queueService.skipTicket({ areaId });
            broadcast({ type: 'TICKET_SKIPPED', data: { turno: skipped } });
            broadcast({
              type: 'QUEUE_UPDATED',
              data: { colaClientes: queueService.state.colaClientes },
            });
            broadcast({
              type: 'STATS_UPDATED',
              data: { estadisticas: queueService.getEstadisticas() },
            });
          } catch (err) {
            sendTo(ws, { type: 'ERROR_OPERATION', data: { mensaje: err.message } });
          }
          break;
        }

        case 'SET_CURRENT_TICKET': {
          try {
            const areaId = payload.areaId || (queueService.state.areas[0]?.id ?? 'general');
            const { area, turno } = queueService.setCurrentTicket({
              areaId,
              newTicketNumber: payload.newTicketNumber,
              mostrador: payload.mostrador || null,
            });
            broadcast({
              type: 'TICKET_UPDATED',
              data: {
                areaId: area.id,
                currentTicket: area.currentTicket,
                lastTicket: area.lastTicket,
                currentMostrador: area.currentMostrador,
                turno,
              },
            });
            broadcast({
              type: 'STATS_UPDATED',
              data: { estadisticas: queueService.getEstadisticas() },
            });
          } catch (err) {
            sendTo(ws, { type: 'ERROR_OPERATION', data: { mensaje: err.message } });
          }
          break;
        }

        case 'RESET_QUEUE': {
          const areas = queueService.resetQueue(payload.areaId || null);
          broadcast({ type: 'QUEUE_RESET', data: { areas } });
          broadcast({
            type: 'QUEUE_UPDATED',
            data: { colaClientes: queueService.state.colaClientes },
          });
          broadcast({
            type: 'STATS_UPDATED',
            data: { estadisticas: queueService.getEstadisticas() },
          });
          break;
        }

        case 'TOGGLE_PAUSA': {
          const pausado = queueService.togglePausa(
            payload.pausado !== undefined ? payload.pausado : null
          );
          broadcast({ type: 'PAUSA_UPDATED', data: { pausado } });
          broadcast({
            type: 'STATS_UPDATED',
            data: { estadisticas: queueService.getEstadisticas() },
          });
          break;
        }

        case 'ADD_AREA': {
          const newArea = payload.area;
          if (newArea && !queueService.state.areas.some((a) => a.id === newArea.id)) {
            const mostradoresIniciales = Array.isArray(newArea.mostradores)
              ? newArea.mostradores
              : Array.isArray(payload.mostradores)
                ? payload.mostradores
                : [];
            delete newArea.mostradores;

            newArea.currentTicket = 0;
            newArea.lastTicket = 0;
            newArea.currentMostrador = '';
            newArea.kioskEnabled = newArea.kioskEnabled !== undefined ? newArea.kioskEnabled : true;
            newArea.apiEnabled = newArea.apiEnabled !== undefined ? newArea.apiEnabled : false;
            newArea.apiUrl = newArea.apiUrl !== undefined ? newArea.apiUrl : '';
            newArea.ledColorPrimary = newArea.ledColorPrimary || '0xFFD32F2F';
            newArea.ledColorSecondary = newArea.ledColorSecondary || '0xFFFFD600';
            queueService.state.areas.push(newArea);

            queueService.syncMostradoresForArea(newArea.id, mostradoresIniciales);

            const baseId =
              queueService.state.productos.length > 0
                ? Math.max(...queueService.state.productos.map((p) => p.id)) + 1
                : 1;
            const carruseles = ['A', 'A', 'A', 'B', 'B', 'B'];
            const tags = ['OFERTA', 'PREMIUM', 'NUEVO', 'ESPECIAL', 'DESTACADO', 'PROMO'];
            for (let i = 0; i < 6; i++) {
              queueService.state.productos.push({
                id: baseId + i,
                areaId: newArea.id,
                tag: tags[i],
                nombre: `Producto ${i + 1} (${newArea.nombre})`,
                descripcion: `Descripción editable desde Vitrina (${newArea.nombre})`,
                precio: '$5.00',
                imagenUrl: '',
                carrusel: carruseles[i],
              });
            }

            queueService.saveState();
            broadcast({ type: 'AREAS_UPDATED', data: { areas: queueService.state.areas } });
            broadcast({
              type: 'MOSTRADORES_UPDATED',
              data: {
                mostradores: queueService.state.mostradores.filter((m) => m.activo),
                allMostradores: queueService.state.mostradores,
              },
            });
            broadcast({
              type: 'PRODUCTOS_UPDATED',
              data: { productos: queueService.state.productos },
            });
          }
          break;
        }

        case 'UPDATE_AREA': {
          const updatedArea = payload.area;
          if (updatedArea) {
            const idx = queueService.state.areas.findIndex((a) => a.id === updatedArea.id);
            if (idx !== -1) {
              if (updatedArea.nombre !== undefined)
                queueService.state.areas[idx].nombre = updatedArea.nombre;
              if (updatedArea.ledColorPrimary !== undefined)
                queueService.state.areas[idx].ledColorPrimary = updatedArea.ledColorPrimary;
              if (updatedArea.ledColorSecondary !== undefined)
                queueService.state.areas[idx].ledColorSecondary = updatedArea.ledColorSecondary;
              if (Array.isArray(updatedArea.mostradores) || Array.isArray(payload.mostradores)) {
                const list = updatedArea.mostradores || payload.mostradores;
                queueService.syncMostradoresForArea(updatedArea.id, list);
                broadcast({
                  type: 'MOSTRADORES_UPDATED',
                  data: {
                    mostradores: queueService.state.mostradores.filter((m) => m.activo),
                    allMostradores: queueService.state.mostradores,
                  },
                });
              }
              queueService.saveState();
              broadcast({ type: 'AREAS_UPDATED', data: { areas: queueService.state.areas } });
            }
          }
          break;
        }

        case 'DELETE_AREA': {
          const areaId = payload.areaId;
          if (areaId && queueService.state.areas.length > 1) {
            queueService.state.areas = queueService.state.areas.filter((a) => a.id !== areaId);
            queueService.state.productos = queueService.state.productos.filter(
              (p) => p.areaId !== areaId
            );
            queueService.state.colaClientes = queueService.state.colaClientes.filter(
              (c) => c.areaId !== areaId
            );
            queueService.state.mostradores = queueService.state.mostradores.filter(
              (m) => m.areaId !== areaId
            );
            queueService.saveState();
            broadcast({ type: 'AREAS_UPDATED', data: { areas: queueService.state.areas } });
            broadcast({
              type: 'MOSTRADORES_UPDATED',
              data: {
                mostradores: queueService.state.mostradores.filter((m) => m.activo),
                allMostradores: queueService.state.mostradores,
              },
            });
            broadcast({
              type: 'PRODUCTOS_UPDATED',
              data: { productos: queueService.state.productos },
            });
          }
          break;
        }

        case 'SET_KIOSK_ENABLED': {
          const area = queueService.state.areas.find((a) => a.id === payload.areaId);
          if (area) {
            area.kioskEnabled = Boolean(payload.enabled);
            queueService.saveState();
            broadcast({ type: 'AREAS_UPDATED', data: { areas: queueService.state.areas } });
          }
          break;
        }

        case 'UPDATE_API_CONFIG': {
          const area = queueService.state.areas.find((a) => a.id === payload.areaId);
          if (area) {
            area.apiEnabled = Boolean(payload.apiEnabled);
            area.apiUrl = payload.apiUrl || '';
            queueService.saveState();
            broadcast({ type: 'AREAS_UPDATED', data: { areas: queueService.state.areas } });
          }
          break;
        }

        case 'ADD_MOSTRADOR': {
          try {
            queueService.addMostrador(payload.nombre, payload.areaId || '');
            broadcast({
              type: 'MOSTRADORES_UPDATED',
              data: {
                mostradores: queueService.state.mostradores.filter((m) => m.activo),
                allMostradores: queueService.state.mostradores,
              },
            });
          } catch (err) {
            sendTo(ws, { type: 'ERROR_OPERATION', data: { mensaje: err.message } });
          }
          break;
        }

        case 'UPDATE_MOSTRADOR': {
          try {
            queueService.updateMostrador(payload.id, payload.nombre, payload.areaId);
            broadcast({
              type: 'MOSTRADORES_UPDATED',
              data: {
                mostradores: queueService.state.mostradores.filter((m) => m.activo),
                allMostradores: queueService.state.mostradores,
              },
            });
          } catch (err) {
            sendTo(ws, { type: 'ERROR_OPERATION', data: { mensaje: err.message } });
          }
          break;
        }

        case 'DELETE_MOSTRADOR': {
          if (queueService.deleteMostrador(payload.id)) {
            broadcast({
              type: 'MOSTRADORES_UPDATED',
              data: {
                mostradores: queueService.state.mostradores.filter((m) => m.activo),
                allMostradores: queueService.state.mostradores,
              },
            });
          }
          break;
        }

        case 'UPDATE_PROMO_IMAGES': {
          if (Array.isArray(payload.newUrls)) {
            queueService.state.promoImages = payload.newUrls;
            queueService.saveState();
            broadcast({
              type: 'PROMO_IMAGES_UPDATED',
              data: { promoImages: queueService.state.promoImages },
            });
          }
          break;
        }

        case 'UPDATE_COLORS': {
          if (payload.colorsMap) {
            queueService.state.colorsMap = {
              ...queueService.state.colorsMap,
              ...payload.colorsMap,
            };
            if (payload.colorsMap.primaryColor) {
              queueService.state.systemConfig.primaryColor = String(
                payload.colorsMap.primaryColor
              )
                .replace(/^#/, '')
                .toUpperCase();
            }
            queueService.saveState();
            broadcast({
              type: 'COLORS_UPDATED',
              data: { colorsMap: queueService.state.colorsMap },
            });
            broadcast({
              type: 'SYSTEM_CONFIG_UPDATED',
              data: { systemConfig: queueService.state.systemConfig },
            });
          }
          break;
        }

        case 'SET_TICKET_ID_CARD': {
          const { ticketNumber, idCard } = payload;
          if (ticketNumber !== undefined && idCard !== undefined) {
            queueService.ticketIdCards.set(ticketNumber, idCard);
            broadcast({
              type: 'TICKET_ID_CARD_SET',
              data: { ticketNumber, idCard },
            });
          }
          break;
        }

        case 'UPDATE_PUBLICIDAD_SECCIONES': {
          queueService.state.publicidadSecciones = payload.publicidadSecciones || [];
          queueService.saveState();
          broadcast({
            type: 'PUBLICIDAD_SECCIONES_UPDATED',
            data: { publicidadSecciones: queueService.state.publicidadSecciones },
          });
          break;
        }

        case 'UPDATE_PUBLICIDAD_CONFIG': {
          queueService.state.publicidadConfig =
            payload.publicidadConfig || queueService.state.publicidadConfig;
          queueService.saveState();
          broadcast({
            type: 'PUBLICIDAD_CONFIG_UPDATED',
            data: { publicidadConfig: queueService.state.publicidadConfig },
          });
          break;
        }

        case 'UPDATE_SYSTEM_CONFIG': {
          if (!validateAdminPin(payload.adminPin)) {
            sendTo(ws, {
              type: 'ERROR_OPERATION',
              data: { mensaje: 'PIN de administrador incorrecto' },
            });
            break;
          }
          const updated = queueService.updateSystemConfig(payload.systemConfig || {});
          broadcast({
            type: 'SYSTEM_CONFIG_UPDATED',
            data: { systemConfig: updated },
          });
          break;
        }

        case 'RESET_SYSTEM_CONFIG': {
          if (!validateAdminPin(payload.adminPin)) {
            sendTo(ws, {
              type: 'ERROR_OPERATION',
              data: { mensaje: 'PIN de administrador incorrecto' },
            });
            break;
          }
          const reset = queueService.resetSystemConfigToEnv();
          broadcast({
            type: 'SYSTEM_CONFIG_UPDATED',
            data: { systemConfig: reset },
          });
          broadcast({
            type: 'COLORS_UPDATED',
            data: { colorsMap: queueService.state.colorsMap },
          });
          break;
        }

        case 'GET_STATS': {
          sendTo(ws, {
            type: 'STATS_UPDATED',
            data: { estadisticas: queueService.getEstadisticas() },
          });
          break;
        }

        case 'PING':
          sendTo(ws, { type: 'PONG' });
          break;
      }
    } catch (error) {
      console.error('Error procesando mensaje WS:', error);
    }
  });

  ws.on('close', () => {
    connectedClients.delete(ws);
  });

  ws.on('error', (error) => {
    console.error('Error en WebSocket:', error);
    connectedClients.delete(ws);
  });
});

// Emitir estadísticas en vivo cada 5 segundos
setInterval(() => {
  if (connectedClients.size > 0) {
    broadcast({
      type: 'STATS_UPDATED',
      data: { estadisticas: queueService.getEstadisticas() },
    });
  }
}, 5000);

server.listen(PORT, '0.0.0.0', () => {
  const localIP = getLocalIP();
  console.log('=========================================');
  console.log(`TurneroKLK Server (${queueService.state.systemConfig.appTitle})`);
  console.log('=========================================');
  console.log(`HTTP + Web: http://localhost:${PORT}`);
  console.log(`Red local : http://${localIP}:${PORT}`);
  console.log(`WebSocket : ws://${localIP}:${PORT}`);
  console.log(`SQL Server: ${envConfig.db.enabled ? `${envConfig.db.server} (${envConfig.db.database})` : 'Deshabilitado (modo local)'}`);
  console.log('=========================================');
});

function gracefulShutdown() {
  console.log('\nGuardando estado y cerrando servidor...');
  queueService.saveState();
  wss.close(() => {
    server.close(() => process.exit(0));
  });
}

process.on('SIGINT', gracefulShutdown);
process.on('SIGTERM', gracefulShutdown);
