import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utilities/date_formatter.dart';
import '../../../../core/utilities/money_formatter.dart';
import '../../../../core/widgets/amount_input_field.dart';
import '../../../../shared/models/accounting_models.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../../shared/providers/database_provider.dart';
import '../../../people/presentation/widgets/add_person_dialog.dart';

class _WorkerRowDraft {
  _WorkerRowDraft({this.personId, required this.amountCtrl});
  int? personId;
  final TextEditingController amountCtrl;
}

class AddFarmExpenseSheet extends ConsumerStatefulWidget {
  const AddFarmExpenseSheet({
    super.key,
    required this.initialFarmId,
    this.initialSeasonId,
    this.existingExpense,
  });

  final int initialFarmId;
  final int? initialSeasonId;
  final FarmExpenseDetail? existingExpense;

  static Future<bool?> show(
    BuildContext context, {
    required int initialFarmId,
    int? initialSeasonId,
    FarmExpenseDetail? existingExpense,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AddFarmExpenseSheet(
        initialFarmId: initialFarmId,
        initialSeasonId: initialSeasonId,
        existingExpense: existingExpense,
      ),
    );
  }

  @override
  ConsumerState<AddFarmExpenseSheet> createState() =>
      _AddFarmExpenseSheetState();
}

class _AddFarmExpenseSheetState extends ConsumerState<AddFarmExpenseSheet> {
  final _formKey = GlobalKey<FormState>();
  late int _farmId;
  int? _seasonId;
  int? _categoryId;
  int? _personId;
  int? _accountId;
  late DateTime _workDate;
  String _paymentMode = 'full'; // 'full' | 'partial' | 'unpaid'
  final String _idempotencyKey = const Uuid().v4();

  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _paidNowCtrl;
  late final TextEditingController _workerCountCtrl;
  late final TextEditingController _descCtrl;
  final List<_WorkerRowDraft> _workerRows = [];

  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingExpense;
    _farmId = existing?.expense.farmId ?? widget.initialFarmId;
    _seasonId = existing?.expense.seasonId ?? widget.initialSeasonId;
    _categoryId = existing?.expense.categoryId;
    _personId = existing?.expense.personId;
    _workDate = existing?.expense.workDate ?? DateTime.now();

    _titleCtrl = TextEditingController(text: existing?.expense.title ?? '');
    _amountCtrl = TextEditingController(
      text: existing != null
          ? MoneyFormatter.toEditableString(existing.expense.totalAmountPaise)
          : '',
    );
    _paidNowCtrl = TextEditingController();
    _workerCountCtrl = TextEditingController(
      text: existing?.expense.workerCount?.toString() ?? '',
    );
    _descCtrl = TextEditingController(
      text: existing?.expense.description ?? '',
    );
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _paidNowCtrl.dispose();
    _workerCountCtrl.dispose();
    _descCtrl.dispose();
    for (final w in _workerRows) {
      w.amountCtrl.dispose();
    }
    super.dispose();
  }

  Future<void> _addCustomCategory() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Expense Category'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'e.g. Diesel / Tractor'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      final id = await ref
          .read(accountingRepositoryProvider)
          .createCustomCategory(name);
      invalidateLedger(ref);
      setState(() => _categoryId = id);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final categories = ref.read(expenseCategoriesProvider).valueOrNull ?? [];
    final catId =
        _categoryId ?? (categories.isNotEmpty ? categories.first.id : null);
    if (catId == null) return;

    final totalPaise = MoneyFormatter.parseRupeesToPaise(_amountCtrl.text)!;
    final title = _titleCtrl.text.trim().isNotEmpty
        ? _titleCtrl.text.trim()
        : categories.firstWhere((c) => c.id == catId).name;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final repo = ref.read(accountingRepositoryProvider);
      if (widget.existingExpense != null) {
        await repo.updateFarmExpense(
          expenseId: widget.existingExpense!.expense.id,
          categoryId: catId,
          title: title,
          totalAmountPaise: totalPaise,
          workDate: _workDate,
          seasonId: _seasonId,
          personId: _personId,
          workerCount: int.tryParse(_workerCountCtrl.text.trim()),
          description: _descCtrl.text,
        );
      } else {
        int paidNow = 0;
        if (_paymentMode == 'full') {
          paidNow = totalPaise;
        } else if (_paymentMode == 'partial') {
          paidNow = MoneyFormatter.parseRupeesToPaise(_paidNowCtrl.text) ?? 0;
        }

        final workers = <WorkerAllocationInput>[];
        for (final row in _workerRows) {
          if (row.personId != null) {
            final amt =
                MoneyFormatter.parseRupeesToPaise(row.amountCtrl.text) ?? 0;
            if (amt > 0) {
              workers.add(
                WorkerAllocationInput(
                  personId: row.personId!,
                  wageAmountPaise: amt,
                ),
              );
            }
          }
        }

        await repo.addFarmExpense(
          farmId: _farmId,
          categoryId: catId,
          title: title,
          totalAmountPaise: totalPaise,
          workDate: _workDate,
          paidNowPaise: paidNow,
          accountId: _accountId,
          seasonId: _seasonId,
          personId: _personId,
          workerCount: int.tryParse(_workerCountCtrl.text.trim()),
          description: _descCtrl.text,
          workers: workers,
          idempotencyKey: paidNow > 0 ? _idempotencyKey : null,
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
    final isEdit = widget.existingExpense != null;
    final farms =
        ref
            .watch(farmSummariesProvider)
            .valueOrNull
            ?.map((e) => e.farm)
            .toList() ??
        [];
    final categories = ref.watch(expenseCategoriesProvider).valueOrNull ?? [];
    final people = ref.watch(peopleListProvider).valueOrNull ?? [];
    final seasons = ref.watch(farmSeasonsProvider(_farmId)).valueOrNull ?? [];
    final accounts = ref.watch(cashAccountsProvider).valueOrNull ?? [];

    final selectedCatId =
        _categoryId ?? (categories.isNotEmpty ? categories.first.id : null);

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
              Text(
                isEdit ? 'Edit Farm Expense' : 'Record Farm Expense (खेत खर्च)',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              if (!isEdit && farms.length > 1) ...[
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
                    child: DropdownButtonFormField<int>(
                      value: selectedCatId,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: categories
                          .map(
                            (c) => DropdownMenuItem(
                              value: c.id,
                              child: Text(c.name),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _categoryId = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Add custom category',
                    onPressed: _addCustomCategory,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Title (Optional — defaults to category)',
                  hintText: 'e.g. Tractor ploughing 4 hours',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AmountInputField(
                      controller: _amountCtrl,
                      label: 'Total Cost (₹) *',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _workDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) setState(() => _workDate = picked);
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Work Date',
                        ),
                        child: Text(DateFormatter.short(_workDate)),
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
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int?>(
                      value: _personId,
                      decoration: const InputDecoration(
                        labelText: 'Worker / Supplier (Optional)',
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
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Add new person',
                    onPressed: () async {
                      final id = await AddPersonDialog.show(context);
                      if (id != null) setState(() => _personId = id);
                    },
                    icon: const Icon(Icons.person_add_alt_1_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _workerCountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Number of Workers (Optional)',
                ),
              ),
              if (!isEdit) ...[
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Multiple Workers (Optional)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _workerRows.add(
                            _WorkerRowDraft(
                              personId: people.isNotEmpty
                                  ? people.first.id
                                  : null,
                              amountCtrl: TextEditingController(),
                            ),
                          );
                        });
                      },
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add Worker'),
                    ),
                  ],
                ),
                for (var i = 0; i < _workerRows.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<int?>(
                            value: _workerRows[i].personId,
                            decoration: const InputDecoration(
                              labelText: 'Worker',
                            ),
                            items: people
                                .map(
                                  (p) => DropdownMenuItem<int?>(
                                    value: p.id,
                                    child: Text(p.name),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _workerRows[i].personId = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: AmountInputField(
                            controller: _workerRows[i].amountCtrl,
                            label: 'Wage ₹',
                            allowZero: true,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            setState(() {
                              _workerRows[i].amountCtrl.dispose();
                              _workerRows.removeAt(i);
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Payment Status',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'full', label: Text('Paid Full')),
                    ButtonSegment(value: 'partial', label: Text('Partial')),
                    ButtonSegment(value: 'unpaid', label: Text('Unpaid')),
                  ],
                  selected: {_paymentMode},
                  onSelectionChanged: (s) =>
                      setState(() => _paymentMode = s.first),
                ),
                if (_paymentMode == 'partial') ...[
                  const SizedBox(height: 12),
                  AmountInputField(
                    controller: _paidNowCtrl,
                    label: 'Amount Paid Now (₹) *',
                    validator: (v) {
                      final total =
                          MoneyFormatter.parseRupeesToPaise(_amountCtrl.text) ??
                          0;
                      final paid = MoneyFormatter.parseRupeesToPaise(v ?? '');
                      if (paid == null || paid <= 0) {
                        return 'Enter paid amount';
                      }
                      if (paid >= total) {
                        return 'Use Paid Full if paying entire amount';
                      }
                      return null;
                    },
                  ),
                ],
                if (_paymentMode != 'unpaid' && accounts.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: _accountId ?? accounts.first.id,
                    decoration: const InputDecoration(
                      labelText: 'Paid From Account',
                    ),
                    items: accounts
                        .map(
                          (a) => DropdownMenuItem(
                            value: a.id,
                            child: Text(a.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _accountId = v),
                  ),
                ],
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description / Notes (Optional)',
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
                  child: Text(
                    _saving
                        ? 'Saving...'
                        : (isEdit ? 'Update Expense' : 'Save Farm Expense'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
