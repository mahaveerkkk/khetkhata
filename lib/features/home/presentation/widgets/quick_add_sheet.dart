import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../farms/presentation/widgets/add_farm_dialog.dart';
import '../../../farms/presentation/widgets/add_farm_expense_sheet.dart';
import '../../../farms/presentation/widgets/add_parchi_sheet.dart';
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
              title: 'खेत खर्च (Farm Expense)',
              subtitle: 'Jutai, khad, dawai, pani, ya majduri',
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
              icon: Icons.receipt_long_rounded,
              color: AppColors.success,
              bgColor: AppColors.successSoft,
              title: 'गन्ने की पर्ची / फसल बिक्री',
              subtitle: 'Parchi no, quintal, mill payment & cutting labour',
              onTap: () async {
                Navigator.pop(context);
                if (farms.isEmpty) {
                  await AddFarmDialog.show(context);
                  return;
                }
                await AddParchiSheet.show(
                  context,
                  initialFarmId: farms.first.id,
                );
              },
            ),
            const SizedBox(height: 10),
            _QuickOptionTile(
              icon: Icons.home_outlined,
              color: AppColors.warning,
              bgColor: AppColors.warningSoft,
              title: 'घर / अन्य खर्च (Home & General)',
              subtitle: 'Rashan, bijli, personal kharch ya pending bill pay',
              onTap: () {
                Navigator.pop(context);
                MoneyOutSheet.show(context);
              },
            ),
            const SizedBox(height: 10),
            _QuickOptionTile(
              icon: Icons.arrow_downward_rounded,
              color: AppColors.primary,
              bgColor: AppColors.primarySoft,
              title: 'पैसे आए / उधार (Money In / Loan)',
              subtitle: 'Cash received, crop sale, ya udhar liya/diya',
              onTap: () {
                Navigator.pop(context);
                showModalBottomSheet<void>(
                  context: context,
                  backgroundColor: AppColors.surface,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  builder: (ctx) => SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            leading: const Icon(
                              Icons.arrow_downward_rounded,
                              color: AppColors.success,
                            ),
                            title: const Text('Money In (पैसे आए)'),
                            onTap: () {
                              Navigator.pop(ctx);
                              MoneyInSheet.show(context);
                            },
                          ),
                          ListTile(
                            leading: const Icon(
                              Icons.handshake_outlined,
                              color: AppColors.info,
                            ),
                            title: const Text('Loan (उधार लिया / दिया)'),
                            onTap: () {
                              Navigator.pop(ctx);
                              AddLoanSheet.show(context);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                );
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
