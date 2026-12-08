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

class LoanRepaymentSheet extends ConsumerStatefulWidget {
  const LoanRepaymentSheet({super.key, required this.loanSummary});

  final LoanSummary loanSummary;

  static Future<bool?> show(
    BuildContext context, {
    required LoanSummary loanSummary,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => LoanRepaymentSheet(loanSummary: loanSummary),
    );
  }

  @override
  ConsumerState<LoanRepaymentSheet> createState() => _LoanRepaymentSheetState();
}

class _LoanRepaymentSheetState extends ConsumerState<LoanRepaymentSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountCtrl;
  final _notesCtrl = TextEditingController();
  final String _idempotencyKey = const Uuid().v4();
  DateTime _date = DateTime.now();
  int? _accountId;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: MoneyFormatter.toEditableString(
        widget.loanSummary.outstandingPaise,
      ),
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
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
          .recordLoanRepayment(
            loanId: widget.loanSummary.loan.id,
            amountPaise: paise,
            repaymentDate: _date,
            accountId: _accountId,
            notes: _notesCtrl.text,
            idempotencyKey: _idempotencyKey,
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
    final outstanding = widget.loanSummary.outstandingPaise;
    final isBorrowed = widget.loanSummary.isBorrowed;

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
                isBorrowed ? 'Repay Borrowed Loan' : 'Receive Lent Loan',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.loanSummary.person.name} • Remaining: ${MoneyFormatter.format(outstanding)}',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              AmountInputField(
                controller: _amountCtrl,
                label: 'Amount (₹) *',
                validator: (v) {
                  final p = MoneyFormatter.parseRupeesToPaise(v ?? '');
                  if (p == null || p <= 0) return 'Enter valid amount';
                  if (p > outstanding) {
                    return 'Cannot exceed ${MoneyFormatter.format(outstanding)}';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              if (accounts.isNotEmpty) ...[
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
                const SizedBox(height: 12),
              ],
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
                  child: Text(_saving ? 'Saving...' : 'Record Settlement'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
