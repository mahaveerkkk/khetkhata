import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utilities/money_formatter.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/models/accounting_models.dart';
import '../../../shared/providers/accounting_providers.dart';
import 'widgets/add_farm_dialog.dart';

class FarmsScreen extends ConsumerWidget {
  const FarmsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final farmsAsync = ref.watch(farmSummariesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('खेत (Farms)')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => AddFarmDialog.show(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Farm'),
      ),
      body: farmsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (farms) {
          if (farms.isEmpty) {
            return EmptyStateWidget(
              icon: Icons.agriculture_outlined,
              title: 'No farms yet',
              subtitle: 'Create your first farm with just a name to start tracking costs, labour, and crop income.',
              actionLabel: 'Create Farm',
              onAction: () => AddFarmDialog.show(context),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => invalidateLedger(ref),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: farms.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) => _FarmCard(
                summary: farms[index],
                onTap: () => context.push('/farms/${farms[index].farm.id}'),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FarmCard extends StatelessWidget {
  const _FarmCard({required this.summary, required this.onTap});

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
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.landscape_rounded,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.farm.name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (summary.farm.areaText != null ||
                        summary.farm.location != null)
                      Text(
                        [
                          if (summary.farm.areaText != null)
                            summary.farm.areaText!,
                          if (summary.farm.location != null)
                            summary.farm.location!,
                        ].join(' • '),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              StatusBadge(
                label:
                    '${isProfit ? 'Profit' : 'Loss'} ${MoneyFormatter.format(profit.abs())}',
                tone: isProfit ? BadgeTone.success : BadgeTone.expense,
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _stat(
                  'Total Cost',
                  MoneyFormatter.format(summary.totalCostPaise),
                  AppColors.expense,
                ),
              ),
              Expanded(
                child: _stat(
                  'Total Income',
                  MoneyFormatter.format(summary.totalIncomePaise),
                  AppColors.success,
                ),
              ),
              Expanded(
                child: _stat(
                  'Pending Due',
                  MoneyFormatter.format(summary.outstandingPaise),
                  summary.outstandingPaise > 0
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

  Widget _stat(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}
