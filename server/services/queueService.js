const fs = require('fs');
const path = require('path');
const { envConfig, mergeSystemConfig, getDefaultSystemConfigFromEnv } = require('../config/env');
const dbService = require('./dbService');

const STATE_FILE = path.join(__dirname, '..', 'store_state.json');

function getTodayDateString() {
  return new Date().toISOString().split('T')[0];
}

function buildDefaultState() {
  const sysCfg = getDefaultSystemConfigFromEnv();
  return {
    areas: [
      {
        id: sysCfg.defaultAreaId || 'general',
        nombre: sysCfg.defaultAreaName || 'Atención General',
        currentTicket: 0,
        lastTicket: 0,
        currentMostrador: '',
        kioskEnabled: true,
        apiEnabled: false,
        apiUrl: '',
        ledColorPrimary: '0xFF24306E',
        ledColorSecondary: '0xFFFFD600',
      },
    ],
    mostradores: [
      {
        id: `mostrador-${sysCfg.defaultAreaId || 'general'}-1`,
        nombre: 'Mostrador 1',
        areaId: sysCfg.defaultAreaId || 'general',
        activo: true,
      },
    ],
    kioskEnabled: true,
    pausado: false,
    promoImages: [
      'https://images.unsplash.com/photo-1544025162-d76694265947?w=800&auto=format&fit=crop&q=60',
      'https://images.unsplash.com/photo-1607623814075-e51df1bdc82f?w=800&auto=format&fit=crop&q=60',
    ],
    colorsMap: {
      primaryColor: sysCfg.primaryColor || '4F46E5',
      secondaryColor: '001756',
      backgroundColor: 'F5F5F4',
      surfaceColor: 'FFFFFF',
      accentColor: '4880FF',
      darkBackgroundColor: '010A23',
    },
    productos: [
      {
        id: 1,
        areaId: sysCfg.defaultAreaId || 'general',
        tag: 'OFERTA',
        nombre: 'Producto Destacado 1',
        descripcion: 'Personaliza este producto desde el Panel de Control',
        precio: '$4.50',
        imagenUrl: 'https://images.unsplash.com/photo-1690983325551-b922137727be?w=900&h=600&fit=crop&auto=format',
        carrusel: 'A',
      },
    ],
    storeLogo: '',
    publicidadSecciones: [],
    publicidadConfig: {
      tiempoSegundos: 5,
      transicionTipo: 'fade',
    },
    systemConfig: sysCfg,
    colaClientes: [],
    historialLlamados: [],
    historialHoy: [],
    estadisticas: {
      atendidosTotal: 0,
      atendidosHoy: 0,
      fechaHoy: getTodayDateString(),
      turnosAtendidosPorHora: {},
      tiemposEspera: [],
      tiemposAtencion: [],
      ultimoLlamado: null,
    },
  };
}

class QueueService {
  constructor() {
    this.isCalling = false;
    this.ticketIdCards = new Map();
    this.turnoActualPorArea = new Map();
    this.ultimoTurnoGlobal = null;
    this.state = this._loadState();
    this._verificarResetDiario();
  }

  _loadState() {
    const defaults = buildDefaultState();
    try {
      if (fs.existsSync(STATE_FILE)) {
        const raw = fs.readFileSync(STATE_FILE, 'utf8');
        const saved = JSON.parse(raw);
        console.log('[State] Estado restaurado desde store_state.json');

        const loadedAreas = (saved.areas && saved.areas.length > 0 ? saved.areas : defaults.areas).map((a) => ({
          id: a.id,
          nombre: a.nombre,
          currentTicket: a.currentTicket || 0,
          lastTicket: a.lastTicket || 0,
          currentMostrador: a.currentMostrador || '',
          kioskEnabled: a.kioskEnabled !== undefined ? a.kioskEnabled : true,
          apiEnabled: a.apiEnabled !== undefined ? a.apiEnabled : false,
          apiUrl: a.apiUrl || '',
          ledColorPrimary: a.ledColorPrimary || '0xFFD32F2F',
          ledColorSecondary: a.ledColorSecondary || '0xFFFFD600',
        }));

        // Asegurar que cada área tenga al menos un mostrador propio por defecto
        const loadedMostradores = Array.isArray(saved.mostradores)
          ? saved.mostradores.filter((m) => m && m.areaId)
          : [];
        loadedAreas.forEach((area) => {
          const hasForArea = loadedMostradores.some(
            (m) => m.areaId === area.id && m.activo !== false
          );
          if (!hasForArea) {
            loadedMostradores.push({
              id: `mostrador-${area.id}-1`,
              nombre: 'Mostrador 1',
              areaId: area.id,
              activo: true,
            });
          }
        });

        const firstAreaId = loadedAreas[0].id;
        const loadedProductos = (saved.productos || defaults.productos).map((p) => ({
          ...p,
          areaId: p.areaId || firstAreaId,
        }));

        return {
          ...defaults,
          areas: loadedAreas,
          mostradores: loadedMostradores.length > 0 ? loadedMostradores : defaults.mostradores,
          kioskEnabled: saved.kioskEnabled !== undefined ? saved.kioskEnabled : true,
          pausado: saved.pausado !== undefined ? saved.pausado : false,
          promoImages: saved.promoImages || defaults.promoImages,
          colorsMap: saved.colorsMap || defaults.colorsMap,
          productos: loadedProductos,
          storeLogo: saved.storeLogo || '',
          publicidadSecciones: saved.publicidadSecciones || [],
          publicidadConfig: saved.publicidadConfig || defaults.publicidadConfig,
          systemConfig: mergeSystemConfig(saved.systemConfig || {}),
          colaClientes: Array.isArray(saved.colaClientes) ? saved.colaClientes : [],
          historialLlamados: Array.isArray(saved.historialLlamados) ? saved.historialLlamados : [],
          historialHoy: Array.isArray(saved.historialHoy) ? saved.historialHoy : [],
          estadisticas: {
            ...defaults.estadisticas,
            ...(saved.estadisticas || {}),
          },
        };
      }
    } catch (err) {
      console.error('[State] Error cargando store_state.json:', err.message);
    }

    console.log('[State] Usando configuración inicial por defecto (.env)');
    return defaults;
  }

  saveState() {
    try {
      const toSave = {
        areas: this.state.areas.map((a) => ({
          id: a.id,
          nombre: a.nombre,
          currentTicket: a.currentTicket || 0,
          lastTicket: a.lastTicket || 0,
          currentMostrador: a.currentMostrador || '',
          kioskEnabled: a.kioskEnabled !== undefined ? a.kioskEnabled : true,
          apiEnabled: a.apiEnabled !== undefined ? a.apiEnabled : false,
          apiUrl: a.apiUrl || '',
          ledColorPrimary: a.ledColorPrimary || '0xFFD32F2F',
          ledColorSecondary: a.ledColorSecondary || '0xFFFFD600',
        })),
        mostradores: this.state.mostradores,
        kioskEnabled: this.state.kioskEnabled,
        pausado: this.state.pausado,
        productos: this.state.productos,
        storeLogo: this.state.storeLogo,
        colorsMap: this.state.colorsMap,
        promoImages: this.state.promoImages,
        publicidadSecciones: this.state.publicidadSecciones,
        publicidadConfig: this.state.publicidadConfig,
        systemConfig: this.state.systemConfig,
        colaClientes: this.state.colaClientes,
        historialLlamados: this.state.historialLlamados.slice(0, 20),
        historialHoy: this.state.historialHoy.slice(-500),
        estadisticas: this.state.estadisticas,
      };
      fs.writeFileSync(STATE_FILE, JSON.stringify(toSave, null, 2), 'utf8');
    } catch (err) {
      console.error('[State] Error guardando store_state.json:', err.message);
    }
  }

  _verificarResetDiario() {
    const hoy = getTodayDateString();
    if (this.state.estadisticas.fechaHoy !== hoy) {
      this.state.estadisticas.atendidosHoy = 0;
      this.state.estadisticas.fechaHoy = hoy;
      this.state.estadisticas.turnosAtendidosPorHora = {};
      this.state.estadisticas.tiemposEspera = [];
      this.state.estadisticas.tiemposAtencion = [];
      this.state.historialHoy = [];
    }
  }

  getMaxTicket() {
    return (this.state.systemConfig && this.state.systemConfig.maxTicketNumber) || 99;
  }

  formatTicketNumber(num) {
    const max = this.getMaxTicket();
    const width = max >= 100 ? 3 : 2;
    return String(num).padStart(width, '0');
  }

  getTicketIdCardsObject() {
    const obj = {};
    this.ticketIdCards.forEach((value, key) => {
      obj[key] = value;
    });
    return obj;
  }

  getEstadisticas() {
    this._verificarResetDiario();
    const ahora = new Date();
    const horaActual = String(ahora.getHours());
    const stats = this.state.estadisticas;
    const atendidosEstaHora = stats.turnosAtendidosPorHora[horaActual] || 0;

    let tiempoPromedioEspera = 0;
    if (stats.tiemposEspera.length > 0) {
      const suma = stats.tiemposEspera.reduce((acc, v) => acc + v, 0);
      tiempoPromedioEspera = Math.round(suma / stats.tiemposEspera.length);
    }

    let tiempoPromedioAtencion = 0;
    if (stats.tiemposAtencion.length > 0) {
      const suma = stats.tiemposAtencion.reduce((acc, v) => acc + v, 0);
      tiempoPromedioAtencion = Math.round(suma / stats.tiemposAtencion.length);
    }

    return {
      atendidosHoy: stats.atendidosHoy || 0,
      atendidosTotal: stats.atendidosTotal || 0,
      atendidosEstaHora,
      colaLength: this.state.colaClientes.length,
      tiempoPromedioEspera,
      tiempoPromedioAtencion,
      turnosPorHora: stats.turnosAtendidosPorHora || {},
      ultimoLlamado: stats.ultimoLlamado,
      turnoActual: this.ultimoTurnoGlobal,
      pausado: this.state.pausado,
      dbEnabled: envConfig.db.enabled,
    };
  }

  getFullStatePayload() {
    return {
      areas: this.state.areas,
      mostradores: this.state.mostradores.filter((m) => m.activo),
      allMostradores: this.state.mostradores,
      kioskEnabled: this.state.kioskEnabled,
      pausado: this.state.pausado,
      promoImages: this.state.promoImages,
      colorsMap: this.state.colorsMap,
      productos: this.state.productos,
      publicidadSecciones: this.state.publicidadSecciones,
      publicidadConfig: this.state.publicidadConfig,
      storeLogo: this.state.storeLogo,
      ticketIdCards: this.getTicketIdCardsObject(),
      systemConfig: this.state.systemConfig,
      colaClientes: this.state.colaClientes,
      historialLlamados: this.state.historialLlamados.slice(0, 10),
      estadisticas: this.getEstadisticas(),
    };
  }

  /**
   * Emite un nuevo turno para un área (soporta cédula, nombre y turno rápido).
   */
  issueNewTicket({ areaId, cedula = null, nombre = null, rapido = false }) {
    if (this.state.pausado) {
      throw new Error('El sistema está pausado temporalmente.');
    }

    const targetAreaId = areaId || (this.state.areas[0] && this.state.areas[0].id);
    const area = this.state.areas.find((a) => a.id === targetAreaId);
    if (!area) {
      throw new Error('Área no encontrada');
    }

    const maxTicket = this.getMaxTicket();
    area.lastTicket = (area.lastTicket || 0) + 1;
    if (area.lastTicket > maxTicket) area.lastTicket = 1;

    const numeroFormateado = this.formatTicketNumber(area.lastTicket);
    const cleanCedula = cedula ? String(cedula).trim() : null;
    const cleanNombre = nombre ? String(nombre).trim().toUpperCase() : (rapido ? 'TURNO RÁPIDO' : 'CLIENTE');

    const itemCola = {
      id: `${area.id}-${Date.now()}-${area.lastTicket}`,
      areaId: area.id,
      areaNombre: area.nombre,
      numero: area.lastTicket,
      numeroFormateado,
      cedula: cleanCedula,
      nombre: cleanNombre,
      rapido: Boolean(rapido),
      fechaRegistro: new Date().toISOString(),
    };

    this.state.colaClientes.push(itemCola);

    if (cleanCedula) {
      const displayCard = cleanNombre && cleanNombre !== 'CLIENTE'
        ? `${cleanCedula} - ${cleanNombre}`
        : cleanCedula;
      this.ticketIdCards.set(area.lastTicket, displayCard);
    }

    this.saveState();

    // Registro asíncrono no bloqueante en SQL Server si está activo
    dbService.registrarTomaTicket({
      numeroTurno: numeroFormateado,
      cedula: cleanCedula,
      nombreCliente: cleanNombre,
    }).catch((err) => console.warn('[SQL] registrarTomaTicket:', err.message));

    return { area, itemCola };
  }

  /**
   * Llama al siguiente turno de un área (o un cliente específico en la cola).
   */
  callNextTicket({ areaId, mostrador = null, ticketId = null }) {
    if (this.state.pausado) {
      throw new Error('El sistema está en pausa.');
    }

    if (this.isCalling) {
      throw new Error('Ya hay un llamado en curso, por favor espere un momento.');
    }

    const targetAreaId = areaId || (this.state.areas[0] && this.state.areas[0].id);
    const area = this.state.areas.find((a) => a.id === targetAreaId);
    if (!area) {
      throw new Error('Área no encontrada');
    }

    // Buscar si hay cliente en la cola detallada para esta área
    let colaItem = null;
    if (ticketId) {
      const idx = this.state.colaClientes.findIndex((c) => c.id === ticketId && c.areaId === area.id);
      if (idx !== -1) {
        colaItem = this.state.colaClientes.splice(idx, 1)[0];
      }
    } else {
      const idx = this.state.colaClientes.findIndex((c) => c.areaId === area.id);
      if (idx !== -1) {
        colaItem = this.state.colaClientes.splice(idx, 1)[0];
      }
    }

    const maxTicket = this.getMaxTicket();
    let nextNumber = area.currentTicket || 0;

    if (colaItem) {
      nextNumber = colaItem.numero;
    } else if (area.currentTicket !== area.lastTicket) {
      nextNumber = (area.currentTicket || 0) + 1;
      if (nextNumber > maxTicket) nextNumber = 1;
    } else {
      throw new Error('No hay turnos en espera para esta área');
    }

    const lockMs = ((this.state.systemConfig && this.state.systemConfig.callLockSeconds) || 0) * 1000;
    if (lockMs > 0) {
      this.isCalling = true;
      setTimeout(() => {
        this.isCalling = false;
      }, lockMs);
    }

    area.currentTicket = nextNumber;
    const areaMostradores = this.state.mostradores.filter(
      (m) => m.activo && m.areaId === area.id
    );
    const resolvedMostrador =
      (mostrador && String(mostrador).trim()) ||
      (areaMostradores.length > 0 ? areaMostradores[0].nombre : 'Mostrador 1');
    area.currentMostrador = resolvedMostrador;
    this._verificarResetDiario();

    const nowIso = new Date().toISOString();
    if (colaItem && colaItem.fechaRegistro) {
      const esperaSeg = Math.max(0, Math.round((Date.now() - new Date(colaItem.fechaRegistro).getTime()) / 1000));
      this.state.estadisticas.tiemposEspera.push(esperaSeg);
      if (this.state.estadisticas.tiemposEspera.length > 200) {
        this.state.estadisticas.tiemposEspera.shift();
      }
    }

    const turnoObj = {
      id: colaItem ? colaItem.id : `${area.id}-${Date.now()}`,
      areaId: area.id,
      areaNombre: area.nombre,
      numero: nextNumber,
      numeroFormateado: this.formatTicketNumber(nextNumber),
      mostrador: resolvedMostrador,
      cliente: {
        cedula: colaItem ? colaItem.cedula : (this.ticketIdCards.get(nextNumber) || null),
        nombre: colaItem ? colaItem.nombre : 'CLIENTE',
      },
      fechaRegistro: colaItem ? colaItem.fechaRegistro : nowIso,
      fechaLlamado: nowIso,
    };

    this.turnoActualPorArea.set(area.id, turnoObj);
    this.ultimoTurnoGlobal = turnoObj;

    this.state.estadisticas.atendidosTotal = (this.state.estadisticas.atendidosTotal || 0) + 1;
    this.state.estadisticas.atendidosHoy = (this.state.estadisticas.atendidosHoy || 0) + 1;
    this.state.estadisticas.ultimoLlamado = nowIso;

    const hora = String(new Date().getHours());
    if (!this.state.estadisticas.turnosAtendidosPorHora[hora]) {
      this.state.estadisticas.turnosAtendidosPorHora[hora] = 0;
    }
    this.state.estadisticas.turnosAtendidosPorHora[hora] += 1;

    this.state.historialLlamados.unshift(turnoObj);
    if (this.state.historialLlamados.length > 20) {
      this.state.historialLlamados.pop();
    }

    this.state.historialHoy.push({
      ...turnoObj,
      estado: 'Llamado',
      tiempoEsperaSeg: colaItem && colaItem.fechaRegistro
        ? Math.max(0, Math.round((Date.now() - new Date(colaItem.fechaRegistro).getTime()) / 1000))
        : 0,
      tiempoAtencionSeg: null,
      fechaFinAtencion: null,
    });

    this.saveState();
    return { area, turno: turnoObj };
  }

  /**
   * Fuerza manualmente el número de turno actual (botón de pánico).
   */
  setCurrentTicket({ areaId, newTicketNumber, mostrador = null }) {
    const area = this.state.areas.find((a) => a.id === areaId);
    if (!area) throw new Error('Área no encontrada');

    const maxTicket = this.getMaxTicket();
    let target = parseInt(newTicketNumber, 10) || 0;
    if (target > maxTicket) target = 1;
    if (target < 0) target = 0;

    area.currentTicket = target;
    if (mostrador !== null && mostrador !== undefined) {
      area.currentMostrador = String(mostrador).trim();
    }
    if (area.currentTicket > area.lastTicket && area.lastTicket !== 0) {
      area.lastTicket = area.currentTicket;
    }

    const nowIso = new Date().toISOString();
    const turnoObj = {
      id: `${area.id}-manual-${Date.now()}`,
      areaId: area.id,
      areaNombre: area.nombre,
      numero: target,
      numeroFormateado: this.formatTicketNumber(target),
      mostrador: mostrador || null,
      cliente: {
        cedula: this.ticketIdCards.get(target) || null,
        nombre: 'CLIENTE',
      },
      fechaRegistro: nowIso,
      fechaLlamado: nowIso,
    };

    this.turnoActualPorArea.set(area.id, turnoObj);
    this.ultimoTurnoGlobal = turnoObj;
    this.state.estadisticas.ultimoLlamado = nowIso;
    this.saveState();

    return { area, turno: turnoObj };
  }

  /**
   * Marca el turno actual de un área como finalizado/atendido.
   */
  finishTicket({ areaId, mostrador = null }) {
    const targetAreaId = areaId || (this.state.areas[0] && this.state.areas[0].id);
    const activeTurn = this.turnoActualPorArea.get(targetAreaId);
    const area = this.state.areas.find((a) => a.id === targetAreaId);

    const numeroTurno = activeTurn ? activeTurn.numeroFormateado : (area ? this.formatTicketNumber(area.currentTicket) : '00');
    const resolvedMostrador = mostrador || (activeTurn && activeTurn.mostrador) || null;

    if (activeTurn && activeTurn.fechaLlamado) {
      const duracionAtencion = Math.max(0, Math.round((Date.now() - new Date(activeTurn.fechaLlamado).getTime()) / 1000));
      this.state.estadisticas.tiemposAtencion.push(duracionAtencion);
      if (this.state.estadisticas.tiemposAtencion.length > 200) {
        this.state.estadisticas.tiemposAtencion.shift();
      }

      const histItem = this.state.historialHoy.find((h) => h.id === activeTurn.id);
      if (histItem) {
        histItem.estado = 'Atendido';
        histItem.tiempoAtencionSeg = duracionAtencion;
        histItem.fechaFinAtencion = new Date().toISOString();
        if (resolvedMostrador) histItem.mostrador = resolvedMostrador;
      }
    }

    this.turnoActualPorArea.delete(targetAreaId);
    if (this.ultimoTurnoGlobal && this.ultimoTurnoGlobal.areaId === targetAreaId) {
      this.ultimoTurnoGlobal = null;
    }

    this.saveState();

    dbService.registrarFinAtencion({
      numeroTurno,
      mostrador: resolvedMostrador,
    }).catch((err) => console.warn('[SQL] registrarFinAtencion:', err.message));

    return {
      areaId: targetAreaId,
      numero: numeroTurno,
      mostrador: resolvedMostrador,
    };
  }

  /**
   * Salta el turno actual devolviéndolo al principio de la cola de espera.
   */
  skipTicket({ areaId }) {
    const targetAreaId = areaId || (this.state.areas[0] && this.state.areas[0].id);
    const activeTurn = this.turnoActualPorArea.get(targetAreaId);
    if (!activeTurn) {
      throw new Error('No hay turno activo para saltar en esta área');
    }

    this.state.colaClientes.unshift({
      id: activeTurn.id,
      areaId: activeTurn.areaId,
      areaNombre: activeTurn.areaNombre,
      numero: activeTurn.numero,
      numeroFormateado: activeTurn.numeroFormateado,
      cedula: activeTurn.cliente ? activeTurn.cliente.cedula : null,
      nombre: activeTurn.cliente ? activeTurn.cliente.nombre : 'CLIENTE',
      rapido: false,
      fechaRegistro: new Date().toISOString(),
    });

    this.turnoActualPorArea.delete(targetAreaId);
    if (this.ultimoTurnoGlobal && this.ultimoTurnoGlobal.areaId === targetAreaId) {
      this.ultimoTurnoGlobal = null;
    }

    this.saveState();
    return activeTurn;
  }

  /**
   * Reinicia la cola de una o todas las áreas (mantiene estadísticas históricas).
   */
  resetQueue(areaId = null) {
    if (areaId) {
      const area = this.state.areas.find((a) => a.id === areaId);
      if (area) {
        area.currentTicket = 0;
        area.lastTicket = 0;
        area.currentMostrador = '';
      }
      this.state.colaClientes = this.state.colaClientes.filter((c) => c.areaId !== areaId);
      this.turnoActualPorArea.delete(areaId);
    } else {
      this.state.areas.forEach((a) => {
        a.currentTicket = 0;
        a.lastTicket = 0;
        a.currentMostrador = '';
      });
      this.state.colaClientes = [];
      this.turnoActualPorArea.clear();
      this.ultimoTurnoGlobal = null;
      this.ticketIdCards.clear();
    }
    this.saveState();
    return this.state.areas;
  }

  togglePausa(forcedState = null) {
    this.state.pausado = forcedState !== null ? Boolean(forcedState) : !this.state.pausado;
    this.saveState();
    return this.state.pausado;
  }

  updateSystemConfig(partialConfig) {
    this.state.systemConfig = mergeSystemConfig({
      ...this.state.systemConfig,
      ...partialConfig,
      screens: {
        ...(this.state.systemConfig.screens || {}),
        ...(partialConfig.screens || {}),
      },
      features: {
        ...(this.state.systemConfig.features || {}),
        ...(partialConfig.features || {}),
      },
    });
    if (partialConfig.primaryColor) {
      this.state.colorsMap = {
        ...this.state.colorsMap,
        primaryColor: String(partialConfig.primaryColor).replace(/^#/, '').toUpperCase(),
      };
    }
    this.saveState();
    return this.state.systemConfig;
  }

  resetSystemConfigToEnv() {
    this.state.systemConfig = getDefaultSystemConfigFromEnv();
    this.state.colorsMap = {
      ...this.state.colorsMap,
      primaryColor: this.state.systemConfig.primaryColor || '4F46E5',
    };
    this.saveState();
    return this.state.systemConfig;
  }

  addMostrador(nombre, areaId = '') {
    const cleanName = String(nombre || '').trim();
    if (!cleanName) throw new Error('Nombre de mostrador requerido');
    const nuevo = {
      id: `mostrador-${Date.now()}`,
      nombre: cleanName,
      areaId: areaId || '',
      activo: true,
    };
    this.state.mostradores.push(nuevo);
    this.saveState();
    return nuevo;
  }

  updateMostrador(id, nombre, areaId = undefined) {
    const idx = this.state.mostradores.findIndex((m) => m.id === id);
    if (idx === -1) throw new Error('Mostrador no encontrado');
    if (nombre !== undefined && String(nombre).trim()) {
      this.state.mostradores[idx].nombre = String(nombre).trim();
    }
    if (areaId !== undefined) {
      this.state.mostradores[idx].areaId = areaId;
    }
    this.saveState();
    return this.state.mostradores[idx];
  }

  deleteMostrador(id) {
    const idx = this.state.mostradores.findIndex((m) => m.id === id);
    if (idx === -1) return false;
    const areaId = this.state.mostradores[idx].areaId;
    this.state.mostradores[idx].activo = false;
    // Si el área quedó sin mostradores activos, crear el mostrador por defecto
    if (areaId) {
      const remaining = this.state.mostradores.filter((m) => m.activo && m.areaId === areaId);
      if (remaining.length === 0) {
        this.state.mostradores.push({
          id: `mostrador-${areaId}-${Date.now()}`,
          nombre: 'Mostrador 1',
          areaId,
          activo: true,
        });
      }
    }
    this.saveState();
    return true;
  }

  /**
   * Reemplaza la lista de mostradores de un área (usado al crear/editar el área).
   * Si no se proporcionan nombres, garantiza un mostrador por defecto ("Mostrador 1").
   */
  syncMostradoresForArea(areaId, nombresLista = []) {
    const cleaned = (Array.isArray(nombresLista) ? nombresLista : [])
      .map((n) => String(n || '').trim())
      .filter((n) => n.length > 0);
    const finalNames = cleaned.length > 0 ? cleaned : ['Mostrador 1'];

    // Desactivar mostradores anteriores de esta área
    this.state.mostradores = this.state.mostradores.filter((m) => m.areaId !== areaId);

    finalNames.forEach((nombre, index) => {
      this.state.mostradores.push({
        id: `mostrador-${areaId}-${Date.now()}-${index}`,
        nombre,
        areaId,
        activo: true,
      });
    });
    this.saveState();
    return this.state.mostradores.filter((m) => m.activo);
  }

  /**
   * Fallback local para Seguimiento Detallado cuando DB_ENABLED=false.
   */
  getLocalSeguimientoDetallado() {
    this._verificarResetDiario();
    const hoyItems = this.state.historialHoy || [];
    const completos = hoyItems.filter((h) => h.estado === 'Atendido');
    const incompletos = hoyItems.filter((h) => h.estado !== 'Atendido');
    const total = hoyItems.length;
    const pct = total > 0 ? Number(((completos.length / total) * 100).toFixed(2)) : 0;

    const avgWait = completos.length > 0
      ? Math.round(completos.reduce((s, h) => s + (h.tiempoEsperaSeg || 0), 0) / completos.length)
      : 0;
    const avgAttend = completos.length > 0
      ? Math.round(completos.reduce((s, h) => s + (h.tiempoAtencionSeg || 0), 0) / completos.length)
      : 0;

    const totales = completos.map((h) => (h.tiempoEsperaSeg || 0) + (h.tiempoAtencionSeg || 0));
    const avgTotal = totales.length > 0 ? Math.round(totales.reduce((a, b) => a + b, 0) / totales.length) : 0;

    return {
      source: 'local',
      data: [
        {
          TotalTransaccionesHoy: total,
          TotalProcesosCompletosHoy: completos.length,
          TotalProcesosIncompletosHoy: incompletos.length,
          PorcentajeCompletadosHoy: pct,
          MuestrasPromedio: completos.length,
          PromedioTiempoPedidoSeg: avgWait,
          PromedioTiempoFacturaSeg: avgAttend,
          PromedioTiempoDespachoSeg: 0,
          PromedioEsperaFacturaSeg: avgWait,
          PromedioEsperaDespachoSeg: 0,
          PromedioTiempoTotalSeg: avgTotal,
          TiempoMaximoTotalSeg: totales.length > 0 ? Math.max(...totales) : 0,
          TiempoMinimoTotalSeg: totales.length > 0 ? Math.min(...totales) : 0,
        },
      ],
    };
  }

  /**
   * Fallback local para Seguimiento por Pedido/Turno cuando DB_ENABLED=false.
   */
  getLocalSeguimientoPedidos() {
    this._verificarResetDiario();
    const items = [...(this.state.historialHoy || [])].reverse().map((h) => {
      const espera = h.tiempoEsperaSeg || 0;
      const atencion = h.tiempoAtencionSeg || 0;
      const total = espera + atencion;
      return {
        CodCliente: h.cliente?.cedula || '--',
        NomCliente: h.cliente?.nombre || 'CLIENTE',
        Direccion: h.areaNombre || '',
        Telefono: h.mostrador || '--',
        CodigoVendedorSAP: h.numeroFormateado,
        NombreVendedorSAP: h.mostrador || h.areaNombre || '--',
        CodigoVendedorPOS: h.numeroFormateado,
        NombreVendedorPOS: h.mostrador || '--',
        FechaFactura: h.fechaLlamado,
        HoraInicioTicketAtencion: h.fechaRegistro,
        HoraFinTicketAtencion: h.fechaFinAtencion,
        HoraInicioPedidoMovil: h.fechaRegistro,
        HoraFinPedidoMovil: h.fechaLlamado,
        HoraInicioFactura: h.fechaLlamado,
        HoraFinFactura: h.fechaFinAtencion,
        HoraInicioDespacho: null,
        HoraFinDespacho: null,
        EstadoProceso: h.estado === 'Atendido' ? 'Proceso Completo' : 'En Atención',
        TiempoPedidoSeg: espera,
        TiempoFacturaSeg: atencion,
        TiempoDespachoSeg: 0,
        EsperaHaciaFacturaSeg: 0,
        EsperaHaciaDespachoSeg: 0,
        TiempoTotalProcesoSeg: total,
        PorcentajeTiempoPedido: total > 0 ? Number(((espera / total) * 100).toFixed(2)) : 0,
        PorcentajeTiempoFactura: total > 0 ? Number(((atencion / total) * 100).toFixed(2)) : 0,
        PorcentajeTiempoDespacho: 0,
      };
    });

    return {
      source: 'local',
      data: items,
    };
  }
}

module.exports = new QueueService();
