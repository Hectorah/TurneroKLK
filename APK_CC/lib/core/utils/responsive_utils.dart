import 'package:flutter/material.dart';

/// Utilidades de diseño adaptativo para pantallas de diversos tamaños (Smartphones, Tablets y TVs).
/// Sigue las directrices del protocolo al prohibir dimensiones estáticas y basarse en MediaQuery.
class ResponsiveUtils {
  ResponsiveUtils._();

  /// Obtiene el ancho total de la pantalla.
  static double screenWidth(BuildContext context) => MediaQuery.of(context).size.width;

  /// Obtiene el alto total de la pantalla.
  static double screenHeight(BuildContext context) => MediaQuery.of(context).size.height;

  /// Retorna un valor proporcional al ancho de la pantalla.
  /// [percent] representa el porcentaje (0.0 a 100.0).
  static double widthPercent(BuildContext context, double percent) {
    return screenWidth(context) * (percent / 100.0);
  }

  /// Retorna un valor proporcional al alto de la pantalla.
  /// [percent] representa el porcentaje (0.0 a 100.0).
  static double heightPercent(BuildContext context, double percent) {
    return screenHeight(context) * (percent / 100.0);
  }

  /// Calcula el tamaño de fuente o espaciado de forma proporcional.
  /// Usa un piso mínimo de 720dp para que en teléfonos Android (APK) los textos
  /// mantengan legibilidad profesional sin encogerse demasiado.
  static double scalePercent(BuildContext context, double percent) {
    final double shortSide = screenWidth(context) < screenHeight(context)
        ? screenWidth(context)
        : screenHeight(context);
    final double effectiveBase = shortSide < 720.0 ? 720.0 : shortSide;
    return effectiveBase * (percent / 100.0);
  }

  /// Determina si la pantalla actual pertenece a una Tablet o TV.
  static bool isTabletOrTv(BuildContext context) {
    return screenWidth(context) >= 600;
  }

  /// Determina si el dispositivo se está comportando como una TV de gran formato.
  static bool isTv(BuildContext context) {
    final double width = screenWidth(context);
    final double height = screenHeight(context);
    // Un TV Box típicamente tiene un ancho mayor a 960 dp en landscape y relación de aspecto ~16:9 (1.77)
    return width >= 960 && (width / height >= 1.5);
  }
}

/// Extensiones sintácticas de conveniencia sobre [BuildContext] para agilizar el desarrollo UI.
extension ResponsiveExtensions on BuildContext {
  /// Obtiene el porcentaje del ancho de pantalla.
  /// Ej: `context.wp(10)` representa el 10% del ancho de pantalla.
  double wp(double percent) => ResponsiveUtils.widthPercent(this, percent);

  /// Obtiene el porcentaje del alto de pantalla.
  /// Ej: `context.hp(5)` representa el 5% del alto de pantalla.
  double hp(double percent) => ResponsiveUtils.heightPercent(this, percent);

  /// Obtiene un valor escalado para fuentes o paddings basado en la dimensión menor.
  /// Ej: `context.sp(4)` escala la fuente armónicamente.
  double sp(double percent) => ResponsiveUtils.scalePercent(this, percent);

  /// Obtiene un valor escalado garantizando un tamaño mínimo en píxeles lógicos.
  double spMin(double percent, double minSize) {
    final val = ResponsiveUtils.scalePercent(this, percent);
    return val < minSize ? minSize : val;
  }

  /// Indica si la pantalla es de tamaño Tablet o superior.
  bool get isTabletOrTv => ResponsiveUtils.isTabletOrTv(this);

  /// Indica si la pantalla se está renderizando en una TV de formato grande.
  bool get isTv => ResponsiveUtils.isTv(this);
}
