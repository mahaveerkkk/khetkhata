import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utilities/date_formatter.dart';
import '../../../../core/utilities/money_formatter.dart';
import '../../../../core/widgets/amount_input_field.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../../shared/providers/database_provider.dart';

class AddParchiSheet extends ConsumerStatefulWidget {
  const AddParchiSheet({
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
      builder: (_) => AddParchiSheet(
        initialFarmId: initialFarmId,
        initialSeasonId: initialSeasonId,
      ),
    );
  }

  @override
  ConsumerState<AddParchiSheet> createState() => _AddParchiSheetState();
}

class _AddParchiSheetState extends ConsumerState<AddParchiSheet> {
  final _formKey = GlobalKey<FormState>();
  late int _farmId = widget.initialFarmId;
  late int? _seasonId = widget.initialSeasonId;
  int? _accountId;
  DateTime _date = DateTime.now();

  final _parchiNoCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _rateCtrl = TextEditingController(text: '370');
  final _totalSaleCtrl = TextEditingController();
  final _receivedCtrl = TextEditingController();
  final _buyerCtrl = TextEditingController();
  final _labourCountCtrl = TextEditingController();
  final _labourWageCtrl = TextEditingController();
  final _labourWorkerCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String _paymentMode = 'pending'; // 'full' | 'pending' | 'partial'
  String _labourPayMode = 'full'; // 'full' | 'unpaid'
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _parchiNoCtrl.dispose();
    _weightCtrl.dispose();
    _rateCtrl.dispose();
    _totalSaleCtrl.dispose();
    _receivedCtrl.dispose();
    _buyerCtrl.dispose();
    _labourCountCtrl.dispose();
    _labourWageCtrl.dispose();
    _labourWorkerCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _recalcSale() {
    final w = double.tryParse(_weightCtrl.text.trim()) ?? 0;
    final r = MoneyFormatter.parseRupeesToPaise(_rateCtrl.text) ?? 0;
    if (w > 0 && r > 0) {
      final totalPaise = (w * r).round();
      _totalSaleCtrl.text = MoneyFormatter.toEditableString(totalPaise);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final totalSalePaise = MoneyFormatter.parseRupeesToPaise(
      _totalSaleCtrl.text,
    )!;
    final weight = double.tryParse(_weightCtrl.text.trim()) ?? 0;
    final ratePaise = MoneyFormatter.parseRupeesToPaise(_rateCtrl.text) ?? 0;

    int receivedPaise = 0;
    if (_paymentMode == 'full') {
      receivedPaise = totalSalePaise;
    } else if (_paymentMode == 'partial') {
      receivedPaise =
          MoneyFormatter.parseRupeesToPaise(_receivedCtrl.text) ?? 0;
    }

    final labourWagePaise =
        MoneyFormatter.parseRupeesToPaise(_labourWageCtrl.text) ?? 0;
    final labourPaidPaise = _labourPayMode == 'full' ? labourWagePaise : 0;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref
          .read(accountingRepositoryProvider)
          .recordSugarcaneParchi(
            farmId: _farmId,
            seasonId: _seasonId,
            parchiNumber: _parchiNoCtrl.text,
            date: _date,
            weightQuintals: weight,
            ratePerQuintalPaise: ratePaise,
            totalSalePaise: totalSalePaise,
            receivedPaise: receivedPaise,
            accountId: _accountId,
            buyerName: _buyerCtrl.text,
            labourCount: int.tryParse(_labourCountCtrl.text.trim()),
            labourWagePaise: labourWagePaise,
            labourPaidNowPaise: labourPaidPaise,
            labourWorkerName: _labourWorkerCtrl.text,
            notes: _notesCtrl.text,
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
                'गन्ने की पर्ची (Sugarcane Parchi)',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text(
                'Record mill slip weight, rate, pending payment & cutting labour together.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              if (farms.length > 1) ...[
                DropdownButtonFormField<int>(
                  value: _farmId,
                  decoration: const InputDecoration(labelText: 'Farm (खेत)'),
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
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _parchiNoCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Parchi No. *',
                        hintText: 'e.g. 1042',
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Enter parchi no.'
                          : null,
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _weightCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'^\d*\.?\d{0,2}'),
                        ),
                      ],
                      onChanged: (_) => _recalcSale(),
                      decoration: const InputDecoration(
                        labelText: 'Weight (Quintal)',
                        hintText: 'e.g. 45',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AmountInputField(
                      controller: _rateCtrl,
                      label: 'Rate (₹/Q)',
                      allowZero: true,
                      onChanged: (_) => _recalcSale(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AmountInputField(
                controller: _totalSaleCtrl,
                label: 'Total Parchi Value (₹) *',
              ),
              const SizedBox(height: 12),
              const Text(
                'Mill Payment Status',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'pending', label: Text('Mill Due')),
                  ButtonSegment(value: 'full', label: Text('Received')),
                  ButtonSegment(value: 'partial', label: Text('Partial')),
                ],
                selected: {_paymentMode},
                onSelectionChanged: (s) =>
                    setState(() => _paymentMode = s.first),
              ),
              if (_paymentMode == 'partial') ...[
                const SizedBox(height: 12),
                AmountInputField(
                  controller: _receivedCtrl,
                  label: 'Received Now (₹) *',
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Chhilai / Loading Labour (Optional)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _labourCountCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Kitne Log Lage',
                              hintText: 'e.g. 4',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AmountInputField(
                            controller: _labourWageCtrl,
                            label: 'Total Majduri ₹',
                            allowZero: true,
                            validator: (_) => null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _labourWorkerCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Labour / Mukadam Name (Optional)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                          value: 'full',
                          label: Text('Majduri Paid'),
                        ),
                        ButtonSegment(
                          value: 'unpaid',
                          label: Text('Majduri Due'),
                        ),
                      ],
                      selected: {_labourPayMode},
                      onSelectionChanged: (s) =>
                          setState(() => _labourPayMode = s.first),
                    ),
                  ],
                ),
              ),
              if (seasons.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  value: _seasonId,
                  decoration: const InputDecoration(labelText: 'Crop Cycle'),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('General'),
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
              if (accounts.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  value: _accountId ?? accounts.first.id,
                  decoration: const InputDecoration(labelText: 'Cash Account'),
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
                controller: _buyerCtrl,
                decoration: const InputDecoration(
                  labelText: 'Mill / Buyer Name (Optional)',
                  hintText: 'e.g. Triveni Sugar Mill',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesCtrl,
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
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _submit,
                  child: Text(_saving ? 'Saving...' : 'Save Parchi'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
