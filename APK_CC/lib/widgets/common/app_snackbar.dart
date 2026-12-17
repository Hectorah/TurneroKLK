import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';

enum AppFeedbackType { success, error, warning, info }

/// Helper centralizado para mostrar SnackBars flotantes y accesibles (sin emojis).
class AppSnackBar {
  AppSnackBar._();

  static void show(
    BuildContext context, {
    required String message,
    AppFeedbackType type = AppFeedbackType.info,
    Duration duration = const Duration(seconds: 3),
  }) {
    final Color bgColor;
    final IconData icon;

    switch (type) {
      case AppFeedbackType.success:
        bgColor = AppColors.success;
        icon = Icons.check_circle_rounded;
        break;
      case AppFeedbackType.error:
        bgColor = AppColors.error;
        icon = Icons.error_outline_rounded;
        break;
      case AppFeedbackType.warning:
        bgColor = AppColors.warning;
        icon = Icons.warning_amber_rounded;
        break;
      case AppFeedbackType.info:
        bgColor = AppColors.info;
        icon = Icons.info_outline_rounded;
        break;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: bgColor,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(AppSpacing.md),
          duration: duration,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          content: Row(
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }
}
