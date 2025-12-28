// Импорт обработчика ошибок
import '../utils/error_handler.dart';

// Класс, представляющий сообщение в чате
class ChatMessage {
  // Текст сообщения
  final String content;
  // Флаг, указывающий, является ли сообщение от пользователя
  final bool isUser;
  // Временная метка сообщения
  final DateTime timestamp;
  // Идентификатор модели, использованной для генерации ответа
  final String? modelId;
  // Идентификатор провайдера
  final int? providerId;
  // Количество использованных токенов
  final int? tokens;
  // Количество токенов в запросе
  final int? promptTokens;
  // Количество токенов в ответе
  final int? completionTokens;
  // Количество токенов в размышлениях
  final int? reasoningTokens;
  // Стоимость запроса
  final double? cost;

  // Конструктор класса ChatMessage
  ChatMessage({
    required this.content, // Обязательный параметр: текст сообщения
    required this.isUser, // Обязательный параметр: флаг пользователя
    DateTime? timestamp, // Необязательный параметр: временная метка
    this.modelId, // Необязательный параметр: идентификатор модели
    this.providerId, // Необязательный параметр: идентификатор провайдера
    this.tokens, // Необязательный параметр: количество токенов
    this.promptTokens, // Необязательный параметр: токены запроса
    this.completionTokens, // Необязательный параметр: токены ответа
    this.reasoningTokens, // Необязательный параметр: токены размышлений
    this.cost, // Необязательный параметр: стоимость запроса
  }) : timestamp = timestamp ??
            DateTime.now(); // Установка текущего времени, если не указано

  // Преобразование объекта в JSON
  Map<String, dynamic> toJson() {
    return {
      'content': content, // Текст сообщения
      'isUser': isUser, // Флаг пользователя
      'timestamp':
          timestamp.toIso8601String(), // Временная метка в формате ISO 8601
      'modelId': modelId, // Идентификатор модели
      'providerId': providerId, // Идентификатор провайдера
      'tokens': tokens, // Количество токенов
      'promptTokens': promptTokens, // Токены запроса
      'completionTokens': completionTokens, // Токены ответа
      'reasoningTokens': reasoningTokens, // Токены размышлений
      'cost': cost, // Стоимость запроса
    };
  }

  // Фабричный метод для создания объекта из JSON
  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ErrorHandler.safeExecute(
      () => ChatMessage(
        content: json['content'] as String,
        isUser: json['isUser'] as bool,
        timestamp: DateTime.parse(json['timestamp'] as String),
        modelId: json['modelId'] as String?,
        providerId: json['providerId'] as int?,
        tokens: json['tokens'] as int?,
        promptTokens: json['promptTokens'] as int?,
        completionTokens: json['completionTokens'] as int?,
        reasoningTokens: json['reasoningTokens'] as int?,
        cost: json['cost'] as double?,
      ),
      context: 'ChatMessage JSON Decoding',
      fallbackValue: ChatMessage(
        content: json['content'] as String,
        isUser: json['isUser'] as bool,
        timestamp: DateTime.parse(json['timestamp'] as String),
        modelId: json['modelId'] as String?,
        providerId: json['providerId'] as int?,
        tokens: json['tokens'] as int?,
      ),
    );
  }

  // Геттер для получения очищенного текста сообщения
  String get cleanContent {
    return ErrorHandler.safeExecute(
      () => content.trim(),
      context: 'Message Content Cleaning',
      fallbackValue: content,
    );
  }
}
