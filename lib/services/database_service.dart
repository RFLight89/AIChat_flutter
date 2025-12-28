// Импорт платформо-зависимых функций
import 'dart:io' show Platform;
// Импорт утилит для работы с путями
import 'package:path/path.dart';
// Импорт основного пакета для работы с SQLite
import 'package:sqflite/sqflite.dart';
// Импорт FFI реализации для desktop платформ
import 'package:sqflite_common_ffi/sqflite_ffi.dart' if (dart.library.html) '';
// Импорт пакета для логирования
import 'package:logging/logging.dart';
// Импорт модели сообщения
import '../models/message.dart';
// Импорт кастомного логгера
import '../utils/logger.dart';
// Импорт обработчика ошибок
import '../utils/error_handler.dart';

// Класс сервиса для работы с базой данных
class DatabaseService {
  // Единственный экземпляр класса (Singleton)
  static final DatabaseService _instance = DatabaseService._internal();
  // Экземпляр базы данных
  static Database? _database;
  // Логгер для этого класса
  static final Logger _logger = AppLogger.getLogger('DatabaseService');

  // Фабричный метод для получения экземпляра
  factory DatabaseService() {
    return _instance;
  }

  // Приватный конструктор для реализации Singleton
  DatabaseService._internal();

  // Геттер для получения экземпляра базы данных
  Future<Database> get database async {
    if (_database != null) return _database!; // Возврат существующей БД
    _database = await _initDatabase(); // Инициализация новой БД
    return _database!;
  }

  // Метод инициализации базы данных
  Future<Database> _initDatabase() async {
    // Инициализация FFI для desktop платформ
    if (Platform.isWindows || Platform.isLinux) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    // Получение пути к базе данных
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'chat_cache.db'); // Имя файла базы данных

    // Открытие/создание базы данных
    return await openDatabase(
      path,
      version: 6,
      onCreate: (Database db, int version) async {
        // Создание таблицы messages при первом запуске
        await db.execute('''
          CREATE TABLE messages (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            content TEXT NOT NULL,
            is_user INTEGER NOT NULL,
            timestamp TEXT NOT NULL,
            model_id TEXT,
            provider_id INTEGER,
            tokens INTEGER,
            prompt_tokens INTEGER,
            completion_tokens INTEGER,
            reasoning_tokens INTEGER,
            cost REAL
          )
        ''');

        // Создание таблицы providers
        await db.execute('''
          CREATE TABLE providers (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            base_url TEXT NOT NULL,
            api_key TEXT NOT NULL,
            provisioning_key TEXT,
            last_used TEXT
          )
        ''');

        // Создание таблицы daily_usage
        await db.execute('''
          CREATE TABLE daily_usage (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            provider_id INTEGER NOT NULL,
            date TEXT NOT NULL,
            tokens_used INTEGER NOT NULL DEFAULT 0,
            FOREIGN KEY (provider_id) REFERENCES providers (id) ON DELETE CASCADE
          )
        ''');

        // Создание индекса для быстрого поиска по провайдеру и дате
        await db.execute('''
          CREATE INDEX idx_daily_usage_provider_date ON daily_usage(provider_id, date)
        ''');
      },
      onUpgrade: (Database db, int oldVersion, int newVersion) async {
        if (oldVersion < 2) {
          // Создание таблицы providers при обновлении
          await db.execute('''
            CREATE TABLE providers (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              base_url TEXT NOT NULL,
              api_key TEXT NOT NULL,
              last_used TEXT
            )
          ''');

          // Создание таблицы daily_usage
          await db.execute('''
            CREATE TABLE daily_usage (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              provider_id INTEGER NOT NULL,
              date TEXT NOT NULL,
              tokens_used INTEGER NOT NULL DEFAULT 0,
              FOREIGN KEY (provider_id) REFERENCES providers (id) ON DELETE CASCADE
            )
          ''');

          // Создание индекса для быстрого поиска по провайдеру и дате
          await db.execute('''
            CREATE INDEX idx_daily_usage_provider_date ON daily_usage(provider_id, date)
          ''');
        }
        if (oldVersion < 4) {
          // Добавление поля provider_id в таблицу messages
          await db
              .execute('ALTER TABLE messages ADD COLUMN provider_id INTEGER');
        }
        if (oldVersion < 5) {
          // Добавление поля provisioning_key в таблицу providers
          try {
            await db.execute(
                'ALTER TABLE providers ADD COLUMN provisioning_key TEXT');
          } catch (e) {
            // Поле уже существует, игнорируем
          }
          // Установка пустого значения для существующих записей
          await db.execute(
              "UPDATE providers SET provisioning_key = '' WHERE provisioning_key IS NULL");
        }
        if (oldVersion < 6) {
          // Добавление полей токенов в таблицу messages
          try {
            await db.execute(
                'ALTER TABLE messages ADD COLUMN prompt_tokens INTEGER');
            await db.execute(
                'ALTER TABLE messages ADD COLUMN completion_tokens INTEGER');
            await db.execute(
                'ALTER TABLE messages ADD COLUMN reasoning_tokens INTEGER');
          } catch (e) {
            // Поля уже существуют, игнорируем
          }
        }
      },
    );
  }

  // Метод сохранения сообщения в базу данных
  // Использует ErrorHandler.safeDatabaseOperation для централизованной обработки ошибок БД
  Future<void> saveMessage(ChatMessage message) async {
    await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        // Вставка данных в таблицу messages
        await db.insert(
          'messages',
          {
            'content': message.content, // Текст сообщения
            'is_user': message.isUser ? 1 : 0, // Преобразование bool в int
            'timestamp': message.timestamp.toIso8601String(), // Временная метка
            'model_id': message.modelId, // Идентификатор модели
            'provider_id': message.providerId, // Идентификатор провайдера
            'tokens': message.tokens, // Количество токенов
            'prompt_tokens': message.promptTokens, // Токены запроса
            'completion_tokens': message.completionTokens, // Токены ответа
            'reasoning_tokens': message.reasoningTokens, // Токены размышлений
            'cost': message.cost, // Стоимость запроса
          },
          conflictAlgorithm:
              ConflictAlgorithm.replace, // Стратегия при конфликтах
        );
      },
      table: 'messages', // Указание таблицы для контекста логирования ошибок
    );
  }

  // Метод получения сообщений из базы данных
  Future<List<ChatMessage>> getMessages({int limit = 50}) async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        // Запрос данных из таблицы messages
        final List<Map<String, dynamic>> maps = await db.query(
          'messages',
          orderBy: 'timestamp ASC', // Сортировка по времени
          limit: limit, // Ограничение количества записей
        );

        // Преобразование данных в объекты ChatMessage
        return List.generate(maps.length, (i) {
          return ChatMessage(
            content: maps[i]['content'] as String, // Текст сообщения
            isUser: maps[i]['is_user'] == 1, // Преобразование int в bool
            timestamp: DateTime.parse(
                maps[i]['timestamp'] as String), // Временная метка
            modelId: maps[i]['model_id'] as String?, // Идентификатор модели
            providerId:
                maps[i]['provider_id'] as int?, // Идентификатор провайдера
            tokens: maps[i]['tokens'] as int?, // Количество токенов
            cost: maps[i]['cost'] as double?, // Стоимость запроса
          );
        });
      },
      table: 'messages',
      fallbackValue: <ChatMessage>[],
    );
  }

  // Метод получения сообщений для конкретной модели
  Future<List<ChatMessage>> getMessagesForModel(String modelId,
      {int limit = 50}) async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        // Запрос данных из таблицы messages для конкретной модели
        final List<Map<String, dynamic>> maps = await db.query(
          'messages',
          where: 'model_id = ?',
          whereArgs: [modelId],
          orderBy: 'timestamp ASC', // Сортировка по времени
          limit: limit, // Ограничение количества записей
        );

        // Преобразование данных в объекты ChatMessage
        return List.generate(maps.length, (i) {
          return ChatMessage(
            content: maps[i]['content'] as String, // Текст сообщения
            isUser: maps[i]['is_user'] == 1, // Преобразование int в bool
            timestamp: DateTime.parse(
                maps[i]['timestamp'] as String), // Временная метка
            modelId: maps[i]['model_id'] as String?, // Идентификатор модели
            providerId:
                maps[i]['provider_id'] as int?, // Идентификатор провайдера
            tokens: maps[i]['tokens'] as int?, // Количество токенов
            cost: maps[i]['cost'] as double?, // Стоимость запроса
          );
        });
      },
      table: 'messages',
      fallbackValue: <ChatMessage>[],
    );
  }

  // Метод очистки истории для конкретной модели
  Future<void> clearHistoryForModel(String modelId) async {
    await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        await db.delete('messages',
            where: 'model_id = ?',
            whereArgs: [modelId]); // Удаление записей для модели
        _logger.info('Cleared chat history for model: $modelId');
      },
      table: 'messages',
    );
  }

  // Метод очистки истории сообщений
  Future<void> clearHistory() async {
    await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        await db.delete('messages'); // Удаление всех записей из таблицы
        _logger.info('Cleared all chat messages from database');
      },
      table: 'messages',
    );
  }

  // Метод получения статистики по сообщениям
  Future<Map<String, dynamic>> getStatistics() async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;

        // Получение общего количества сообщений
        final totalMessagesResult =
            await db.rawQuery('SELECT COUNT(*) as count FROM messages');
        final totalMessages = Sqflite.firstIntValue(totalMessagesResult) ?? 0;

        // Получение общего количества токенов
        final totalTokensResult = await db.rawQuery(
            'SELECT SUM(tokens) as total FROM messages WHERE tokens IS NOT NULL');
        final totalTokens = Sqflite.firstIntValue(totalTokensResult) ?? 0;

        // Получение статистики использования моделей
        final modelStats = await db.rawQuery('''
          SELECT
            model_id,
            COUNT(*) as message_count,
            SUM(tokens) as total_tokens
          FROM messages
          WHERE model_id IS NOT NULL
          GROUP BY model_id
        ''');

        // Формирование данных по использованию моделей
        final modelUsage = <String, Map<String, int>>{};
        for (final stat in modelStats) {
          final modelId = stat['model_id'] as String;
          modelUsage[modelId] = {
            'count': stat['message_count'] as int, // Количество сообщений
            'tokens':
                stat['total_tokens'] as int? ?? 0, // Общее количество токенов
          };
        }

        return {
          'total_messages': totalMessages, // Общее количество сообщений
          'total_tokens': totalTokens, // Общее количество токенов
          'model_usage': modelUsage, // Статистика по моделям
        };
      },
      table: 'messages',
      fallbackValue: {
        'total_messages': 0,
        'total_tokens': 0,
        'model_usage': {},
      },
    );
  }

  // Метод сохранения провайдера
  Future<int> saveProvider(Map<String, dynamic> provider) async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        return await db.insert(
          'providers',
          {
            'name': provider['name'],
            'base_url': provider['base_url'],
            'api_key': provider['api_key'],
            'provisioning_key': provider['provisioning_key'],
            'last_used': provider['last_used']?.toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      },
      table: 'providers',
      fallbackValue: -1,
    );
  }

  // Метод обновления провайдера
  Future<int> updateProvider(int id, Map<String, dynamic> provider) async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        return await db.update(
          'providers',
          {
            'name': provider['name'],
            'base_url': provider['base_url'],
            'api_key': provider['api_key'],
            'provisioning_key': provider['provisioning_key'],
            'last_used': provider['last_used']?.toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
      },
      table: 'providers',
      fallbackValue: -1,
    );
  }

  // Метод получения всех провайдеров
  Future<List<Map<String, dynamic>>> getProviders() async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        return await db.query('providers', orderBy: 'last_used DESC');
      },
      table: 'providers',
      fallbackValue: <Map<String, dynamic>>[],
    );
  }

  // Метод получения последнего использованного провайдера
  Future<Map<String, dynamic>?> getLastUsedProvider() async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        final results = await db.query(
          'providers',
          orderBy: 'last_used DESC',
          limit: 1,
        );
        return results.isNotEmpty ? results.first : null;
      },
      table: 'providers',
      fallbackValue: null,
    );
  }

  // Метод обновления времени последнего использования провайдера
  Future<void> updateLastUsed(int id) async {
    await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        await db.update(
          'providers',
          {'last_used': DateTime.now().toIso8601String()},
          where: 'id = ?',
          whereArgs: [id],
        );
      },
      table: 'providers',
    );
  }

  // Метод удаления провайдера
  Future<int> deleteProvider(int id) async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        return await db.delete('providers', where: 'id = ?', whereArgs: [id]);
      },
      table: 'providers',
      fallbackValue: -1,
    );
  }

  // Метод сохранения ежедневного использования токенов
  Future<void> saveDailyUsage(int providerId, int tokensUsed) async {
    await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;

        // Проверяем существование таблицы daily_usage
        final tables = await db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='daily_usage'");
        if (tables.isEmpty) {
          // Создаем таблицу, если она не существует
          await db.execute('''
            CREATE TABLE daily_usage (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              provider_id INTEGER NOT NULL,
              date TEXT NOT NULL,
              tokens_used INTEGER NOT NULL DEFAULT 0,
              FOREIGN KEY (provider_id) REFERENCES providers (id) ON DELETE CASCADE
            )
          ''');
          await db.execute('''
            CREATE INDEX idx_daily_usage_provider_date ON daily_usage(provider_id, date)
          ''');
        }

        final today =
            DateTime.now().toIso8601String().split('T')[0]; // YYYY-MM-DD

        // Проверяем, существует ли запись для сегодняшнего дня
        final existing = await db.query(
          'daily_usage',
          where: 'provider_id = ? AND date = ?',
          whereArgs: [providerId, today],
        );

        if (existing.isNotEmpty) {
          // Обновляем существующую запись
          await db.update(
            'daily_usage',
            {
              'tokens_used': (existing.first['tokens_used'] as int) + tokensUsed
            },
            where: 'provider_id = ? AND date = ?',
            whereArgs: [providerId, today],
          );
        } else {
          // Создаем новую запись
          await db.insert(
            'daily_usage',
            {
              'provider_id': providerId,
              'date': today,
              'tokens_used': tokensUsed,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      },
      table: 'daily_usage',
    );
  }

  // Метод получения ежедневного использования токенов для провайдера
  Future<List<Map<String, dynamic>>> getDailyUsage(int providerId,
      {int days = 7}) async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;

        // Проверяем существование таблицы daily_usage
        final tables = await db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='daily_usage'");
        if (tables.isEmpty) {
          // Создаем таблицу, если она не существует
          await db.execute('''
            CREATE TABLE daily_usage (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              provider_id INTEGER NOT NULL,
              date TEXT NOT NULL,
              tokens_used INTEGER NOT NULL DEFAULT 0,
              FOREIGN KEY (provider_id) REFERENCES providers (id) ON DELETE CASCADE
            )
          ''');
          await db.execute('''
            CREATE INDEX idx_daily_usage_provider_date ON daily_usage(provider_id, date)
          ''');
        }

        final endDate = DateTime.now();
        final startDate = endDate.subtract(Duration(days: days - 1));

        final startDateStr = startDate.toIso8601String().split('T')[0];
        final endDateStr = endDate.toIso8601String().split('T')[0];

        final results = await db.query(
          'daily_usage',
          where: 'provider_id = ? AND date BETWEEN ? AND ?',
          whereArgs: [providerId, startDateStr, endDateStr],
          orderBy: 'date ASC',
        );

        return results;
      },
      table: 'daily_usage',
      fallbackValue: <Map<String, dynamic>>[],
    );
  }

  // Метод получения общего количества токенов для провайдера
  Future<int> getTotalTokensForProvider(int providerId) async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        final result = await db.rawQuery(
          'SELECT SUM(tokens_used) as total FROM daily_usage WHERE provider_id = ?',
          [providerId],
        );
        return Sqflite.firstIntValue(result) ?? 0;
      },
      table: 'daily_usage',
      fallbackValue: 0,
    );
  }

  // Метод получения моделей с использованием токенов для провайдера
  Future<List<Map<String, dynamic>>> getModelsWithTokensForProvider(
      int providerId) async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        final results = await db.rawQuery('''
          SELECT
            model_id,
            SUM(tokens) as total_tokens,
            SUM(prompt_tokens) as prompt_tokens,
            SUM(completion_tokens) as completion_tokens,
            SUM(reasoning_tokens) as reasoning_tokens,
            SUM(cost) as total_cost,
            COUNT(*) as message_count
          FROM messages
          WHERE model_id IS NOT NULL AND tokens > 0 AND provider_id = ?
          GROUP BY model_id
          HAVING SUM(tokens) > 0
          ORDER BY total_tokens DESC
        ''', [providerId]);

        return results
            .map((row) => {
                  'model_id': row['model_id'],
                  'total_tokens': row['total_tokens'],
                  'prompt_tokens': row['prompt_tokens'] ?? 0,
                  'completion_tokens': row['completion_tokens'] ?? 0,
                  'reasoning_tokens': row['reasoning_tokens'] ?? 0,
                  'total_cost': row['total_cost'] ?? 0.0,
                  'message_count': row['message_count'],
                })
            .toList();
      },
      table: 'messages',
      fallbackValue: <Map<String, dynamic>>[],
    );
  }

  // Метод получения ежедневного использования токенов для конкретной модели и провайдера
  Future<List<Map<String, dynamic>>> getDailyUsageForModel(
      int providerId, String modelId,
      {int days = 7}) async {
    return await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        final endDate = DateTime.now();
        final startDate = endDate.subtract(Duration(days: days - 1));

        final startDateStr = startDate.toIso8601String().split('T')[0];
        final endDateStr = endDate.toIso8601String().split('T')[0];

        // Получаем все сообщения для модели в заданном диапазоне дат
        final messages = await db.query(
          'messages',
          where: 'model_id = ? AND DATE(timestamp) BETWEEN ? AND ?',
          whereArgs: [modelId, startDateStr, endDateStr],
          orderBy: 'DATE(timestamp) ASC',
        );

        // Группируем по датам
        final dailyData = <String, int>{};
        for (final message in messages) {
          final date = DateTime.parse(message['timestamp'] as String)
              .toIso8601String()
              .split('T')[0];
          dailyData[date] =
              (dailyData[date] ?? 0) + (message['tokens'] as int? ?? 0);
        }

        // Создаем список для всех дней в диапазоне
        final result = <Map<String, dynamic>>[];
        for (int i = 0; i < days; i++) {
          final date = startDate.add(Duration(days: i));
          final dateStr = date.toIso8601String().split('T')[0];
          result.add({
            'date': dateStr,
            'tokens_used': dailyData[dateStr] ?? 0,
          });
        }

        return result;
      },
      table: 'messages',
      fallbackValue: <Map<String, dynamic>>[],
    );
  }

  // Метод очистки данных об использовании токенов
  Future<void> clearUsageData() async {
    await ErrorHandler.safeDatabaseOperation(
      () async {
        final db = await database;
        await db.delete('daily_usage');
        _logger.info('Cleared daily usage data from database');
      },
      table: 'daily_usage',
    );
  }
}
