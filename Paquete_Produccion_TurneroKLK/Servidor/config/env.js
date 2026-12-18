const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });

/**
 * Convierte una variable de entorno a booleano con valor por defecto.
 */
function parseBool(value, defaultValue) {
  if (value === undefined || value === null || value === '') return defaultValue;
  const normalized = String(value).trim().toLowerCase();
  if (['true', '1', 'yes', 'si', 'on'].includes(normalized)) return true;
  if (['false', '0', 'no', 'off'].includes(normalized)) return false;
  return defaultValue;
}

/**
 * Convierte una variable de entorno a entero con límites seguros.
 */
function parseIntBounded(value, defaultValue, min, max) {
  const parsed = parseInt(value, 10);
  if (Number.isNaN(parsed)) return defaultValue;
  if (min !== undefined && parsed < min) return min;
  if (max !== undefined && parsed > max) return max;
  return parsed;
}

/**
 * Sanitiza un identificador SQL (esquema.tabla) para evitar inyección desde .env.
 */
function sanitizeSqlIdentifier(value, fallback) {
  if (!value) return fallback;
  const cleaned = String(value).trim();
  return /^[A-Za-z0-9_.]+$/.test(cleaned) ? cleaned : fallback;
}

function sanitizeHexColor(value, fallback = '4F46E5') {
  if (!value) return fallback;
  const cleaned = String(value).trim().replace(/^#/, '').toUpperCase();
  return /^[0-9A-F]{6}$/.test(cleaned) ? cleaned : fallback;
}

const envConfig = {
  port: parseIntBounded(process.env.PORT, 8005, 1, 65535),
  corsOrigin: process.env.CORS_ORIGIN || '*',
  envForceOverrides: parseBool(process.env.ENV_FORCE_OVERRIDES, false),

  db: {
    enabled: parseBool(process.env.DB_ENABLED, false),
    server: process.env.SQL_SERVER || 'localhost',
    database: process.env.SQL_DATABASE || 'KLKPOS',
    user: process.env.SQL_USER || 'sa',
    password: process.env.SQL_PASSWORD || '',
    encrypt: parseBool(process.env.SQL_ENCRYPT, false),
    trustServerCertificate: parseBool(process.env.SQL_TRUST_SERVER_CERTIFICATE, true),
    tables: {
      cliente: sanitizeSqlIdentifier(process.env.SQL_TABLE_CLIENTE, 'dbo.KLK_CLIENTE'),
      turnos: sanitizeSqlIdentifier(process.env.SQL_TABLE_TURNOS, 'dbo.KLK_TURNOS_ATENCION'),
      factura: sanitizeSqlIdentifier(process.env.SQL_TABLE_FACTURA, 'dbo.KLK_FACTURAHDR'),
    },
  },
};

/**
 * Retorna la configuración base del sistema derivada del .env.
 * Sirve como plantilla inicial y como valores de respaldo cuando no hay
 * sobreescritura desde el Panel de Control.
 */
function getDefaultSystemConfigFromEnv() {
  return {
    appTitle: process.env.APP_TITLE || 'TurneroKLK',
    storeName: process.env.STORE_NAME || 'Turnero KLK',
    primaryColor: sanitizeHexColor(process.env.PRIMARY_COLOR, '4F46E5'),
    defaultAreaId: process.env.DEFAULT_AREA_ID || 'general',
    defaultAreaName: process.env.DEFAULT_AREA_NAME || 'Atención General',
    maxTicketNumber: parseIntBounded(process.env.MAX_TICKET_NUMBER, 99, 9, 999),
    callLockSeconds: parseIntBounded(process.env.CALL_LOCK_SECONDS, 2, 0, 30),
    kioskIdleEnabled: parseBool(process.env.ENABLE_KIOSK_IDLE_CAROUSEL, true),
    kioskIdleSeconds: parseIntBounded(process.env.KIOSK_IDLE_SECONDS, 60, 10, 1800),
    kioskIdleSectionId: (process.env.KIOSK_IDLE_SECTION_ID || '').trim(),
    adminPin: process.env.ADMIN_PIN || '',
    envForceOverrides: envConfig.envForceOverrides,

    screens: {
      kiosk: parseBool(process.env.ENABLE_SCREEN_KIOSK, true),
      led: parseBool(process.env.ENABLE_SCREEN_LED, true),
      control: parseBool(process.env.ENABLE_SCREEN_CONTROL, true),
      publicidad: parseBool(process.env.ENABLE_SCREEN_PUBLICIDAD, true),
      tvStats: parseBool(process.env.ENABLE_SCREEN_TV_STATS, true),
      seguimientoDetallado: parseBool(process.env.ENABLE_SCREEN_SEGUIMIENTO_DETALLADO, true),
      seguimientoPedidos: parseBool(process.env.ENABLE_SCREEN_SEGUIMIENTO_PEDIDOS, true),
    },

    features: {
      vitrina: parseBool(process.env.ENABLE_VITRINA, true),
      mostradores: parseBool(process.env.ENABLE_MOSTRADORES, true),
      turnoRapido: parseBool(process.env.ENABLE_TURNO_RAPIDO, false),
      cedulaKiosk: parseBool(process.env.ENABLE_CEDULA_KIOSK, true),
      pausaSistema: parseBool(process.env.ENABLE_PAUSA_SISTEMA, true),
      autoAvanceMostrador: parseBool(process.env.ENABLE_AUTO_AVANCE_MOSTRADOR, false),
      showClientOnLed: parseBool(process.env.ENABLE_SHOW_CLIENT_ON_LED, true),
      showMostradorOnLed: parseBool(process.env.ENABLE_SHOW_MOSTRADOR_ON_LED, true),
      dbEnabled: envConfig.db.enabled,
    },
  };
}

/**
 * Combina la configuración persistida en disco con los defaults del .env.
 * Si ENV_FORCE_OVERRIDES=true, las banderas del .env prevalecen sobre store_state.json.
 */
function mergeSystemConfig(savedConfig = {}) {
  const envDefaults = getDefaultSystemConfigFromEnv();

  if (envConfig.envForceOverrides) {
    return {
      ...savedConfig,
      ...envDefaults,
      screens: { ...envDefaults.screens },
      features: { ...envDefaults.features },
    };
  }

  return {
    ...envDefaults,
    ...savedConfig,
    envForceOverrides: envConfig.envForceOverrides,
    screens: {
      ...envDefaults.screens,
      ...(savedConfig.screens || {}),
    },
    features: {
      ...envDefaults.features,
      ...(savedConfig.features || {}),
      dbEnabled: envConfig.db.enabled,
    },
  };
}

module.exports = {
  envConfig,
  getDefaultSystemConfigFromEnv,
  mergeSystemConfig,
};
