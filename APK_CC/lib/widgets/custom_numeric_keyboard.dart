import 'package:flutter/material.dart';

/// Teclado numérico táctil moderno y responsivo para el Kiosco de Autoservicio.
/// Mantiene áreas táctiles amplias (>= 48dp) y estilo limpio tipo panel bancario/retail.
class CustomNumericKeyboard extends StatelessWidget {
  final Function(String) onKeyPressed;
  final VoidCallback onDeletePressed;
  final VoidCallback onConfirmPressed;
  final double maxWidth;

  const CustomNumericKeyboard({
    super.key,
    required this.onKeyPressed,
    required this.onDeletePressed,
    required this.onConfirmPressed,
    this.maxWidth = 520,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double width = constraints.maxWidth.isFinite
              ? constraints.maxWidth.clamp(240.0, maxWidth)
              : maxWidth;
          final bool compact = width < 340;
          final bool large = width >= 680;
          final double buttonHeight = compact
              ? 48.0
              : large
                  ? 68.0
                  : 56.0;
          final double gap = compact ? 8.0 : large ? 14.0 : 10.0;
          final double numberFontSize = compact
              ? 20.0
              : large
                  ? 28.0
                  : 23.0;

          return ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildRow(
                  gap: gap,
                  children: [
                    _buildNumberButton('1', buttonHeight, numberFontSize),
                    _buildNumberButton('2', buttonHeight, numberFontSize),
                    _buildNumberButton('3', buttonHeight, numberFontSize),
                  ],
                ),
                SizedBox(height: gap),
                _buildRow(
                  gap: gap,
                  children: [
                    _buildNumberButton('4', buttonHeight, numberFontSize),
                    _buildNumberButton('5', buttonHeight, numberFontSize),
                    _buildNumberButton('6', buttonHeight, numberFontSize),
                  ],
                ),
                SizedBox(height: gap),
                _buildRow(
                  gap: gap,
                  children: [
                    _buildNumberButton('7', buttonHeight, numberFontSize),
                    _buildNumberButton('8', buttonHeight, numberFontSize),
                    _buildNumberButton('9', buttonHeight, numberFontSize),
                  ],
                ),
                SizedBox(height: gap),
                _buildRow(
                  gap: gap,
                  children: [
                    _buildActionButton(
                      label: 'Borrar',
                      icon: Icons.backspace_outlined,
                      backgroundColor: const Color(0xFFFEE2E2),
                      borderColor: const Color(0xFFFECACA),
                      foregroundColor: const Color(0xFFDC2626),
                      onPressed: onDeletePressed,
                      height: buttonHeight,
                      compact: compact,
                    ),
                    _buildNumberButton('0', buttonHeight, numberFontSize),
                    _buildActionButton(
                      label: 'Confirmar',
                      icon: Icons.check_rounded,
                      backgroundColor: const Color(0xFFDCFCE7),
                      borderColor: const Color(0xFFBBF7D0),
                      foregroundColor: const Color(0xFF15803D),
                      onPressed: onConfirmPressed,
                      height: buttonHeight,
                      compact: compact,
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildRow({required double gap, required List<Widget> children}) {
    return Row(
      children: [
        Expanded(child: children[0]),
        SizedBox(width: gap),
        Expanded(child: children[1]),
        SizedBox(width: gap),
        Expanded(child: children[2]),
      ],
    );
  }

  Widget _buildNumberButton(String number, double height, double fontSize) {
    return SizedBox(
      height: height,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          backgroundColor: const Color(0xFFF1F5F9),
          foregroundColor: const Color(0xFF0F172A),
          side: const BorderSide(color: Color(0xFFE2E8F0), width: 1.2),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: EdgeInsets.zero,
        ),
        onPressed: () => onKeyPressed(number),
        child: Text(
          number,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0F172A),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required Color backgroundColor,
    required Color borderColor,
    required Color foregroundColor,
    required VoidCallback onPressed,
    required double height,
    required bool compact,
  }) {
    return SizedBox(
      height: height,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          side: BorderSide(color: borderColor, width: 1.2),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        onPressed: onPressed,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: compact
                      ? 13
                      : height >= 64
                          ? 18
                          : 15,
                  fontWeight: FontWeight.w700,
                  color: foregroundColor,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                icon,
                size: compact
                    ? 17
                    : height >= 64
                        ? 22
                        : 19,
                color: foregroundColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
