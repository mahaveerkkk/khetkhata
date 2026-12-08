import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utilities/date_formatter.dart';
import '../../../../core/utilities/money_formatter.dart';
import '../../../../core/widgets/amount_input_field.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../../shared/providers/database_provider.dart';

class AddFarmIncomeSheet extends ConsumerStatefulWidget {
  const AddFarmIncomeSheet({
    super.key,
    required this.initialFarmId,
    this.initialSeasonId,
  });

  final int initialFarmId;
  final int? initialSeasonId;

  static Future<bool?> show(
    BuildContext context, {
    required int initialFarmId,
    int? initialSeasonId,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AddFarmIncomeSheet(
        initialFarmId: initialFarmId,
        initialSeasonId: initialSeasonId,
      ),
    );
  }

  @override
  ConsumerState<AddFarmIncomeSheet> createState() => _AddFarmIncomeSheetState();
}

class _AddFarmIncomeSheetState extends ConsumerState<AddFarmIncomeSheet> {
  final _formKey = GlobalKey<FormState>();
  late int _farmId;
  int? _seasonId;
  int? _personId;
  int? _accountId;
  String _category = 'Crop Sale';
  DateTime _date = DateTime.now();

  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _farmId = widget.initialFarmId;
    _seasonId = widget.initialSeasonId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final amountPaise = MoneyFormatter.parseRupeesToPaise(_amountCtrl.text)!;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref
          .read(accountingRepositoryProvider)
          .addIncomeEntry(
            title: _titleCtrl.text.trim().isEmpty
                ? _category
                : _titleCtrl.text.trim(),
            category: _category,
            amountPaise: amountPaise,
            receivedPaise: amountPaise,
            incomeDate: _date,
            farmId: _farmId,
            seasonId: _seasonId,
            personId: _personId,
            accountId: _accountId,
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
    final farms =
        ref
            .watch(farmSummariesProvider)
            .valueOrNull
            ?.map((e) => e.farm)
            .toList() ??
        [];
    final seasons = ref.watch(farmSeasonsProvider(_farmId)).valueOrNull ?? [];
    final people = ref.watch(peopleListProvider).valueOrNull ?? [];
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
                'Record Farm Income (फसल बिक्री)',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              if (farms.length > 1) ...[
                DropdownButtonFormField<int>(
                  value: _farmId,
                  decoration: const InputDecoration(labelText: 'Farm'),
                  items: farms
                      .map(
                        (f) =>
                            DropdownMenuItem(value: f.id, child: Text(f.name)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _farmId = v;
                        _seasonId = null;
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
              ],
              DropdownButtonFormField<String>(
                value: _category,
                decoration: const InputDecoration(labelText: 'Income Type'),
                items: const [
                  DropdownMenuItem(
                    value: 'Crop Sale',
                    child: Text('Crop Sale'),
                  ),
                  DropdownMenuItem(
                    value: 'Other Farm Income',
                    child: Text('Other Farm Income'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Crop / Title (Optional)',
                  hintText: 'e.g. Wheat 20 Quintal',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AmountInputField(
                      controller: _amountCtrl,
                      label: 'Sale Amount (₹) *',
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
              if (seasons.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  value: _seasonId,
                  decoration: const InputDecoration(
                    labelText: 'Season (Optional)',
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('No specific season'),
                    ),
                    ...seasons.map(
                      (s) => DropdownMenuItem<int?>(
                        value: s.id,
                        child: Text(s.name),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _seasonId = v),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                value: _personId,
                decoration: const InputDecoration(
                  labelText: 'Buyer / Person (Optional)',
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
              if (accounts.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  value: _accountId ?? accounts.first.id,
                  decoration: const InputDecoration(
                    labelText: 'Received Into Account',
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
                  child: Text(_saving ? 'Saving...' : 'Save Income'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
