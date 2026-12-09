import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/app_database.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utilities/date_formatter.dart';
import '../../../core/utilities/money_formatter.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/summary_metric_card.dart';
import '../../../shared/models/accounting_models.dart';
import '../../../shared/providers/accounting_providers.dart';
import '../../../shared/providers/database_provider.dart';
import 'widgets/add_farm_dialog.dart';
import 'widgets/add_farm_expense_sheet.dart';
import 'widgets/add_farm_income_sheet.dart';
import 'widgets/add_parchi_sheet.dart';
import 'widgets/add_season_dialog.dart';
import 'widgets/expense_detail_sheet.dart';
import 'widgets/record_payment_sheet.dart';

class FarmDetailScreen extends ConsumerStatefulWidget {
  const FarmDetailScreen({super.key, required this.farmId});

  final int farmId;

  @override
  ConsumerState<FarmDetailScreen> createState() => _FarmDetailScreenState();
}

class _FarmDetailScreenState extends ConsumerState<FarmDetailScreen> {
  int? _selectedSeasonId;

  Future<void> _confirmAndCompleteCrop(CropCycleSummary cycle) async {
    final ok = await AppConfirmDialog.show(
      context,
      title: 'Mark Crop as Completed?',
      message:
          'Are you sure you want to mark "${cycle.season.name}" as Completed? All its expenses, payments, and income will be preserved in historical records.',
      confirmLabel: 'Mark as Completed',
    );
    if (ok && mounted) {
      await ref
          .read(accountingRepositoryProvider)
          .completeCropCycle(cycle.season.id);
      invalidateLedger(ref);
    }
  }

  @override
  Widget build(BuildContext context) {
    final farmAsync = ref.watch(farmByIdProvider(widget.farmId));
    final lifetimeAsync = ref.watch(farmLifetimeSummaryProvider(widget.farmId));
    final expensesAsync = ref.watch(
      farmExpensesProvider((
        farmId: widget.farmId,
        seasonId: _selectedSeasonId,
      )),
    );
    final incomesAsync = ref.watch(
      farmIncomesProvider((farmId: widget.farmId, seasonId: _selectedSeasonId)),
    );

    return farmAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('Error: $e'))),
      data: (farm) {
        if (farm == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Farm not found')),
          );
        }

        final lifetime = lifetimeAsync.valueOrNull;
        final cropCycles = lifetime?.cropCycles ?? [];
        final selectedCycle = _selectedSeasonId == null
            ? null
            : cropCycles
                  .where((c) => c.season.id == _selectedSeasonId)
                  .firstOrNull;

        final expenses = expensesAsync.valueOrNull ?? [];
        final incomes = incomesAsync.valueOrNull ?? [];

        final totalCost = expenses.fold<int>(
          0,
          (s, e) => s + e.expense.totalAmountPaise,
        );
        final totalPaid = expenses.fold<int>(
          0,
          (s, e) => s + e.paidAmountPaise,
        );
        final outstanding = (totalCost - totalPaid).clamp(0, totalCost);
        final totalIncome = incomes.fold<int>(0, (s, i) => s + i.amountPaise);
        final netProfit = totalIncome - totalCost;

        return DefaultTabController(
          length: 4,
          child: Scaffold(
            appBar: AppBar(
              title: Text(farm.name),
              actions: [
                IconButton(
                  tooltip: 'Edit Farm',
                  onPressed: () =>
                      AddFarmDialog.show(context, existingFarm: farm),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: 'Delete Farm',
                  onPressed: () async {
                    final ok = await AppConfirmDialog.show(
                      context,
                      title: 'Delete Farm?',
                      message:
                          'This will delete "${farm.name}" and all its crop cycles, expenses, and income records.',
                      confirmLabel: 'Delete',
                      isDestructive: true,
                    );
                    if (ok && context.mounted) {
                      await ref
                          .read(accountingRepositoryProvider)
                          .deleteFarm(farm.id);
                      invalidateLedger(ref);
                      if (context.mounted) context.pop();
                    }
                  },
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
              bottom: const TabBar(
                isScrollable: false,
                labelColor: AppColors.primary,
                indicatorColor: AppColors.primary,
                tabs: [
                  Tab(text: 'Overview'),
                  Tab(text: 'Expenses'),
                  Tab(text: 'Income'),
                  Tab(text: 'History'),
                ],
              ),
            ),
            body: Column(
              children: [
                _CropCycleBar(
                  cropCycles: cropCycles,
                  selectedSeasonId: _selectedSeasonId,
                  onSelect: (id) => setState(() => _selectedSeasonId = id),
                  onAddCrop: () async {
                    final id = await AddSeasonDialog.show(
                      context,
                      farmId: farm.id,
                    );
                    if (id != null) setState(() => _selectedSeasonId = id);
                  },
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _OverviewTab(
                        farmId: farm.id,
                        selectedCycle: selectedCycle,
                        lifetime: lifetime,
                        totalCost: totalCost,
                        totalPaid: totalPaid,
                        outstanding: outstanding,
                        totalIncome: totalIncome,
                        netProfit: netProfit,
                        onSelectCycle: (id) =>
                            setState(() => _selectedSeasonId = id),
                        onAddCrop: () async {
                          final id = await AddSeasonDialog.show(
                            context,
                            farmId: farm.id,
                          );
                          if (id != null) {
                            setState(() => _selectedSeasonId = id);
                          }
                        },
                        onCompleteCycle: _confirmAndCompleteCrop,
                      ),
                      _ExpensesTab(
                        farmId: farm.id,
                        seasonId: _selectedSeasonId,
                        expenses: expenses,
                      ),
                      _IncomeTab(
                        farmId: farm.id,
                        seasonId: _selectedSeasonId,
                        incomes: incomes,
                      ),
                      _HistoryTab(expenses: expenses, incomes: incomes),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CropCycleBar extends StatelessWidget {
  const _CropCycleBar({
    required this.cropCycles,
    required this.selectedSeasonId,
    required this.onSelect,
    required this.onAddCrop,
  });

  final List<CropCycleSummary> cropCycles;
  final int? selectedSeasonId;
  final ValueChanged<int?> onSelect;
  final VoidCallback onAddCrop;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Center(
            child: ChoiceChip(
              label: const Text('Lifetime (All)'),
              selected: selectedSeasonId == null,
              onSelected: (_) => onSelect(null),
            ),
          ),
          for (final c in cropCycles) ...[
            const SizedBox(width: 8),
            Center(
              child: ChoiceChip(
                label: Text(
                  c.isCompleted ? '${c.season.name} ✓' : c.season.name,
                ),
                selected: selectedSeasonId == c.season.id,
                onSelected: (_) => onSelect(c.season.id),
              ),
            ),
          ],
          const SizedBox(width: 8),
          Center(
            child: ActionChip(
              avatar: const Icon(Icons.add, size: 16),
              label: const Text('+ नई फसल'),
              onPressed: onAddCrop,
            ),
          ),
        ],
      ),
    );
  }
}

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({
    required this.farmId,
    required this.selectedCycle,
    required this.lifetime,
    required this.totalCost,
    required this.totalPaid,
    required this.outstanding,
    required this.totalIncome,
    required this.netProfit,
    required this.onSelectCycle,
    required this.onAddCrop,
    required this.onCompleteCycle,
  });

  final int farmId;
  final CropCycleSummary? selectedCycle;
  final FarmLifetimeSummary? lifetime;
  final int totalCost;
  final int totalPaid;
  final int outstanding;
  final int totalIncome;
  final int netProfit;
  final ValueChanged<int?> onSelectCycle;
  final VoidCallback onAddCrop;
  final Future<void> Function(CropCycleSummary) onCompleteCycle;

  @override
  Widget build(BuildContext context) {
    final isProfit = netProfit >= 0;
    final cycles = lifetime?.cropCycles ?? [];
    final activeNames =
        lifetime?.activeCrops.map((c) => c.season.name).join(', ') ?? '';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (selectedCycle != null) ...[
          AppCard(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              selectedCycle!.season.name,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          StatusBadge(
                            label: selectedCycle!.isCompleted
                                ? 'Completed'
                                : 'Active',
                            tone: selectedCycle!.isCompleted
                                ? BadgeTone.neutral
                                : BadgeTone.success,
                          ),
                        ],
                      ),
                      if (selectedCycle!.season.startDate != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Sowing: ${DateFormatter.short(selectedCycle!.season.startDate!)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (selectedCycle!.isActive)
                  OutlinedButton(
                    onPressed: () => onCompleteCycle(selectedCycle!),
                    child: const Text('Mark as Completed'),
                  )
                else
                  TextButton(
                    onPressed: () => onSelectCycle(null),
                    child: const Text('Lifetime'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        AppCard(
          backgroundColor: isProfit
              ? AppColors.successSoft
              : AppColors.expenseSoft,
          borderColor: isProfit
              ? AppColors.success.withValues(alpha: 0.3)
              : AppColors.expense.withValues(alpha: 0.3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                selectedCycle == null
                    ? (isProfit ? 'Farm Lifetime Profit' : 'Farm Lifetime Loss')
                    : (isProfit ? 'Crop Net Profit' : 'Crop Net Loss'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isProfit ? AppColors.success : AppColors.expense,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                MoneyFormatter.format(netProfit.abs()),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: isProfit ? AppColors.success : AppColors.expense,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Income (${MoneyFormatter.format(totalIncome)}) − Cost (${MoneyFormatter.format(totalCost)})',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              if (selectedCycle == null && cycles.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Crop Cycles: ${cycles.length} • Active: ${activeNames.isEmpty ? 'None' : activeNames}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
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
              label: selectedCycle == null
                  ? 'Historical Cost'
                  : 'Crop Total Cost',
              value: MoneyFormatter.format(totalCost),
              icon: Icons.agriculture_rounded,
              valueColor: AppColors.expense,
              iconBgColor: AppColors.expenseSoft,
            ),
            SummaryMetricCard(
              label: selectedCycle == null
                  ? 'Historical Income'
                  : 'Crop Total Income',
              value: MoneyFormatter.format(totalIncome),
              icon: Icons.eco_rounded,
              valueColor: AppColors.success,
              iconBgColor: AppColors.successSoft,
            ),
            SummaryMetricCard(
              label: 'Amount Paid',
              value: MoneyFormatter.format(totalPaid),
              icon: Icons.check_circle_outline,
            ),
            SummaryMetricCard(
              label: 'Outstanding Due',
              value: MoneyFormatter.format(outstanding),
              icon: Icons.pending_actions_rounded,
              valueColor: AppColors.warning,
              iconBgColor: AppColors.warningSoft,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => AddFarmExpenseSheet.show(
                  context,
                  initialFarmId: farmId,
                  initialSeasonId: selectedCycle?.season.id,
                ),
                icon: const Icon(Icons.add),
                label: const Text('Add Expense'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => AddParchiSheet.show(
                  context,
                  initialFarmId: farmId,
                  initialSeasonId: selectedCycle?.season.id,
                ),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('+ गन्ने की पर्ची'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => AddFarmIncomeSheet.show(
              context,
              initialFarmId: farmId,
              initialSeasonId: selectedCycle?.season.id,
            ),
            icon: const Icon(Icons.eco_outlined),
            label: const Text('Add Crop Sale / Other Income'),
          ),
        ),
        if (selectedCycle == null) ...[
          const SizedBox(height: 22),
          SectionHeader(
            title: 'Crop Cycles (${cycles.length})',
            actionLabel: '+ नई फसल',
            onAction: onAddCrop,
          ),
          const SizedBox(height: 10),
          if (cycles.isEmpty)
            AppCard(
              child: EmptyStateWidget(
                icon: Icons.grass_outlined,
                title: 'No crop cycles yet',
                subtitle: 'Tap "+ नई फसल" to track Wheat, Paddy, Sugarcane, or any seasonal crop separately.',
                actionLabel: '+ नई फसल',
                onAction: onAddCrop,
              ),
            )
          else
            ...cycles.map(
              (cycle) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _CropCycleCard(
                  cycle: cycle,
                  onTap: () => onSelectCycle(cycle.season.id),
                  onComplete: cycle.isActive
                      ? () => onCompleteCycle(cycle)
                      : null,
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _CropCycleCard extends StatelessWidget {
  const _CropCycleCard({
    required this.cycle,
    required this.onTap,
    this.onComplete,
  });

  final CropCycleSummary cycle;
  final VoidCallback onTap;
  final VoidCallback? onComplete;

  @override
  Widget build(BuildContext context) {
    final profit = cycle.netProfitPaise;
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
                  cycle.season.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              StatusBadge(
                label: cycle.isCompleted ? 'Completed' : 'Active',
                tone: cycle.isCompleted ? BadgeTone.neutral : BadgeTone.success,
              ),
            ],
          ),
          if (cycle.season.startDate != null) ...[
            const SizedBox(height: 4),
            Text(
              'Sown: ${DateFormatter.short(cycle.season.startDate!)}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _miniStat(
                  'Cost',
                  MoneyFormatter.format(cycle.totalCostPaise),
                  AppColors.expense,
                ),
              ),
              Expanded(
                child: _miniStat(
                  'Income',
                  MoneyFormatter.format(cycle.totalIncomePaise),
                  AppColors.success,
                ),
              ),
              Expanded(
                child: _miniStat(
                  isProfit ? 'Profit' : 'Loss',
                  MoneyFormatter.format(profit.abs()),
                  isProfit ? AppColors.success : AppColors.expense,
                ),
              ),
              Expanded(
                child: _miniStat(
                  'Due',
                  MoneyFormatter.format(cycle.outstandingPaise),
                  cycle.outstandingPaise > 0
                      ? AppColors.warning
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
          if (onComplete != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: onComplete,
                child: const Text('Mark as Completed'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _miniStat(String label, String value, Color color) {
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
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _ExpensesTab extends ConsumerWidget {
  const _ExpensesTab({
    required this.farmId,
    required this.seasonId,
    required this.expenses,
  });

  final int farmId;
  final int? seasonId;
  final List<FarmExpenseDetail> expenses;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => AddFarmExpenseSheet.show(
          context,
          initialFarmId: farmId,
          initialSeasonId: seasonId,
        ),
        icon: const Icon(Icons.add),
        label: const Text('Add Expense'),
      ),
      body: expenses.isEmpty
          ? EmptyStateWidget(
              icon: Icons.receipt_long_outlined,
              title: 'No farm expenses yet',
              subtitle: 'Record ploughing, sowing, seeds, fertilizers, irrigation, or labour wages.',
              actionLabel: 'Add Expense',
              onAction: () => AddFarmExpenseSheet.show(
                context,
                initialFarmId: farmId,
                initialSeasonId: seasonId,
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
              itemCount: expenses.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final detail = expenses[index];
                final e = detail.expense;
                final tone = switch (detail.paymentStatus) {
                  'Paid' => BadgeTone.success,
                  'Partial' => BadgeTone.warning,
                  _ => BadgeTone.expense,
                };

                return AppCard(
                  onTap: () => ExpenseDetailSheet.show(context, detail: detail),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              e.title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          StatusBadge(label: detail.paymentStatus, tone: tone),
                          PopupMenuButton<String>(
                            onSelected: (action) async {
                              if (action == 'edit') {
                                await AddFarmExpenseSheet.show(
                                  context,
                                  initialFarmId: farmId,
                                  existingExpense: detail,
                                );
                              } else if (action == 'delete') {
                                final ok = await AppConfirmDialog.show(
                                  context,
                                  title: 'Delete Expense?',
                                  message:
                                      'Deleting "${e.title}" will also remove its linked payments and recalculate cash balance.',
                                  confirmLabel: 'Delete',
                                  isDestructive: true,
                                );
                                if (ok) {
                                  await ref
                                      .read(accountingRepositoryProvider)
                                      .deleteFarmExpense(e.id);
                                  invalidateLedger(ref);
                                }
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${detail.category.name} • ${DateFormatter.short(e.workDate)}'
                        '${detail.person != null ? ' • ${detail.person!.name}' : ''}'
                        '${detail.season != null ? ' • ${detail.season!.name}' : ''}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (detail.workers.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: detail.workers
                              .map(
                                (w) => Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    '${w.person.name}: ${MoneyFormatter.format(w.allocation.wageAmountPaise)}',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Cost: ${MoneyFormatter.format(e.totalAmountPaise)}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            'Paid: ${MoneyFormatter.format(detail.paidAmountPaise)}',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.success,
                            ),
                          ),
                          if (detail.outstandingPaise > 0) ...[
                            const SizedBox(width: 10),
                            Text(
                              'Due: ${MoneyFormatter.format(detail.outstandingPaise)}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.warning,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (detail.outstandingPaise > 0) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: () => RecordPaymentSheet.show(
                              context,
                              expenseDetail: detail,
                            ),
                            child: const Text('Pay Remaining Due'),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _IncomeTab extends ConsumerWidget {
  const _IncomeTab({
    required this.farmId,
    required this.seasonId,
    required this.incomes,
  });

  final int farmId;
  final int? seasonId;
  final List<IncomeEntry> incomes;

  Future<void> _collectDialog(
    BuildContext context,
    WidgetRef ref,
    IncomeEntry inc,
  ) async {
    final pending = inc.amountPaise - inc.receivedPaise;
    final ctrl = TextEditingController(
      text: MoneyFormatter.toEditableString(pending),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Collect Pending Payment'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Amount Received (₹)',
            helperText: 'Pending: ${MoneyFormatter.format(pending)}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final paise = MoneyFormatter.parseRupeesToPaise(ctrl.text);
      if (paise != null && paise > 0 && paise <= pending) {
        await ref
            .read(accountingRepositoryProvider)
            .collectIncomeReceipt(
              incomeEntryId: inc.id,
              amountPaise: paise,
              date: DateTime.now(),
            );
        invalidateLedger(ref);
      }
    }
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => AddParchiSheet.show(
          context,
          initialFarmId: farmId,
          initialSeasonId: seasonId,
        ),
        icon: const Icon(Icons.add),
        label: const Text('+ गन्ने की पर्ची'),
      ),
      body: incomes.isEmpty
          ? EmptyStateWidget(
              icon: Icons.eco_outlined,
              title: 'No farm income recorded',
              subtitle:
                  'Record Sugarcane Parchi or other crop sales from this farm.',
              actionLabel: '+ गन्ने की पर्ची',
              onAction: () => AddParchiSheet.show(
                context,
                initialFarmId: farmId,
                initialSeasonId: seasonId,
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
              itemCount: incomes.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final inc = incomes[index];
                final pending = inc.amountPaise - inc.receivedPaise;
                return AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.successSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.eco_rounded,
                              color: AppColors.success,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  inc.title,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${inc.category} • ${DateFormatter.short(inc.incomeDate)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '+${MoneyFormatter.format(inc.amountPaise)}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.success,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 20),
                            onPressed: () async {
                              final ok = await AppConfirmDialog.show(
                                context,
                                title: 'Delete Income?',
                                message:
                                    'Remove "${inc.title}" from farm income?',
                                confirmLabel: 'Delete',
                                isDestructive: true,
                              );
                              if (ok) {
                                await ref
                                    .read(accountingRepositoryProvider)
                                    .deleteIncomeEntry(inc.id);
                                invalidateLedger(ref);
                              }
                            },
                          ),
                        ],
                      ),
                      if (pending > 0) ...[
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            StatusBadge(
                              label:
                                  'Mill Due: ${MoneyFormatter.format(pending)}',
                              tone: BadgeTone.warning,
                            ),
                            OutlinedButton(
                              onPressed: () =>
                                  _collectDialog(context, ref, inc),
                              child: const Text('Paisa Aaya'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _HistoryTab extends StatelessWidget {
  const _HistoryTab({required this.expenses, required this.incomes});

  final List<FarmExpenseDetail> expenses;
  final List<IncomeEntry> incomes;

  @override
  Widget build(BuildContext context) {
    final entries =
        <({DateTime date, String title, String sub, int amount, bool isIncome})>[
          for (final e in expenses)
            (
              date: e.expense.workDate,
              title: e.expense.title,
              sub:
                  'Expense (${e.paymentStatus}) • Paid ${MoneyFormatter.format(e.paidAmountPaise)}',
              amount: e.expense.totalAmountPaise,
              isIncome: false,
            ),
          for (final i in incomes)
            (
              date: i.incomeDate,
              title: i.title,
              sub: 'Income (${i.category})',
              amount: i.amountPaise,
              isIncome: true,
            ),
        ]..sort((a, b) => b.date.compareTo(a.date));

    if (entries.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.history_rounded,
        title: 'No history yet',
        subtitle: 'All expenses and income for this farm will appear here.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: entries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final item = entries[i];
        return AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${item.sub} • ${DateFormatter.short(item.date)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${item.isIncome ? '+' : '-'}${MoneyFormatter.format(item.amount)}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: item.isIncome ? AppColors.success : AppColors.expense,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
