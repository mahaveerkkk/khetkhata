import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../utilities/date_formatter.dart';
import '../utilities/money_formatter.dart';

enum TransactionKind { credit, debit, transfer, neutral }

class TransactionRow extends StatelessWidget {
  const TransactionRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.date,
    required this.amountPaise,
    required this.kind,
    this.badge,
    this.onTap,
    this.trailingAction,
  });

  final String title;
  final String subtitle;
  final DateTime date;
  final int amountPaise;
  final TransactionKind kind;
  final Widget? badge;
  final VoidCallback? onTap;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final (icon, iconColor, bgColor, amountColor, prefix) = switch (kind) {
      TransactionKind.credit => (
        Icons.arrow_downward_rounded,
        AppColors.success,
        AppColors.successSoft,
        AppColors.success,
        '+',
      ),
      TransactionKind.debit => (
        Icons.arrow_upward_rounded,
        AppColors.expense,
        AppColors.expenseSoft,
        AppColors.expense,
        '-',
      ),
      TransactionKind.transfer => (
        Icons.swap_horiz_rounded,
        AppColors.info,
        AppColors.infoSoft,
        AppColors.info,
        '',
      ),
      TransactionKind.neutral => (
        Icons.receipt_long_outlined,
        AppColors.textSecondary,
        AppColors.surfaceVariant,
        AppColors.textPrimary,
        '',
      ),
    };

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (badge != null) ...[const SizedBox(width: 6), badge!],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$subtitle • ${DateFormatter.short(date)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$prefix${MoneyFormatter.format(amountPaise)}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: amountColor,
                  ),
                ),
                if (trailingAction != null) trailingAction!,
              ],
            ),
          ],
        ),
      ),
    );
  }
}
