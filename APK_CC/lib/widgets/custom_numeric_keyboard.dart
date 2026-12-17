import 'package:flutter/material.dart';
import '../core/utils/responsive_utils.dart';

/// Un teclado numérico táctil premium, responsivo y adaptado al diseño de la plantilla.
/// Con soporte básico para Android TV (autofocus y navegación mejorada).
class CustomNumericKeyboard extends StatelessWidget {
  /// Callback disparado cuando se pulsa un dígito (0-9).
  final Function(String) onKeyPressed;

  /// Callback disparado cuando se pulsa el botón de retroceso (⌫).
  final VoidCallback onDeletePressed;

  /// Callback disparado cuando se confirma el número (✔).
  final VoidCallback onConfirmPressed;

  const CustomNumericKeyboard({
    super.key,
    required this.onKeyPressed,
    required this.onDeletePressed,
    required this.onConfirmPressed,
  });

  @override
  Widget build(BuildContext context) {
    // Proporciones responsivas para los botones
    final double buttonHeight = context.isTabletOrTv ? context.hp(9.0) : context.hp(7.8);
    final double fontSize = context.isTabletOrTv ? context.sp(3.2) : context.sp(5.5);
    final double outerPadding = context.isTabletOrTv ? context.wp(5) : context.wp(2);

    return RepaintBoundary(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460),
        padding: EdgeInsets.symmetric(
          horizontal: outerPadding,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                _buildNumberButton(context, '1', buttonHeight, fontSize),
                _buildNumberButton(context, '2', buttonHeight, fontSize),
                _buildNumberButton(context, '3', buttonHeight, fontSize),
              ],
            ),
            Row(
              children: [
                _buildNumberButton(context, '4', buttonHeight, fontSize),
                _buildNumberButton(context, '5', buttonHeight, fontSize),
                _buildNumberButton(context, '6', buttonHeight, fontSize),
              ],
            ),
            Row(
              children: [
                _buildNumberButton(context, '7', buttonHeight, fontSize),
                _buildNumberButton(context, '8', buttonHeight, fontSize),
                _buildNumberButton(context, '9', buttonHeight, fontSize),
              ],
            ),
            Row(
              children: [
                // Botón Borrar: Fondo rojo muy claro, borde rosa, icono rojo
                _buildActionButton(
                  context,
                  const Icon(Icons.backspace_rounded, size: 28, color: Color(0xFFD32F2F)),
                  const Color(0xFFFFEBEE),
                  const Color(0xFFFFCDD2),
                  onDeletePressed,
                  buttonHeight,
                ),
                _buildNumberButton(context, '0', buttonHeight, fontSize),
                // Botón Confirmar: Fondo verde muy claro, borde verde suave, icono verde
                _buildActionButton(
                  context,
                  const Icon(Icons.check_rounded, size: 28, color: Color(0xFF2E7D32)),
                  const Color(0xFFE8F5E9),
                  const Color(0xFFA5D6A7),
                  onConfirmPressed,
                  buttonHeight,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Construye un botón numérico estándar (Gris claro #F0F0F0 con borde #E0E0E0).
  Widget _buildNumberButton(
    BuildContext context,
    String number,
    double height,
    double fontSize,
  ) {
    return Expanded(
      child: Padding(
        padding: EdgeInsets.all(context.sp(0.6)),
        child: SizedBox(
          height: height < 48 ? 48 : height,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              backgroundColor: const Color(0xFFF0F0F0),
              foregroundColor: const Color(0xFF111111),
              side: const BorderSide(color: Color(0xFFE0E0E0), width: 2.0),
              elevation: 1,
              shadowColor: Colors.black.withValues(alpha: 0.05),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.sp(1.6)),
              ),
              padding: EdgeInsets.zero,
            ),
            onPressed: () => onKeyPressed(number),
            child: Text(
              number,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w900,
                color: const Color(0xFF111111),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Construye un botón de acción especial (Borrar o Confirmar) con fondo y borde específicos.
  Widget _buildActionButton(
    BuildContext context,
    Widget child,
    Color backgroundColor,
    Color borderColor,
    VoidCallback onPressed,
    double height,
  ) {
    return Expanded(
      child: Padding(
        padding: EdgeInsets.all(context.sp(0.6)),
        child: SizedBox(
          height: height < 48 ? 48 : height,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              backgroundColor: backgroundColor,
              side: BorderSide(color: borderColor, width: 2.0),
              elevation: 2,
              shadowColor: backgroundColor.withValues(alpha: 0.2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.sp(1.6)),
              ),
              padding: EdgeInsets.zero,
            ),
            onPressed: onPressed,
            child: child,
          ),
        ),
      ),
    );
  }
}