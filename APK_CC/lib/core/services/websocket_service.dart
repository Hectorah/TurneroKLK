import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../theme/app_colors.dart';
import '../models/system_config.dart';
import 'queue_manager.dart';
import 'vitrina_controller.dart';

/// Servicio singleton para manejar la conexión WebSocket y URL HTTP con el servidor Node.js.
class WebSocketService {
  static WebSocketService? _instance;

  static const String _serverIpKey = 'websocket_server_ip';
  static const String _serverPortKey = 'websocket_server_port';

  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  bool _isConnected = false;
  bool _isConnecting = false;
  Timer? _reconnectTimer;
  Timer? _pingTimer;

  final ValueNotifier<bool> connectionStatusNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String> connectionErrorNotifier = ValueNotifier<String>('');
  final ValueNotifier<String> serverIpNotifier = ValueNotifier<String>('');

  QueueManager? _queueManager;
  SharedPreferences? _prefs;
  bool _isInitialized = false;

  WebSocketService._internal();

  factory WebSocketService() {
    _instance ??= WebSocketService._internal();
    return _instance!;
  }

  static WebSocketService get instance {
    _instance ??= WebSocketService._internal();
    return _instance!;
  }

  void initialize({
    required QueueManager queueManager,
    required SharedPreferences prefs,
  }) {
    if (_isInitialized) return;

    _queueManager = queueManager;
    _prefs = prefs;
    _isInitialized = true;

    if (kIsWeb) {
      final currentUrl = Uri.base;
      final host = currentUrl.host.isEmpty ? 'localhost' : currentUrl.host;
      final port = currentUrl.hasPort &&
              currentUrl.port != 0 &&
              currentUrl.port != 80 &&
              currentUrl.port != 443
          ? currentUrl.port.toString()
          : '';

      serverIpNotifier.value = port.isEmpty ? host : '$host:$port';
      Future.delayed(const Duration(milliseconds: 500), () {
        connect(host, port);
      });
    } else {
      final savedIp = _prefs?.getString(_serverIpKey);
      final savedPort = _prefs?.getString(_serverPortKey) ?? '8005';

      if (savedIp != null && savedIp.isNotEmpty) {
        serverIpNotifier.value = '$savedIp:$savedPort';
        Future.delayed(const Duration(milliseconds: 500), () {
          connect(savedIp, savedPort);
        });
      }
    }
  }

  /// Construye la URL HTTP completa para endpoints REST en Web y APK.
  String buildHttpUrl(String endpoint) {
    final normalized = endpoint.startsWith('/') ? endpoint : '/$endpoint';
    if (kIsWeb) {
      return '${Uri.base.origin}$normalized';
    }
    final ipPort = serverIpNotifier.value;
    if (ipPort.isNotEmpty) {
      return 'http://$ipPort$normalized';
    }
    return 'http://localhost:8005$normalized';
  }

  String _getServerUrl(String ip, String port) {
    if (kIsWeb) {
      final currentUrl = Uri.base;
      final scheme = currentUrl.scheme == 'https' ? 'wss' : 'ws';
      final host = currentUrl.host.isEmpty ? 'localhost' : currentUrl.host;
      final portStr = port.isEmpty ? '' : ':$port';
      return '$scheme://$host$portStr';
    }
    return 'ws://$ip:$port';
  }

  Future<bool> connect(String ip, String port) async {
    if (_isConnecting) return false;

    _isConnecting = true;
    connectionErrorNotifier.value = '';

    try {
      disconnect();

      final url = _getServerUrl(ip, port);
      developer.log('Conectando a WebSocket: $url');

      _channel = WebSocketChannel.connect(Uri.parse(url));
      await _channel!.ready;

      _subscription = _channel!.stream.listen(
        _handleMessage,
        onError: _handleError,
        onDone: _handleDisconnect,
      );

      await _prefs?.setString(_serverIpKey, ip);
      await _prefs?.setString(_serverPortKey, port);
      serverIpNotifier.value = port.isEmpty ? ip : '$ip:$port';

      _startPingTimer();

      _isConnected = true;
      _isConnecting = false;
      connectionStatusNotifier.value = true;

      VitrinaController.instance.setServerBaseUrl(serverIpNotifier.value);
      VitrinaController.instance.fetchProductos();
      VitrinaController.instance.fetchLogo();

      return true;
    } catch (error) {
      _isConnecting = false;
      connectionErrorNotifier.value = 'Error de conexión: $error';
      developer.log('Error conectando WebSocket: $error');
      _scheduleReconnect();
      return false;
    }
  }

  void disconnect() {
    _stopPingTimer();
    _stopReconnectTimer();

    _subscription?.cancel();
    _subscription = null;

    _channel?.sink.close();
    _channel = null;

    _isConnected = false;
    _isConnecting = false;
    connectionStatusNotifier.value = false;
  }

  void sendMessage(Map<String, dynamic> message) {
    if (_channel != null && _isConnected) {
      try {
        _channel!.sink.add(json.encode(message));
      } catch (error) {
        developer.log('Error enviando mensaje: $error');
        _handleDisconnect();
      }
    }
  }

  void _handleMessage(dynamic message) {
    try {
      final Map<String, dynamic> parsedData = message is String
          ? _jsonDecode(message)
          : Map<String, dynamic>.from(message);

      final type = parsedData['type'];
      final Map<String, dynamic> messageData = parsedData['data'] is Map
          ? Map<String, dynamic>.from(parsedData['data'])
          : <String, dynamic>{};

      switch (type) {
        case 'FULL_STATE':
          _handleFullState(messageData);
          break;

        case 'TICKET_ISSUED':
        case 'TICKET_CALLED':
        case 'TICKET_UPDATED':
          final areaId = messageData['areaId'];
          final currentTicket = messageData['currentTicket'];
          final lastTicket = messageData['lastTicket'];
          final currentMostrador = messageData['currentMostrador'];

          if (areaId != null && _queueManager != null) {
            final newAreas = List<dynamic>.from(_queueManager!.areasNotifier.value);
            final index = newAreas.indexWhere((a) => a['id'] == areaId);
            if (index != -1) {
              final updated = Map<String, dynamic>.from(newAreas[index]);
              if (currentTicket != null) updated['currentTicket'] = currentTicket;
              if (lastTicket != null) updated['lastTicket'] = lastTicket;
              if (currentMostrador != null) {
                updated['currentMostrador'] = currentMostrador;
              }
              newAreas[index] = updated;
              _queueManager!.areasNotifier.value = newAreas;
            }
          }
          if (messageData['historialLlamados'] != null) {
            _queueManager?.historialLlamadosNotifier.value =
                List<dynamic>.from(messageData['historialLlamados']);
          }
          break;

        case 'TICKET_RECALLED':
          _queueManager?.lastRecallNotifier.value = {
            ...messageData,
            '_ts': DateTime.now().millisecondsSinceEpoch,
          };
          break;

        case 'QUEUE_UPDATED':
          if (messageData['colaClientes'] != null) {
            _queueManager?.colaClientesNotifier.value =
                List<dynamic>.from(messageData['colaClientes']);
          }
          break;

        case 'STATS_UPDATED':
          if (messageData['estadisticas'] is Map) {
            _queueManager?.estadisticasNotifier.value =
                Map<String, dynamic>.from(messageData['estadisticas']);
          }
          break;

        case 'MOSTRADORES_UPDATED':
          if (messageData['mostradores'] != null) {
            _queueManager?.mostradoresNotifier.value =
                List<dynamic>.from(messageData['mostradores']);
          }
          if (messageData['allMostradores'] != null) {
            _queueManager?.allMostradoresNotifier.value =
                List<dynamic>.from(messageData['allMostradores']);
          }
          break;

        case 'PAUSA_UPDATED':
          _queueManager?.pausadoNotifier.value =
              messageData['pausado'] as bool? ?? false;
          break;

        case 'SYSTEM_CONFIG_UPDATED':
          if (messageData['systemConfig'] is Map) {
            final cfg = SystemConfig.fromJson(
              Map<String, dynamic>.from(messageData['systemConfig']),
            );
            _queueManager?.systemConfigNotifier.value = cfg;
            if (cfg.primaryColor.isNotEmpty) {
              AppColors.instance.updateFromMap({'primaryColor': cfg.primaryColor});
            }
          }
          break;

        case 'ERROR_OPERATION':
          final msg = messageData['mensaje']?.toString();
          if (msg != null && msg.isNotEmpty) {
            _queueManager?.lastErrorNotifier.value = msg;
          }
          break;

        case 'KIOSK_STATUS_CHANGED':
          _queueManager?.isKioskEnabledNotifier.value =
              messageData['kioskEnabled'] as bool? ?? true;
          break;

        case 'PROMO_IMAGES_UPDATED':
          if (messageData['promoImages'] != null) {
            _queueManager?.promoImagesNotifier.value =
                List<String>.from(messageData['promoImages']);
          }
          break;

        case 'PUBLICIDAD_SECCIONES_UPDATED':
          if (messageData['publicidadSecciones'] != null) {
            _queueManager?.publicidadSeccionesNotifier.value =
                List<dynamic>.from(messageData['publicidadSecciones']);
          }
          break;

        case 'PUBLICIDAD_CONFIG_UPDATED':
          if (messageData['publicidadConfig'] != null) {
            _queueManager?.publicidadConfigNotifier.value =
                Map<String, dynamic>.from(messageData['publicidadConfig']);
          }
          break;

        case 'QUEUE_RESET':
        case 'AREAS_UPDATED':
          if (messageData['areas'] != null) {
            _queueManager?.areasNotifier.value =
                List<dynamic>.from(messageData['areas']);
          }
          break;

        case 'COLORS_UPDATED':
          if (messageData['colorsMap'] is Map) {
            final map = Map<String, String>.from(
              (messageData['colorsMap'] as Map)
                  .map((k, v) => MapEntry(k.toString(), v.toString())),
            );
            AppColors.instance.updateFromMap(map);
          }
          break;

        case 'PRODUCTOS_UPDATED':
          if (messageData['productos'] != null) {
            VitrinaController.instance.updateProductosFromWebSocket(
              List<dynamic>.from(messageData['productos']),
            );
          }
          break;

        case 'LOGO_UPDATED':
          if (messageData['logoUrl'] != null) {
            VitrinaController.instance.updateLogoFromWebSocket(
              messageData['logoUrl'] as String,
            );
          }
          break;

        case 'TICKET_ID_CARD_SET':
          final ticketNumber = messageData['ticketNumber'];
          final idCard = messageData['idCard'];
          if (ticketNumber != null && idCard != null) {
            final currentMap = Map<int, String>.from(
              _queueManager?.ticketIdCardsNotifier.value ?? {},
            );
            currentMap[int.parse(ticketNumber.toString())] = idCard.toString();
            _queueManager?.ticketIdCardsNotifier.value = currentMap;
          }
          break;

        case 'PONG':
          break;
      }
    } catch (error) {
      developer.log('Error procesando mensaje WebSocket: $error');
    }
  }

  void _handleFullState(Map<String, dynamic> data) {
    if (_queueManager == null) return;

    if (data['areas'] != null) {
      _queueManager!.areasNotifier.value = List<dynamic>.from(data['areas']);
    }

    if (data['mostradores'] != null) {
      _queueManager!.mostradoresNotifier.value =
          List<dynamic>.from(data['mostradores']);
    }
    if (data['allMostradores'] != null) {
      _queueManager!.allMostradoresNotifier.value =
          List<dynamic>.from(data['allMostradores']);
    }
    if (data['colaClientes'] != null) {
      _queueManager!.colaClientesNotifier.value =
          List<dynamic>.from(data['colaClientes']);
    }
    if (data['historialLlamados'] != null) {
      _queueManager!.historialLlamadosNotifier.value =
          List<dynamic>.from(data['historialLlamados']);
    }
    if (data['estadisticas'] is Map) {
      _queueManager!.estadisticasNotifier.value =
          Map<String, dynamic>.from(data['estadisticas']);
    }
    if (data['systemConfig'] is Map) {
      _queueManager!.systemConfigNotifier.value = SystemConfig.fromJson(
        Map<String, dynamic>.from(data['systemConfig']),
      );
    }

    _queueManager!.isKioskEnabledNotifier.value = data['kioskEnabled'] ?? true;
    _queueManager!.pausadoNotifier.value = data['pausado'] ?? false;
    _queueManager!.apiEnabledNotifier.value = data['apiEnabled'] ?? false;
    _queueManager!.apiUrlNotifier.value = data['apiUrl'] ?? '';

    if (data['promoImages'] != null) {
      _queueManager!.promoImagesNotifier.value =
          List<String>.from(data['promoImages']);
    }

    if (data['publicidadSecciones'] != null) {
      _queueManager!.publicidadSeccionesNotifier.value =
          List<dynamic>.from(data['publicidadSecciones']);
    }

    if (data['publicidadConfig'] != null) {
      _queueManager!.publicidadConfigNotifier.value =
          Map<String, dynamic>.from(data['publicidadConfig']);
    }

    if (data['colorsMap'] is Map) {
      final map = Map<String, String>.from(
        (data['colorsMap'] as Map)
            .map((k, v) => MapEntry(k.toString(), v.toString())),
      );
      AppColors.instance.updateFromMap(map);
    }

    if (data['productos'] != null) {
      VitrinaController.instance.updateProductosFromWebSocket(
        List<dynamic>.from(data['productos']),
      );
    }

    if (data['storeLogo'] != null) {
      VitrinaController.instance.updateLogoFromWebSocket(
        data['storeLogo'] as String,
      );
    }

    if (data['ticketIdCards'] != null) {
      final Map<String, dynamic> idCardsMap =
          Map<String, dynamic>.from(data['ticketIdCards']);
      final Map<int, String> convertedMap = {};
      idCardsMap.forEach((key, value) {
        final parsed = int.tryParse(key);
        if (parsed != null) {
          convertedMap[parsed] = value.toString();
        }
      });
      _queueManager!.ticketIdCardsNotifier.value = convertedMap;
    }
  }

  void _handleError(dynamic error) {
    connectionErrorNotifier.value = 'Error de conexión: $error';
    _handleDisconnect();
  }

  void _handleDisconnect() {
    _isConnected = false;
    connectionStatusNotifier.value = false;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    _stopReconnectTimer();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      final parts = serverIpNotifier.value.split(':');
      final currentIp = parts.isNotEmpty ? parts.first : null;
      final currentPort = parts.length > 1 ? parts.last : (kIsWeb ? '' : '8005');

      if (currentIp != null && currentIp.isNotEmpty) {
        connect(currentIp, currentPort);
      }
    });
  }

  void _stopReconnectTimer() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  void _startPingTimer() {
    _stopPingTimer();
    _pingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_isConnected && _channel != null) {
        sendMessage({'type': 'PING'});
      }
    });
  }

  void _stopPingTimer() {
    _pingTimer?.cancel();
    _pingTimer = null;
  }

  // ==========================================
  // Métodos de negocio WebSocket
  // ==========================================

  void issueNewTicket(
    String areaId, {
    String? cedula,
    String? nombre,
    bool rapido = false,
  }) {
    sendMessage({
      'type': 'ISSUE_NEW_TICKET',
      'data': {
        'areaId': areaId,
        if (cedula != null) 'cedula': cedula,
        if (nombre != null) 'nombre': nombre,
        'rapido': rapido,
      },
    });
  }

  void callNextTicket(String areaId, {String? mostrador, String? ticketId}) {
    sendMessage({
      'type': 'CALL_NEXT_TICKET',
      'data': {
        'areaId': areaId,
        if (mostrador != null) 'mostrador': mostrador,
        if (ticketId != null) 'ticketId': ticketId,
      },
    });
  }

  void recallTicket(String areaId, {String? mostrador}) {
    sendMessage({
      'type': 'RECALL_TICKET',
      'data': {
        'areaId': areaId,
        if (mostrador != null) 'mostrador': mostrador,
      },
    });
  }

  void finishTicket(String areaId, {String? mostrador}) {
    sendMessage({
      'type': 'FINISH_TICKET',
      'data': {
        'areaId': areaId,
        if (mostrador != null) 'mostrador': mostrador,
      },
    });
  }

  void skipTicket(String areaId) {
    sendMessage({
      'type': 'SKIP_TICKET',
      'data': {'areaId': areaId},
    });
  }

  void togglePausa([bool? pausado]) {
    sendMessage({
      'type': 'TOGGLE_PAUSA',
      'data': {
        if (pausado != null) 'pausado': pausado,
      },
    });
  }

  void setCurrentTicket(String areaId, int newTicketNumber, {String? mostrador}) {
    sendMessage({
      'type': 'SET_CURRENT_TICKET',
      'data': {
        'areaId': areaId,
        'newTicketNumber': newTicketNumber,
        if (mostrador != null) 'mostrador': mostrador,
      },
    });
  }

  void setKioskEnabled(String areaId, bool enabled) {
    sendMessage({
      'type': 'SET_KIOSK_ENABLED',
      'data': {'areaId': areaId, 'enabled': enabled},
    });
  }

  void updatePromoImages(List<String> newUrls) {
    sendMessage({
      'type': 'UPDATE_PROMO_IMAGES',
      'data': {'newUrls': newUrls},
    });
  }

  void updatePublicidadSecciones(List<dynamic> secciones) {
    sendMessage({
      'type': 'UPDATE_PUBLICIDAD_SECCIONES',
      'data': {'publicidadSecciones': secciones},
    });
  }

  void updatePublicidadConfig(Map<String, dynamic> config) {
    sendMessage({
      'type': 'UPDATE_PUBLICIDAD_CONFIG',
      'data': {'publicidadConfig': config},
    });
  }

  void updateApiConfig(String areaId, bool enabled, String url) {
    sendMessage({
      'type': 'UPDATE_API_CONFIG',
      'data': {'areaId': areaId, 'apiEnabled': enabled, 'apiUrl': url},
    });
  }

  void resetQueue([String? areaId]) {
    sendMessage({
      'type': 'RESET_QUEUE',
      'data': areaId != null ? {'areaId': areaId} : null,
    });
  }

  void addArea(Map<String, dynamic> area) {
    sendMessage({'type': 'ADD_AREA', 'data': {'area': area}});
  }

  void updateArea(Map<String, dynamic> area) {
    sendMessage({'type': 'UPDATE_AREA', 'data': {'area': area}});
  }

  void deleteArea(String areaId) {
    sendMessage({'type': 'DELETE_AREA', 'data': {'areaId': areaId}});
  }

  void addMostrador(String nombre, [String areaId = '']) {
    sendMessage({
      'type': 'ADD_MOSTRADOR',
      'data': {'nombre': nombre, 'areaId': areaId},
    });
  }

  void updateMostrador(String id, String nombre, [String? areaId]) {
    sendMessage({
      'type': 'UPDATE_MOSTRADOR',
      'data': {
        'id': id,
        'nombre': nombre,
        if (areaId != null) 'areaId': areaId,
      },
    });
  }

  void deleteMostrador(String id) {
    sendMessage({'type': 'DELETE_MOSTRADOR', 'data': {'id': id}});
  }

  void updateSystemConfig(Map<String, dynamic> partialConfig, {String? adminPin}) {
    sendMessage({
      'type': 'UPDATE_SYSTEM_CONFIG',
      'data': {
        'systemConfig': partialConfig,
        if (adminPin != null) 'adminPin': adminPin,
      },
    });
  }

  void resetSystemConfig({String? adminPin}) {
    sendMessage({
      'type': 'RESET_SYSTEM_CONFIG',
      'data': {if (adminPin != null) 'adminPin': adminPin},
    });
  }

  void requestStats() {
    sendMessage({'type': 'GET_STATS'});
  }

  void updateColors(Map<String, String> colorsMap) {
    sendMessage({'type': 'UPDATE_COLORS', 'data': {'colorsMap': colorsMap}});
  }

  void setTicketIdCard(String areaId, int ticketNumber, String idCard) {
    sendMessage({
      'type': 'SET_TICKET_ID_CARD',
      'data': {
        'areaId': areaId,
        'ticketNumber': ticketNumber,
        'idCard': idCard,
      },
    });
  }

  bool hasServerConfig() => serverIpNotifier.value.isNotEmpty;
  String getServerIp() => serverIpNotifier.value;

  Future<void> clearServerConfig() async {
    await _prefs?.remove(_serverIpKey);
    await _prefs?.remove(_serverPortKey);
    serverIpNotifier.value = '';
    disconnect();
  }

  Future<bool> tryReconnect() async {
    final parts = serverIpNotifier.value.split(':');
    final currentIp = parts.isNotEmpty ? parts.first : null;
    final currentPort = parts.length > 1 ? parts.last : (kIsWeb ? '' : '8005');

    if (currentIp != null && currentIp.isNotEmpty && !_isConnected && !_isConnecting) {
      return await connect(currentIp, currentPort);
    }
    return false;
  }

  bool get isConnected => _isConnected;
  bool get isConnecting => _isConnecting;
  bool get isInitialized => _isInitialized;
}

Map<String, dynamic> _jsonDecode(String source) =>
    Map<String, dynamic>.from(json.decode(source));
