import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utilities/date_formatter.dart';
import '../../../core/utilities/money_formatter.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/summary_metric_card.dart';
import '../../../core/widgets/transaction_row.dart';
import '../../../shared/providers/accounting_providers.dart';
import '../../farms/presentation/widgets/record_payment_sheet.dart';
import 'widgets/add_loan_sheet.dart';
import 'widgets/loan_repayment_sheet.dart';

class PersonDetailScreen extends ConsumerWidget {
  const PersonDetailScreen({super.key, required this.personId});

  final int personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(personDetailProvider(personId));

    return detailAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('Error: $e'))),
      data: (detail) {
        if (detail == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Person not found')),
          );
        }

        final s = detail.summary;

        return Scaffold(
          appBar: AppBar(
            title: Text(s.person.name),
            actions: [
              TextButton.icon(
                onPressed: () =>
                    AddLoanSheet.show(context, initialPersonId: s.person.id),
                icon: const Icon(Icons.handshake_outlined, size: 18),
                label: const Text('Add Loan'),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              GridView.count(
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 1.6,
                children: [
                  SummaryMetricCard(
                    label: 'Total Given',
                    value: MoneyFormatter.format(s.totalGivenPaise),
                    icon: Icons.arrow_upward_rounded,
                    valueColor: AppColors.expense,
                    iconBgColor: AppColors.expenseSoft,
                  ),
                  SummaryMetricCard(
                    label: 'Total Received',
                    value: MoneyFormatter.format(s.totalReceivedPaise),
                    icon: Icons.arrow_downward_rounded,
                    valueColor: AppColors.success,
                    iconBgColor: AppColors.successSoft,
                  ),
                  SummaryMetricCard(
                    label: 'Outstanding Payable',
                    value: MoneyFormatter.format(s.outstandingPayablePaise),
                    icon: Icons.pending_actions_rounded,
                    valueColor: AppColors.warning,
                    iconBgColor: AppColors.warningSoft,
                  ),
                  SummaryMetricCard(
                    label: 'Outstanding Receivable',
                    value: MoneyFormatter.format(s.outstandingReceivablePaise),
                    icon: Icons.call_received_rounded,
                    valueColor: AppColors.info,
                    iconBgColor: AppColors.infoSoft,
                  ),
                ],
              ),
              if (detail.unpaidExpenses.isNotEmpty) ...[
                const SizedBox(height: 20),
                const SectionHeader(title: 'Pending Farm / Labour Dues'),
                const SizedBox(height: 8),
                ...detail.unpaidExpenses.map(
                  (exp) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  exp.expense.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Due: ${MoneyFormatter.format(exp.outstandingPaise)} • ${DateFormatter.short(exp.expense.workDate)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.warning,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton(
                            onPressed: () => RecordPaymentSheet.show(
                              context,
                              expenseDetail: exp,
                            ),
                            child: const Text('Settle'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              SectionHeader(
                title: 'Loans (Borrowing & Lending)',
                actionLabel: 'New Loan',
                onAction: () =>
                    AddLoanSheet.show(context, initialPersonId: s.person.id),
              ),
              const SizedBox(height: 8),
              if (detail.loans.isEmpty)
                const AppCard(
                  child: Text(
                    'No loans recorded with this person.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              else
                ...detail.loans.map(
                  (loanSum) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              StatusBadge(
                                label: loanSum.isBorrowed ? 'Borrowed' : 'Lent',
                                tone: loanSum.isBorrowed
                                    ? BadgeTone.warning
                                    : BadgeTone.info,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  MoneyFormatter.format(
                                    loanSum.loan.principalPaise,
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              if (!loanSum.isSettled)
                                OutlinedButton(
                                  onPressed: () => LoanRepaymentSheet.show(
                                    context,
                                    loanSummary: loanSum,
                                  ),
                                  child: const Text('Settle'),
                                )
                              else
                                const StatusBadge(
                                  label: 'Settled',
                                  tone: BadgeTone.success,
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Date: ${DateFormatter.short(loanSum.loan.loanDate)} • Repaid: ${MoneyFormatter.format(loanSum.repaidPaise)} • Remaining: ${MoneyFormatter.format(loanSum.outstandingPaise)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              const SectionHeader(title: 'Labour & Work Payments'),
              const SizedBox(height: 8),
              if (detail.labourTransactions.isEmpty)
                const AppCard(
                  child: Text(
                    'No labour or work payments recorded yet.',
                    style: TextStyle(color: AppColors.textSecondary),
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
                        i < detail.labourTransactions.length;
                        i++
                      ) ...[
                        if (i > 0) const Divider(),
                        TransactionRow(
                          title: detail.labourTransactions[i].transaction.title,
                          subtitle:
                              detail.labourTransactions[i].farmName ??
                              'General',
                          date: detail.labourTransactions[i].transaction.date,
                          amountPaise: detail
                              .labourTransactions[i]
                              .transaction
                              .amountPaise,
                          kind: TransactionKind.debit,
                        ),
                      ],
                    ],
                  ),
                ),
              if (detail.relatedFarms.isNotEmpty) ...[
                const SizedBox(height: 20),
                const SectionHeader(title: 'Related Farms'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: detail.relatedFarms
                      .map((f) => Chip(label: Text(f.name)))
                      .toList(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
