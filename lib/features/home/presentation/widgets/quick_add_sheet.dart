import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../farms/presentation/widgets/add_farm_dialog.dart';
import '../../../farms/presentation/widgets/add_farm_expense_sheet.dart';
import '../../../farms/presentation/widgets/add_farm_income_sheet.dart';
import '../../../money/presentation/widgets/money_in_sheet.dart';
import '../../../money/presentation/widgets/money_out_sheet.dart';
import '../../../people/presentation/widgets/add_loan_sheet.dart';

class QuickAddSheet extends ConsumerWidget {
  const QuickAddSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const QuickAddSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final farmsAsync = ref.watch(farmSummariesProvider);
    final farms = farmsAsync.valueOrNull?.map((f) => f.farm).toList() ?? [];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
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
            const Text(
              'Quick Add Entry',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Choose what you want to record',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            _QuickOptionTile(
              icon: Icons.agriculture_rounded,
              color: AppColors.expense,
              bgColor: AppColors.expenseSoft,
              title: 'Farm Expense (खेत खर्च)',
              subtitle: 'Ploughing, seeds, fertilizer, labour, harvesting',
              onTap: () async {
                Navigator.pop(context);
                if (farms.isEmpty) {
                  await AddFarmDialog.show(context);
                  return;
                }
                await AddFarmExpenseSheet.show(
                  context,
                  initialFarmId: farms.first.id,
                );
              },
            ),
            const SizedBox(height: 10),
            _QuickOptionTile(
              icon: Icons.eco_rounded,
              color: AppColors.success,
              bgColor: AppColors.successSoft,
              title: 'Farm Income / Crop Sale',
              subtitle: 'Record crop sale or other farm income',
              onTap: () async {
                Navigator.pop(context);
                if (farms.isEmpty) {
                  await AddFarmDialog.show(context);
                  return;
                }
                await AddFarmIncomeSheet.show(
                  context,
                  initialFarmId: farms.first.id,
                );
              },
            ),
            const SizedBox(height: 10),
            _QuickOptionTile(
              icon: Icons.arrow_downward_rounded,
              color: AppColors.primary,
              bgColor: AppColors.primarySoft,
              title: 'Money In (पैसे आए)',
              subtitle: 'Cash received, general income',
              onTap: () {
                Navigator.pop(context);
                MoneyInSheet.show(context);
              },
            ),
            const SizedBox(height: 10),
            _QuickOptionTile(
              icon: Icons.arrow_upward_rounded,
              color: AppColors.warning,
              bgColor: AppColors.warningSoft,
              title: 'Money Out (पैसे गए)',
              subtitle: 'Household, general expense, or pay pending farm bill',
              onTap: () {
                Navigator.pop(context);
                MoneyOutSheet.show(context);
              },
            ),
            const SizedBox(height: 10),
            _QuickOptionTile(
              icon: Icons.handshake_outlined,
              color: AppColors.info,
              bgColor: AppColors.infoSoft,
              title: 'Loan (उधार लिया / दिया)',
              subtitle: 'Record money borrowed or lent (separate from profit)',
              onTap: () {
                Navigator.pop(context);
                AddLoanSheet.show(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickOptionTile extends StatelessWidget {
  const _QuickOptionTile({
    required this.icon,
    required this.color,
    required this.bgColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final Color bgColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
