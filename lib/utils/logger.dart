import 'package:logging/logging.dart';

/// Кастомный логгер для приложения с поддержкой уровней логирования
class AppLogger {
  static final Logger _rootLogger = Logger('AIChatFlutter');
  static Level _currentLevel = Level.INFO;

  // Уровни логирования
  static const Level levelTrace = Level.FINEST;
  static const Level levelDebug = Level.FINER;
  static const Level levelInfo = Level.INFO;
  static const Level levelWarn = Level.WARNING;
  static const Level levelError = Level.SEVERE;
  static const Level levelFatal = Level.SHOUT;

  /// Инициализация логгера
  static void init() {
    // Устанавливаем уровень логирования из переменных окружения или по умолчанию
    final logLevel =
        const String.fromEnvironment('LOG_LEVEL', defaultValue: 'INFO');
    _currentLevel = _parseLevel(logLevel);

    Logger.root.level = _currentLevel;
    Logger.root.onRecord.listen((record) {
      // Форматирование вывода
      final message =
          '[${record.level.name}] ${record.loggerName}: ${record.message}';

      // Вывод в консоль только в debug режиме для производительности
      if (const bool.fromEnvironment('dart.vm.product')) {
        // В production режиме логи могут отправляться на сервер или в файл
        _handleProductionLog(record);
      } else {
        // В debug режиме выводим в консоль
        _handleDebugLog(record, message);
      }
    });
  }

  /// Установка уровня логирования во время выполнения
  static void setLevel(Level level) {
    _currentLevel = level;
    Logger.root.level = level;
  }

  /// Получение логгера для конкретного компонента
  static Logger getLogger(String name) {
    return Logger(name);
  }

  /// Парсинг уровня логирования из строки
  static Level _parseLevel(String level) {
    switch (level.toUpperCase()) {
      case 'TRACE':
      case 'FINEST':
        return Level.FINEST;
      case 'DEBUG':
      case 'FINER':
        return Level.FINER;
      case 'INFO':
        return Level.INFO;
      case 'WARN':
      case 'WARNING':
        return Level.WARNING;
      case 'ERROR':
      case 'SEVERE':
        return Level.SEVERE;
      case 'FATAL':
      case 'SHOUT':
        return Level.SHOUT;
      case 'OFF':
        return Level.OFF;
      default:
        return Level.INFO;
    }
  }

  /// Обработка логов в debug режиме
  static void _handleDebugLog(LogRecord record, String message) {
    // Используем debugPrint для лучшей производительности в Flutter
    // ignore: avoid_print
    print(message);

    // Для ошибок добавляем stack trace если есть
    if (record.level >= Level.SEVERE && record.stackTrace != null) {
      // ignore: avoid_print
      print('Stack trace: ${record.stackTrace}');
    }
  }

  /// Обработка логов в production режиме
  static void _handleProductionLog(LogRecord record) {
    // В production можно отправлять логи на сервер, в файл или аналитику
    // Пока просто игнорируем или можно добавить логику отправки на сервер
    if (record.level >= Level.SEVERE) {
      // Для критических ошибок можно отправить на crash reporting сервис
      _sendToCrashReporting(record);
    }
  }

  /// Отправка критических ошибок в crash reporting
  static void _sendToCrashReporting(LogRecord record) {
    // Здесь можно интегрировать Firebase Crashlytics, Sentry и т.д.
    // Пока оставляем пустым
  }

  /// Быстрые методы для корневого логгера
  static void trace(String message, [Object? error, StackTrace? stackTrace]) {
    _rootLogger.finest(message, error, stackTrace);
  }

  static void debug(String message, [Object? error, StackTrace? stackTrace]) {
    _rootLogger.fine(message, error, stackTrace);
  }

  static void info(String message, [Object? error, StackTrace? stackTrace]) {
    _rootLogger.info(message, error, stackTrace);
  }

  static void warn(String message, [Object? error, StackTrace? stackTrace]) {
    _rootLogger.warning(message, error, stackTrace);
  }

  static void error(String message, [Object? error, StackTrace? stackTrace]) {
    _rootLogger.severe(message, error, stackTrace);
  }

  static void fatal(String message, [Object? error, StackTrace? stackTrace]) {
    _rootLogger.shout(message, error, stackTrace);
  }
}
