import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utilities/date_formatter.dart';
import '../../../../core/utilities/money_formatter.dart';
import '../../../../core/widgets/amount_input_field.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../../shared/providers/database_provider.dart';

class MoneyInSheet extends ConsumerStatefulWidget {
  const MoneyInSheet({super.key});

  static Future<bool?> show(BuildContext context) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const MoneyInSheet(),
    );
  }

  @override
  ConsumerState<MoneyInSheet> createState() => _MoneyInSheetState();
}

class _MoneyInSheetState extends ConsumerState<MoneyInSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  String _source = AppConstants.moneyInSources.first;
  int? _personId;
  int? _farmId;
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
      await ref
          .read(accountingRepositoryProvider)
          .recordGeneralMoneyIn(
            title: _titleCtrl.text.trim().isEmpty
                ? _source
                : _titleCtrl.text.trim(),
            category: _source,
            amountPaise: paise,
            date: _date,
            accountId: _accountId,
            personId: _personId,
            farmId: (_source == 'Crop Sale' || _source == 'Other Farm Income')
                ? _farmId
                : null,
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
    final people = ref.watch(peopleListProvider).valueOrNull ?? [];
    final farms =
        ref
            .watch(farmSummariesProvider)
            .valueOrNull
            ?.map((e) => e.farm)
            .toList() ??
        [];
    final accounts = ref.watch(cashAccountsProvider).valueOrNull ?? [];
    final showFarmPicker =
        (_source == 'Crop Sale' || _source == 'Other Farm Income') &&
        farms.isNotEmpty;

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
                'Money In (पैसे आए)',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              AmountInputField(controller: _amountCtrl, label: 'Amount (₹) *'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _source,
                decoration: const InputDecoration(
                  labelText: 'Source / Category',
                ),
                items: AppConstants.moneyInSources
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _source = v);
                },
              ),
              if (showFarmPicker) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  value: _farmId,
                  decoration: const InputDecoration(
                    labelText: 'Farm (Optional)',
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Not linked to a farm'),
                    ),
                    ...farms.map(
                      (f) => DropdownMenuItem<int?>(
                        value: f.id,
                        child: Text(f.name),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _farmId = v),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Title (Optional)',
                  hintText: 'e.g. Mustard crop sale',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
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
                  child: Text(_saving ? 'Saving...' : 'Save Money In'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
