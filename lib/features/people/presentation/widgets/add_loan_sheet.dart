import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utilities/date_formatter.dart';
import '../../../../core/utilities/money_formatter.dart';
import '../../../../core/widgets/amount_input_field.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../../shared/providers/database_provider.dart';
import 'add_person_dialog.dart';

class AddLoanSheet extends ConsumerStatefulWidget {
  const AddLoanSheet({super.key, this.initialPersonId});

  final int? initialPersonId;

  static Future<bool?> show(BuildContext context, {int? initialPersonId}) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AddLoanSheet(initialPersonId: initialPersonId),
    );
  }

  @override
  ConsumerState<AddLoanSheet> createState() => _AddLoanSheetState();
}

class _AddLoanSheetState extends ConsumerState<AddLoanSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  late int? _personId = widget.initialPersonId;
  int? _accountId;
  String _direction = 'borrowed'; // 'borrowed' | 'lent'
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final people = ref.read(peopleListProvider).valueOrNull ?? [];
    final pid = _personId ?? (people.isNotEmpty ? people.first.id : null);
    if (pid == null) {
      setState(() => _error = 'Please add or select a person first.');
      return;
    }

    final paise = MoneyFormatter.parseRupeesToPaise(_amountCtrl.text)!;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref
          .read(accountingRepositoryProvider)
          .recordLoan(
            personId: pid,
            direction: _direction,
            principalPaise: paise,
            loanDate: _date,
            accountId: _accountId,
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
    final people = ref.watch(peopleListProvider).valueOrNull ?? [];
    final accounts = ref.watch(cashAccountsProvider).valueOrNull ?? [];
    final selectedPersonId =
        _personId ?? (people.isNotEmpty ? people.first.id : null);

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
                'Record Loan (उधार)',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text(
                'Loans affect cash balance and liabilities, not farm profit or income.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'borrowed',
                    label: Text('Borrowed (उधार लिया)'),
                  ),
                  ButtonSegment(value: 'lent', label: Text('Lent (उधार दिया)')),
                ],
                selected: {_direction},
                onSelectionChanged: (s) => setState(() => _direction = s.first),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int?>(
                      value: selectedPersonId,
                      decoration: const InputDecoration(labelText: 'Person *'),
                      items: people
                          .map(
                            (p) => DropdownMenuItem<int?>(
                              value: p.id,
                              child: Text(p.name),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _personId = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Add person',
                    onPressed: () async {
                      final id = await AddPersonDialog.show(context);
                      if (id != null) setState(() => _personId = id);
                    },
                    icon: const Icon(Icons.person_add_alt_1_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AmountInputField(
                controller: _amountCtrl,
                label: 'Loan Amount (₹) *',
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
                  child: Text(_saving ? 'Saving...' : 'Save Loan'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
