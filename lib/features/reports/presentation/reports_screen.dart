import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utilities/date_formatter.dart';
import '../../../core/utilities/money_formatter.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/summary_metric_card.dart';
import '../../../shared/providers/accounting_providers.dart';
import '../services/report_export_service.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String _preset = 'all'; // 'all' | 'month' | '30d' | 'custom'
  DateTime? _from;
  DateTime? _to;
  bool _exporting = false;

  void _applyPreset(String preset) async {
    final now = DateTime.now();
    if (preset == 'all') {
      setState(() {
        _preset = 'all';
        _from = null;
        _to = null;
      });
    } else if (preset == 'month') {
      setState(() {
        _preset = 'month';
        _from = DateTime(now.year, now.month, 1);
        _to = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
      });
    } else if (preset == '30d') {
      setState(() {
        _preset = '30d';
        _from = now.subtract(const Duration(days: 30));
        _to = now;
      });
    } else if (preset == 'custom') {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(2100),
      );
      if (range != null) {
        setState(() {
          _preset = 'custom';
          _from = range.start;
          _to = DateTime(
            range.end.year,
            range.end.month,
            range.end.day,
            23,
            59,
            59,
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final reportAsync = ref.watch(reportsDataProvider((from: _from, to: _to)));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          IconButton(
            tooltip: 'Backup & Restore',
            onPressed: () => context.push('/backup'),
            icon: const Icon(Icons.backup_outlined),
          ),
        ],
      ),
      body: reportAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (report) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('All Time'),
                    selected: _preset == 'all',
                    onSelected: (_) => _applyPreset('all'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('This Month'),
                    selected: _preset == 'month',
                    onSelected: (_) => _applyPreset('month'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Last 30 Days'),
                    selected: _preset == '30d',
                    onSelected: (_) => _applyPreset('30d'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(
                      _preset == 'custom' && _from != null && _to != null
                          ? '${DateFormatter.short(_from!)} - ${DateFormatter.short(_to!)}'
                          : 'Custom',
                    ),
                    selected: _preset == 'custom',
                    onSelected: (_) => _applyPreset('custom'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.55,
              children: [
                SummaryMetricCard(
                  label: 'Overall Income',
                  value: MoneyFormatter.format(report.overallIncomePaise),
                  icon: Icons.trending_up_rounded,
                  valueColor: AppColors.success,
                  iconBgColor: AppColors.successSoft,
                ),
                SummaryMetricCard(
                  label: 'Overall Expenses',
                  value: MoneyFormatter.format(report.overallExpensesPaise),
                  icon: Icons.trending_down_rounded,
                  valueColor: AppColors.expense,
                  iconBgColor: AppColors.expenseSoft,
                ),
                SummaryMetricCard(
                  label: 'Total Cash Balance',
                  value: MoneyFormatter.format(report.totalCashBalancePaise),
                  icon: Icons.account_balance_wallet_outlined,
                ),
                SummaryMetricCard(
                  label: 'Total Farming Cost',
                  value: MoneyFormatter.format(report.totalFarmingCostPaise),
                  icon: Icons.agriculture_rounded,
                ),
                SummaryMetricCard(
                  label: 'Outstanding Payables',
                  value: MoneyFormatter.format(report.outstandingPayablesPaise),
                  icon: Icons.pending_actions_rounded,
                  valueColor: AppColors.warning,
                  iconBgColor: AppColors.warningSoft,
                ),
                SummaryMetricCard(
                  label: 'Receivables',
                  value: MoneyFormatter.format(report.receivablesPaise),
                  icon: Icons.call_received_rounded,
                  valueColor: AppColors.info,
                  iconBgColor: AppColors.infoSoft,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _exporting
                        ? null
                        : () async {
                            setState(() => _exporting = true);
                            try {
                              final file = await ReportExportService.exportPdf(
                                report,
                              );
                              await Share.shareXFiles([XFile(file.path)]);
                            } finally {
                              if (mounted) setState(() => _exporting = false);
                            }
                          },
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('Export PDF'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _exporting
                        ? null
                        : () async {
                            setState(() => _exporting = true);
                            try {
                              final file = await ReportExportService.exportCsv(
                                report,
                              );
                              await Share.shareXFiles([XFile(file.path)]);
                            } finally {
                              if (mounted) setState(() => _exporting = false);
                            }
                          },
                    icon: const Icon(Icons.table_chart_outlined),
                    label: const Text('Export CSV'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            const SectionHeader(title: 'Farm-wise Profit & Loss'),
            const SizedBox(height: 8),
            if (report.farmSummaries.isEmpty)
              const AppCard(
                child: Text(
                  'No farms recorded.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              )
            else
              ...report.farmSummaries.map((f) {
                final isProfit = f.netProfitPaise >= 0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              f.farm.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              '${isProfit ? 'Profit' : 'Loss'}: ${MoneyFormatter.format(f.netProfitPaise.abs())}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: isProfit
                                    ? AppColors.success
                                    : AppColors.expense,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Cost: ${MoneyFormatter.format(f.totalCostPaise)} • Income: ${MoneyFormatter.format(f.totalIncomePaise)} • Due: ${MoneyFormatter.format(f.outstandingPaise)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            const SizedBox(height: 20),
            const SectionHeader(title: 'Category-wise Farming Expenses'),
            const SizedBox(height: 8),
            if (report.categoryExpenses.isEmpty)
              const AppCard(
                child: Text(
                  'No category expenses in this period.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              )
            else
              AppCard(
                child: Column(
                  children: [
                    for (
                      var i = 0;
                      i < report.categoryExpenses.length;
                      i++
                    ) ...[
                      if (i > 0) const Divider(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              report.categoryExpenses[i].categoryName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Text(
                            MoneyFormatter.format(
                              report.categoryExpenses[i].totalPaise,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 20),
            const SectionHeader(title: 'Monthly Farming Expense Summary'),
            const SizedBox(height: 8),
            if (report.monthlyExpenses.isEmpty)
              const AppCard(
                child: Text(
                  'No monthly data in this period.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              )
            else
              AppCard(
                child: Column(
                  children: [
                    for (var i = 0; i < report.monthlyExpenses.length; i++) ...[
                      if (i > 0) const Divider(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            DateFormatter.monthYear(
                              report.monthlyExpenses[i].month,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                          Text(
                            MoneyFormatter.format(
                              report.monthlyExpenses[i].totalPaise,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            if (report.seasonReports.isNotEmpty) ...[
              const SizedBox(height: 20),
              const SectionHeader(title: 'Season-wise Reports'),
              const SizedBox(height: 8),
              ...report.seasonReports.map((sr) {
                final isProfit = sr.netProfitPaise >= 0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${sr.farmName} — ${sr.seasonName}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Cost: ${MoneyFormatter.format(sr.totalCostPaise)} • Income: ${MoneyFormatter.format(sr.totalIncomePaise)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          MoneyFormatter.format(sr.netProfitPaise),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: isProfit
                                ? AppColors.success
                                : AppColors.expense,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}
