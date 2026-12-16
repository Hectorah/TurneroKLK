import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../theme/app_colors.dart';
import '../models/system_config.dart';
import 'websocket_service.dart';

/// Manejador de estado reactivo para el sistema de turnos multiplataforma.
/// Gestiona colas, áreas, mostradores, configuración parametrizable y métricas en tiempo real.
class QueueManager {
  static const String _promoImagesKey = 'queue_promo_images_key';

  final SharedPreferences _prefs;
  final WebSocketService _webSocketService = WebSocketService();

  /// Notificador para la lista de áreas (colas).
  late final ValueNotifier<List<dynamic>> areasNotifier;

  /// Notificador para saber si el kiosco está operativo o cerrado globalmente.
  late final ValueNotifier<bool> isKioskEnabledNotifier;

  /// Notificador de pausa global del sistema.
  final ValueNotifier<bool> pausadoNotifier = ValueNotifier<bool>(false);

  /// Notificadores de configuración de API heredada.
  final ValueNotifier<bool> apiEnabledNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String> apiUrlNotifier = ValueNotifier<String>('');

  /// Notificador para la configuración global parametrizable del sistema.
  final ValueNotifier<SystemConfig> systemConfigNotifier =
      ValueNotifier<SystemConfig>(const SystemConfig());

  /// Notificador para mostradores activos y completos.
  final ValueNotifier<List<dynamic>> mostradoresNotifier = ValueNotifier<List<dynamic>>([]);
  final ValueNotifier<List<dynamic>> allMostradoresNotifier = ValueNotifier<List<dynamic>>([]);

  /// Notificador para la cola detallada de clientes en espera.
  final ValueNotifier<List<dynamic>> colaClientesNotifier = ValueNotifier<List<dynamic>>([]);

  /// Notificador para historial de últimos turnos llamados.
  final ValueNotifier<List<dynamic>> historialLlamadosNotifier = ValueNotifier<List<dynamic>>([]);

  /// Notificador para métricas/estadísticas en tiempo real.
  final ValueNotifier<Map<String, dynamic>> estadisticasNotifier =
      ValueNotifier<Map<String, dynamic>>({
    'atendidosHoy': 0,
    'atendidosTotal': 0,
    'atendidosEstaHora': 0,
    'colaLength': 0,
    'tiempoPromedioEspera': 0,
    'tiempoPromedioAtencion': 0,
    'turnosPorHora': <String, dynamic>{},
    'pausado': false,
    'dbEnabled': false,
  });

  /// Notificador para eventos de rellamado y errores operativos.
  final ValueNotifier<Map<String, dynamic>?> lastRecallNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<String?> lastErrorNotifier = ValueNotifier<String?>(null);

  /// Notificador para la lista de URLs de imágenes a rotar en la pantalla de TV.
  late final ValueNotifier<List<String>> promoImagesNotifier;

  /// Notificador para las secciones de publicidad.
  late final ValueNotifier<List<dynamic>> publicidadSeccionesNotifier;

  /// Notificador para la configuración de publicidad (tiempo, transición, etc.).
  late final ValueNotifier<Map<String, dynamic>> publicidadConfigNotifier;

  /// Notificador para el mapa de cédulas por número de turno.
  late final ValueNotifier<Map<int, String>> ticketIdCardsNotifier;

  QueueManager(this._prefs) {
    final List<String> defaultImages = [
      'https://images.unsplash.com/photo-1573496359142-b8d87734a5a2?w=800&auto=format&fit=crop&q=60',
      'https://images.unsplash.com/photo-1581091226825-a6a2a5aee158?w=800&auto=format&fit=crop&q=60',
    ];
    final List<String> promoImagesSaved =
        _prefs.getStringList(_promoImagesKey) ?? defaultImages;

    areasNotifier = ValueNotifier<List<dynamic>>([
      {
        'id': 'general',
        'nombre': 'Atención General',
        'currentTicket': 0,
        'lastTicket': 0,
        'kioskEnabled': true,
      }
    ]);
    isKioskEnabledNotifier = ValueNotifier<bool>(true);
    promoImagesNotifier = ValueNotifier<List<String>>(promoImagesSaved);
    publicidadSeccionesNotifier = ValueNotifier<List<dynamic>>([]);
    publicidadConfigNotifier = ValueNotifier<Map<String, dynamic>>({
      'tiempoSegundos': 5,
      'transicionTipo': 'fade',
    });
    ticketIdCardsNotifier = ValueNotifier<Map<int, String>>({});

    _webSocketService.initialize(queueManager: this, prefs: _prefs);
  }

  /// Obtiene un área por su ID.
  Map<String, dynamic>? getArea(String areaId) {
    try {
      return areasNotifier.value.firstWhere((a) => a['id'] == areaId)
          as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Retorna el máximo de numeración de tickets configurado.
  int get maxTicketNumber => systemConfigNotifier.value.maxTicketNumber;

  /// Formatea un número de turno con ceros a la izquierda.
  String formatTicket(int ticketNumber) {
    final width = maxTicketNumber >= 100 ? 3 : 2;
    return ticketNumber.toString().padLeft(width, '0');
  }

  /// Registra un nuevo turno en el Kiosco Digital (con cédula opcional o modo rápido).
  int issueNewTicket(
    String areaId, {
    String? cedula,
    String? nombre,
    bool rapido = false,
  }) {
    final area = getArea(areaId);
    if (area == null) return 0;

    final int maxNum = maxTicketNumber;
    int nextTicket = (area['lastTicket'] as int? ?? 0) + 1;
    if (nextTicket > maxNum) nextTicket = 1;

    final newAreas = List<dynamic>.from(areasNotifier.value);
    final index = newAreas.indexWhere((a) => a['id'] == areaId);
    if (index != -1) {
      newAreas[index] = Map<String, dynamic>.from(newAreas[index])
        ..['lastTicket'] = nextTicket;
      areasNotifier.value = newAreas;
    }

    _webSocketService.issueNewTicket(
      areaId,
      cedula: cedula,
      nombre: nombre,
      rapido: rapido,
    );

    return nextTicket;
  }

  /// Retorna los mostradores activos pertenecientes a un área.
  /// Si el área no tiene mostradores propios, devuelve un mostrador por defecto.
  List<Map<String, dynamic>> getMostradoresForArea(String areaId) {
    final all = mostradoresNotifier.value
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    final forArea = all.where((m) => m['areaId'] == areaId).toList();
    if (forArea.isNotEmpty) return forArea;

    final generic = all.where((m) => (m['areaId']?.toString() ?? '').isEmpty).toList();
    if (generic.isNotEmpty) return generic;

    return [
      {'id': 'default-$areaId', 'nombre': 'Mostrador 1', 'areaId': areaId, 'activo': true}
    ];
  }

  /// Llama al siguiente turno en el Panel de Control si hay clientes en cola.
  bool callNextTicket(
    String areaId, {
    String? mostrador,
    String? ticketId,
  }) {
    final area = getArea(areaId);
    if (area == null) return false;

    final hasQueueForArea =
        colaClientesNotifier.value.any((c) => c['areaId'] == areaId);
    final current = area['currentTicket'] as int? ?? 0;
    final last = area['lastTicket'] as int? ?? 0;

    if (!hasQueueForArea && current == last) {
      return false;
    }

    final int maxNum = maxTicketNumber;
    int nextTicket = current + 1;
    if (nextTicket > maxNum) nextTicket = 1;

    final newAreas = List<dynamic>.from(areasNotifier.value);
    final index = newAreas.indexWhere((a) => a['id'] == areaId);
    if (index != -1 && ticketId == null) {
      final updated = Map<String, dynamic>.from(newAreas[index])
        ..['currentTicket'] = nextTicket;
      if (mostrador != null && mostrador.isNotEmpty) {
        updated['currentMostrador'] = mostrador;
      }
      newAreas[index] = updated;
      areasNotifier.value = newAreas;
    }

    _webSocketService.callNextTicket(
      areaId,
      mostrador: mostrador,
      ticketId: ticketId,
    );

    return true;
  }

  /// Rellama el turno actual de un área.
  void recallTicket(String areaId, {String? mostrador}) {
    _webSocketService.recallTicket(areaId, mostrador: mostrador);
  }

  /// Finaliza/atiende el turno actual del área.
  void finishTicket(String areaId, {String? mostrador}) {
    _webSocketService.finishTicket(areaId, mostrador: mostrador);
  }

  /// Salta el turno actual devolviéndolo al principio de la cola.
  void skipTicket(String areaId) {
    _webSocketService.skipTicket(areaId);
  }

  /// Pausa o reanuda el sistema globalmente.
  void togglePausa([bool? pausado]) {
    _webSocketService.togglePausa(pausado);
  }

  /// Permite modificar manualmente el turno actual (botón de pánico).
  void setCurrentTicket(String areaId, int newTicketNumber, {String? mostrador}) {
    final newAreas = List<dynamic>.from(areasNotifier.value);
    final index = newAreas.indexWhere((a) => a['id'] == areaId);
    if (index != -1) {
      final updated = Map<String, dynamic>.from(newAreas[index]);
      updated['currentTicket'] = newTicketNumber;
      if (newTicketNumber > (updated['lastTicket'] as int? ?? 0)) {
        updated['lastTicket'] = newTicketNumber;
      }
      newAreas[index] = updated;
      areasNotifier.value = newAreas;
    }

    _webSocketService.setCurrentTicket(areaId, newTicketNumber, mostrador: mostrador);
  }

  /// Habilita o deshabilita el Kiosco del área desde el panel de control.
  void setKioskEnabled(String areaId, bool enabled) {
    final newAreas = List<dynamic>.from(areasNotifier.value);
    final index = newAreas.indexWhere((a) => a['id'] == areaId);
    if (index != -1) {
      newAreas[index] = Map<String, dynamic>.from(newAreas[index])
        ..['kioskEnabled'] = enabled;
      areasNotifier.value = newAreas;
    }

    _webSocketService.setKioskEnabled(areaId, enabled);
  }

  void updateApiConfig(String areaId, bool enabled, String url) {
    final newAreas = List<dynamic>.from(areasNotifier.value);
    final index = newAreas.indexWhere((a) => a['id'] == areaId);
    if (index != -1) {
      newAreas[index] = Map<String, dynamic>.from(newAreas[index])
        ..['apiEnabled'] = enabled
        ..['apiUrl'] = url;
      areasNotifier.value = newAreas;
    }

    _webSocketService.updateApiConfig(areaId, enabled, url);
  }

  void updatePromoImages(List<String> newUrls) {
    promoImagesNotifier.value = newUrls;
    _prefs.setStringList(_promoImagesKey, newUrls);
    _webSocketService.updatePromoImages(newUrls);
  }

  void updatePublicidadSecciones(List<dynamic> secciones) {
    publicidadSeccionesNotifier.value = secciones;
    _webSocketService.updatePublicidadSecciones(secciones);
  }

  void updatePublicidadConfig(Map<String, dynamic> config) {
    publicidadConfigNotifier.value = config;
    _webSocketService.updatePublicidadConfig(config);
  }

  void resetQueue([String? areaId]) {
    final newAreas = List<dynamic>.from(areasNotifier.value);
    for (int i = 0; i < newAreas.length; i++) {
      if (areaId == null || newAreas[i]['id'] == areaId) {
        newAreas[i] = Map<String, dynamic>.from(newAreas[i])
          ..['currentTicket'] = 0
          ..['lastTicket'] = 0;
      }
    }
    areasNotifier.value = newAreas;
    _webSocketService.resetQueue(areaId);
  }

  // Operaciones de áreas
  void addArea(Map<String, dynamic> area) => _webSocketService.addArea(area);
  void updateArea(Map<String, dynamic> area) => _webSocketService.updateArea(area);
  void deleteArea(String areaId) => _webSocketService.deleteArea(areaId);

  void updateAreaColors(String areaId, String primaryColor, String secondaryColor) {
    final newAreas = List<dynamic>.from(areasNotifier.value);
    final index = newAreas.indexWhere((a) => a['id'] == areaId);
    if (index != -1) {
      newAreas[index] = Map<String, dynamic>.from(newAreas[index])
        ..['ledColorPrimary'] = primaryColor
        ..['ledColorSecondary'] = secondaryColor;
      areasNotifier.value = newAreas;
    }
    _webSocketService.updateArea({
      'id': areaId,
      'ledColorPrimary': primaryColor,
      'ledColorSecondary': secondaryColor,
    });
  }

  // Operaciones de mostradores
  void addMostrador(String nombre, [String areaId = '']) =>
      _webSocketService.addMostrador(nombre, areaId);
  void updateMostrador(String id, String nombre, [String? areaId]) =>
      _webSocketService.updateMostrador(id, nombre, areaId);
  void deleteMostrador(String id) => _webSocketService.deleteMostrador(id);

  // Operaciones de configuración del sistema
  void updateSystemConfig(Map<String, dynamic> partialConfig, {String? adminPin}) {
    _webSocketService.updateSystemConfig(partialConfig, adminPin: adminPin);
  }

  void resetSystemConfig({String? adminPin}) {
    _webSocketService.resetSystemConfig(adminPin: adminPin);
  }

  void updateGlobalColors(Map<String, String> colorsMap) {
    AppColors.instance.updateFromMap(colorsMap);
    _webSocketService.updateColors(colorsMap);
  }

  void setTicketIdCard(String areaId, int ticketNumber, String idCard) {
    _webSocketService.setTicketIdCard(areaId, ticketNumber, idCard);
  }

  String? getIdCardForTicket(int ticketNumber) {
    return ticketIdCardsNotifier.value[ticketNumber];
  }

  /// Consulta un cliente en el backend (SQL Server si DB_ENABLED=true).
  Future<Map<String, dynamic>?> buscarClienteBackend(String cedula) async {
    try {
      final uri = Uri.parse(_webSocketService.buildHttpUrl('/api/clientes/buscar/$cedula'));
      final response = await http.get(uri).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final body = json.decode(response.body) as Map<String, dynamic>;
        if (body['found'] == true && body['data'] != null) {
          return Map<String, dynamic>.from(body['data']);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Consulta seguimiento detallado (SQL Server o fallback local).
  Future<Map<String, dynamic>> fetchSeguimientoDetallado(String fecha) async {
    final uri = Uri.parse(
      _webSocketService.buildHttpUrl('/api/seguimiento/detallado?fecha=$fecha'),
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 10));
    final body = json.decode(response.body) as Map<String, dynamic>;
    if (response.statusCode == 200 && body['success'] == true) {
      return body;
    }
    if (body['fallback'] != null) {
      return Map<String, dynamic>.from(body['fallback']);
    }
    throw Exception(body['error'] ?? 'Error obteniendo seguimiento detallado');
  }

  /// Consulta seguimiento por pedidos (SQL Server o fallback local).
  Future<Map<String, dynamic>> fetchSeguimientoPedidos(String fecha) async {
    final uri = Uri.parse(
      _webSocketService.buildHttpUrl('/api/seguimiento/pedidos?fecha=$fecha'),
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 12));
    final body = json.decode(response.body) as Map<String, dynamic>;
    if (response.statusCode == 200 && body['success'] == true) {
      return body;
    }
    if (body['fallback'] != null) {
      return Map<String, dynamic>.from(body['fallback']);
    }
    throw Exception(body['error'] ?? 'Error obteniendo seguimiento por pedido');
  }

  /// Verifica el PIN de administrador contra el backend.
  Future<bool> verifyAdminPin(String pin) async {
    try {
      final uri = Uri.parse(_webSocketService.buildHttpUrl('/api/config/verify-pin'));
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'pin': pin}),
          )
          .timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final body = json.decode(response.body) as Map<String, dynamic>;
        return body['valid'] == true;
      }
    } catch (_) {}
    return false;
  }

  WebSocketService get webSocketService => _webSocketService;
}
