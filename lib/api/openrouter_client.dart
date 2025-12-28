// Import JSON library
import 'dart:convert';
// Import HTTP client
import 'package:http/http.dart' as http;
// Import package for working with .env files
import 'package:flutter_dotenv/flutter_dotenv.dart';
// Import custom logger
import '../utils/logger.dart';
// Import error handler
import '../utils/error_handler.dart';

// Класс клиента для работы с API OpenRouter
class OpenRouterClient {
  // API ключ для авторизации
  String? apiKey;
  // Provisioning ключ для статистики
  String? provisioningKey;
  // Базовый URL API
  String? baseUrl;
  // Заголовки HTTP запросов
  Map<String, String> headers;

  // Единственный экземпляр класса (Singleton)
  static final OpenRouterClient _instance = OpenRouterClient._internal();

  // Фабричный метод для получения экземпляра
  factory OpenRouterClient() {
    return _instance;
  }

  // Приватный конструктор для реализации Singleton
  OpenRouterClient._internal()
      : apiKey = null, // API ключ устанавливается динамически
        baseUrl = null, // Базовый URL устанавливается динамически
        headers = {
          'Authorization': '', // Заголовок устанавливается динамически
          'Content-Type': 'application/json', // Указание типа контента
          'X-Title': 'AI Chat Flutter', // Название приложения
        } {
    // Инициализация клиента
    _initializeClient();
  }

  // Метод инициализации клиента
  void _initializeClient() {
    final logger = AppLogger.getLogger('OpenRouterClient');
    logger.info('Initializing OpenRouterClient...');
    logger.fine('Base URL: $baseUrl');
    logger.info('OpenRouterClient initialized successfully');
  }

  // Метод получения списка доступных моделей
  Future<List<Map<String, dynamic>>> getModels() async {
    return await ErrorHandler.safeHttpRequest(
      () async {
        // Выполнение GET запроса для получения моделей
        final response = await http.get(
          Uri.parse('$baseUrl/models'),
          headers: headers,
        );

        final logger = AppLogger.getLogger('OpenRouterClient');
        logger.fine('Models response status: ${response.statusCode}');
        logger.fine('Models response body length: ${response.body.length}');

        if (response.statusCode == 200) {
          // Парсинг данных о моделях
          final modelsData = json.decode(response.body);
          if (modelsData['data'] != null) {
            return (modelsData['data'] as List)
                .map(
                  (model) => {
                    'id': model['id'] as String,
                    'name': (() {
                      try {
                        return utf8.decode((model['name'] as String).codeUnits);
                      } catch (e) {
                        // Remove invalid UTF-8 characters and try again
                        final cleaned = (model['name'] as String).replaceAll(
                          RegExp(r'[^\x00-\x7F]'),
                          '',
                        );
                        return utf8.decode(cleaned.codeUnits);
                      }
                    })(),
                    'pricing': {
                      'prompt': model['pricing']['prompt'] as String,
                      'completion': model['pricing']['completion'] as String,
                    },
                    'context_length': (model['context_length'] ??
                            model['top_provider']['context_length'] ??
                            0)
                        .toString(),
                  },
                )
                .toList();
          }
          throw Exception('Invalid API response format');
        } else {
          // Возвращение моделей по умолчанию, если API недоступен
          return [
            {'id': 'deepseek-coder', 'name': 'DeepSeek'},
            {'id': 'claude-3-sonnet', 'name': 'Claude 3.5 Sonnet'},
            {'id': 'gpt-3.5-turbo', 'name': 'GPT-3.5 Turbo'},
          ];
        }
      },
      endpoint: 'models',
      fallbackValue: [
        {'id': 'deepseek-coder', 'name': 'DeepSeek'},
        {'id': 'claude-3-sonnet', 'name': 'Claude 3.5 Sonnet'},
        {'id': 'gpt-3.5-turbo', 'name': 'GPT-3.5 Turbo'},
      ],
    );
  }

  // Метод отправки сообщения через API
  Future<Map<String, dynamic>> sendMessage(String message, String model) async {
    try {
      // Подготовка данных для отправки
      final data = {
        'model': model, // Модель для генерации ответа
        'messages': [
          {'role': 'user', 'content': message}, // Сообщение пользователя
        ],
        'max_tokens': int.parse(
          dotenv.env['MAX_TOKENS'] ?? '1000',
        ), // Максимальное количество токенов
        'temperature': double.parse(
          dotenv.env['TEMPERATURE'] ?? '0.7',
        ), // Температура генерации
        'stream': false, // Отключение потоковой передачи
      };

      final logger = AppLogger.getLogger('OpenRouterClient');
      logger.fine('Sending message to API: ${json.encode(data)}');

      // Выполнение POST запроса
      final response = await http.post(
        Uri.parse('$baseUrl/chat/completions'),
        headers: headers,
        body: json.encode(data),
      );

      logger.fine('Message response status: ${response.statusCode}');
      logger.fine('Message response body: ${response.body}');

      if (response.statusCode == 200) {
        // Успешный ответ
        final responseData = json.decode(utf8.decode(response.bodyBytes));
        return responseData;
      } else {
        // Обработка ошибки
        final errorData = json.decode(utf8.decode(response.bodyBytes));
        return {
          'error': errorData['error']?['message'] ?? 'Unknown error occurred',
        };
      }
    } catch (e) {
      final logger = AppLogger.getLogger('OpenRouterClient');
      logger.severe('Error sending message: $e');
      return {'error': e.toString()};
    }
  }

  // Метод получения текущего баланса
  Future<String> getBalance() async {
    return await ErrorHandler.safeHttpRequest(
      () async {
        // Выполнение GET запроса для получения баланса
        final response = await http.get(
          Uri.parse(
            baseUrl?.contains('vsegpt.ru') == true
                ? '$baseUrl/balance'
                : '$baseUrl/credits',
          ),
          headers: headers,
        );

        final logger = AppLogger.getLogger('OpenRouterClient');
        logger.fine('Balance response status: ${response.statusCode}');
        logger.fine('Balance response body: ${response.body}');

        if (response.statusCode == 200) {
          // Парсинг данных о балансе
          final data = json.decode(response.body);
          if (data != null && data['data'] != null) {
            if (baseUrl?.contains('vsegpt.ru') == true) {
              final credits =
                  double.tryParse(data['data']['credits'].toString()) ??
                      0.0; // Доступно средств
              return '${credits.toStringAsFixed(2)}₽'; // Расчет доступного баланса
            } else {
              final credits =
                  data['data']['total_credits'] ?? 0; // Общие кредиты
              final usage =
                  data['data']['total_usage'] ?? 0; // Использованные кредиты
              return '\$${(credits - usage).toStringAsFixed(2)}'; // Расчет доступного баланса
            }
          }
        }
        return baseUrl?.contains('vsegpt.ru') == true
            ? '0.00₽'
            : '\$0.00'; // Возвращение нулевого баланса по умолчанию
      },
      endpoint: 'balance/credits',
      fallbackValue: 'Error',
    );
  }

  // Метод получения статистики использования по моделям
  Future<Map<String, dynamic>?> getUsage() async {
    if (baseUrl?.contains('vsegpt.ru') == true) {
      // VseGPT не поддерживает детальную статистику
      return null;
    }

    return await ErrorHandler.safeHttpRequest(
      () async {
        final requestUrl = '$baseUrl/activity';
        final usageHeaders = provisioningKey != null
            ? {...headers, 'Authorization': 'Bearer $provisioningKey'}
            : headers;
        final logger = AppLogger.getLogger('OpenRouterClient');
        logger.fine('Usage request URL: $requestUrl');
        // Выполнение GET запроса для получения статистики
        final response = await http.get(
          Uri.parse(requestUrl),
          headers: usageHeaders,
        );

        logger.fine('Usage response status: ${response.statusCode}');

        if (response.statusCode == 200) {
          // Парсинг данных о использовании
          final data = json.decode(response.body);
          if (data != null && data['data'] != null && data['data'] is List) {
            // Группировка данных по моделям
            final models = <String, Map<String, dynamic>>{};
            for (final item in data['data']) {
              final model = item['model'] as String;
              final promptTokens = item['prompt_tokens'] as int? ?? 0;
              final completionTokens = item['completion_tokens'] as int? ?? 0;
              final reasoningTokens = item['reasoning_tokens'] as int? ?? 0;
              final usage = (item['usage'] as num?)?.toDouble() ?? 0.0;

              if (models.containsKey(model)) {
                models[model]!['total_tokens'] +=
                    promptTokens + completionTokens + reasoningTokens;
                models[model]!['prompt_tokens'] += promptTokens;
                models[model]!['completion_tokens'] += completionTokens;
                models[model]!['reasoning_tokens'] += reasoningTokens;
                models[model]!['total_cost'] += usage;
              } else {
                models[model] = {
                  'total_tokens':
                      promptTokens + completionTokens + reasoningTokens,
                  'prompt_tokens': promptTokens,
                  'completion_tokens': completionTokens,
                  'reasoning_tokens': reasoningTokens,
                  'total_cost': usage,
                };
              }
            }

            // Возврат в формате, ожидаемом balance_screen
            return {
              'usage': {'models': models},
            };
          }
        }
        return null;
      },
      endpoint: 'activity',
      fallbackValue: null,
    );
  }

  // Метод установки базового URL
  void setBaseUrl(String url) {
    baseUrl = url;
    final logger = AppLogger.getLogger('OpenRouterClient');
    logger.info('Base URL updated to: $baseUrl');
  }

  // Метод установки API ключа
  void setApiKey(String key) {
    apiKey = key;
    headers['Authorization'] = 'Bearer $key';
    final logger = AppLogger.getLogger('OpenRouterClient');
    logger.info('API key updated');
  }

  // Метод установки provisioning ключа
  void setProvisioningKey(String key) {
    provisioningKey = key;
    final logger = AppLogger.getLogger('OpenRouterClient');
    logger.info('Provisioning key updated');
  }

  // Метод форматирования цен
  String formatPricing(double pricing) {
    try {
      if (baseUrl?.contains('vsegpt.ru') == true) {
        return '${pricing.toStringAsFixed(3)}₽/K';
      } else {
        return '\$${(pricing * 1000000).toStringAsFixed(3)}/M';
      }
    } catch (e) {
      final logger = AppLogger.getLogger('OpenRouterClient');
      logger.severe('Error formatting pricing: $e');
      return '0.00';
    }
  }
}
