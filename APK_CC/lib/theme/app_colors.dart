import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Paleta de colores centralizada de la aplicación (Material 3).
/// Mantiene compatibilidad con los getters estáticos existentes y añade
/// tokens semánticos consistentes (éxito, advertencia, error, info, bordes).
class AppColors {
  static AppColors instance = AppColors();

  Color _primaryColor;
  Color _secondaryColor;
  Color _backgroundColor;
  Color _surfaceColor;
  Color _accentColor;
  Color _darkBackgroundColor;

  SharedPreferences? _prefs;

  AppColors({
    Color primaryColor = const Color(0xFF4F46E5),       // Índigo corporativo
    Color secondaryColor = const Color(0xFF475569),     // Gris pizarra neutro
    Color backgroundColor = const Color(0xFFF5F5F4),    // Fondo claro piedra
    Color surfaceColor = const Color(0xFFFFFFFF),       // Superficie blanca
    Color accentColor = const Color(0xFFE2E8F0),        // Borde / acento sutil
    Color darkBackgroundColor = const Color(0xFF0F172A), // Fondo oscuro LED / texto
  })  : _primaryColor = primaryColor,
        _secondaryColor = secondaryColor,
        _backgroundColor = backgroundColor,
        _surfaceColor = surfaceColor,
        _accentColor = accentColor,
        _darkBackgroundColor = darkBackgroundColor;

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
  // TOKENS CORPORATIVOS Y NEUTROS
  // ==========================================
  static Color get primary => instance._primaryColor;
  static String get primaryHex =>
      (instance._primaryColor.toARGB32() & 0xFFFFFF)
          .toRadixString(16)
          .padLeft(6, '0')
          .toUpperCase();
  static Color get secondary => instance._secondaryColor;
  static Color get accent => instance._accentColor;
  static Color get foreground => instance._darkBackgroundColor;
  static Color get background => instance._backgroundColor;
  static Color get surface => instance._surfaceColor;
  static Color get border => const Color(0xFFE2E8F0);
  static Color get textPrimary => const Color(0xFF0F172A);
  static Color get textSecondary => const Color(0xFF475569);
  static Color get textMuted => const Color(0xFF64748B);

  // ==========================================
  // COLORES SEMÁNTICOS (WCAG AA)
  // ==========================================
  static Color get success => const Color(0xFF16A34A);
  static Color get successSoft => const Color(0xFFDCFCE7);
  static Color get warning => const Color(0xFFD97706);
  static Color get warningSoft => const Color(0xFFFEF3C7);
  static Color get error => const Color(0xFFDC2626);
  static Color get errorSoft => const Color(0xFFFEE2E2);
  static Color get info => const Color(0xFF2563EB);
  static Color get infoSoft => const Color(0xFFDBEAFE);

  // ==========================================
  // GETTERS DE COMPATIBILIDAD POR MÓDULO
  // ==========================================
  static Color get kioskBackground => instance._backgroundColor;
  static Color get kioskSurface => instance._surfaceColor;
  static Color get kioskTextPrimary => instance._darkBackgroundColor;
  static Color get kioskTextSecondary => instance._secondaryColor.withValues(alpha: 0.85);
  static Color get kioskCardBorder => border;
  static Color get keyboardButtonBg => instance._backgroundColor;
  static Color get keyboardConfirmBg => const Color(0xFF2B8A3E);
  static Color get keyboardDeleteBg => const Color(0xFFC92A2A);

  static Color get ledBackground => instance._darkBackgroundColor;
  static Color get ledCardBackground => instance._secondaryColor.withValues(alpha: 0.2);
  static Color get ledNeonCyan => instance._accentColor;
  static Color get ledNeonGreen => const Color(0xFF00E676);
  static Color get ledTextPrimary => instance._surfaceColor;
  static Color get ledTextSecondary => instance._backgroundColor.withValues(alpha: 0.7);

  static Color get controlBackground => instance._backgroundColor;
  static Color get controlCardBg => instance._surfaceColor;
  static Color get controlTextPrimary => instance._darkBackgroundColor;
  static Color get controlTextSecondary => instance._secondaryColor.withValues(alpha: 0.85);
  static Color get controlButtonBg => instance._accentColor;
  static Color get controlButtonActive => instance._secondaryColor;

  static Color get white => Colors.white;
  static Color get transparent => Colors.transparent;

  static final ValueNotifier<int> themeNotifier = ValueNotifier<int>(0);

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

    themeNotifier.value++;
  }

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
