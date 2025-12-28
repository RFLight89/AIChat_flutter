// Импорт основных виджетов Flutter
import 'package:flutter/material.dart';
// Импорт для работы с провайдерами состояния
import 'package:provider/provider.dart';
// Импорт для PointerDeviceKind
import 'dart:ui';
// Импорт провайдера чата
import '../providers/chat_provider.dart';
// Импорт обработчика ошибок
import '../utils/error_handler.dart';

// Кастомное поведение прокрутки для баланса (без кастомной физики)
class BalanceScrollBehavior extends ScrollBehavior {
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

// Экран баланса и статистики использования
class BalanceScreen extends StatefulWidget {
  const BalanceScreen({super.key});

  @override
  State<BalanceScreen> createState() => _BalanceScreenState();
}

class _BalanceScreenState extends State<BalanceScreen> {
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadUsageData();
  }

  Future<void> _loadUsageData() async {
    setState(() {
      _isLoading = true;
    });

    try {
      await ErrorHandler.safeExecuteAsync(
        () async {
          final chatProvider = context.read<ChatProvider>();
          // Сбросить usageData, чтобы перезагрузить, если provisioning key установлен
          chatProvider.resetUsageData();
          if (mounted) {
            setState(() {});
          }
        },
        context: 'Balance screen data loading',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<Map<String, dynamic>> _getBalanceData(BuildContext context) async {
    final chatProvider = context.read<ChatProvider>();

    final openRouterData = await _getOpenRouterData(chatProvider);
    final vsegptData = await _getVsegptData(chatProvider);

    return {
      ...openRouterData,
      ...vsegptData,
    };
  }

  Future<Map<String, dynamic>> _getOpenRouterData(
      ChatProvider chatProvider) async {
    final provider = chatProvider.providers.firstWhere(
      (p) => p['base_url'].contains('openrouter.ai'),
      orElse: () => <String, dynamic>{},
    );

    if (provider.isEmpty) {
      return {
        'openrouter_balance': '\$0.00',
        'openrouter_total_tokens': 0,
        'openrouter_total_cost': 0.0,
        'openrouter_models': <Map<String, dynamic>>[],
        'openrouter_has_key': false,
        'openrouter_usage_success': false,
      };
    }

    final hasKey = provider['provisioning_key']?.isNotEmpty == true;
    String balance = '\$0.00';
    Map<String, dynamic>? usageData;
    bool usageSuccess = false;
    List<Map<String, dynamic>> models = [];

    if (hasKey) {
      usageData = await chatProvider.getUsageForProvider(provider);
      usageSuccess = usageData != null;
      balance = await chatProvider.getCurrentBalance();
    } else {
      balance = await chatProvider.getBalanceForProvider(provider);
    }

    if (usageData != null && hasKey) {
      models = _processApiModels(usageData);
    } else {
      final stats = await chatProvider.getProviderStats(provider['id']);
      models = (stats['models'] as List<Map<String, dynamic>>?)
              ?.where((model) => (model['total_tokens'] ?? 0) > 0)
              .toList() ??
          [];
    }

    final totalTokens = models.fold(
        0,
        (sum, model) =>
            sum + ((model['tokens'] ?? model['total_tokens'] ?? 0) as int));
    final totalCost = models.fold(0.0,
        (sum, model) => sum + (model['cost'] ?? model['total_cost'] ?? 0.0));

    return {
      'openrouter_balance': balance,
      'openrouter_total_tokens': totalTokens,
      'openrouter_total_cost': totalCost,
      'openrouter_models': models,
      'openrouter_has_key': hasKey,
      'openrouter_usage_success': usageSuccess,
    };
  }

  Future<Map<String, dynamic>> _getVsegptData(ChatProvider chatProvider) async {
    final provider = chatProvider.providers.firstWhere(
      (p) => p['base_url'].contains('vsegpt.ru'),
      orElse: () => <String, dynamic>{},
    );

    if (provider.isEmpty) {
      return {
        'vsegpt_balance': '0.00₽',
        'vsegpt_total_tokens': 0,
        'vsegpt_total_cost': 0.0,
        'vsegpt_models': <Map<String, dynamic>>[],
      };
    }

    final balance = await chatProvider.getBalanceForProvider(provider);
    final stats = await chatProvider.getProviderStats(provider['id']);
    final models = stats['models'] as List<Map<String, dynamic>>? ?? [];
    final totalTokens = stats['total_tokens'] as int? ?? 0;
    final totalCost =
        models.fold(0.0, (sum, model) => sum + (model['total_cost'] ?? 0.0));

    return {
      'vsegpt_balance': balance,
      'vsegpt_total_tokens': totalTokens,
      'vsegpt_total_cost': totalCost,
      'vsegpt_models': models,
    };
  }

  List<Map<String, dynamic>> _processApiModels(Map<String, dynamic> usageData) {
    final models = usageData['usage']?['models'] as Map<String, dynamic>? ?? {};
    return models.entries
        .map((entry) => {
              'id': entry.key,
              'name': entry.key,
              'tokens': entry.value['total_tokens'] ?? 0,
              'prompt_tokens': entry.value['prompt_tokens'] ?? 0,
              'completion_tokens': entry.value['completion_tokens'] ?? 0,
              'reasoning_tokens': entry.value['reasoning_tokens'] ?? 0,
              'cost': (entry.value['total_cost'] ?? 0.0).toDouble(),
            })
        .where((model) => (model['tokens'] ?? 0) > 0)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1E1E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF262626),
        title: const Text(
          'Баланс',
          style: TextStyle(color: Colors.white, fontSize: 18),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              final chatProvider = context.read<ChatProvider>();
              chatProvider.resetUsageData();
              setState(() {});
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : FutureBuilder<Map<String, dynamic>>(
              future: _getBalanceData(context),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Ошибка: ${snapshot.error}'),
                  );
                }
                final data = snapshot.data!;
                return ScrollConfiguration(
                  behavior: BalanceScrollBehavior(),
                  child: ListView(
                    padding: const EdgeInsets.all(16.0),
                    children: [
                      // OpenRouter Section
                      _buildProviderSection(
                        context,
                        'OpenRouter',
                        data['openrouter_balance'],
                        data['openrouter_total_tokens'],
                        data['openrouter_total_cost'],
                        data['openrouter_models'],
                        false,
                        data['openrouter_has_key'],
                        data['openrouter_usage_success'],
                      ),
                      const SizedBox(height: 24),
                      // VseGPT Section
                      _buildProviderSection(
                        context,
                        'VseGPT',
                        data['vsegpt_balance'],
                        data['vsegpt_total_tokens'],
                        data['vsegpt_total_cost'],
                        data['vsegpt_models'],
                        true,
                        false,
                        false,
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _buildProviderSection(
    BuildContext context,
    String providerName,
    String currentBalance,
    int totalTokens,
    double totalCost,
    List<Map<String, dynamic>> modelsUsage,
    bool isVseGPT,
    bool hasKey,
    bool usageSuccess,
  ) {
    return Card(
      color: const Color(0xFF333333),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              providerName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (providerName == 'OpenRouter') ...[
              const SizedBox(height: 8),
              Text(
                hasKey && usageSuccess
                    ? 'Используется статистика из личного кабинета'
                    : 'Provisioning Key не предоставлен. Используется локальная статистика',
                style: TextStyle(
                  color: hasKey && usageSuccess ? Colors.green : Colors.red,
                  fontSize: 14,
                ),
              ),
            ] else if (providerName == 'VseGPT') ...[
              const SizedBox(height: 8),
              const Text(
                'Для расчета используется локальная статистика',
                style: TextStyle(
                  color: Colors.red,
                  fontSize: 14,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Текущий баланс: $currentBalance',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Всего токенов использовано: $totalTokens',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 16,
              ),
            ),
            Text(
              'Стоимость всех сообщений: ${isVseGPT ? '${totalCost.toStringAsFixed(3)}₽' : '\$${totalCost.toStringAsFixed(3)}'}',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Статистика по моделям:',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            if (modelsUsage.isEmpty)
              const Text(
                'Нет данных об использовании',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 14,
                ),
              )
            else
              Column(
                children: modelsUsage.map((model) {
                  final totalTokens =
                      model['tokens'] ?? model['total_tokens'] ?? 0;
                  final totalCost = model['total_cost'] ?? 0.0;
                  final isFree = providerName == 'OpenRouter' &&
                      totalTokens > 0 &&
                      totalCost == 0.0;
                  final costText = isVseGPT
                      ? '${totalCost.toStringAsFixed(3)}₽'
                      : '\$${totalCost.toStringAsFixed(3)}';

                  return ListTile(
                    title: Text(
                      model['name'] ??
                          model['model_id'] ??
                          model['id'] ??
                          'Unknown',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text.rich(
                      TextSpan(
                        text:
                            'Токенов: ${model['tokens'] ?? model['total_tokens'] ?? 0}${isVseGPT ? ' (запрос: ${model['prompt_tokens'] ?? 0}, ответ: ${model['completion_tokens'] ?? 0})' : ' (запрос: ${model['prompt_tokens'] ?? 0}, ответ: ${model['completion_tokens'] ?? 0}, мысли: ${model['reasoning_tokens'] ?? 0})'}, Стоимость: $costText',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 12,
                        ),
                        children: isFree
                            ? [
                                TextSpan(
                                  text: ' (free)',
                                  style: const TextStyle(
                                    color: Colors.green,
                                    fontSize: 12,
                                  ),
                                ),
                              ]
                            : [],
                      ),
                    ),
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }
}
