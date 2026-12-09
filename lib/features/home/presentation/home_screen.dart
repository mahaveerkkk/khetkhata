import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utilities/money_formatter.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/summary_metric_card.dart';
import '../../../core/widgets/transaction_row.dart';
import '../../../shared/models/accounting_models.dart';
import '../../../shared/providers/accounting_providers.dart';
import '../../farms/presentation/widgets/add_farm_dialog.dart';
import '../../money/presentation/widgets/opening_cash_dialog.dart';
import '../../money/presentation/widgets/transaction_detail_sheet.dart';
import 'widgets/quick_add_sheet.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(dashboardSummaryProvider);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/app_logo.png',
                width: 34,
                height: 34,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppConstants.appName,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  AppConstants.tagline,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Backup & Restore',
            onPressed: () => context.push('/backup'),
            icon: const Icon(Icons.backup_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => QuickAddSheet.show(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Quick Add'),
      ),
      body: summaryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error loading dashboard: $err')),
        data: (summary) => RefreshIndicator(
          onRefresh: () async => invalidateLedger(ref),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              _CashBalanceHero(summary: summary),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 1.55,
                children: [
                  SummaryMetricCard(
                    label: 'Total Income',
                    value: MoneyFormatter.format(summary.totalIncomePaise),
                    icon: Icons.trending_up_rounded,
                    valueColor: AppColors.success,
                    iconBgColor: AppColors.successSoft,
                  ),
                  SummaryMetricCard(
                    label: 'Total Expenses',
                    value: MoneyFormatter.format(summary.totalExpensesPaise),
                    icon: Icons.trending_down_rounded,
                    valueColor: AppColors.expense,
                    iconBgColor: AppColors.expenseSoft,
                  ),
                  SummaryMetricCard(
                    label: 'Farming Cost',
                    value: MoneyFormatter.format(summary.totalFarmingCostPaise),
                    icon: Icons.agriculture_rounded,
                    subtitle: '${summary.farmCount} active farms',
                    onTap: () => context.go('/farms'),
                  ),
                  SummaryMetricCard(
                    label: 'Payables / Due',
                    value: MoneyFormatter.format(
                      summary.outstandingPayablesPaise,
                    ),
                    icon: Icons.pending_actions_rounded,
                    valueColor: AppColors.warning,
                    iconBgColor: AppColors.warningSoft,
                    onTap: () => context.go('/money'),
                  ),
                  SummaryMetricCard(
                    label: 'Receivables',
                    value: MoneyFormatter.format(summary.receivablesPaise),
                    icon: Icons.call_received_rounded,
                    valueColor: AppColors.info,
                    iconBgColor: AppColors.infoSoft,
                  ),
                  SummaryMetricCard(
                    label: 'Farms',
                    value: '${summary.farmCount}',
                    icon: Icons.landscape_rounded,
                    subtitle: 'Tap to manage',
                    onTap: () => context.go('/farms'),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              SectionHeader(
                title: 'Farm-wise Summary',
                actionLabel: summary.farmSummaries.isEmpty
                    ? 'Add Farm'
                    : 'View All',
                onAction: () {
                  if (summary.farmSummaries.isEmpty) {
                    AddFarmDialog.show(context);
                  } else {
                    context.go('/farms');
                  }
                },
              ),
              const SizedBox(height: 10),
              if (summary.farmSummaries.isEmpty)
                AppCard(
                  child: EmptyStateWidget(
                    icon: Icons.agriculture_outlined,
                    title: 'No farms added yet',
                    subtitle: 'Add your first खेत (farm) to track ploughing, seeds, labour, and crop income.',
                    actionLabel: 'Add Farm',
                    onAction: () => AddFarmDialog.show(context),
                  ),
                )
              else
                ...summary.farmSummaries.map(
                  (farmSummary) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _FarmSummaryTile(
                      summary: farmSummary,
                      onTap: () =>
                          context.push('/farms/${farmSummary.farm.id}'),
                    ),
                  ),
                ),
              const SizedBox(height: 18),
              SectionHeader(
                title: 'Recent Transactions',
                actionLabel: 'Money Ledger',
                onAction: () => context.go('/money'),
              ),
              const SizedBox(height: 8),
              if (summary.recentTransactions.isEmpty)
                const AppCard(
                  child: EmptyStateWidget(
                    icon: Icons.receipt_long_outlined,
                    title: 'No cash transactions yet',
                    subtitle: 'Tap Quick Add below to record your first farm expense, crop sale, or cash entry.',
                  ),
                )
              else
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      for (
                        var i = 0;
                        i < summary.recentTransactions.length;
                        i++
                      ) ...[
                        if (i > 0) const Divider(),
                        _buildTxRow(context, summary.recentTransactions[i]),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTxRow(BuildContext context, CashTransactionWithMeta item) {
    final tx = item.transaction;
    final kind = switch (tx.type) {
      'money_in' => TransactionKind.credit,
      'money_out' => TransactionKind.debit,
      'transfer' => TransactionKind.transfer,
      _ => TransactionKind.neutral,
    };
    final parts = <String>[tx.category];
    if (item.farmName != null) parts.add(item.farmName!);
    if (item.personName != null) parts.add(item.personName!);

    return TransactionRow(
      title: tx.title,
      subtitle: parts.join(' • '),
      date: tx.date,
      amountPaise: tx.amountPaise,
      kind: kind,
      onTap: () => TransactionDetailSheet.show(context, item: item),
    );
  }
}

class _CashBalanceHero extends StatelessWidget {
  const _CashBalanceHero({required this.summary});

  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primaryLight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,
                color: Colors.white70,
                size: 18,
              ),
              const SizedBox(width: 8),
              const Text(
                'Available Cash Balance',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: () => OpeningCashDialog.show(context),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    '+ Opening Cash',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            MoneyFormatter.format(summary.cashBalancePaise),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Actual cash across your accounts (separate from farm profit)',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _FarmSummaryTile extends StatelessWidget {
  const _FarmSummaryTile({required this.summary, required this.onTap});

  final FarmSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final profit = summary.netProfitPaise;
    final isProfit = profit >= 0;

    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  summary.farm.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Text(
                '${isProfit ? 'Profit' : 'Loss'}: ${MoneyFormatter.format(profit.abs())}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isProfit ? AppColors.success : AppColors.expense,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMuted,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _miniStat(
                  'Cost',
                  MoneyFormatter.format(summary.totalCostPaise),
                ),
              ),
              Expanded(
                child: _miniStat(
                  'Income',
                  MoneyFormatter.format(summary.totalIncomePaise),
                ),
              ),
              Expanded(
                child: _miniStat(
                  'Due',
                  MoneyFormatter.format(summary.outstandingPaise),
                  color: summary.outstandingPaise > 0
                      ? AppColors.warning
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniStat(String label, String value, {Color? color}) {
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
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: color ?? AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
