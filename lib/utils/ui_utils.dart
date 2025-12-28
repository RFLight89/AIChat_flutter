import 'package:flutter/material.dart';

/// Утилиты для UI операций
class UiUtils {
  /// Показать SnackBar с сообщением
  static void showSnackBar(
    BuildContext context,
    String message, {
    Color backgroundColor = Colors.green,
    Duration duration = const Duration(seconds: 2),
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 12)),
        backgroundColor: backgroundColor,
        duration: duration,
      ),
    );
  }

  /// Показать SnackBar об успехе
  static void showSuccessSnackBar(BuildContext context, String message) {
    showSnackBar(context, message, backgroundColor: Colors.green);
  }

  /// Показать SnackBar об ошибке
  static void showErrorSnackBar(BuildContext context, String message) {
    showSnackBar(context, message, backgroundColor: Colors.red);
  }
}
