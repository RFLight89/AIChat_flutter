import 'package:flutter/material.dart';

/// Универсальный виджет для выбора из списка с выпадающим меню
class SelectorDropdown<T> extends StatelessWidget {
  final String label;
  final T? selectedValue;
  final String Function(T) displayText;
  final String placeholder;
  final List<T> items;
  final ValueChanged<T> onSelected;

  const SelectorDropdown({
    super.key,
    required this.label,
    required this.selectedValue,
    required this.displayText,
    required this.placeholder,
    required this.items,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
              color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        IntrinsicWidth(
          child: PopupMenuButton<T>(
            onSelected: onSelected,
            itemBuilder: (BuildContext context) {
              return items.map((item) {
                return PopupMenuItem<T>(
                  value: item,
                  child: Text(
                    displayText(item),
                    style: const TextStyle(color: Colors.white),
                  ),
                );
              }).toList();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF333333),
                border: Border.all(color: Colors.white54),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    selectedValue != null
                        ? displayText(selectedValue!)
                        : placeholder,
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
      ],
    );
  }
}
