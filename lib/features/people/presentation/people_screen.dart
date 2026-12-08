import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utilities/money_formatter.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/providers/accounting_providers.dart';
import 'widgets/add_loan_sheet.dart';
import 'widgets/add_person_dialog.dart';

class PeopleScreen extends ConsumerWidget {
  const PeopleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final peopleAsync = ref.watch(peopleSummariesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('लोग (People)'),
        actions: [
          TextButton.icon(
            onPressed: () => AddLoanSheet.show(context),
            icon: const Icon(Icons.handshake_outlined, size: 18),
            label: const Text('Loan'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => AddPersonDialog.show(context),
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Add Person'),
      ),
      body: peopleAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (people) {
          if (people.isEmpty) {
            return EmptyStateWidget(
              icon: Icons.groups_outlined,
              title: 'No people added yet',
              subtitle: 'Add workers, suppliers, buyers, or lenders to track wages, dues, and loans.',
              actionLabel: 'Add Person',
              onAction: () => AddPersonDialog.show(context),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => invalidateLedger(ref),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: people.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = people[index];
                return AppCard(
                  onTap: () => context.push('/people/${item.person.id}'),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: AppColors.primarySoft,
                        child: Text(
                          item.person.name[0].toUpperCase(),
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.person.name,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Given: ${MoneyFormatter.format(item.totalGivenPaise)} • Recv: ${MoneyFormatter.format(item.totalReceivedPaise)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (item.outstandingPayablePaise > 0)
                            StatusBadge(
                              label:
                                  'Pay ${MoneyFormatter.format(item.outstandingPayablePaise)}',
                              tone: BadgeTone.warning,
                            ),
                          if (item.outstandingReceivablePaise > 0) ...[
                            const SizedBox(height: 4),
                            StatusBadge(
                              label:
                                  'Recv ${MoneyFormatter.format(item.outstandingReceivablePaise)}',
                              tone: BadgeTone.info,
                            ),
                          ],
                          if (item.outstandingPayablePaise == 0 &&
                              item.outstandingReceivablePaise == 0)
                            const StatusBadge(
                              label: 'Settled',
                              tone: BadgeTone.success,
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
