import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utilities/date_formatter.dart';
import '../../../../core/utilities/money_formatter.dart';
import '../../../../core/widgets/amount_input_field.dart';
import '../../../../core/widgets/app_confirm_dialog.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../shared/models/accounting_models.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../../shared/providers/database_provider.dart';

class TransactionDetailSheet extends ConsumerStatefulWidget {
  const TransactionDetailSheet({super.key, required this.item});

  final CashTransactionWithMeta item;

  static Future<void> show(
    BuildContext context, {
    required CashTransactionWithMeta item,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => TransactionDetailSheet(item: item),
    );
  }

  @override
  ConsumerState<TransactionDetailSheet> createState() =>
      _TransactionDetailSheetState();
}

class _TransactionDetailSheetState
    extends ConsumerState<TransactionDetailSheet> {
  bool _editing = false;
  bool _saving = false;
  String? _error;

  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _descCtrl;
  late DateTime _date;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    final tx = widget.item.transaction;
    _titleCtrl = TextEditingController(text: tx.title);
    _amountCtrl = TextEditingController(
      text: MoneyFormatter.toEditableString(tx.amountPaise),
    );
    _descCtrl = TextEditingController(text: tx.description ?? '');
    _date = tx.date;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveEdit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final paise = MoneyFormatter.parseRupeesToPaise(_amountCtrl.text)!;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(accountingRepositoryProvider)
          .updateCashTransaction(
            transactionId: widget.item.transaction.id,
            title: _titleCtrl.text,
            amountPaise: paise,
            date: _date,
            description: _descCtrl.text,
          );
      invalidateLedger(ref);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tx = widget.item.transaction;
    final (label, tone, color, prefix) = switch (tx.type) {
      'money_in' => ('Money In', BadgeTone.success, AppColors.success, '+'),
      'money_out' => ('Money Out', BadgeTone.expense, AppColors.expense, '-'),
      _ => ('Transfer', BadgeTone.info, AppColors.info, ''),
    };

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (!_editing) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tx.title,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    StatusBadge(label: label, tone: tone),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '$prefix${MoneyFormatter.format(tx.amountPaise)}',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(height: 14),
                _row('Category', tx.category),
                _row('Date', DateFormatter.short(tx.date)),
                if (widget.item.accountName != null)
                  _row(
                    tx.type == 'transfer' ? 'From Account' : 'Account',
                    widget.item.accountName!,
                  ),
                if (widget.item.toAccountName != null)
                  _row('To Account', widget.item.toAccountName!),
                if (widget.item.farmName != null)
                  _row('Farm', widget.item.farmName!),
                if (widget.item.personName != null)
                  _row('Person', widget.item.personName!),
                if (tx.description != null && tx.description!.isNotEmpty)
                  _row('Notes', tx.description!),
                const SizedBox(height: 18),
                Row(
                  children: [
                    if (tx.loanId == null && tx.type != 'transfer') ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => setState(() => _editing = true),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Edit'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.expense,
                          side: const BorderSide(color: AppColors.expense),
                        ),
                        onPressed: () async {
                          final ok = await AppConfirmDialog.show(
                            context,
                            title: 'Delete Transaction?',
                            message:
                                'Remove "${tx.title}" (${MoneyFormatter.format(tx.amountPaise)})? All cash balances and dues will recalculate.',
                            confirmLabel: 'Delete',
                            isDestructive: true,
                          );
                          if (ok && context.mounted) {
                            await ref
                                .read(accountingRepositoryProvider)
                                .deleteCashTransaction(tx.id);
                            invalidateLedger(ref);
                            if (context.mounted) Navigator.pop(context);
                          }
                        },
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Delete'),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                const Text(
                  'Edit Transaction',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _titleCtrl,
                        decoration: const InputDecoration(labelText: 'Title *'),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Enter title'
                            : null,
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
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _saving
                                  ? null
                                  : () => setState(() => _editing = false),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _saving ? null : _saveEdit,
                              child: Text(_saving ? 'Saving...' : 'Save'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
