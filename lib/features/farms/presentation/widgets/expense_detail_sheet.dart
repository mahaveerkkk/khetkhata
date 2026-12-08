import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utilities/date_formatter.dart';
import '../../../../core/utilities/money_formatter.dart';
import '../../../../core/widgets/app_confirm_dialog.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../shared/models/accounting_models.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../../shared/providers/database_provider.dart';
import 'add_farm_expense_sheet.dart';
import 'record_payment_sheet.dart';

class ExpenseDetailSheet extends ConsumerWidget {
  const ExpenseDetailSheet({super.key, required this.detail});

  final FarmExpenseDetail detail;

  static Future<void> show(
    BuildContext context, {
    required FarmExpenseDetail detail,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ExpenseDetailSheet(detail: detail),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = detail.expense;
    final tone = switch (detail.paymentStatus) {
      'Paid' => BadgeTone.success,
      'Partial' => BadgeTone.warning,
      _ => BadgeTone.expense,
    };

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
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
              Row(
                children: [
                  Expanded(
                    child: Text(
                      e.title,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  StatusBadge(label: detail.paymentStatus, tone: tone),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${detail.category.name} • ${DateFormatter.short(e.workDate)}',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _metric(
                        'Total Cost',
                        MoneyFormatter.format(e.totalAmountPaise),
                        AppColors.textPrimary,
                      ),
                    ),
                    Expanded(
                      child: _metric(
                        'Paid',
                        MoneyFormatter.format(detail.paidAmountPaise),
                        AppColors.success,
                      ),
                    ),
                    Expanded(
                      child: _metric(
                        'Due',
                        MoneyFormatter.format(detail.outstandingPaise),
                        detail.outstandingPaise > 0
                            ? AppColors.warning
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (detail.season != null)
                _infoRow('Crop Cycle', detail.season!.name),
              if (detail.person != null)
                _infoRow('Worker / Person', detail.person!.name),
              if (e.workerCount != null)
                _infoRow('Number of Workers', '${e.workerCount}'),
              if (e.description != null && e.description!.isNotEmpty)
                _infoRow('Notes', e.description!),
              if (detail.workers.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Worker Wages',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                ...detail.workers.map(
                  (w) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(w.person.name),
                        Text(
                          MoneyFormatter.format(w.allocation.wageAmountPaise),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (detail.payments.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Payment History',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                ...detail.payments.map(
                  (p) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          DateFormatter.short(p.date),
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          MoneyFormatter.format(p.amountPaise),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              if (detail.outstandingPaise > 0) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      RecordPaymentSheet.show(context, expenseDetail: detail);
                    },
                    icon: const Icon(Icons.payments_outlined),
                    label: Text(
                      'Pay Due (${MoneyFormatter.format(detail.outstandingPaise)})',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        AddFarmExpenseSheet.show(
                          context,
                          initialFarmId: e.farmId,
                          existingExpense: detail,
                        );
                      },
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.expense,
                        side: const BorderSide(color: AppColors.expense),
                      ),
                      onPressed: () async {
                        final ok = await AppConfirmDialog.show(
                          context,
                          title: 'Delete Expense?',
                          message:
                              'Deleting "${e.title}" will remove its linked payments and recalculate cash balance.',
                          confirmLabel: 'Delete',
                          isDestructive: true,
                        );
                        if (ok && context.mounted) {
                          await ref
                              .read(accountingRepositoryProvider)
                              .deleteFarmExpense(e.id);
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _metric(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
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
