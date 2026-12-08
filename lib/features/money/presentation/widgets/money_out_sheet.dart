import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utilities/date_formatter.dart';
import '../../../../core/utilities/money_formatter.dart';
import '../../../../core/widgets/amount_input_field.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../../shared/providers/database_provider.dart';

class MoneyOutSheet extends ConsumerStatefulWidget {
  const MoneyOutSheet({super.key});

  static Future<bool?> show(BuildContext context) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const MoneyOutSheet(),
    );
  }

  @override
  ConsumerState<MoneyOutSheet> createState() => _MoneyOutSheetState();
}

class _MoneyOutSheetState extends ConsumerState<MoneyOutSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final String _idempotencyKey = const Uuid().v4();

  String _mode = 'general'; // 'general' | 'farm_bill'
  String _category = AppConstants.moneyOutCategories.first;
  int? _selectedExpenseId;
  int? _personId;
  int? _accountId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final paise = MoneyFormatter.parseRupeesToPaise(_amountCtrl.text)!;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final repo = ref.read(accountingRepositoryProvider);
      if (_mode == 'farm_bill') {
        if (_selectedExpenseId == null) {
          setState(() => _error = 'Please select a pending farm expense.');
          return;
        }
        await repo.recordExpensePayment(
          farmExpenseId: _selectedExpenseId!,
          amountPaise: paise,
          date: _date,
          accountId: _accountId,
          description: _descCtrl.text,
          idempotencyKey: _idempotencyKey,
        );
      } else {
        await repo.recordGeneralMoneyOut(
          title: _titleCtrl.text.trim().isEmpty
              ? _category
              : _titleCtrl.text.trim(),
          category: _category,
          amountPaise: paise,
          date: _date,
          accountId: _accountId,
          personId: _personId,
          description: _descCtrl.text,
        );
      }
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
    final people = ref.watch(peopleListProvider).valueOrNull ?? [];
    final accounts = ref.watch(cashAccountsProvider).valueOrNull ?? [];
    final unpaidExpenses =
        ref.watch(unpaidFarmExpensesProvider).valueOrNull ?? [];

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
                'Money Out (पैसे गए)',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'general',
                    label: Text('General / Home'),
                  ),
                  ButtonSegment(
                    value: 'farm_bill',
                    label: Text('Pay Farm Bill'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (s) {
                  setState(() {
                    _mode = s.first;
                    if (_mode == 'farm_bill' &&
                        unpaidExpenses.isNotEmpty &&
                        _selectedExpenseId == null) {
                      _selectedExpenseId = unpaidExpenses.first.expense.id;
                      _amountCtrl.text = MoneyFormatter.toEditableString(
                        unpaidExpenses.first.outstandingPaise,
                      );
                    }
                  });
                },
              ),
              const SizedBox(height: 14),
              if (_mode == 'farm_bill') ...[
                if (unpaidExpenses.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'All farm expenses are fully paid!',
                      style: TextStyle(color: AppColors.success),
                    ),
                  )
                else ...[
                  DropdownButtonFormField<int>(
                    value:
                        _selectedExpenseId ?? unpaidExpenses.first.expense.id,
                    decoration: const InputDecoration(
                      labelText: 'Select Pending Farm Expense',
                    ),
                    items: unpaidExpenses
                        .map(
                          (e) => DropdownMenuItem(
                            value: e.expense.id,
                            child: Text(
                              '${e.expense.title} (Due ${MoneyFormatter.format(e.outstandingPaise)})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      setState(() {
                        _selectedExpenseId = v;
                        final found = unpaidExpenses
                            .where((e) => e.expense.id == v)
                            .firstOrNull;
                        if (found != null) {
                          _amountCtrl.text = MoneyFormatter.toEditableString(
                            found.outstandingPaise,
                          );
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                ],
              ] else ...[
                DropdownButtonFormField<String>(
                  value: _category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: AppConstants.moneyOutCategories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _category = v);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Title (Optional)',
                    hintText: 'e.g. Ration / Electricity bill',
                  ),
                ),
                const SizedBox(height: 12),
              ],
              AmountInputField(controller: _amountCtrl, label: 'Amount (₹) *'),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (_mode == 'general') ...[
                    Expanded(
                      child: DropdownButtonFormField<int?>(
                        value: _personId,
                        decoration: const InputDecoration(
                          labelText: 'Person (Optional)',
                        ),
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('None'),
                          ),
                          ...people.map(
                            (p) => DropdownMenuItem<int?>(
                              value: p.id,
                              child: Text(p.name),
                            ),
                          ),
                        ],
                        onChanged: (v) => setState(() => _personId = v),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: InkWell(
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
                  ),
                ],
              ),
              if (accounts.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  value: _accountId ?? accounts.first.id,
                  decoration: const InputDecoration(
                    labelText: 'Pay From Account',
                  ),
                  items: accounts
                      .map(
                        (a) =>
                            DropdownMenuItem(value: a.id, child: Text(a.name)),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _accountId = v),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Description (Optional)',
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
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _submit,
                  child: Text(_saving ? 'Saving...' : 'Save Money Out'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
