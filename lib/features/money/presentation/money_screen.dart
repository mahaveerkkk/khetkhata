import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utilities/money_formatter.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/transaction_row.dart';
import '../../../shared/models/accounting_models.dart';
import '../../../shared/providers/accounting_providers.dart';
import 'widgets/cash_accounts_sheet.dart';
import 'widgets/money_in_sheet.dart';
import 'widgets/money_out_sheet.dart';
import 'widgets/transaction_detail_sheet.dart';
import 'widgets/transfer_sheet.dart';

class MoneyScreen extends ConsumerStatefulWidget {
  const MoneyScreen({super.key});

  @override
  ConsumerState<MoneyScreen> createState() => _MoneyScreenState();
}

class _MoneyScreenState extends ConsumerState<MoneyScreen> {
  String? _filter; // null | 'money_in' | 'money_out' | 'transfer'
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final balancesAsync = ref.watch(accountBalancesProvider);
    final txsAsync = ref.watch(cashTransactionsProvider(_filter));

    final totalCash =
        balancesAsync.valueOrNull?.fold<int>(
          0,
          (sum, b) => sum + b.balancePaise,
        ) ??
        0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('पैसे (Cash Ledger)'),
        actions: [
          TextButton.icon(
            onPressed: () => CashAccountsSheet.show(context),
            icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
            label: const Text('Accounts'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => invalidateLedger(ref),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            AppCard(
              backgroundColor: AppColors.primarySoft,
              borderColor: AppColors.primary.withValues(alpha: 0.2),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Total Cash Available',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          MoneyFormatter.format(totalCash),
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                    ),
                    onPressed: () => MoneyInSheet.show(context),
                    icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                    label: const Text('Money In'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.expense,
                    ),
                    onPressed: () => MoneyOutSheet.show(context),
                    icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                    label: const Text('Money Out'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => TransferSheet.show(context),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                  ),
                  child: const Icon(Icons.swap_horiz_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              decoration: InputDecoration(
                hintText: 'Search by title, person, farm, or category...',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: _filter == null,
                    onSelected: (_) => setState(() => _filter = null),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Money In'),
                    selected: _filter == 'money_in',
                    onSelected: (_) => setState(() => _filter = 'money_in'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Money Out'),
                    selected: _filter == 'money_out',
                    onSelected: (_) => setState(() => _filter = 'money_out'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Transfers'),
                    selected: _filter == 'transfer',
                    onSelected: (_) => setState(() => _filter = 'transfer'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            txsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text('Error: $e'),
              data: (txs) {
                final q = _searchQuery.toLowerCase();
                final filtered = q.isEmpty
                    ? txs
                    : txs.where((item) {
                        final tx = item.transaction;
                        return tx.title.toLowerCase().contains(q) ||
                            tx.category.toLowerCase().contains(q) ||
                            (item.personName?.toLowerCase().contains(q) ??
                                false) ||
                            (item.farmName?.toLowerCase().contains(q) ?? false);
                      }).toList();

                if (filtered.isEmpty) {
                  return const AppCard(
                    child: EmptyStateWidget(
                      icon: Icons.account_balance_wallet_outlined,
                      title: 'No transactions found',
                      subtitle: 'Use Money In, Money Out, or Transfer above to record cash activity.',
                    ),
                  );
                }

                return AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < filtered.length; i++) ...[
                        if (i > 0) const Divider(),
                        _buildTxItem(context, filtered[i]),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTxItem(BuildContext context, CashTransactionWithMeta item) {
    final tx = item.transaction;
    final kind = switch (tx.type) {
      'money_in' => TransactionKind.credit,
      'money_out' => TransactionKind.debit,
      'transfer' => TransactionKind.transfer,
      _ => TransactionKind.neutral,
    };

    final meta = <String>[tx.category];
    if (item.accountName != null) {
      if (tx.type == 'transfer' && item.toAccountName != null) {
        meta.add('${item.accountName} → ${item.toAccountName}');
      } else {
        meta.add(item.accountName!);
      }
    }
    if (item.farmName != null) meta.add(item.farmName!);
    if (item.personName != null) meta.add(item.personName!);

    return TransactionRow(
      title: tx.title,
      subtitle: meta.join(' • '),
      date: tx.date,
      amountPaise: tx.amountPaise,
      kind: kind,
      onTap: () => TransactionDetailSheet.show(context, item: item),
    );
  }
}
