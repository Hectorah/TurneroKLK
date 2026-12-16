import 'package:shared_preferences/shared_preferences.dart';

/// Roles/Pantallas disponibles para el dispositivo en el sistema de turnos.
enum DeviceRole {
  kiosk('kiosk'),
  led('led'),
  control('control'),
  publicidad('publicidad'),
  tvStats('tv_stats'),
  seguimientoDetallado('seguimiento_detallado'),
  seguimientoPedidos('seguimiento_pedidos');

  final String value;
  const DeviceRole(this.value);

  /// Obtiene un [DeviceRole] a partir de su representación en String.
  static DeviceRole? fromString(String? val) {
    if (val == null || val.isEmpty) return null;
    for (final role in DeviceRole.values) {
      if (role.value == val) return role;
    }
    return null;
  }
}

/// Servicio para gestionar la persistencia y lectura del rol del dispositivo.
class RoleService {
  static const String _roleKey = 'device_role_key';
  static const String _mostradorKey = 'selected_mostrador_name';
  final SharedPreferences _prefs;

  RoleService(this._prefs);

  /// Obtiene el rol configurado actualmente en el dispositivo.
  DeviceRole? getSelectedRole() {
    final String? roleStr = _prefs.getString(_roleKey);
    return DeviceRole.fromString(roleStr);
  }

  /// Guarda el rol seleccionado del dispositivo de forma persistente.
  Future<bool> saveRole(DeviceRole role) async {
    return await _prefs.setString(_roleKey, role.value);
  }

  /// Borra el rol del dispositivo, forzando la pantalla de selección al iniciar.
  Future<bool> clearRole() async {
    return await _prefs.remove(_roleKey);
  }

  /// Verifica si el dispositivo ya tiene un rol asignado.
  bool hasAssignedRole() {
    return _prefs.containsKey(_roleKey);
  }

  /// Obtiene el mostrador seleccionado localmente por este operador (opcionalmente por área).
  String? getSelectedMostrador([String? areaId]) {
    if (areaId != null && areaId.isNotEmpty) {
      final byArea = _prefs.getString('${_mostradorKey}_$areaId');
      if (byArea != null && byArea.isNotEmpty) return byArea;
    }
    return _prefs.getString(_mostradorKey);
  }

  /// Guarda el mostrador seleccionado localmente (por área y global).
  Future<bool> saveSelectedMostrador(String? mostrador, [String? areaId]) async {
    if (areaId != null && areaId.isNotEmpty) {
      if (mostrador == null || mostrador.isEmpty) {
        await _prefs.remove('${_mostradorKey}_$areaId');
      } else {
        await _prefs.setString('${_mostradorKey}_$areaId', mostrador);
      }
    }
    if (mostrador == null || mostrador.isEmpty) {
      return await _prefs.remove(_mostradorKey);
    }
    return await _prefs.setString(_mostradorKey, mostrador);
  }

  /// Getter para acceder a las preferencias compartidas.
  SharedPreferences get prefs => _prefs;
}
