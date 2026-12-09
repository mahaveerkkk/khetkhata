import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../models/accounting_models.dart';
import 'database_provider.dart';

/// Incremented whenever any database mutation happens so all dependent
/// accounting providers recalculate immediately from stored records.
final ledgerRevisionProvider = StateProvider<int>((ref) => 0);

void invalidateLedger(WidgetRef ref) {
  ref.read(ledgerRevisionProvider.notifier).state++;
}

final dashboardSummaryProvider = FutureProvider<DashboardSummary>((ref) {
  ref.watch(ledgerRevisionProvider);
  return ref.watch(accountingRepositoryProvider).getDashboardSummary();
});

final farmSummariesProvider = FutureProvider<List<FarmSummary>>((ref) {
  ref.watch(ledgerRevisionProvider);
  return ref.watch(accountingRepositoryProvider).getFarmSummaries();
});

final farmByIdProvider = FutureProvider.family<Farm?, int>((ref, farmId) {
  ref.watch(ledgerRevisionProvider);
  return ref.watch(accountingRepositoryProvider).getFarmById(farmId);
});

final farmSeasonsProvider = FutureProvider.family<List<Season>, int>((
  ref,
  farmId,
) {
  ref.watch(ledgerRevisionProvider);
  return ref.watch(accountingRepositoryProvider).getSeasonsForFarm(farmId);
});

final cropCycleSummariesProvider =
    FutureProvider.family<List<CropCycleSummary>, int>((ref, farmId) {
      ref.watch(ledgerRevisionProvider);
      return ref
          .watch(accountingRepositoryProvider)
          .getCropCycleSummaries(farmId);
    });

final farmLifetimeSummaryProvider =
    FutureProvider.family<FarmLifetimeSummary?, int>((ref, farmId) {
      ref.watch(ledgerRevisionProvider);
      return ref
          .watch(accountingRepositoryProvider)
          .getFarmLifetimeSummary(farmId);
    });

final farmExpensesProvider =
    FutureProvider.family<
      List<FarmExpenseDetail>,
      ({int farmId, int? seasonId})
    >((ref, arg) {
      ref.watch(ledgerRevisionProvider);
      return ref
          .watch(accountingRepositoryProvider)
          .getFarmExpenseDetails(arg.farmId, seasonId: arg.seasonId);
    });

final farmIncomesProvider =
    FutureProvider.family<List<IncomeEntry>, ({int farmId, int? seasonId})>((
      ref,
      arg,
    ) {
      ref.watch(ledgerRevisionProvider);
      return ref
          .watch(accountingRepositoryProvider)
          .getFarmIncomeEntries(arg.farmId, seasonId: arg.seasonId);
    });

final expenseCategoriesProvider = FutureProvider<List<ExpenseCategory>>((ref) {
  ref.watch(ledgerRevisionProvider);
  return ref.watch(accountingRepositoryProvider).getExpenseCategories();
});

final cashAccountsProvider = FutureProvider<List<CashAccount>>((ref) {
  ref.watch(ledgerRevisionProvider);
  return ref.watch(accountingRepositoryProvider).getCashAccounts();
});

final accountBalancesProvider = FutureProvider<List<CashAccountBalance>>((ref) {
  ref.watch(ledgerRevisionProvider);
  return ref.watch(accountingRepositoryProvider).getAccountBalances();
});

final cashTransactionsProvider =
    FutureProvider.family<List<CashTransactionWithMeta>, String?>((
      ref,
      typeFilter,
    ) {
      ref.watch(ledgerRevisionProvider);
      return ref
          .watch(accountingRepositoryProvider)
          .getCashTransactions(typeFilter: typeFilter, limit: 200);
    });

final unpaidFarmExpensesProvider = FutureProvider<List<FarmExpenseDetail>>((
  ref,
) {
  ref.watch(ledgerRevisionProvider);
  return ref.watch(accountingRepositoryProvider).getUnpaidFarmExpenses();
});

final peopleSummariesProvider = FutureProvider<List<PersonSummary>>((ref) {
  ref.watch(ledgerRevisionProvider);
  return ref.watch(accountingRepositoryProvider).getPeopleSummaries();
});

final peopleListProvider = FutureProvider<List<Person>>((ref) {
  ref.watch(ledgerRevisionProvider);
  return ref.watch(accountingRepositoryProvider).getPeople();
});

final personDetailProvider = FutureProvider.family<PersonDetailData?, int>((
  ref,
  personId,
) {
  ref.watch(ledgerRevisionProvider);
  return ref.watch(accountingRepositoryProvider).getPersonDetail(personId);
});

final reportsDataProvider =
    FutureProvider.family<ReportsData, ({DateTime? from, DateTime? to})>((
      ref,
      range,
    ) {
      ref.watch(ledgerRevisionProvider);
      return ref
          .watch(accountingRepositoryProvider)
          .getReportsData(from: range.from, to: range.to);
    });

final spendingBreakdownProvider =
    FutureProvider.family<
      SpendingBreakdownData,
      ({DateTime? from, DateTime? to})
    >((ref, range) {
      ref.watch(ledgerRevisionProvider);
      return ref
          .watch(accountingRepositoryProvider)
          .getSpendingBreakdown(from: range.from, to: range.to);
    });
