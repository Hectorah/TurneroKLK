import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Paleta de colores de la aplicación (Material 3).
/// Se rediseñó para ser completamente parametrizable mediante un Singleton mutable,
/// manteniendo compatibilidad con la interfaz estática para evitar refactorizaciones pesadas.
class AppColors {
  // Instancia global compartida
  static AppColors instance = AppColors();

  // Campos privados mutables de la paleta
  Color _primaryColor;
  Color _secondaryColor;
  Color _backgroundColor;
  Color _surfaceColor;
  Color _accentColor;
  Color _darkBackgroundColor;

  // Persistencia local para los colores modificados
  SharedPreferences? _prefs;

  /// Constructor parametrizable con los colores por defecto especificados por el usuario.
  AppColors({
    Color primaryColor = const Color(0xFF4F46E5),       // Índigo principal parametrizable
    Color secondaryColor = const Color(0xFF64748B),     // Gris secundario
    Color backgroundColor = const Color(0xFFF5F5F4),    // Fondo claro piedra
    Color surfaceColor = const Color(0xFFFFFFFF),       // Superficie blanca
    Color accentColor = const Color(0xFFE2E8F0),        // Acento gris claro
    Color darkBackgroundColor = const Color(0xFF0F172A), // Fondo oscuro para Visor LED
  })  : _primaryColor = primaryColor,
        _secondaryColor = secondaryColor,
        _backgroundColor = backgroundColor,
        _surfaceColor = surfaceColor,
        _accentColor = accentColor,
        _darkBackgroundColor = darkBackgroundColor;

  /// Inicializa la instancia con las preferencias guardadas.
  void initialize(SharedPreferences prefs) {
    _prefs = prefs;
    final String? primaryHex = _prefs?.getString('theme_primary_color');
    final String? secondaryHex = _prefs?.getString('theme_secondary_color');
    final String? backgroundHex = _prefs?.getString('theme_background_color');
    final String? surfaceHex = _prefs?.getString('theme_surface_color');
    final String? accentHex = _prefs?.getString('theme_accent_color');
    final String? darkBgHex = _prefs?.getString('theme_dark_background_color');

    if (primaryHex != null) _primaryColor = _parseHex(primaryHex);
    if (secondaryHex != null) _secondaryColor = _parseHex(secondaryHex);
    if (backgroundHex != null) _backgroundColor = _parseHex(backgroundHex);
    if (surfaceHex != null) _surfaceColor = _parseHex(surfaceHex);
    if (accentHex != null) _accentColor = _parseHex(accentHex);
    if (darkBgHex != null) _darkBackgroundColor = _parseHex(darkBgHex);
  }

  // ==========================================
  // GETTERS ESTÁTICOS COMPATIBLES
  // ==========================================

  // Colores Principales (Estética Corporativa Retail)
  static Color get primary => instance._primaryColor;
  static String get primaryHex =>
      (instance._primaryColor.toARGB32() & 0xFFFFFF)
          .toRadixString(16)
          .padLeft(6, '0')
          .toUpperCase();
  static Color get secondary => instance._secondaryColor;
  static Color get accent => instance._accentColor;
  static Color get foreground => instance._darkBackgroundColor; // #0F172A para texto

  // Colores del Kiosco Digital (Fondo Claro parametrizado)
  static Color get kioskBackground => instance._backgroundColor;
  static Color get kioskSurface => instance._surfaceColor;
  static Color get kioskTextPrimary => instance._darkBackgroundColor; // #0F172A para legibilidad
  static Color get kioskTextSecondary => instance._secondaryColor.withValues(alpha: 0.7);
  static Color get kioskCardBorder => instance._primaryColor.withValues(alpha: 0.12);
  static Color get keyboardButtonBg => instance._backgroundColor;
  static Color get keyboardConfirmBg => const Color(0xFF2B8A3E); // Éxito (Verde)
  static Color get keyboardDeleteBg => const Color(0xFFC92A2A); // Error (Rojo)

  // Colores del Visor LED (Fondo Oscuro Profundo parametrizado)
  static Color get ledBackground => instance._darkBackgroundColor;
  static Color get ledCardBackground => instance._secondaryColor.withValues(alpha: 0.2); // Basado en el secundario
  static Color get ledNeonCyan => instance._accentColor; // Acento de neón (Azul vibrante)
  static Color get ledNeonGreen => const Color(0xFF00E676);
  static Color get ledTextPrimary => instance._surfaceColor;
  static Color get ledTextSecondary => instance._backgroundColor.withValues(alpha: 0.7);

  // Colores del Panel de Control (Turnero)
  static Color get controlBackground => instance._backgroundColor;
  static Color get controlCardBg => instance._surfaceColor;
  static Color get controlTextPrimary => instance._darkBackgroundColor; // #0F172A para texto
  static Color get controlTextSecondary => instance._secondaryColor.withValues(alpha: 0.8);
  static Color get controlButtonBg => instance._accentColor;
  static Color get controlButtonActive => instance._secondaryColor;

  // Colores Comunes del Sistema
  static Color get error => const Color(0xFFFA5252);
  static Color get success => const Color(0xFF40C057);
  static Color get white => Colors.white;
  static Color get transparent => Colors.transparent;

  // Notificador reactivo global para avisar a la aplicación que la paleta ha cambiado en caliente.
  static final ValueNotifier<int> themeNotifier = ValueNotifier<int>(0);

  // ==========================================
  // MÉTODOS DE PARAMETRIZACIÓN
  // ==========================================

  /// Actualiza la paleta de colores dinámicamente desde un mapa de cadenas hexadecimales.
  /// Útil para integraciones de API o configuraciones remotas.
  void updateFromMap(Map<String, String> hexMap) {
    if (hexMap.containsKey('primaryColor')) {
      final String hex = hexMap['primaryColor']!;
      _primaryColor = _parseHex(hex);
      _prefs?.setString('theme_primary_color', hex);
    }
    if (hexMap.containsKey('secondaryColor')) {
      final String hex = hexMap['secondaryColor']!;
      _secondaryColor = _parseHex(hex);
      _prefs?.setString('theme_secondary_color', hex);
    }
    if (hexMap.containsKey('backgroundColor')) {
      final String hex = hexMap['backgroundColor']!;
      _backgroundColor = _parseHex(hex);
      _prefs?.setString('theme_background_color', hex);
    }
    if (hexMap.containsKey('surfaceColor')) {
      final String hex = hexMap['surfaceColor']!;
      _surfaceColor = _parseHex(hex);
      _prefs?.setString('theme_surface_color', hex);
    }
    if (hexMap.containsKey('accentColor')) {
      final String hex = hexMap['accentColor']!;
      _accentColor = _parseHex(hex);
      _prefs?.setString('theme_accent_color', hex);
    }
    if (hexMap.containsKey('darkBackgroundColor')) {
      final String hex = hexMap['darkBackgroundColor']!;
      _darkBackgroundColor = _parseHex(hex);
      _prefs?.setString('theme_dark_background_color', hex);
    }
    
    // Dispara la reconstrucción reactiva en el widget raíz (main.dart)
    themeNotifier.value++;
  }

  /// Convierte una cadena Hexadecimal (#RRGGBB o RRGGBB) a una instancia de [Color] de Flutter.
  static Color parseHex(String hexStr) => _parseHex(hexStr);

  static Color _parseHex(String hexStr) {
    try {
      final buffer = StringBuffer();
      final clean = hexStr.trim().replaceFirst('#', '');
      if (clean.length == 6) {
        buffer.write('ff');
      }
      buffer.write(clean);
      return Color(int.parse(buffer.toString(), radix: 16));
    } catch (_) {
      return const Color(0xFF4F46E5);
    }
  }
}
