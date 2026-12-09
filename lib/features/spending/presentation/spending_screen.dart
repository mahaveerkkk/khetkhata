import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utilities/money_formatter.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/summary_metric_card.dart';
import '../../../core/widgets/transaction_row.dart';
import '../../../shared/providers/accounting_providers.dart';
import '../../money/presentation/widgets/transaction_detail_sheet.dart';

class SpendingScreen extends ConsumerStatefulWidget {
  const SpendingScreen({super.key});

  @override
  ConsumerState<SpendingScreen> createState() => _SpendingScreenState();
}

class _SpendingScreenState extends ConsumerState<SpendingScreen> {
  String _preset = 'all'; // 'all' | 'month' | '30d'
  DateTime? _from;
  DateTime? _to;
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _setPreset(String preset) {
    final now = DateTime.now();
    setState(() {
      _preset = preset;
      if (preset == 'all') {
        _from = null;
        _to = null;
      } else if (preset == 'month') {
        _from = DateTime(now.year, now.month, 1);
        _to = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
      } else if (preset == '30d') {
        _from = now.subtract(const Duration(days: 30));
        _to = now;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final spendingAsync = ref.watch(
      spendingBreakdownProvider((from: _from, to: _to)),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('खर्च (Where Spent)'),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/people'),
            icon: const Icon(Icons.groups_outlined, size: 18),
            label: const Text('लोग / उधार'),
          ),
        ],
      ),
      body: spendingAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (data) {
          final q = _query.toLowerCase();
          final filteredTxs = q.isEmpty
              ? data.transactions
              : data.transactions.where((item) {
                  final tx = item.transaction;
                  return tx.title.toLowerCase().contains(q) ||
                      tx.category.toLowerCase().contains(q) ||
                      (item.personName?.toLowerCase().contains(q) ?? false) ||
                      (item.farmName?.toLowerCase().contains(q) ?? false);
                }).toList();

          return RefreshIndicator(
            onRefresh: () async => invalidateLedger(ref),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All Time'),
                        selected: _preset == 'all',
                        onSelected: (_) => _setPreset('all'),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('This Month'),
                        selected: _preset == 'month',
                        onSelected: (_) => _setPreset('month'),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Last 30 Days'),
                        selected: _preset == '30d',
                        onSelected: (_) => _setPreset('30d'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AppCard(
                  backgroundColor: AppColors.expenseSoft,
                  borderColor: AppColors.expense.withValues(alpha: 0.25),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Total Spent (कुल खर्च)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.expense,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        MoneyFormatter.format(data.totalSpentPaise),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: AppColors.expense,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SummaryMetricCard(
                        label: 'खेत खर्च (Farm)',
                        value: MoneyFormatter.format(data.farmSpentPaise),
                        icon: Icons.agriculture_rounded,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SummaryMetricCard(
                        label: 'घर / अन्य (Home)',
                        value: MoneyFormatter.format(
                          data.homeAndGeneralSpentPaise,
                        ),
                        icon: Icons.home_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const SectionHeader(title: 'Category-wise (कहाँ कितना खर्च)'),
                const SizedBox(height: 8),
                if (data.categoryTotals.isEmpty)
                  const AppCard(
                    child: Text(
                      'No expenses recorded in this period.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                else
                  AppCard(
                    child: Column(
                      children: [
                        for (
                          var i = 0;
                          i < data.categoryTotals.length;
                          i++
                        ) ...[
                          if (i > 0) const Divider(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  data.categoryTotals[i].categoryName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                MoneyFormatter.format(
                                  data.categoryTotals[i].totalPaise,
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.expense,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                if (data.personTotals.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  SectionHeader(
                    title: 'Person-wise (किसको कितना दिया)',
                    actionLabel: 'लोग / उधार',
                    onAction: () => context.push('/people'),
                  ),
                  const SizedBox(height: 8),
                  AppCard(
                    child: Column(
                      children: [
                        for (var i = 0; i < data.personTotals.length; i++) ...[
                          if (i > 0) const Divider(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  data.personTotals[i].name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                MoneyFormatter.format(
                                  data.personTotals[i].totalPaise,
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                const SectionHeader(title: 'All Cash Payments'),
                const SizedBox(height: 8),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v.trim()),
                  decoration: InputDecoration(
                    hintText: 'Search payments...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                if (filteredTxs.isEmpty)
                  const AppCard(
                    child: EmptyStateWidget(
                      icon: Icons.receipt_long_outlined,
                      title: 'No matching payments',
                      subtitle: 'All your farm and home payments appear here.',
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
                        for (var i = 0; i < filteredTxs.length; i++) ...[
                          if (i > 0) const Divider(),
                          TransactionRow(
                            title: filteredTxs[i].transaction.title,
                            subtitle: [
                              filteredTxs[i].transaction.category,
                              if (filteredTxs[i].farmName != null)
                                filteredTxs[i].farmName!,
                              if (filteredTxs[i].personName != null)
                                filteredTxs[i].personName!,
                            ].join(' • '),
                            date: filteredTxs[i].transaction.date,
                            amountPaise: filteredTxs[i].transaction.amountPaise,
                            kind: TransactionKind.debit,
                            onTap: () => TransactionDetailSheet.show(
                              context,
                              item: filteredTxs[i],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
