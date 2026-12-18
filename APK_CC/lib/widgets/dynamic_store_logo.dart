import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../core/services/vitrina_controller.dart';

/// Widget reutilizable que muestra el logo dinámico de la tienda.
/// Consume el logoUrlNotifier del VitrinaController y hace fallback
/// al asset local 'assets/logos/full_pollo.png' cuando no hay logo configurado.
class DynamicStoreLogo extends StatelessWidget {
  /// Altura del logo.
  final double height;

  /// Radio de borde (por defecto 8).
  final double borderRadius;

  /// Color opcional para tintar logos monocromáticos (ej. blanco sobre fondo oscuro).
  final Color? color;

  const DynamicStoreLogo({
    super.key,
    required this.height,
    this.borderRadius = 8.0,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: VitrinaController.instance.logoUrlNotifier,
      builder: (context, logoUrl, _) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: logoUrl.isNotEmpty
              ? CachedNetworkImage(
                  imageUrl: logoUrl,
                  height: height,
                  fit: BoxFit.contain,
                  color: color,
                  colorBlendMode: color != null ? BlendMode.srcIn : null,
                  placeholder: (context, url) => SizedBox(
                    height: height,
                    width: height,
                    child: Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: color ?? const Color(0xFFD32F2F),
                        ),
                      ),
                    ),
                  ),
                  errorWidget: (context, url, error) => Image.asset(
                    'assets/logos/logo_klk.png',
                    height: height,
                    fit: BoxFit.contain,
                    color: color,
                    colorBlendMode: color != null ? BlendMode.srcIn : null,
                    errorBuilder: (c, e, s) => Icon(
                      Icons.store_rounded,
                      size: height * 0.7,
                      color: color ?? const Color(0xFF24306E),
                    ),
                  ),
                )
              : Image.asset(
                  'assets/logos/logo_klk.png',
                  height: height,
                  fit: BoxFit.contain,
                  color: color,
                  colorBlendMode: color != null ? BlendMode.srcIn : null,
                  errorBuilder: (c, e, s) => Icon(
                    Icons.store_rounded,
                    size: height * 0.7,
                    color: color ?? const Color(0xFF24306E),
                  ),
                ),
        );
      },
    );
  }
}
