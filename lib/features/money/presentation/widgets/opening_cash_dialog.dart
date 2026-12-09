import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utilities/money_formatter.dart';
import '../../../../core/widgets/amount_input_field.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../../shared/providers/database_provider.dart';

class OpeningCashDialog extends ConsumerStatefulWidget {
  const OpeningCashDialog({super.key});

  static Future<bool?> show(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (_) => const OpeningCashDialog(),
    );
  }

  @override
  ConsumerState<OpeningCashDialog> createState() => _OpeningCashDialogState();
}

class _OpeningCashDialogState extends ConsumerState<OpeningCashDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  int? _accountId;
  bool _saving = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final paise = MoneyFormatter.parseRupeesToPaise(_amountCtrl.text)!;
    setState(() => _saving = true);
    try {
      await ref
          .read(accountingRepositoryProvider)
          .setOpeningCashBalance(amountPaise: paise, accountId: _accountId);
      invalidateLedger(ref);
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(cashAccountsProvider).valueOrNull ?? [];

    return AlertDialog(
      title: const Text('Add Opening Cash'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter the cash you currently have in hand or bank. This sets your cash balance without counting as farm profit.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              AmountInputField(
                controller: _amountCtrl,
                label: 'Opening Cash (₹) *',
              ),
              if (accounts.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  value: _accountId ?? accounts.first.id,
                  decoration: const InputDecoration(labelText: 'Account'),
                  items: accounts
                      .map(
                        (a) =>
                            DropdownMenuItem(value: a.id, child: Text(a.name)),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _accountId = v),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: const Text('Save Cash'),
        ),
      ],
    );
  }
}
