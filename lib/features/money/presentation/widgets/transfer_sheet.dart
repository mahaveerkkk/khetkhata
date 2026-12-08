import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utilities/date_formatter.dart';
import '../../../../core/utilities/money_formatter.dart';
import '../../../../core/widgets/amount_input_field.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../../shared/providers/database_provider.dart';

class TransferSheet extends ConsumerStatefulWidget {
  const TransferSheet({super.key});

  static Future<bool?> show(BuildContext context) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const TransferSheet(),
    );
  }

  @override
  ConsumerState<TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends ConsumerState<TransferSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  int? _fromId;
  int? _toId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final accounts = ref.read(cashAccountsProvider).valueOrNull ?? [];
    if (accounts.length < 2) {
      setState(
        () => _error = 'Add at least 2 accounts to transfer between them.',
      );
      return;
    }

    final from = _fromId ?? accounts.first.id;
    final to = _toId ?? accounts[1].id;
    final paise = MoneyFormatter.parseRupeesToPaise(_amountCtrl.text)!;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref
          .read(accountingRepositoryProvider)
          .recordTransfer(
            fromAccountId: from,
            toAccountId: to,
            amountPaise: paise,
            date: _date,
            description: _descCtrl.text,
          );
      invalidateLedger(ref);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(cashAccountsProvider).valueOrNull ?? [];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Transfer Between Accounts',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text(
                'Transfers move cash between your own accounts and do not count as income or expense.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              if (accounts.length < 2)
                const Text(
                  'You currently have only 1 account. Add another account (e.g. Bank / UPI) from the Accounts button first.',
                  style: TextStyle(color: AppColors.warning),
                )
              else ...[
                DropdownButtonFormField<int>(
                  value: _fromId ?? accounts.first.id,
                  decoration: const InputDecoration(labelText: 'From Account'),
                  items: accounts
                      .map(
                        (a) =>
                            DropdownMenuItem(value: a.id, child: Text(a.name)),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _fromId = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  value: _toId ?? accounts[1].id,
                  decoration: const InputDecoration(labelText: 'To Account'),
                  items: accounts
                      .map(
                        (a) =>
                            DropdownMenuItem(value: a.id, child: Text(a.name)),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _toId = v),
                ),
                const SizedBox(height: 12),
                AmountInputField(
                  controller: _amountCtrl,
                  label: 'Amount (₹) *',
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) setState(() => _date = picked);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Date'),
                    child: Text(DateFormatter.short(_date)),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notes (Optional)',
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: AppColors.expense,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: (accounts.length < 2 || _saving) ? null : _submit,
                  child: Text(_saving ? 'Transferring...' : 'Record Transfer'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
