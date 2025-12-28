// Импорт основных виджетов Flutter
import 'package:flutter/material.dart';
// Импорт пакета для работы с провайдерами состояния
import 'package:provider/provider.dart';
// Импорт библиотеки для построения графиков
import 'package:fl_chart/fl_chart.dart';
// Импорт для PointerDeviceKind
import 'dart:ui';
// Импорт провайдера чата
import '../providers/chat_provider.dart';
// Импорт сервиса базы данных
import '../services/database_service.dart';
// Импорт виджетов
import '../widgets/usage_chart.dart';
import '../widgets/selector_dropdown.dart';

// Кастомное поведение прокрутки для аналитики (без кастомной физики)
class AnalyticsScrollBehavior extends ScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
      };

  @override
  Widget buildScrollbar(
      BuildContext context, Widget child, ScrollableDetails details) {
    // Отключаем системный scrollbar
    return child;
  }
}

// Экран аналитики использования
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  // Выбранный провайдер
  Map<String, dynamic>? _selectedProvider;
  // Выбранная модель для детального графика
  Map<String, dynamic>? _selectedModel;
  // Данные для общего графика
  List<FlSpot> _generalChartData = [];
  // Данные для графика модели
  List<FlSpot> _modelChartData = [];
  // Общее количество токенов
  int _totalTokens = 0;
  // Список моделей с токенами
  List<Map<String, dynamic>> _modelsWithTokens = [];
  // Максимальная высота Y для общего графика
  double _generalMaxY = 1000;
  // Интервал подписей Y для общего графика
  double _generalInterval = 100;
  // Максимальная высота Y для графика модели
  double _modelMaxY = 1000;
  // Интервал подписей Y для графика модели
  double _modelInterval = 100;
  // Общее количество токенов для модели
  int _modelTotalTokens = 0;
  // Первая дата для общего графика
  DateTime _generalFirstDate = DateTime.now();
  // Первая дата для графика модели
  DateTime _modelFirstDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadAnalyticsData();
    });
  }

  // Метод загрузки данных аналитики
  Future<void> _loadAnalyticsData() async {
    final chatProvider = context.read<ChatProvider>();
    final providers = chatProvider.providers;

    if (providers.isNotEmpty) {
      // Выбираем текущего провайдера или первого в списке
      final provider = chatProvider.currentProvider ?? providers.first;
      await _loadProviderData(provider);
    }
  }

  // Метод загрузки данных для провайдера
  Future<void> _loadProviderData(Map<String, dynamic> provider) async {
    setState(() {
      _selectedProvider = provider;
      _selectedModel = null;
    });

    final db = DatabaseService();
    final providerId = provider['id'] as int;

    // Загружаем общее количество токенов
    _totalTokens = await db.getTotalTokensForProvider(providerId);

    // Загружаем данные для общего графика (последние 7 дней с данными)
    final allUsage = await db.getDailyUsage(providerId, days: 30);
    final dailyUsage =
        allUsage.where((d) => (d['tokens_used'] as int) > 0).toList();
    final recentUsage = dailyUsage.length > 7
        ? dailyUsage.sublist(dailyUsage.length - 7)
        : dailyUsage;
    final firstDate = recentUsage.isNotEmpty
        ? DateTime.parse(recentUsage.first['date'] as String)
        : DateTime.now();
    _generalFirstDate = firstDate;
    _generalChartData = _convertToChartData(recentUsage, firstDate);

    // Вычисляем максимум токенов и параметры графика
    int maxTokens = recentUsage.isNotEmpty
        ? recentUsage
            .map((d) => d['tokens_used'] as int)
            .reduce((a, b) => a > b ? a : b)
        : 0;
    _generalMaxY = _calculateMaxY(maxTokens).toDouble();
    _generalInterval = _calculateInterval(maxTokens).toDouble();

    // Загружаем модели с использованием токенов
    _modelsWithTokens = await db.getModelsWithTokensForProvider(providerId);

    // Автоматически выбираем модель с максимальным использованием токенов
    if (_modelsWithTokens.isNotEmpty) {
      _selectedModel = _modelsWithTokens.first;
      await _loadModelData(_selectedModel!);
    } else {
      _modelChartData = [];
    }

    setState(() {});
  }

  // Метод загрузки данных для модели
  Future<void> _loadModelData(Map<String, dynamic> model) async {
    if (_selectedProvider == null) return;

    final db = DatabaseService();
    final providerId = _selectedProvider!['id'] as int;
    final modelId = model['model_id'] as String;

    final allModelUsage =
        await db.getDailyUsageForModel(providerId, modelId, days: 30);
    final modelUsage =
        allModelUsage.where((d) => (d['tokens_used'] as int) > 0).toList();
    final recentModelUsage = modelUsage.length > 7
        ? modelUsage.sublist(modelUsage.length - 7)
        : modelUsage;
    final firstModelDate = recentModelUsage.isNotEmpty
        ? DateTime.parse(recentModelUsage.first['date'] as String)
        : DateTime.now();
    _modelFirstDate = firstModelDate;
    _modelChartData = _convertToChartData(recentModelUsage, firstModelDate);

    // Вычисляем общее количество токенов для модели
    _modelTotalTokens = recentModelUsage.isNotEmpty
        ? recentModelUsage
            .map((d) => d['tokens_used'] as int)
            .reduce((a, b) => a + b)
        : 0;

    // Вычисляем максимум токенов и параметры графика для модели
    int maxTokensModel = recentModelUsage.isNotEmpty
        ? recentModelUsage
            .map((d) => d['tokens_used'] as int)
            .reduce((a, b) => a > b ? a : b)
        : 0;
    _modelMaxY = _calculateMaxY(maxTokensModel).toDouble();
    _modelInterval = _calculateInterval(maxTokensModel).toDouble();

    setState(() {});
  }

  // Метод конвертации данных в формат графика
  List<FlSpot> _convertToChartData(
      List<Map<String, dynamic>> data, DateTime firstDate) {
    final spots = <FlSpot>[];
    for (final item in data) {
      final date = DateTime.parse(item['date'] as String);
      final daysDiff = date.difference(firstDate).inDays;
      final tokens = item['tokens_used'] as int;
      spots.add(FlSpot(daysDiff.toDouble(), tokens.toDouble()));
    }
    return spots;
  }

  // Метод получения подписей для оси X
  String _getDayLabel(int index, DateTime firstDate) {
    final date = firstDate.add(Duration(days: index));
    return '${date.day}.${date.month}';
  }

  // Метод вычисления максимальной высоты Y
  int _calculateMaxY(int maxTokens) {
    const List<int> fixedOptions = [1000, 5000, 10000];
    for (int option in fixedOptions) {
      if (maxTokens <= option) return option;
    }
    // После 10000 шаг 5000
    int y = 10000;
    while (true) {
      y += 5000;
      if (maxTokens <= y) return y;
    }
  }

  // Метод вычисления интервала подписей Y
  int _calculateInterval(int maxTokens) {
    if (maxTokens <= 1000) return 100;
    if (maxTokens <= 10000) return 1000;
    return 5000; // Для больших значений
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1E1E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF262626),
        title: const Text(
          'Аналитика использования',
          style: TextStyle(color: Colors.white),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Consumer<ChatProvider>(
          builder: (context, chatProvider, child) {
            final providers = chatProvider.providers;

            if (providers.isEmpty) {
              return const Center(
                child: Text(
                  'Нет доступных провайдеров',
                  style: TextStyle(color: Colors.white, fontSize: 18),
                ),
              );
            }

            return ScrollConfiguration(
              behavior: AnalyticsScrollBehavior(),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Выбор провайдера
                    SelectorDropdown<Map<String, dynamic>>(
                      label: 'Провайдер',
                      selectedValue: _selectedProvider,
                      displayText: (provider) => provider['name'] ?? '',
                      placeholder: 'Выберите провайдер',
                      items: providers,
                      onSelected: (provider) {
                        _loadProviderData(provider);
                      },
                    ),
                    const SizedBox(height: 24),

                    // Общее количество токенов
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF333333),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Использовано токенов всего:',
                            style: TextStyle(color: Colors.white, fontSize: 14),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${_totalTokens.toString()} токенов',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Общий график использования
                    const Text(
                      'Статистика использования',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    UsageChart(
                      chartData: _generalChartData,
                      maxY: _generalMaxY,
                      interval: _generalInterval,
                      firstDate: _generalFirstDate,
                      getDayLabel: _getDayLabel,
                    ),
                    const SizedBox(height: 24),

                    // Выбор модели
                    if (_modelsWithTokens.isNotEmpty) ...[
                      SelectorDropdown<Map<String, dynamic>>(
                        label: 'Модель',
                        selectedValue: _selectedModel,
                        displayText: (model) => model['model_id'] ?? '',
                        placeholder: 'Выберите модель',
                        items: _modelsWithTokens,
                        onSelected: (model) {
                          setState(() {
                            _selectedModel = model;
                          });
                          _loadModelData(model);
                        },
                      ),
                      const SizedBox(height: 24),

                      // Количество токенов для модели
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF333333),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Использовано токенов моделью:',
                              style:
                                  TextStyle(color: Colors.white, fontSize: 14),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${_modelTotalTokens.toString()} токенов',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // График для модели
                      const Text(
                        'Статистика использования модели',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 16),
                      UsageChart(
                        chartData: _modelChartData,
                        maxY: _modelMaxY,
                        interval: _modelInterval,
                        firstDate: _modelFirstDate,
                        getDayLabel: _getDayLabel,
                      ),
                    ] else ...[
                      const Text(
                        'Нет моделей с использованием токенов',
                        style: TextStyle(color: Colors.white54, fontSize: 14),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
