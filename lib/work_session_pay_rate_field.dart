import 'package:flutter/material.dart';

class WorkSessionPayRateField extends StatelessWidget {
  const WorkSessionPayRateField({
    super.key,
    required this.controller,
    required this.isEditable,
    required this.onChanged,
    this.errorText,
  });

  final TextEditingController controller;
  final bool isEditable;
  final ValueChanged<String> onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      readOnly: !isEditable,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: 'Pay rate',
        border: const OutlineInputBorder(),
        errorText: errorText,
      ),
      onChanged: isEditable ? onChanged : null,
    );
  }
}
