// Импорт библиотеки для работы с JSON
import 'dart:convert';
// Импорт библиотеки для работы с файловой системой
import 'dart:io';
// Импорт основных классов Flutter
import 'package:flutter/foundation.dart';
// Импорт пакета для получения путей к директориям
import 'package:path_provider/path_provider.dart';
// Импорт пакета для логирования
import 'package:logging/logging.dart';
// Импорт кастомного логгера
import '../utils/logger.dart';
// Импорт обработчика ошибок
import '../utils/error_handler.dart';
// Импорт SharedPreferences для хранения настроек
import 'package:shared_preferences/shared_preferences.dart';
// Импорт модели сообщения
import '../models/message.dart';
// Импорт клиента для работы с API
import '../api/openrouter_client.dart';
// Импорт сервиса для работы с базой данных
import '../services/database_service.dart';
// Импорт сервиса для аналитики
import '../services/analytics_service.dart';

// Основной класс провайдера для управления состоянием чата
class ChatProvider with ChangeNotifier {
  // Логгер для этого класса
  static final Logger _logger = AppLogger.getLogger('ChatProvider');
  // Клиент для работы с API
  final OpenRouterClient _api = OpenRouterClient();
  // Список сообщений чата
  final List<ChatMessage> _messages = [];
  // Логи для отладки
  final List<String> _debugLogs = [];
  // Список доступных моделей
  List<Map<String, dynamic>> _availableModels = [];
  // Текущая выбранная модель
  String? _currentModel;
  // Баланс пользователя
  String _balance = '\$0.00';
  // Флаг загрузки
  bool _isLoading = false;
  // Набор ID запомненных моделей по провайдерам
  final Map<String, Set<String>> _bookmarkedModelIdsPerProvider = {};
  // Список провайдеров
  final List<Map<String, dynamic>> _providers = [];
  // Текущий провайдер
  Map<String, dynamic>? _currentProvider;
  // Данные статистики использования по провайдерам
  final Map<String, Map<String, dynamic>?> _usageDataPerProvider = {};

  // Максимальное количество хранимых логов в памяти для предотвращения утечки памяти
  static const int _maxDebugLogs = 1000;

  // Метод для логирования сообщений с ограничением размера хранилища логов
  void _log(String message) {
    // Для экономии места в debug логах, ограничиваем длину сообщений
    String logMessage = message;
    if (message.contains('Response OK (length:')) {
      // API response уже оптимизирован
    } else if (message.length > 100) {
      // Ограничиваем длину длинных сообщений до 100 символов
      logMessage = '${message.substring(0, 97)}...';
    }

    // Добавление сообщения в временной меткой
    _debugLogs.add('${DateTime.now()}: $logMessage');

    // Ограничение количества логов в памяти для предотвращения переполнения
    // Храним только последние 1000 записей, удаляя самые старые
    if (_debugLogs.length > _maxDebugLogs) {
      _debugLogs.removeAt(0); // Удаляем самый старый лог
    }

    // Вывод сообщения через логгер
    _logger.info(logMessage);
  }

  // Геттер для получения неизменяемого списка сообщений
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  // Геттер для получения списка доступных моделей
  List<Map<String, dynamic>> get availableModels => _availableModels;
  // Геттер для получения текущей модели
  String? get currentModel => _currentModel;
  // Геттер для получения баланса
  String get balance => _balance;
  // Геттер для получения состояния загрузки
  bool get isLoading => _isLoading;
  // Геттер для получения набора ID запомненных моделей
  Set<String> get bookmarkedModelIds => Set.unmodifiable(
      _bookmarkedModelIdsPerProvider[currentProvider?['id']?.toString()] ?? {});
  // Геттер для получения списка провайдеров
  List<Map<String, dynamic>> get providers => List.unmodifiable(_providers);
  // Геттер для получения текущего провайдера
  Map<String, dynamic>? get currentProvider => _currentProvider;

  // Геттер для получения базового URL
  String? get baseUrl => _api.baseUrl;

  // Конструктор провайдера
  ChatProvider() {
    // Инициализация провайдера
    _initializeProvider();
  }

  // Метод инициализации провайдера
  Future<void> _initializeProvider() async {
    try {
      // Логирование начала инициализации
      _log('Initializing provider...');
      // Загрузка провайдеров
      await _loadProviders();
      _log('Providers loaded: ${_providers.length} providers');
      // Загрузка доступных моделей
      await _loadModels();
      _log('Models loaded: ${_availableModels.length} models');
      // Загрузка баланса
      await _loadBalance();
      _log('Balance loaded: $_balance');
      // Загрузка истории сообщений
      await _loadHistory();
      _log('History loaded: ${_messages.length} messages');
      // Загрузка закладок
      await _loadBookmarks();
      _log(
          'Bookmarks loaded: ${_bookmarkedModelIdsPerProvider.length} providers with bookmarks');
      // Загрузка последней выбранной модели
      await _loadLastSelectedModel();
      // Загрузка модели для текущего провайдера, если сохранена
      await _loadLastModelForCurrentProvider();
    } catch (e, stackTrace) {
      // Логирование ошибок инициализации
      _log('Error initializing provider: $e');
      _log('Stack trace: $stackTrace');
    }
  }

  // Метод загрузки доступных моделей
  // Использует ErrorHandler.safeHttpRequest для централизованной обработки ошибок HTTP запросов
  Future<void> _loadModels() async {
    await ErrorHandler.safeHttpRequest(
      () async {
        // Получение списка моделей из API
        _availableModels = await _api.getModels();
        // Сортировка моделей по имени по возрастанию
        _availableModels.sort(
            (a, b) => (a['name'] as String).compareTo(b['name'] as String));
        // Установка модели по умолчанию, если она не выбрана
        if (_availableModels.isNotEmpty && _currentModel == null) {
          _currentModel = _availableModels[0]['id'];
        }
        // Уведомление слушателей об изменениях
        notifyListeners();
      },
      endpoint: 'models', // Указание endpoint для контекста логирования ошибок
    );
  }

  // Метод загрузки баланса пользователя
  Future<void> _loadBalance() async {
    await ErrorHandler.safeHttpRequest(
      () async {
        // Получение баланса из API
        _balance = await _api.getBalance();
        // Уведомление слушателей об изменениях
        notifyListeners();
      },
      endpoint: 'balance',
    );
  }

  // Сервис для работы с базой данных
  final DatabaseService _db = DatabaseService();
  // Сервис для сбора аналитики
  final AnalyticsService _analytics = AnalyticsService();

  // Метод загрузки истории сообщений для текущей модели
  Future<void> _loadHistory() async {
    await ErrorHandler.safeDatabaseOperation(
      () async {
        if (_currentModel != null) {
          // Получение сообщений из базы данных для текущей модели
          final messages = await _db.getMessagesForModel(_currentModel!);
          // Очистка текущего списка и добавление новых сообщений
          _messages.clear();
          _messages.addAll(messages);
          _log('Loaded ${messages.length} messages for model $_currentModel');
        } else {
          _messages.clear();
        }
        // Уведомление слушателей об изменениях
        notifyListeners();
      },
      table: 'messages',
    );
  }

  // Метод сохранения сообщения в базу данных
  Future<void> _saveMessage(ChatMessage message) async {
    await ErrorHandler.safeDatabaseOperation(
      () async {
        // Сохранение сообщения в базу данных
        await _db.saveMessage(message);
      },
      table: 'messages',
    );
  }

  // Метод отправки сообщения
  Future<void> sendMessage(String content, {bool trackAnalytics = true}) async {
    // Проверка на пустое сообщение или отсутствие модели
    if (content.trim().isEmpty || _currentModel == null) return;

    // Установка флага загрузки
    _isLoading = true;
    // Уведомление слушателей об изменениях
    notifyListeners();

    try {
      // Обеспечение правильного кодирования сообщения
      content = utf8.decode(utf8.encode(content));

      // Добавление сообщения пользователя
      final userMessage = ChatMessage(
        content: content,
        isUser: true,
        modelId: _currentModel,
        providerId: currentProvider?['id'],
      );
      _messages.add(userMessage);
      // Уведомление слушателей об изменениях
      notifyListeners();

      // Сохранение сообщения пользователя
      await _saveMessage(userMessage);

      // Запись времени начала отправки
      final startTime = DateTime.now();

      // Отправка сообщения в API
      final response = await _api.sendMessage(content, _currentModel!);
      // Логирование ответа API (без полного текста для экономии места)
      final hasChoices = response.containsKey('choices') &&
          response['choices'] is List &&
          response['choices'].isNotEmpty;
      final responsePreview = hasChoices
          ? 'Response OK (length: ${(response['choices'][0]['message']['content'] as String?)?.length ?? 0})'
          : 'Response: $response';
      _log('API Response: $responsePreview');

      // Расчет времени ответа
      final responseTime =
          DateTime.now().difference(startTime).inMilliseconds / 1000;

      if (response.containsKey('error')) {
        // Добавление сообщения об ошибке
        final errorMessage = ChatMessage(
          content: utf8.decode(utf8.encode('Error: ${response['error']}')),
          isUser: false,
          modelId: _currentModel,
          providerId: currentProvider?['id'],
        );
        _messages.add(errorMessage);
        await _saveMessage(errorMessage);
      } else if (response.containsKey('choices') &&
          response['choices'] is List &&
          response['choices'].isNotEmpty &&
          response['choices'][0] is Map &&
          response['choices'][0].containsKey('message') &&
          response['choices'][0]['message'] is Map &&
          response['choices'][0]['message'].containsKey('content')) {
        // Добавление ответа AI
        final aiContent = utf8.decode(utf8.encode(
          response['choices'][0]['message']['content'] as String,
        ));

        // Проверка на пустой контент (прерванный ответ)
        final finalContent =
            aiContent.trim().isEmpty ? 'ответ от модели прерван' : aiContent;

        // Получение количества использованных токенов
        final tokens = response['usage']?['total_tokens'] as int? ?? 0;

        // Трекинг аналитики, если включен
        if (trackAnalytics) {
          _analytics.trackMessage(
            model: _currentModel!,
            messageLength: content.length,
            responseTime: responseTime,
            tokensUsed: tokens,
          );
        }

        // Создание и добавление сообщения AI
        // Получение количества токенов из ответа
        final promptTokens = response['usage']['prompt_tokens'] as int? ?? 0;
        final completionTokens =
            response['usage']['completion_tokens'] as int? ?? 0;
        final reasoningTokens = response['usage']['completion_tokens_details']
                ?['reasoning_tokens'] as int? ??
            0;

        final totalCost = response['usage']?['total_cost'];

        // Расчет стоимости запроса (используем total_cost из ответа, если есть, иначе 0)
        final cost = totalCost ?? 0.0;

        // Логирование ответа API
        _log('Cost Response: $cost');

        final aiMessage = ChatMessage(
          content: finalContent,
          isUser: false,
          modelId: _currentModel,
          providerId: currentProvider?['id'],
          tokens: tokens,
          promptTokens: promptTokens,
          completionTokens: completionTokens,
          reasoningTokens: reasoningTokens,
          cost: cost,
        );
        _messages.add(aiMessage);
        // Сохранение сообщения AI
        await _saveMessage(aiMessage);

        // Сохранение ежедневного использования токенов
        if (tokens > 0 && currentProvider != null) {
          await _db.saveDailyUsage(currentProvider!['id'], tokens);
        }

        // Обновление баланса после успешного сообщения
        await _loadBalance();
      } else {
        throw Exception('Invalid API response format');
      }
    } catch (e) {
      // Логирование ошибок отправки сообщения
      _log('Error sending message: $e');
      // Добавление сообщения об ошибке
      final errorMessage = ChatMessage(
        content: utf8.decode(utf8.encode('Error: $e')),
        isUser: false,
        modelId: _currentModel,
        providerId: currentProvider?['id'],
      );
      _messages.add(errorMessage);
      // Сохранение сообщения об ошибке
      await _saveMessage(errorMessage);
    } finally {
      // Сброс флага загрузки
      _isLoading = false;
      // Уведомление слушателей об изменениях
      notifyListeners();
    }
  }

  // Метод установки текущей модели
  Future<void> setCurrentModel(String modelId) async {
    // Проверка, отличается ли модель от текущей
    if (_currentModel != modelId) {
      // Установка новой модели
      _currentModel = modelId;
      _log('Switching to model: $modelId');
      // Сохранение последней выбранной модели для текущего провайдера
      await _saveLastSelectedModelForProvider(modelId);
      // Загрузка истории для новой модели
      await _loadHistory();
    } else {
      // Установка той же модели (обновление состояния)
      _currentModel = modelId;
      notifyListeners();
    }
  }

  // Метод очистки истории
  Future<void> clearHistory() async {
    // Очистка списка сообщений
    _messages.clear();
    // Очистка истории в базе данных
    await _db.clearHistory();
    // Очистка данных аналитики
    _analytics.clearData();
    _log('Cleared all chat history');
    // Уведомление слушателей об изменениях
    notifyListeners();
  }

  // Метод очистки только сообщений
  Future<void> clearMessagesOnly() async {
    // Очистка списка сообщений
    _messages.clear();
    // Очистка истории в базе данных
    await _db.clearHistory();
    // Очистка данных аналитики
    _analytics.clearData();
    _log('Cleared messages only (kept usage data)');
    // Уведомление слушателей об изменениях
    notifyListeners();
  }

  // Метод очистки всех данных об использовании
  Future<void> clearAllUsageData() async {
    // Очистка списка сообщений
    _messages.clear();
    // Очистка истории в базе данных
    await _db.clearHistory();
    // Очистка данных об использовании токенов
    await _db.clearUsageData();
    // Очистка данных аналитики
    _analytics.clearData();
    // Очистка кэшированных данных статистики использования
    _usageDataPerProvider.clear();
    _log('Cleared all usage data including messages and tokens');
    // Уведомление слушателей об изменениях
    notifyListeners();
  }

  // Метод очистки истории для текущей модели
  Future<void> clearHistoryForCurrentModel() async {
    if (_currentModel != null) {
      // Очистка списка сообщений
      _messages.clear();
      // Очистка истории в базе данных для текущей модели
      await _db.clearHistoryForModel(_currentModel!);
      _log('Cleared history for model: $_currentModel');
      // Уведомление слушателей об изменениях
      notifyListeners();
    }
  }

  // Метод экспорта логов
  Future<String> exportLogs() async {
    // Получение директории для сохранения файла
    final directory = await getApplicationDocumentsDirectory();
    // Генерация имени файла с текущей датой и временем
    final now = DateTime.now();
    final fileName =
        'chat_logs_${now.year}${now.month}${now.day}_${now.hour}${now.minute}${now.second}.txt';
    // Создание файла
    final file = File('${directory.path}/$fileName');

    // Создание буфера для записи логов
    final buffer = StringBuffer();
    buffer.writeln('=== Debug Logs ===\n');
    // Запись всех логов
    for (final log in _debugLogs) {
      buffer.writeln(log);
    }

    buffer.writeln('\n=== Chat Logs ===\n');
    // Запись времени генерации
    buffer.writeln('Generated: ${now.toString()}\n');

    // Запись всех сообщений
    for (final message in _messages) {
      buffer.writeln('${message.isUser ? "User" : "AI"} (${message.modelId}):');
      final truncatedContent = message.content.length > 10
          ? '${message.content.substring(0, 10)}...'
          : message.content;
      buffer.writeln(truncatedContent);
      // Запись количества токенов, если есть
      if (message.tokens != null) {
        buffer.writeln('Tokens: ${message.tokens}');
      }
      // Запись времени сообщения
      buffer.writeln('Time: ${message.timestamp}');
      buffer.writeln('---\n');
    }

    // Запись содержимого в файл
    await file.writeAsString(buffer.toString());
    // Возвращение пути к файлу
    return file.path;
  }

  // Метод экспорта сообщений в формате JSON
  Future<String> exportMessagesAsJson() async {
    // Получение директории для сохранения файла
    final directory = await getApplicationDocumentsDirectory();
    // Генерация имени файла с текущей датой и временем
    final now = DateTime.now();
    final fileName =
        'chat_history_${now.year}${now.month}${now.day}_${now.hour}${now.minute}${now.second}.json';
    // Создание файла
    final file = File('${directory.path}/$fileName');

    // Преобразование сообщений в JSON
    final List<Map<String, dynamic>> messagesJson =
        _messages.map((message) => message.toJson()).toList();

    // Запись JSON в файл
    await file.writeAsString(jsonEncode(messagesJson));
    // Возвращение пути к файлу
    return file.path;
  }

  // Метод загрузки закладок
  Future<void> _loadBookmarks() async {
    await ErrorHandler.safePrefsOperation(
      () async {
        final prefs = await SharedPreferences.getInstance();
        final bookmarksJson =
            prefs.getString('bookmarked_models_per_provider') ?? '{}';
        final bookmarksMap = jsonDecode(bookmarksJson) as Map<String, dynamic>;
        _bookmarkedModelIdsPerProvider.clear();
        bookmarksMap.forEach((key, value) {
          _bookmarkedModelIdsPerProvider[key] = Set<String>.from(value as List);
        });
        _log(
            'Loaded bookmarks: ${_bookmarkedModelIdsPerProvider.length} providers with bookmarks');
      },
      key: 'bookmarked_models_per_provider',
    );
  }

  // Метод сохранения закладок
  Future<void> _saveBookmarks() async {
    await ErrorHandler.safePrefsOperation(
      () async {
        final prefs = await SharedPreferences.getInstance();
        final bookmarksJson = jsonEncode(_bookmarkedModelIdsPerProvider
            .map((key, value) => MapEntry(key, value.toList())));
        await prefs.setString('bookmarked_models_per_provider', bookmarksJson);
        _log('Saved bookmarks');
      },
      key: 'bookmarked_models_per_provider',
    );
  }

  // Метод переключения закладки для модели
  Future<void> toggleBookmark(String modelId) async {
    final providerId = currentProvider?['id']?.toString();
    if (providerId != null) {
      final set =
          _bookmarkedModelIdsPerProvider.putIfAbsent(providerId, () => {});
      if (set.contains(modelId)) {
        set.remove(modelId);
        _log('Removed bookmark for model: $modelId');
      } else {
        set.add(modelId);
        _log('Added bookmark for model: $modelId');
      }
      await _saveBookmarks();
      notifyListeners();
    }
  }

  // Метод загрузки последней выбранной модели
  Future<void> _loadLastSelectedModel() async {
    await ErrorHandler.safePrefsOperation(
      () async {
        final prefs = await SharedPreferences.getInstance();
        final savedModelId = prefs.getString('last_selected_model');
        if (savedModelId != null &&
            _availableModels.any((model) => model['id'] == savedModelId)) {
          _currentModel = savedModelId;
          _log('Loaded last selected model: $_currentModel');
          // Перезагрузка истории для выбранной модели
          await _loadHistory();
        } else if (savedModelId != null) {
          _log(
              'Saved model $savedModelId not found in available models, using default');
        }
      },
      key: 'last_selected_model',
    );
  }

  // Метод сохранения последней выбранной модели для провайдера
  Future<void> _saveLastSelectedModelForProvider(String modelId) async {
    await ErrorHandler.safePrefsOperation(
      () async {
        final prefs = await SharedPreferences.getInstance();
        final providerId = currentProvider?['id']?.toString();
        if (providerId != null) {
          final lastModelsJson =
              prefs.getString('last_models_per_provider') ?? '{}';
          final lastModelsMap =
              jsonDecode(lastModelsJson) as Map<String, dynamic>;
          lastModelsMap[providerId] = modelId;
          await prefs.setString(
              'last_models_per_provider', jsonEncode(lastModelsMap));
          _log('Saved last selected model for provider $providerId: $modelId');
        }
      },
      key: 'last_models_per_provider',
    );
  }

  // Метод проверки, является ли модель запомненной
  bool isBookmarked(String modelId) {
    return _bookmarkedModelIdsPerProvider[currentProvider?['id']?.toString()]
            ?.contains(modelId) ??
        false;
  }

  // Метод получения списка запомненных моделей
  List<Map<String, dynamic>> getBookmarkedModels() {
    return _availableModels
        .where((model) => isBookmarked(model['id']))
        .toList();
  }

  String formatPricing(double pricing) {
    return _api.formatPricing(pricing);
  }

  // Геттер для получения данных статистики использования
  Future<Map<String, dynamic>?> get usageData async {
    final providerId = currentProvider?['id']?.toString();
    if (providerId != null && _usageDataPerProvider[providerId] == null) {
      _usageDataPerProvider[providerId] = await ErrorHandler.safeHttpRequest(
        () async {
          return await _api.getUsage();
        },
        endpoint: 'usage',
        fallbackValue: null,
      );
    }
    return providerId != null ? _usageDataPerProvider[providerId] : null;
  }

  // Метод сброса данных статистики использования
  void resetUsageData() {
    final providerId = currentProvider?['id']?.toString();
    if (providerId != null) {
      _usageDataPerProvider[providerId] = null;
    }
  }

  // Метод получения данных статистики использования для конкретного провайдера
  Future<Map<String, dynamic>?> getUsageForProvider(
      Map<String, dynamic> provider) async {
    // Сохранить текущие настройки
    final originalBaseUrl = _api.baseUrl;
    final originalApiKey = _api.apiKey;
    final originalProvisioningKey = _api.provisioningKey;

    try {
      // Установить настройки для провайдера
      _api.setBaseUrl(provider['base_url']);
      _api.setApiKey(provider['api_key']);
      if (provider['provisioning_key'] != null &&
          provider['provisioning_key'].isNotEmpty) {
        _api.setProvisioningKey(provider['provisioning_key']);
      }
      // Получить данные с обработкой ошибок
      return await ErrorHandler.safeHttpRequest(
        () async {
          return await _api.getUsage();
        },
        endpoint: 'usage',
        fallbackValue: null,
      );
    } finally {
      // Восстановить оригинальные настройки
      if (originalBaseUrl != null) _api.setBaseUrl(originalBaseUrl);
      if (originalApiKey != null) _api.setApiKey(originalApiKey);
      if (originalProvisioningKey != null) {
        _api.setProvisioningKey(originalProvisioningKey);
      }
    }
  }

  // Метод получения статистики для провайдера
  Future<Map<String, dynamic>> getProviderStats(int providerId) async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final totalTokens = await _db.getTotalTokensForProvider(providerId);
        final models = await _db.getModelsWithTokensForProvider(providerId);
        return {
          'total_tokens': totalTokens,
          'models': models,
        };
      },
      table: 'daily_usage',
      fallbackValue: {
        'total_tokens': 0,
        'models': [],
      },
    );
  }

  // Метод получения баланса для конкретного провайдера
  Future<String> getBalanceForProvider(Map<String, dynamic> provider) async {
    // Сохранить текущие настройки
    final originalBaseUrl = _api.baseUrl;
    final originalApiKey = _api.apiKey;

    try {
      // Установить настройки для провайдера
      _api.setBaseUrl(provider['base_url']);
      _api.setApiKey(provider['api_key']);
      // Получить баланс с обработкой ошибок
      return await ErrorHandler.safeHttpRequest(
        () async {
          return await _api.getBalance();
        },
        endpoint: 'balance',
        fallbackValue:
            provider['base_url'].contains('vsegpt.ru') ? '0.00₽' : '\$0.00',
      );
    } finally {
      // Восстановить оригинальные настройки
      if (originalBaseUrl != null) _api.setBaseUrl(originalBaseUrl);
      if (originalApiKey != null) _api.setApiKey(originalApiKey);
    }
  }

  // Метод получения текущего баланса (без установки настроек)
  Future<String> getCurrentBalance() async {
    return await ErrorHandler.safeHttpRequest(
      () async {
        return await _api.getBalance();
      },
      endpoint: 'balance',
      fallbackValue:
          _api.baseUrl?.contains('vsegpt.ru') == true ? '0.00₽' : '\$0.00',
    );
  }

  // Метод экспорта истории
  Future<Map<String, dynamic>> exportHistory() async {
    // Получение статистики из базы данных
    final dbStats = await _db.getStatistics();
    // Получение статистики аналитики
    final analyticsStats = _analytics.getStatistics();
    // Получение данных сессий
    final sessionData = _analytics.exportSessionData();
    // Получение эффективности моделей
    final modelEfficiency = _analytics.getModelEfficiency();
    // Получение статистики времени ответа
    final responseTimeStats = _analytics.getResponseTimeStats();
    // Получение статистики длины сообщений
    final messageLengthStats = _analytics.getMessageLengthStats();

    // Возвращение всех данных в виде Map
    return {
      'database_stats': dbStats,
      'analytics_stats': analyticsStats,
      'session_data': sessionData,
      'model_efficiency': modelEfficiency,
      'response_time_stats': responseTimeStats,
      'message_length_stats': messageLengthStats,
    };
  }

  // Метод загрузки провайдеров
  Future<void> _loadProviders() async {
    await ErrorHandler.safeDatabaseOperation(
      () async {
        final providers = await _db.getProviders();
        _providers.clear();
        _providers.addAll(providers);

        // Восстановление текущего провайдера или установка первого
        if (_providers.isNotEmpty) {
          // Если текущий провайдер уже установлен, найти его в новом списке
          Map<String, dynamic>? existingProvider;
          if (_currentProvider != null) {
            existingProvider = _providers.firstWhere(
              (p) => p['id'] == _currentProvider!['id'],
              orElse: () => <String, dynamic>{},
            );
          }

          // Если текущий провайдер найден, оставить его, иначе взять первый
          if (existingProvider != null && existingProvider.isNotEmpty) {
            _currentProvider = existingProvider;
            // Проверить, изменились ли настройки провайдера
            final needsUpdate = _api.baseUrl != _currentProvider!['base_url'] ||
                _api.apiKey != _currentProvider!['api_key'] ||
                _api.provisioningKey != _currentProvider!['provisioning_key'];
            if (needsUpdate) {
              _api.setBaseUrl(_currentProvider!['base_url']);
              _api.setApiKey(_currentProvider!['api_key']);
              if (_currentProvider!['provisioning_key'] != null &&
                  _currentProvider!['provisioning_key'].isNotEmpty) {
                _api.setProvisioningKey(_currentProvider!['provisioning_key']);
              }
            }
          } else {
            _currentProvider = _providers.first;
            // Установить настройки только если провайдер изменился
            _api.setBaseUrl(_currentProvider!['base_url']);
            _api.setApiKey(_currentProvider!['api_key']);
            if (_currentProvider!['provisioning_key'] != null &&
                _currentProvider!['provisioning_key'].isNotEmpty) {
              _api.setProvisioningKey(_currentProvider!['provisioning_key']);
            }
            await _db.updateLastUsed(_currentProvider!['id']);
          }
        } else {
          _currentProvider = null;
        }

        _log('Loaded providers: ${_providers.length}');
        notifyListeners();
      },
      table: 'providers',
    );
  }

  // Метод установки текущего провайдера
  Future<void> setCurrentProvider(Map<String, dynamic> provider) async {
    if (_currentProvider?['id'] != provider['id']) {
      _currentProvider = provider;
      _api.setBaseUrl(provider['base_url']);
      _api.setApiKey(provider['api_key']);
      if (provider['provisioning_key'] != null &&
          provider['provisioning_key'].isNotEmpty) {
        _api.setProvisioningKey(provider['provisioning_key']);
      }
      await _db.updateLastUsed(provider['id']);
      // Сброс кэшированных данных статистики использования при смене провайдера
      resetUsageData();
      // Очистка текущего состояния
      _currentModel = null;
      _messages.clear();
      // Перезагрузка моделей и баланса
      await _loadModels();
      // Автоматический выбор последней модели для провайдера
      await _loadLastModelForCurrentProvider();
      await _loadBalance();
      _log('Switched to provider: ${provider['name']}');
      notifyListeners();
    }
  }

  // Метод загрузки последней выбранной модели для текущего провайдера
  Future<void> _loadLastModelForCurrentProvider() async {
    await ErrorHandler.safePrefsOperation(
      () async {
        final prefs = await SharedPreferences.getInstance();
        final providerId = currentProvider?['id']?.toString();
        if (providerId != null) {
          final lastModelsJson =
              prefs.getString('last_models_per_provider') ?? '{}';
          final lastModelsMap =
              jsonDecode(lastModelsJson) as Map<String, dynamic>;
          final lastModelId = lastModelsMap[providerId] as String?;
          if (lastModelId != null &&
              _availableModels.any((model) => model['id'] == lastModelId)) {
            _currentModel = lastModelId;
            _log('Loaded last model for provider $providerId: $_currentModel');
            // Загрузка истории для выбранной модели
            await _loadHistory();
          } else {
            // Выбор первой доступной модели по умолчанию
            if (_availableModels.isNotEmpty) {
              _currentModel = _availableModels[0]['id'];
              _log(
                  'Using default model for provider $providerId: $_currentModel');
            }
          }
        }
      },
      key: 'last_models_per_provider',
    );
  }

  // Метод сохранения провайдера
  Future<bool> saveProvider(Map<String, dynamic> provider) async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final id = await _db.saveProvider({
          ...provider,
          'last_used': DateTime.now(),
        });
        if (id > 0) {
          await _loadProviders();
          // Перезагрузка моделей и баланса после добавления провайдера
          await _loadModels();
          await _loadBalance();
          return true;
        }
        return false;
      },
      table: 'providers',
      fallbackValue: false,
    );
  }

  // Метод обновления провайдера
  Future<bool> updateProvider(int id, Map<String, dynamic> provider) async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final result = await _db.updateProvider(id, provider);
        if (result > 0) {
          await _loadProviders();
          return true;
        }
        return false;
      },
      table: 'providers',
      fallbackValue: false,
    );
  }

  // Метод удаления провайдера
  Future<bool> deleteProvider(int id) async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final result = await _db.deleteProvider(id);
        if (result > 0) {
          await _loadProviders();
          return true;
        }
        return false;
      },
      table: 'providers',
      fallbackValue: false,
    );
  }
}
