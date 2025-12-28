// Импорт основных виджетов Flutter
import 'package:flutter/material.dart';
// Импорт пакета для работы с провайдерами состояния
import 'package:provider/provider.dart';
// Импорт провайдера чата
import '../providers/chat_provider.dart';
// Импорт UI утилит
import '../utils/ui_utils.dart';
// Импорт кастомного TextField
import '../widgets/form_text_field.dart';

// Экран настройки провайдеров
class ProvidersScreen extends StatefulWidget {
  const ProvidersScreen({super.key});

  @override
  State<ProvidersScreen> createState() => _ProvidersScreenState();
}

class _ProvidersScreenState extends State<ProvidersScreen> {
  // Флаг, показывать ли форму
  bool _showForm = false;
  // Флаг, редактирование ли
  bool _isEditing = false;
  // Текущий редактируемый провайдер
  Map<String, dynamic>? _editingProvider;
  // Контроллеры для полей формы
  final _nameController = TextEditingController();
  final _baseUrlController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _provisioningKeyController = TextEditingController();
  // Флаг видимости API ключа
  bool _apiKeyVisible = false;
  // Флаг видимости provisioning ключа
  bool _provisioningKeyVisible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.read<ChatProvider>().providers.isEmpty) {
        _showAddForm();
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    _provisioningKeyController.dispose();
    super.dispose();
  }

  // Метод показа формы для добавления
  void _showAddForm() {
    setState(() {
      _showForm = true;
      _isEditing = false;
      _editingProvider = null;
      _nameController.clear();
      _baseUrlController.clear();
      _apiKeyController.clear();
      _provisioningKeyController.clear();
      _apiKeyVisible = false;
      _provisioningKeyVisible = false;
    });
  }

  // Метод показа формы для редактирования
  void _showEditForm(Map<String, dynamic> provider) {
    setState(() {
      _showForm = true;
      _isEditing = true;
      _editingProvider = provider;
      _nameController.text = provider['name'] ?? '';
      _baseUrlController.text = provider['base_url'] ?? '';
      _apiKeyController.text = provider['api_key'] ?? '';
      _provisioningKeyController.text = provider['provisioning_key'] ?? '';
      _apiKeyVisible = false;
      _provisioningKeyVisible = false;
    });
  }

  // Метод скрытия формы
  void _hideForm() {
    setState(() {
      _showForm = false;
      _isEditing = false;
      _editingProvider = null;
      _nameController.clear();
      _baseUrlController.clear();
      _apiKeyController.clear();
      _provisioningKeyController.clear();
    });
  }

  // Метод сохранения провайдера
  Future<void> _saveProvider() async {
    final navigator = Navigator.of(context);
    final chatProvider = context.read<ChatProvider>();
    final provider = {
      'name': _nameController.text.trim(),
      'base_url': _baseUrlController.text.trim(),
      'api_key': _apiKeyController.text.trim(),
      'provisioning_key': _provisioningKeyController.text.trim(),
    };

    final wasEmpty = chatProvider.providers.isEmpty;

    bool success;
    if (_isEditing && _editingProvider != null) {
      success =
          await chatProvider.updateProvider(_editingProvider!['id'], provider);
    } else {
      success = await chatProvider.saveProvider(provider);
    }

    if (success) {
      UiUtils.showSuccessSnackBar(context, 'Провайдер сохранен');
      if (wasEmpty && chatProvider.providers.isNotEmpty) {
        // Первый провайдер добавлен, вернуться на главный экран
        navigator.pop();
      } else {
        _hideForm();
      }
    } else {
      UiUtils.showErrorSnackBar(context, 'Ошибка сохранения провайдера');
    }
  }

  // Метод выбора провайдера
  void _selectProvider(Map<String, dynamic>? provider) {
    if (provider != null) {
      context.read<ChatProvider>().setCurrentProvider(provider);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1E1E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF262626),
        title: const Text(
          'Настройка провайдера',
          style: TextStyle(color: Colors.white),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Consumer<ChatProvider>(
            builder: (context, chatProvider, child) {
              final providers = chatProvider.providers;
              final currentProvider = chatProvider.currentProvider;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Выбор провайдера
                  if (!_showForm) ...[
                    const Text(
                      'Текущий провайдер:',
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    if (providers.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF333333),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Добавьте провайдера...',
                          style: TextStyle(color: Colors.white54, fontSize: 16),
                        ),
                      )
                    else
                      IntrinsicWidth(
                        child: PopupMenuButton<Map<String, dynamic>>(
                          onSelected: _selectProvider,
                          itemBuilder: (BuildContext context) {
                            return providers.map((provider) {
                              return PopupMenuItem<Map<String, dynamic>>(
                                value: provider,
                                child: Text(
                                  provider['name'] ?? '',
                                  style: const TextStyle(color: Colors.white),
                                ),
                              );
                            }).toList();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF333333),
                              border: Border.all(color: Colors.white54),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  currentProvider?['name'] ??
                                      'Выберите провайдер',
                                  style: const TextStyle(color: Colors.white),
                                ),
                                const Icon(
                                  Icons.arrow_drop_down,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    if (providers.isNotEmpty && currentProvider != null) ...[
                      ElevatedButton(
                        onPressed: () => _showEditForm(currentProvider),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF96730C),
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Изменить'),
                      ),
                      const SizedBox(height: 8),
                    ],
                    ElevatedButton(
                      onPressed: _showAddForm,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF555555),
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Добавить'),
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: providers.isNotEmpty && currentProvider != null
                          ? () async {
                              final chatProvider = context.read<ChatProvider>();
                              final success = await chatProvider
                                  .deleteProvider(currentProvider['id']);
                              if (success) {
                                UiUtils.showSuccessSnackBar(
                                    context, 'Провайдер удален');
                              } else {
                                UiUtils.showErrorSnackBar(
                                    context, 'Ошибка удаления провайдера');
                              }
                            }
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            providers.isNotEmpty && currentProvider != null
                                ? Colors.red
                                : const Color(0xFF333333),
                        foregroundColor:
                            providers.isNotEmpty && currentProvider != null
                                ? Colors.white
                                : Colors.white54,
                      ),
                      child: const Text('Удалить'),
                    ),
                  ],
                  // Форма редактирования
                  if (_showForm) ...[
                    const Text(
                      'Настройки провайдера:',
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                    const SizedBox(height: 16),
                    FormTextField(
                      controller: _nameController,
                      label: 'Название провайдера',
                      hintText: 'OpenRouter',
                    ),
                    const SizedBox(height: 16),
                    FormTextField(
                      controller: _baseUrlController,
                      label: 'Адрес провайдера',
                      hintText: 'https://openrouter.ai/api/v1',
                    ),
                    const SizedBox(height: 16),
                    FormTextField(
                      controller: _apiKeyController,
                      label: 'API ключ',
                      hintText: 'sk-...',
                      obscureText: !_apiKeyVisible,
                      showVisibilityToggle: true,
                      onVisibilityToggle: () {
                        setState(() {
                          _apiKeyVisible = !_apiKeyVisible;
                        });
                      },
                    ),
                    const SizedBox(height: 16),
                    FormTextField(
                      controller: _provisioningKeyController,
                      label:
                          'Provisioning key (опционально, только для OpenRouter)',
                      hintText: 'для запроса статистики использования',
                      obscureText: !_provisioningKeyVisible,
                      showVisibilityToggle: true,
                      onVisibilityToggle: () {
                        setState(() {
                          _provisioningKeyVisible = !_provisioningKeyVisible;
                        });
                      },
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _saveProvider,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Сохранить'),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _hideForm,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF555555),
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Отмена'),
                          ),
                        ),
                      ],
                    ),
                    if (_isEditing) ...[
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () async {
                          if (_editingProvider != null) {
                            final chatProvider = context.read<ChatProvider>();
                            final success = await chatProvider
                                .deleteProvider(_editingProvider!['id']);
                            if (success) {
                              _hideForm();
                              UiUtils.showSuccessSnackBar(
                                  context, 'Провайдер удален');
                            } else {
                              UiUtils.showErrorSnackBar(
                                  context, 'Ошибка удаления провайдера');
                            }
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Удалить'),
                      ),
                    ],
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
