import 'logger.dart';

/// Утилиты для безопасной обработки ошибок с логированием
/// Предоставляет методы для graceful degradation при исключениях,
/// автоматически логируя ошибки через AppLogger с контекстом
class ErrorHandler {
  /// Безопасное выполнение синхронной функции с логированием ошибок
  /// Возвращает результат выполнения или fallbackValue при исключении
  static T safeExecute<T>(
    T Function() operation, {
    String? context,
    T? fallbackValue,
    bool rethrowError = false,
  }) {
    try {
      return operation();
    } catch (e, stackTrace) {
      _logError(e, stackTrace, context);
      if (rethrowError) rethrow;
      if (fallbackValue != null) return fallbackValue;
      rethrow; // Если fallback не указан, пробрасываем ошибку дальше
    }
  }

  /// Безопасное выполнение асинхронной функции с логированием ошибок
  static Future<T> safeExecuteAsync<T>(
    Future<T> Function() operation, {
    String? context,
    T? fallbackValue,
    bool rethrowError = false,
  }) async {
    try {
      return await operation();
    } catch (e, stackTrace) {
      _logError(e, stackTrace, context);
      if (rethrowError) rethrow;
      if (fallbackValue != null) return fallbackValue;
      rethrow; // Если fallback не указан, пробрасываем ошибку дальше
    }
  }

  /// Специфично для операций с базой данных
  static Future<T> safeDatabaseOperation<T>(
    Future<T> Function() operation, {
    String? table,
    T? fallbackValue,
  }) async {
    return safeExecuteAsync(
      operation,
      context: 'Database operation${table != null ? ' on $table' : ''}',
      fallbackValue: fallbackValue,
    );
  }

  /// Специфично для HTTP запросов
  static Future<T> safeHttpRequest<T>(
    Future<T> Function() request, {
    String? endpoint,
    T? fallbackValue,
  }) async {
    return safeExecuteAsync(
      request,
      context: 'HTTP request${endpoint != null ? ' to $endpoint' : ''}',
      fallbackValue: fallbackValue,
    );
  }

  /// Специфично для операций с SharedPreferences
  static Future<T> safePrefsOperation<T>(
    Future<T> Function() operation, {
    String? key,
    T? fallbackValue,
  }) async {
    return safeExecuteAsync(
      operation,
      context: 'SharedPreferences operation${key != null ? ' for $key' : ''}',
      fallbackValue: fallbackValue,
    );
  }

  /// Специфично для операций с провайдерами
  static Future<T> safeProviderOperation<T>(
    Future<T> Function() operation, {
    String? providerName,
    T? fallbackValue,
  }) async {
    return safeExecuteAsync(
      operation,
      context:
          'Provider operation${providerName != null ? ' for $providerName' : ''}',
      fallbackValue: fallbackValue,
    );
  }

  static void _logError(Object e, StackTrace stackTrace, String? context) {
    final message = context != null ? '$context: $e' : e.toString();
    AppLogger.error(message);
    AppLogger.error('Stack trace: $stackTrace');
  }
}

extension ErrorHandlerExtension on Object {
  void logError([String? context, StackTrace? stackTrace]) {
    final message = context != null ? '$context: $this' : toString();
    AppLogger.error(message);
    if (stackTrace != null) {
      AppLogger.error('Stack trace: $stackTrace');
    }
  }
}
