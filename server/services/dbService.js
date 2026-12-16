const sql = require('mssql');
const { envConfig } = require('../config/env');

let pool = null;

function buildSqlConfig() {
  return {
    server: envConfig.db.server,
    database: envConfig.db.database,
    user: envConfig.db.user,
    password: envConfig.db.password,
    options: {
      encrypt: envConfig.db.encrypt,
      trustServerCertificate: envConfig.db.trustServerCertificate,
    },
    connectionTimeout: 5000,
    requestTimeout: 10000,
  };
}

/**
 * Obtiene o crea el pool de conexiones SQL Server.
 * Si la BD está deshabilitada por .env, retorna null sin intentar conectar.
 */
async function getPool() {
  if (!envConfig.db.enabled) return null;
  if (pool && pool.connected) return pool;

  try {
    pool = await new sql.ConnectionPool(buildSqlConfig()).connect();
    pool.on('error', (err) => {
      console.error('[SQL] Error en pool:', err.message);
      pool = null;
    });
    return pool;
  } catch (err) {
    pool = null;
    throw err;
  }
}

function extraerDigitos(str) {
  return String(str || '').replace(/\D/g, '');
}

/**
 * Verifica el estado de conectividad SQL Server para diagnóstico.
 */
async function testConnection() {
  if (!envConfig.db.enabled) {
    return {
      enabled: false,
      connected: false,
      server: envConfig.db.server,
      database: envConfig.db.database,
      message: 'SQL Server deshabilitado (DB_ENABLED=false)',
    };
  }

  try {
    const activePool = await getPool();
    await activePool.request().query('SELECT 1 AS ok');
    return {
      enabled: true,
      connected: true,
      server: envConfig.db.server,
      database: envConfig.db.database,
      message: 'Conexión SQL Server activa',
    };
  } catch (err) {
    return {
      enabled: true,
      connected: false,
      server: envConfig.db.server,
      database: envConfig.db.database,
      error: err.message,
    };
  }
}

/**
 * Busca un cliente por cédula/RIF en la tabla parametrizada de clientes.
 */
async function buscarClientePorCedula(cedula) {
  if (!envConfig.db.enabled) return null;
  try {
    const activePool = await getPool();
    const digitos = extraerDigitos(cedula);
    if (!digitos) return null;

    const tablaCliente = envConfig.db.tables.cliente;
    const result = await activePool.request()
      .input('digitos', sql.VarChar(20), digitos)
      .input('digitosLike', sql.VarChar(30), '%' + digitos)
      .query(`
        SELECT RifCliente, NomCliente
        FROM ${tablaCliente}
        WHERE REPLACE(REPLACE(REPLACE(RifCliente, '-', ''), '.', ''), ' ', '') LIKE @digitosLike
           OR RifCliente LIKE @digitosLike
        ORDER BY CASE
          WHEN REPLACE(REPLACE(REPLACE(RifCliente, '-', ''), '.', ''), ' ', '') = @digitos THEN 0
          ELSE 1
        END
      `);

    return result.recordset.length > 0 ? result.recordset[0] : null;
  } catch (e) {
    console.error('[SQL] Error consultando cliente:', e.message);
    return null;
  }
}

/**
 * Registra la toma de ticket en la tabla de atención (si DB_ENABLED=true).
 */
async function registrarTomaTicket({ numeroTurno, cedula, nombreCliente }) {
  if (!envConfig.db.enabled) return false;
  try {
    const activePool = await getPool();
    const tablaTurnos = envConfig.db.tables.turnos;
    const numeroStr = String(numeroTurno).padStart(2, '0').slice(-2);

    await activePool.request()
      .input('NUMERO_TURNO', sql.VarChar(10), numeroStr)
      .input('CEDULA', sql.VarChar(20), cedula || null)
      .input('NOMBRE_CLIENTE', sql.VarChar(150), nombreCliente ? String(nombreCliente).toUpperCase() : 'CLIENTE')
      .query(`
        INSERT INTO ${tablaTurnos} (NUMERO_TURNO, CEDULA, NOMBRE_CLIENTE, FECHA_HORA_TOMA)
        VALUES (@NUMERO_TURNO, @CEDULA, @NOMBRE_CLIENTE, GETDATE())
      `);
    return true;
  } catch (e) {
    console.error('[SQL] Error guardando toma de ticket:', e.message);
    return false;
  }
}

/**
 * Registra el fin de atención en SQL Server (si DB_ENABLED=true).
 */
async function registrarFinAtencion({ numeroTurno, mostrador }) {
  if (!envConfig.db.enabled) return false;
  try {
    const activePool = await getPool();
    const tablaTurnos = envConfig.db.tables.turnos;
    const numeroStr = String(numeroTurno).padStart(2, '0').slice(-2);

    const result = await activePool.request()
      .input('NUMERO_TURNO', sql.VarChar(10), numeroStr)
      .input('MOSTRADOR', sql.VarChar(50), mostrador || null)
      .query(`
        UPDATE T
        SET T.FECHA_HORA_FIN_ATENCION = GETDATE(),
            T.MOSTRADOR = COALESCE(@MOSTRADOR, T.MOSTRADOR)
        FROM ${tablaTurnos} T
        INNER JOIN (
          SELECT TOP 1 ID
          FROM ${tablaTurnos}
          WHERE NUMERO_TURNO = @NUMERO_TURNO
            AND FECHA_HORA_FIN_ATENCION IS NULL
          ORDER BY FECHA_HORA_TOMA DESC
        ) X ON T.ID = X.ID
      `);
    console.log(`[SQL] registrarFinAtencion -> Filas afectadas: ${result.rowsAffected[0]} | Turno: ${numeroStr} | Mostrador: ${mostrador || 'N/A'}`);
    return true;
  } catch (e) {
    console.error('[SQL] Error guardando fin de atención:', e.message);
    return false;
  }
}

/**
 * Obtiene el resumen detallado por etapas desde SQL Server (KLK_FACTURAHDR).
 */
async function obtenerSeguimientoDetallado(fecha = null) {
  if (!envConfig.db.enabled) {
    return null;
  }

  const activePool = await getPool();
  const request = activePool.request();
  const fechaFiltro = fecha || new Date().toISOString().split('T')[0];
  const tablaFactura = envConfig.db.tables.factura;
  request.input('fecha', sql.Date, fechaFiltro);

  const result = await request.query(`
    WITH TiemposBase AS (
      SELECT
        CASE
          WHEN a.HoraInicioPedidoMovil IS NULL THEN 'Falta Iniciar Pedido'
          WHEN a.HoraFinPedidoMovil IS NULL    THEN 'Falta Finalizar Pedido'
          WHEN a.HoraInicioFactura IS NULL     THEN 'Falta Iniciar Factura'
          WHEN a.HoraFinFactura IS NULL        THEN 'Falta Finalizar Factura'
          WHEN a.HoraInicioDespacho IS NULL    THEN 'Falta Iniciar Despacho'
          WHEN a.HoraFinDespacho IS NULL       THEN 'Falta Finalizar Despacho'
          ELSE 'Proceso Completo'
        END AS EstadoProceso,
        DATEDIFF(SECOND, a.HoraInicioPedidoMovil, a.HoraFinPedidoMovil) AS TiempoPedidoSeg,
        DATEDIFF(SECOND, a.HoraInicioFactura, a.HoraFinFactura)         AS TiempoFacturaSeg,
        DATEDIFF(SECOND, a.HoraInicioDespacho, a.HoraFinDespacho)       AS TiempoDespachoSeg,
        CASE
          WHEN DATEDIFF(SECOND, a.HoraFinPedidoMovil, a.HoraInicioFactura) < 0 THEN 0
          ELSE DATEDIFF(SECOND, a.HoraFinPedidoMovil, a.HoraInicioFactura)
        END AS EsperaHaciaFacturaSeg,
        CASE
          WHEN DATEDIFF(SECOND, a.HoraFinFactura, a.HoraInicioDespacho) < 0 THEN 0
          ELSE DATEDIFF(SECOND, a.HoraFinFactura, a.HoraInicioDespacho)
        END AS EsperaHaciaDespachoSeg,
        DATEDIFF(SECOND, a.HoraInicioPedidoMovil, a.HoraFinDespacho) AS TiempoTotalProcesoSeg
      FROM ${tablaFactura} a
      WHERE a.EnEspera = 0
        AND CAST(a.FechaFactura AS DATE) = @fecha
    )
    SELECT
      COUNT(*) AS TotalTransaccionesHoy,
      SUM(CASE WHEN EstadoProceso = 'Proceso Completo' THEN 1 ELSE 0 END) AS TotalProcesosCompletosHoy,
      SUM(CASE WHEN EstadoProceso <> 'Proceso Completo' THEN 1 ELSE 0 END) AS TotalProcesosIncompletosHoy,
      ROUND((CAST(SUM(CASE WHEN EstadoProceso = 'Proceso Completo' THEN 1 ELSE 0 END) AS FLOAT) / NULLIF(COUNT(*), 0)) * 100, 2) AS PorcentajeCompletadosHoy,
      SUM(CASE WHEN EstadoProceso = 'Proceso Completo' AND TiempoTotalProcesoSeg IS NOT NULL THEN 1 ELSE 0 END) AS MuestrasPromedio,
      ROUND(AVG(CASE WHEN EstadoProceso = 'Proceso Completo' THEN CAST(TiempoPedidoSeg AS FLOAT) END), 0) AS PromedioTiempoPedidoSeg,
      ROUND(AVG(CASE WHEN EstadoProceso = 'Proceso Completo' THEN CAST(TiempoFacturaSeg AS FLOAT) END), 0) AS PromedioTiempoFacturaSeg,
      ROUND(AVG(CASE WHEN EstadoProceso = 'Proceso Completo' THEN CAST(TiempoDespachoSeg AS FLOAT) END), 0) AS PromedioTiempoDespachoSeg,
      ROUND(AVG(CASE WHEN EstadoProceso = 'Proceso Completo' THEN CAST(EsperaHaciaFacturaSeg AS FLOAT) END), 0) AS PromedioEsperaFacturaSeg,
      ROUND(AVG(CASE WHEN EstadoProceso = 'Proceso Completo' THEN CAST(EsperaHaciaDespachoSeg AS FLOAT) END), 0) AS PromedioEsperaDespachoSeg,
      ROUND(AVG(CASE WHEN EstadoProceso = 'Proceso Completo' THEN CAST(TiempoTotalProcesoSeg AS FLOAT) END), 0) AS PromedioTiempoTotalSeg,
      MAX(CASE WHEN EstadoProceso = 'Proceso Completo' THEN TiempoTotalProcesoSeg END) AS TiempoMaximoTotalSeg,
      MIN(CASE WHEN EstadoProceso = 'Proceso Completo' THEN TiempoTotalProcesoSeg END) AS TiempoMinimoTotalSeg
    FROM TiemposBase
  `);

  return result.recordset;
}

/**
 * Obtiene el seguimiento pedido por pedido desde SQL Server.
 */
async function obtenerSeguimientoPorPedido(fecha = null) {
  if (!envConfig.db.enabled) {
    return null;
  }

  const activePool = await getPool();
  const request = activePool.request();
  const fechaFiltro = fecha || new Date().toISOString().split('T')[0];
  const tablaFactura = envConfig.db.tables.factura;
  const tablaTurnos = envConfig.db.tables.turnos;
  request.input('fecha', sql.Date, fechaFiltro);

  const result = await request.query(`
    WITH TiemposBase AS (
      SELECT
        a.CodCliente,
        a.NomCliente,
        a.Direccion,
        a.Telefono,
        a.CodigoVendedorSAP,
        a.NombreVendedorSAP,
        a.CodigoVendedorPOS,
        a.NombreVendedorPOS,
        b.FECHA_HORA_TOMA AS HoraInicioTicketAtencion,
        b.FECHA_HORA_FIN_ATENCION AS HoraFinTicketAtencion,
        a.HoraInicioPedidoMovil,
        a.HoraFinPedidoMovil,
        a.HoraInicioFactura,
        a.HoraFinFactura,
        a.HoraInicioDespacho,
        a.HoraFinDespacho,
        a.FechaFactura,
        CASE
          WHEN a.HoraInicioPedidoMovil IS NULL THEN 'Falta Iniciar Pedido'
          WHEN a.HoraFinPedidoMovil IS NULL    THEN 'Falta Finalizar Pedido'
          WHEN a.HoraInicioFactura IS NULL     THEN 'Falta Iniciar Factura'
          WHEN a.HoraFinFactura IS NULL        THEN 'Falta Finalizar Factura'
          WHEN a.HoraInicioDespacho IS NULL    THEN 'Falta Iniciar Despacho'
          WHEN a.HoraFinDespacho IS NULL       THEN 'Falta Finalizar Despacho'
          ELSE 'Proceso Completo'
        END AS EstadoProceso,
        DATEDIFF(SECOND, a.HoraInicioPedidoMovil, a.HoraFinPedidoMovil) AS TiempoPedidoSeg,
        DATEDIFF(SECOND, a.HoraInicioFactura, a.HoraFinFactura)         AS TiempoFacturaSeg,
        DATEDIFF(SECOND, a.HoraInicioDespacho, a.HoraFinDespacho)       AS TiempoDespachoSeg,
        CASE
          WHEN DATEDIFF(SECOND, a.HoraFinPedidoMovil, a.HoraInicioFactura) < 0 THEN 0
          ELSE DATEDIFF(SECOND, a.HoraFinPedidoMovil, a.HoraInicioFactura)
        END AS EsperaHaciaFacturaSeg,
        CASE
          WHEN DATEDIFF(SECOND, a.HoraFinFactura, a.HoraInicioDespacho) < 0 THEN 0
          ELSE DATEDIFF(SECOND, a.HoraFinFactura, a.HoraInicioDespacho)
        END AS EsperaHaciaDespachoSeg,
        DATEDIFF(SECOND, a.HoraInicioPedidoMovil, a.HoraFinDespacho) AS TiempoTotalProcesoSeg
      FROM ${tablaFactura} a
      OUTER APPLY (
        SELECT TOP 1
          t.FECHA_HORA_TOMA,
          t.FECHA_HORA_FIN_ATENCION
        FROM ${tablaTurnos} t
        WHERE t.CEDULA = a.CodCliente
        ORDER BY ABS(DATEDIFF(SECOND, t.FECHA_HORA_TOMA, a.FechaFactura)) ASC
      ) b
      WHERE a.EnEspera = 0
        AND CAST(a.FechaFactura AS DATE) = @fecha
    )
    SELECT
      CodCliente,
      NomCliente,
      Direccion,
      Telefono,
      CodigoVendedorSAP,
      NombreVendedorSAP,
      CodigoVendedorPOS,
      NombreVendedorPOS,
      FechaFactura,
      HoraInicioTicketAtencion,
      HoraFinTicketAtencion,
      HoraInicioPedidoMovil,
      HoraFinPedidoMovil,
      HoraInicioFactura,
      HoraFinFactura,
      HoraInicioDespacho,
      HoraFinDespacho,
      EstadoProceso,
      TiempoPedidoSeg,
      TiempoFacturaSeg,
      TiempoDespachoSeg,
      EsperaHaciaFacturaSeg,
      EsperaHaciaDespachoSeg,
      TiempoTotalProcesoSeg,
      ROUND(CASE WHEN COALESCE(TiempoTotalProcesoSeg, 0) <= 0 THEN 0 ELSE (CAST(TiempoPedidoSeg AS FLOAT) / TiempoTotalProcesoSeg) * 100 END, 2) AS PorcentajeTiempoPedido,
      ROUND(CASE WHEN COALESCE(TiempoTotalProcesoSeg, 0) <= 0 THEN 0 ELSE (CAST(TiempoFacturaSeg AS FLOAT) / TiempoTotalProcesoSeg) * 100 END, 2) AS PorcentajeTiempoFactura,
      ROUND(CASE WHEN COALESCE(TiempoTotalProcesoSeg, 0) <= 0 THEN 0 ELSE (CAST(TiempoDespachoSeg AS FLOAT) / TiempoTotalProcesoSeg) * 100 END, 2) AS PorcentajeTiempoDespacho
    FROM TiemposBase
    ORDER BY FechaFactura DESC
  `);

  return result.recordset;
}

module.exports = {
  testConnection,
  buscarClientePorCedula,
  registrarTomaTicket,
  registrarFinAtencion,
  obtenerSeguimientoDetallado,
  obtenerSeguimientoPorPedido,
};
