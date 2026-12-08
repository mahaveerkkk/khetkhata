import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utilities/money_formatter.dart';

class AmountInputField extends StatelessWidget {
  const AmountInputField({
    super.key,
    required this.controller,
    this.label = 'Amount (₹)',
    this.hint = '0',
    this.allowZero = false,
    this.validator,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final bool allowZero;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
      ],
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: '₹ ',
      ),
      onChanged: onChanged,
      validator:
          validator ??
          (value) {
            final paise = MoneyFormatter.parseRupeesToPaise(value ?? '');
            if (paise == null) return 'Enter a valid amount';
            if (!allowZero && paise <= 0)
              return 'Amount must be greater than 0';
            return null;
          },
    );
  }
}
