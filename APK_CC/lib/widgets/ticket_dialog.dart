import 'dart:async';
import 'package:flutter/material.dart';
import '../core/utils/responsive_utils.dart';
import '../theme/app_colors.dart';
import 'dynamic_store_logo.dart';

/// Alerta de pantalla completa (Fullscreen Dialog) e imponente que muestra el número de turno asignado.
/// Se cierra automáticamente tras 3 segundos mediante un temporizador interno.
/// Adaptado estéticamente a la paleta de colores premium de la tienda (Rojo, Dorado, Blanco).
class TicketDialog extends StatefulWidget {
  /// Número de turno asignado al cliente.
  final int ticketNumber;
  
  /// Cédula del cliente (opcional).
  final String? idCard;

  const TicketDialog({
    super.key,
    required this.ticketNumber,
    this.idCard,
  });

  @override
  State<TicketDialog> createState() => _TicketDialogState();
}

class _TicketDialogState extends State<TicketDialog> {
  Timer? _autoCloseTimer;

  @override
  void initState() {
    super.initState();
    // Temporizador estricto de 3 segundos para que el cliente recuerde su número
    _autoCloseTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    _autoCloseTimer?.cancel();
    super.dispose();
  }

  String _formatIdNumber(String raw) {
    if (raw.isEmpty) return '';
    final buffer = StringBuffer();
    for (int i = 0; i < raw.length; i++) {
      if (i > 0 && (raw.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(raw[i]);
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final double logoHeight = context.isTabletOrTv ? context.hp(10.0) : context.hp(7.0);

    return Dialog.fullscreen(
      backgroundColor: AppColors.kioskBackground,
      child: Container(
        color: AppColors.kioskBackground,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.wp(6.0),
              vertical: context.hp(4.0),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // 1. CABECERA: Logos Corporativos alineados
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    DynamicStoreLogo(
                      height: logoHeight,
                      borderRadius: context.sp(1.0),
                    ),
                    SizedBox(width: context.wp(4.0)),
                    _buildAssetLogo(
                      path: 'assets/logos/logo_klk.png',
                      height: logoHeight,
                      borderRadius: context.sp(1.0),
                    ),
                  ],
                ),

                // 2. CUERPO: Mensaje del Turno y Número Masivo dentro de tarjeta blanca premium
                Card(
                  color: Colors.white,
                  elevation: 6,
                  shadowColor: Colors.black.withValues(alpha: 0.08),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(context.sp(2.5)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.wp(8.0),
                      vertical: context.hp(4.0),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'SU TURNO ASIGNADO ES',
                          style: TextStyle(
                            color: const Color(0xFF111111),
                            fontSize: context.isTabletOrTv ? context.sp(2.4) : context.sp(3.8),
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3.0,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        SizedBox(height: context.hp(2.5)),
                        
                        // Contenedor del número con brillo neón rojo
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: context.wp(10.0),
                            vertical: context.hp(2.5),
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF111111), // Negro profundo premium
                            borderRadius: BorderRadius.circular(context.sp(2.5)),
                            border: Border.all(
                              color: AppColors.primary,
                              width: 3,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary,
                                blurRadius: 25,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              widget.ticketNumber.toString().padLeft(2, '0'),
                              style: TextStyle(
                                color: const Color(0xFFFFD600), // Número dorado
                                fontSize: context.isTabletOrTv ? context.sp(18.0) : context.sp(24.0),
                                fontWeight: FontWeight.w900,
                                height: 1.0,
                                shadows: const [
                                  Shadow(
                                    color: Colors.black,
                                    blurRadius: 10,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: context.hp(3.0)),
                        
                        // Mostrar cédula
                        if (widget.idCard != null && widget.idCard!.isNotEmpty)
                          Column(
                            children: [
                              Text(
                                'CÉDULA: ${_formatIdNumber(widget.idCard!)}',
                                style: TextStyle(
                                  color: const Color(0xFF111111),
                                  fontSize: context.isTabletOrTv ? context.sp(2.0) : context.sp(3.0),
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.5,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              SizedBox(height: context.hp(2.0)),
                            ],
                          ),
                        
                        Text(
                          '¡RECUERDE ESTE NÚMERO!',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2.0,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),

                // 3. PIE DE PÁGINA: Instrucción para el cliente
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.tv_rounded,
                      color: AppColors.primary,
                      size: 48,
                    ),
                    SizedBox(height: context.hp(1.0)),
                    Text(
                      'POR FAVOR, ESTÉ ATENTO A LA PANTALLA DE TURNOS',
                      style: TextStyle(
                        color: const Color(0xFF111111),
                        fontSize: context.isTabletOrTv ? context.sp(1.4) : context.sp(2.2),
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: context.hp(0.8)),
                    const Text(
                      'Esta pantalla se cerrará automáticamente.',
                      style: TextStyle(
                        color: Color(0xFF888888),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Construye los logotipos desde assets
  Widget _buildAssetLogo({
    required String path,
    required double height,
    required double borderRadius,
  }) {
    return Container(
      height: height,
      width: height * 1.35,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 6,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.asset(
          path,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) {
            return Center(
              child: Icon(
                Icons.image_not_supported_rounded,
                color: const Color(0xFFD32F2F),
                size: height * 0.45,
              ),
            );
          },
        ),
      ),
    );
  }
}
