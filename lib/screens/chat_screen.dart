// Импорт основных виджетов Flutter
import 'package:flutter/material.dart';
// Импорт для работы с системными сервисами (буфер обмена)
import 'package:flutter/services.dart';
// Импорт обработчика ошибок
import '../utils/error_handler.dart';

// Импорт для PointerDeviceKind
import 'dart:ui';
// Импорт для работы с провайдерами состояния
import 'package:provider/provider.dart';
// Импорт для работы со шрифтами Google
import 'package:google_fonts/google_fonts.dart';
// Импорт провайдера чата
import '../providers/chat_provider.dart';
// Импорт модели сообщения
import '../models/message.dart';
// Импорт экрана настройки провайдеров
import 'providers_screen.dart';
// Импорт экрана аналитики
import 'analytics_screen.dart';
// Импорт экрана баланса
import 'balance_screen.dart';

// Виджет для обработки ошибок в UI
class ErrorBoundary extends StatelessWidget {
  final Widget child;

  const ErrorBoundary({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ErrorHandler.safeExecute(
      () => child,
      context: 'UI Error Boundary',
      fallbackValue: Container(
        padding: const EdgeInsets.all(12),
        color: Colors.red,
        child: const Text(
          'Произошла ошибка в интерфейсе',
          style: TextStyle(color: Colors.white, fontSize: 12),
        ),
      ),
    );
  }
}

// Виджет для отображения отдельного сообщения в чате
class _MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final List<ChatMessage> messages;
  final int index;

  const _MessageBubble({
    required this.message,
    required this.messages,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: message.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment:
            message.isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.75,
            ),
            margin: const EdgeInsets.symmetric(vertical: 6.0),
            padding: const EdgeInsets.all(10.0),
            decoration: BoxDecoration(
              color: message.isUser
                  ? const Color(0xFF1A73E8)
                  : const Color(0xFF424242),
              borderRadius: BorderRadius.circular(16),
            ),
            child: SelectableText(
              message.cleanContent,
              style: GoogleFonts.roboto(
                color: Colors.white,
                fontSize: 13,
                locale: const Locale('ru', 'RU'),
              ),
            ),
          ),
          if (message.tokens != null || message.cost != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.tokens != null)
                    Text(
                      'Токенов: ${message.tokens}',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                      ),
                    ),
                  if (message.tokens != null && message.cost != null)
                    const SizedBox(width: 8),
                  if (message.cost != null)
                    Consumer<ChatProvider>(
                      builder: (context, chatProvider, child) {
                        final isVsetgpt =
                            chatProvider.baseUrl?.contains('vsetgpt.ru') ==
                                true;
                        return Text(
                          message.cost! < 0.001
                              ? isVsetgpt
                                  ? 'Стоимость: <0.001₽'
                                  : 'Стоимость: <\$0.001'
                              : isVsetgpt
                                  ? 'Стоимость: ${message.cost!.toStringAsFixed(3)}₽'
                                  : 'Стоимость: \$${message.cost!.toStringAsFixed(3)}',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                          ),
                        );
                      },
                    ),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 16),
                    color: Colors.white54,
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(
                      minWidth: 24,
                      minHeight: 24,
                    ),
                    onPressed: () {
                      final textToCopy = message.isUser
                          ? message.cleanContent
                          : '${messages[index - 1].cleanContent}\n\n${message.cleanContent}';
                      Clipboard.setData(ClipboardData(text: textToCopy));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Текст скопирован',
                              style: TextStyle(fontSize: 12)),
                          backgroundColor: Colors.green,
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                    tooltip: 'Копировать текст',
                  ),
                  const Spacer()
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// Виджет для ввода сообщений
class _MessageInput extends StatefulWidget {
  final void Function(String) onSubmitted;

  const _MessageInput({required this.onSubmitted});

  @override
  _MessageInputState createState() => _MessageInputState();
}

// Состояние виджета ввода сообщений
class _MessageInputState extends State<_MessageInput> {
  // Контроллер для управления текстовым полем
  final _controller = TextEditingController();
  // Фокус для обработки клавиш
  final _focusNode = FocusNode();
  // Флаг, указывающий, вводится ли сейчас сообщение
  bool _isComposing = false;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleSubmitted(String text) {
    _controller.clear();
    setState(() {
      _isComposing = false;
    });
    widget.onSubmitted(text);
  }

  // Обработчик клавиш для Enter и Shift+Enter
  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.enter) {
        // Если Shift зажат - добавляем перенос строки
        if (HardwareKeyboard.instance.isShiftPressed) {
          final currentText = _controller.text;
          final selection = _controller.selection;
          final newText =
              '${currentText.substring(0, selection.start)}\n${currentText.substring(selection.end)}';
          _controller.text = newText;
          _controller.selection = TextSelection.collapsed(
            offset: selection.start + 1,
          );
          return KeyEventResult.handled;
        } else {
          // Обычный Enter - отправляем сообщение
          if (_isComposing) {
            _handleSubmitted(_controller.text);
            return KeyEventResult.handled;
          }
        }
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 6.0),
      decoration: BoxDecoration(
        color: const Color(0xFF333333),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Focus(
              focusNode: _focusNode,
              onKeyEvent: _handleKeyEvent,
              child: TextField(
                controller: _controller,
                maxLines: null, // Разрешить многострочный ввод
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.send,
                onChanged: (String text) {
                  setState(() {
                    _isComposing = text.trim().isNotEmpty;
                  });
                },
                decoration: const InputDecoration(
                  hintText: 'Введите сообщение...',
                  hintStyle: TextStyle(color: Colors.white54, fontSize: 13),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12.0,
                    vertical: 8.0,
                  ),
                ),
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.send, size: 20),
            color: _isComposing ? Colors.blue : Colors.grey,
            onPressed:
                _isComposing ? () => _handleSubmitted(_controller.text) : null,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(
              minWidth: 40,
              minHeight: 40,
            ),
          ),
        ],
      ),
    );
  }
}

// Кастомная физика прокрутки с увеличенной скоростью и ограничением в пределах контента
class CustomScrollPhysics extends ClampingScrollPhysics {
  const CustomScrollPhysics({super.parent});

  @override
  CustomScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return CustomScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  Simulation? createBallisticSimulation(
      ScrollMetrics position, double velocity) {
    if (velocity.abs() < 50.0) return null;
    // Увеличиваем скорость прокрутки для более динамичного эффекта
    return ClampingScrollSimulation(
      position: position.pixels,
      velocity: velocity * 1.5, // коэффициент скорости
      friction: 0.015,
    );
  }
}

// Кастомное поведение прокрутки для включения drag на desktop
class CustomScrollBehavior extends ScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const CustomScrollPhysics();
  }

  @override
  Widget buildScrollbar(
      BuildContext context, Widget child, ScrollableDetails details) {
    // Отключаем системный scrollbar, оставляем только наш кастомный
    return child;
  }
}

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

// Виджет для выбора модели с поиском
class ModelSelector extends StatefulWidget {
  const ModelSelector({super.key});

  @override
  State<ModelSelector> createState() => _ModelSelectorState();
}

class _ModelSelectorState extends State<ModelSelector> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _showModelSelectionDialog(BuildContext context) {
    // Получаем провайдер для проверки наличия запомненных моделей
    final chatProvider = Provider.of<ChatProvider>(context, listen: false);
    // По умолчанию показываем только запомненные модели, если они есть
    bool showOnlyBookmarked = chatProvider.bookmarkedModelIds.isNotEmpty;

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF333333),
              title: const Text(
                'Выберите модель',
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
              content: SizedBox(
                width: double.maxFinite,
                height: 400,
                child: Column(
                  children: [
                    TextField(
                      controller: _searchController,
                      onChanged: (value) {
                        setState(() {
                          _searchQuery = value.toLowerCase();
                        });
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (_scrollController.hasClients &&
                              _scrollController.offset >
                                  _scrollController.position.maxScrollExtent) {
                            _scrollController.animateTo(
                              _scrollController.position.maxScrollExtent,
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOut,
                            );
                          }
                        });
                      },
                      decoration: const InputDecoration(
                        hintText: 'Поиск модели...',
                        hintStyle:
                            TextStyle(color: Colors.white54, fontSize: 14),
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                    const SizedBox(height: 10),
                    // Кнопка переключения фильтра закладок
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          setState(() {
                            showOnlyBookmarked = !showOnlyBookmarked;
                          });
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: showOnlyBookmarked
                              ? const Color(0xFF96730C)
                              : const Color(0xFF555555),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                        child: Text(
                          showOnlyBookmarked
                              ? 'Показать все модели'
                              : 'Показать только запомненные',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: Stack(
                        children: [
                          Consumer<ChatProvider>(
                            builder: (context, chatProvider, child) {
                              final allModels = showOnlyBookmarked
                                  ? chatProvider.getBookmarkedModels()
                                  : chatProvider.availableModels;

                              final filteredModels = allModels
                                  .where((model) => (model['name'] ?? '')
                                      .toLowerCase()
                                      .contains(_searchQuery))
                                  .toList();

                              return Scrollbar(
                                controller: _scrollController,
                                thickness: 12,
                                radius: const Radius.circular(8),
                                child: ScrollConfiguration(
                                  behavior: CustomScrollBehavior(),
                                  child: ListView.builder(
                                    controller: _scrollController,
                                    itemCount: filteredModels.length,
                                    itemBuilder: (context, index) {
                                      final model = filteredModels[index];
                                      final isSelected = model['id'] ==
                                          chatProvider.currentModel;
                                      final isBookmarked = chatProvider
                                          .isBookmarked(model['id']);

                                      return ListTile(
                                        leading: IconButton(
                                          icon: Icon(
                                            isBookmarked
                                                ? Icons.star
                                                : Icons.star_border,
                                            color: isBookmarked
                                                ? const Color(0xFF96730C)
                                                : Colors.white54,
                                            size: 20,
                                          ),
                                          onPressed: () async {
                                            await chatProvider
                                                .toggleBookmark(model['id']);
                                          },
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(
                                            minWidth: 24,
                                            minHeight: 24,
                                          ),
                                        ),
                                        title: Text(
                                          model['name'] ?? '',
                                          style: TextStyle(
                                            color: isSelected
                                                ? Colors.blue
                                                : Colors.white,
                                            fontSize: 14,
                                          ),
                                        ),
                                        subtitle: Row(
                                          children: [
                                            const Icon(Icons.arrow_upward,
                                                size: 12,
                                                color: Colors.white54),
                                            Text(
                                              chatProvider.formatPricing(
                                                  double.tryParse(
                                                          model['pricing']
                                                              ?['prompt']) ??
                                                      0.0),
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.white54),
                                            ),
                                            const SizedBox(width: 8),
                                            const Icon(Icons.arrow_downward,
                                                size: 12,
                                                color: Colors.white54),
                                            Text(
                                              chatProvider.formatPricing(double
                                                      .tryParse(model['pricing']
                                                          ?['completion']) ??
                                                  0.0),
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.white54),
                                            ),
                                            const SizedBox(width: 8),
                                            const Icon(Icons.memory,
                                                size: 12,
                                                color: Colors.white54),
                                            Text(
                                              ' ${model['context_length'] ?? '0'}',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.white54),
                                            ),
                                          ],
                                        ),
                                        onTap: () async {
                                          await chatProvider
                                              .setCurrentModel(model['id']);
                                          if (context.mounted) {
                                            Navigator.of(context).pop();
                                          }
                                          _searchController.clear();
                                          this.setState(() {
                                            _searchQuery = '';
                                          });
                                        },
                                      );
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                          Positioned(
                            right: 16,
                            top: 0,
                            bottom: 0,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                ElevatedButton(
                                  onPressed: () {
                                    final current = _scrollController.offset;
                                    final pageHeight = _scrollController
                                        .position.viewportDimension;
                                    final newOffset = (current - pageHeight)
                                        .clamp(
                                            0.0,
                                            _scrollController
                                                .position.maxScrollExtent);
                                    _scrollController.animateTo(
                                      newOffset,
                                      duration:
                                          const Duration(milliseconds: 300),
                                      curve: Curves.easeInOut,
                                    );
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF555555),
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(40, 40),
                                    shape: const CircleBorder(),
                                  ),
                                  child: const Icon(Icons.keyboard_arrow_up,
                                      size: 20),
                                ),
                                const SizedBox(height: 120),
                                ElevatedButton(
                                  onPressed: () {
                                    final current = _scrollController.offset;
                                    final pageHeight = _scrollController
                                        .position.viewportDimension;
                                    final newOffset = (current + pageHeight)
                                        .clamp(
                                            0.0,
                                            _scrollController
                                                .position.maxScrollExtent);
                                    _scrollController.animateTo(
                                      newOffset,
                                      duration:
                                          const Duration(milliseconds: 300),
                                      curve: Curves.easeInOut,
                                    );
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF555555),
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(40, 40),
                                    shape: const CircleBorder(),
                                  ),
                                  child: const Icon(Icons.keyboard_arrow_down,
                                      size: 20),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    _searchController.clear();
                    this.setState(() {
                      _searchQuery = '';
                    });
                  },
                  child: const Text('Закрыть',
                      style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ChatProvider>(
      builder: (context, chatProvider, child) {
        final currentModelName = chatProvider.availableModels.firstWhere(
          (model) => model['id'] == chatProvider.currentModel,
          orElse: () => <String, Object>{'name': 'Выберите модель'},
        )['name'];
        return SizedBox(
          width: MediaQuery.of(context).size.width * 0.6,
          child: ElevatedButton(
            onPressed: () => _showModelSelectionDialog(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF333333),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              textStyle: const TextStyle(fontSize: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    currentModelName ?? 'Выберите модель',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                if (chatProvider.currentModel != null)
                  IconButton(
                    icon: Icon(
                      chatProvider.isBookmarked(chatProvider.currentModel!)
                          ? Icons.star
                          : Icons.star_border,
                      color:
                          chatProvider.isBookmarked(chatProvider.currentModel!)
                              ? const Color(0xFF96730C)
                              : Colors.white54,
                      size: 16,
                    ),
                    onPressed: () {
                      chatProvider.toggleBookmark(chatProvider.currentModel!);
                    },
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 24,
                      minHeight: 24,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// Основной экран чата
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  // ScrollController для автоматической прокрутки к последнему сообщению
  final ScrollController _messagesScrollController = ScrollController();
  // Флаг видимости drawer
  bool _isDrawerOpen = false;
  // GlobalKey для определения позиции AppBar
  final GlobalKey _appBarKey = GlobalKey();
  // Высота AppBar (будет рассчитана после рендеринга)
  double _appBarHeight = kToolbarHeight;

  // Вычисляем оптимальную ширину drawer на основе текста
  double _calculateDrawerWidth(BuildContext context) {
    const double minWidth = 200.0; // Минимальная ширина
    const double maxWidth = 300.0; // Максимальная ширина
    const double padding = 32.0; // Отступы слева и справа

    // Список текстов в drawer
    final texts = [
      'Баланс',
      'Аналитика',
      'Экспорт истории',
      'Очистить историю модели',
      'Очистить всю историю',
      'Настройка',
      'Скачать логи',
    ];

    // Находим максимальную ширину текста
    double maxTextWidth = 0.0;
    for (final text in texts) {
      final textPainter = TextPainter(
        text: TextSpan(
          text: text,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.normal),
        ),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();
      maxTextWidth =
          maxTextWidth > textPainter.width ? maxTextWidth : textPainter.width;
    }

    // Добавляем ширину иконки и отступов
    final calculatedWidth = maxTextWidth +
        72.0 +
        padding; // 24 (иконка) + 24 (отступ) + 24 (дополнительно) + padding

    // Ограничиваем ширину в допустимых пределах
    return calculatedWidth.clamp(minWidth, maxWidth);
  }

  @override
  void dispose() {
    _messagesScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ErrorBoundary(
      child: Consumer<ChatProvider>(
        builder: (context, chatProvider, child) {
          if (chatProvider.providers.isEmpty) {
            return Scaffold(
              backgroundColor: const Color(0xFF1E1E1E),
              body: SafeArea(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'Для использования необходимо добавить провайдера',
                        style: TextStyle(color: Colors.white, fontSize: 18),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (context) => const ProvidersScreen(),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 12),
                        ),
                        child: const Text('Добавить',
                            style: TextStyle(fontSize: 16)),
                      ),
                    ],
                  ),
                ),
              ),
            );
          } else {
            // Используем LayoutBuilder для точного расчета позиции drawer
            return LayoutBuilder(
              builder: (context, constraints) {
                // Рассчитываем позицию drawer после рендеринга
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  final RenderBox? appBarBox = _appBarKey.currentContext
                      ?.findRenderObject() as RenderBox?;
                  if (appBarBox != null) {
                    final appBarPosition = appBarBox.localToGlobal(Offset.zero);
                    final appBarBottom =
                        appBarPosition.dy + appBarBox.size.height;
                    if (_appBarHeight != appBarBottom) {
                      setState(() => _appBarHeight = appBarBottom);
                    }
                  }
                });

                return Stack(
                  children: [
                    Scaffold(
                      backgroundColor: const Color(0xFF1E1E1E),
                      appBar: AppBar(
                        key:
                            _appBarKey, // Добавляем key для определения позиции
                        backgroundColor: const Color(0xFF262626),
                        toolbarHeight: 48,
                        title: Builder(
                            builder: (context) => _buildAppBarContent(context)),
                      ),
                      body: SafeArea(
                        child: GestureDetector(
                          onTap: () {
                            // Снимаем фокус с текстового поля при тапе на любом месте экрана
                            FocusScope.of(context).unfocus();
                          },
                          child: Column(
                            children: [
                              Expanded(
                                child: _buildMessagesList(),
                              ),
                              _buildInputArea(context),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Animated positioned drawer that starts below the appbar
                    AnimatedPositioned(
                      duration: const Duration(
                          milliseconds: 300), // Animation duration
                      curve: Curves.easeInOut, // Animation curve
                      top:
                          _appBarHeight, // Используем рассчитанную позицию AppBar
                      left: _isDrawerOpen
                          ? 0
                          : -_calculateDrawerWidth(
                              context), // Animate from left
                      bottom: 0,
                      width: _calculateDrawerWidth(
                          context), // Use calculated width based on text
                      child: GestureDetector(
                        onTap: () => setState(() =>
                            _isDrawerOpen = false), // Close on tap outside
                        child: Container(
                          color: Colors.black.withValues(
                              alpha: _isDrawerOpen
                                  ? 0.5
                                  : 0.0), // Animate overlay opacity
                          child: _buildDrawerContent(context),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          }
        },
      ),
    );
  }

  // Построение содержимого верхней панели приложения
  Widget _buildAppBarContent(BuildContext context) {
    return Row(
      children: [
        // Кнопка открытия drawer (меню)
        IconButton(
          icon: const Icon(Icons.menu, color: Colors.white),
          onPressed: () {
            // Снимаем фокус с поля ввода перед открытием drawer
            FocusScope.of(context).unfocus();
            setState(() => _isDrawerOpen = !_isDrawerOpen);
          },
          tooltip: 'Меню',
        ),
        const SizedBox(width: 8),
        const ModelSelector(),
        const Spacer(),
        _buildBalanceDisplay(context),
      ],
    );
  }

  // Отображение текущего баланса пользователя
  Widget _buildBalanceDisplay(BuildContext context) {
    return Consumer<ChatProvider>(
      builder: (context, chatProvider, child) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3.0),
          child: Row(
            children: [
              Icon(Icons.credit_card, size: 12, color: Colors.white70),
              const SizedBox(width: 4),
              Text(
                chatProvider.balance,
                style: const TextStyle(
                  color: Color(0xFF33CC33),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Построение содержимого drawer для кастомного позиционирования
  Widget _buildDrawerContent(BuildContext context) {
    return Material(
      // Оборачиваем в Material для поддержки Material widgets
      color: const Color(0xFF333333),
      child: GestureDetector(
        onHorizontalDragEnd: (details) {
          // Закрываем drawer при свайпе влево (отрицательная скорость)
          if (details.primaryVelocity != null &&
              details.primaryVelocity! < -300) {
            setState(() => _isDrawerOpen = false);
          }
        },
        child: ListView(
          padding: EdgeInsets
              .zero, // Без отступа, так как позиционируется ниже AppBar
          children: [
            ListTile(
              leading:
                  const Icon(Icons.account_balance_wallet, color: Colors.white),
              title: const Text('Баланс',
                  style: TextStyle(color: Colors.white, fontSize: 14)),
              onTap: () {
                // Закрываем drawer и переходим к экрану баланса
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const BalanceScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.analytics, color: Colors.white),
              title: const Text('Аналитика',
                  style: TextStyle(color: Colors.white, fontSize: 14)),
              onTap: () {
                // Закрываем drawer и переходим к экрану аналитики
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const AnalyticsScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.save, color: Colors.white),
              title: const Text('Экспорт истории',
                  style: TextStyle(color: Colors.white, fontSize: 14)),
              onTap: () async {
                final path =
                    await context.read<ChatProvider>().exportMessagesAsJson();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('История сохранена в: $path',
                          style: const TextStyle(fontSize: 12)),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_forever, color: Colors.white),
              title: const Text('Очистить историю модели',
                  style: TextStyle(color: Colors.white, fontSize: 14)),
              onTap: () {
                _showClearHistoryForModelDialog(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.white),
              title: const Text('Очистить всю историю',
                  style: TextStyle(color: Colors.white, fontSize: 14)),
              onTap: () {
                _showClearHistoryDialog(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings, color: Colors.white),
              title: const Text('Настройка',
                  style: TextStyle(color: Colors.white, fontSize: 14)),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const ProvidersScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.download, color: Colors.white),
              title: const Text('Скачать логи',
                  style: TextStyle(color: Colors.white, fontSize: 14)),
              onTap: () async {
                final path = await context.read<ChatProvider>().exportLogs();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Логи сохранены в: $path',
                          style: const TextStyle(fontSize: 12)),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

// Построение списка сообщений чата
  Widget _buildMessagesList() {
    return Consumer<ChatProvider>(
      builder: (context, chatProvider, child) {
        // Автоматическая прокрутка к последнему сообщению при добавлении
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_messagesScrollController.hasClients) {
            _messagesScrollController.animateTo(
              _messagesScrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
            );
          }
        });

        return ScrollConfiguration(
          behavior: CustomScrollBehavior(),
          child: ListView.builder(
            controller: _messagesScrollController,
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
            reverse: false,
            itemCount: chatProvider.messages.length,
            itemBuilder: (context, index) {
              final message = chatProvider.messages[index];
              return _MessageBubble(
                message: message,
                messages: chatProvider.messages,
                index: index,
              );
            },
          ),
        );
      },
    );
  }

  // Построение области ввода сообщений
  Widget _buildInputArea(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 4.0),
      color: const Color(0xFF262626),
      child: Row(
        children: [
          Expanded(
            child: _MessageInput(
              onSubmitted: (String text) {
                if (text.trim().isNotEmpty) {
                  context.read<ChatProvider>().sendMessage(text);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  // Отображение диалога выбора типа очистки истории
  void _showClearHistoryDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF333333),
          title: const Text(
            'Выберите тип очистки',
            style: TextStyle(color: Colors.white, fontSize: 14),
          ),
          content: const Text(
            'Очистить только историю сообщений или удалить все данные об использовании (включая историю чата и использованные токены)?',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Отмена', style: TextStyle(fontSize: 12)),
            ),
            TextButton(
              onPressed: () {
                context.read<ChatProvider>().clearMessagesOnly();
                Navigator.of(context).pop();
              },
              child: const Text(
                'Только сообщения',
                style: TextStyle(color: Colors.orange, fontSize: 12),
              ),
            ),
            TextButton(
              onPressed: () {
                context.read<ChatProvider>().clearAllUsageData();
                Navigator.of(context).pop();
              },
              child: const Text(
                'Все данные',
                style: TextStyle(color: Colors.red, fontSize: 12),
              ),
            ),
          ],
        );
      },
    );
  }

  // Отображение диалога подтверждения очистки истории для текущей модели
  void _showClearHistoryForModelDialog(BuildContext context) {
    final chatProvider = context.read<ChatProvider>();
    final currentModel = chatProvider.currentModel;
    final currentModelName = chatProvider.availableModels.firstWhere(
      (model) => model['id'] == currentModel,
      orElse: () => <String, Object>{'name': 'неизвестная модель'},
    )['name'];

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF333333),
          title: const Text(
            'Очистить историю текущей модели',
            style: TextStyle(color: Colors.white, fontSize: 14),
          ),
          content: Text(
            'Вы уверены, что хотите очистить историю для модели "$currentModelName"? Это действие нельзя отменить.',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Отмена', style: TextStyle(fontSize: 12)),
            ),
            TextButton(
              onPressed: () {
                chatProvider.clearHistoryForCurrentModel();
                Navigator.of(context).pop();
              },
              child: const Text(
                'Очистить',
                style: TextStyle(color: Colors.red, fontSize: 12),
              ),
            ),
          ],
        );
      },
    );
  }
}
