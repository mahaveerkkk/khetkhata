import '../../core/database/app_database.dart';

class DashboardSummary {
  const DashboardSummary({
    required this.cashBalancePaise,
    required this.totalIncomePaise,
    required this.totalExpensesPaise,
    required this.totalFarmingCostPaise,
    required this.outstandingPayablesPaise,
    required this.receivablesPaise,
    required this.farmCount,
    required this.farmSummaries,
    required this.recentTransactions,
  });

  final int cashBalancePaise;
  final int totalIncomePaise;
  final int totalExpensesPaise;
  final int totalFarmingCostPaise;
  final int outstandingPayablesPaise;
  final int receivablesPaise;
  final int farmCount;
  final List<FarmSummary> farmSummaries;
  final List<CashTransactionWithMeta> recentTransactions;
}

class FarmSummary {
  const FarmSummary({
    required this.farm,
    required this.totalCostPaise,
    required this.totalPaidPaise,
    required this.outstandingPaise,
    required this.totalIncomePaise,
  });

  final Farm farm;
  final int totalCostPaise;
  final int totalPaidPaise;
  final int outstandingPaise;
  final int totalIncomePaise;

  int get netProfitPaise => totalIncomePaise - totalCostPaise;
}

class CropCycleSummary {
  const CropCycleSummary({
    required this.season,
    required this.totalCostPaise,
    required this.totalPaidPaise,
    required this.outstandingPaise,
    required this.totalIncomePaise,
    required this.expenseCount,
    required this.incomeCount,
  });

  final Season season;
  final int totalCostPaise;
  final int totalPaidPaise;
  final int outstandingPaise;
  final int totalIncomePaise;
  final int expenseCount;
  final int incomeCount;

  int get netProfitPaise => totalIncomePaise - totalCostPaise;
  bool get isCompleted => season.status == 'completed' || !season.isActive;
  bool get isActive => !isCompleted;
}

class FarmLifetimeSummary {
  const FarmLifetimeSummary({
    required this.farm,
    required this.totalCostPaise,
    required this.totalPaidPaise,
    required this.outstandingPaise,
    required this.totalIncomePaise,
    required this.cropCycles,
  });

  final Farm farm;
  final int totalCostPaise;
  final int totalPaidPaise;
  final int outstandingPaise;
  final int totalIncomePaise;
  final List<CropCycleSummary> cropCycles;

  int get netProfitPaise => totalIncomePaise - totalCostPaise;
  int get cropCycleCount => cropCycles.length;
  List<CropCycleSummary> get activeCrops =>
      cropCycles.where((c) => c.isActive).toList();
  List<CropCycleSummary> get completedCrops =>
      cropCycles.where((c) => c.isCompleted).toList();
}

class WorkerAllocationInput {
  const WorkerAllocationInput({
    required this.personId,
    required this.wageAmountPaise,
    this.notes,
  });

  final int personId;
  final int wageAmountPaise;
  final String? notes;
}

class ExpenseWorkerDetail {
  const ExpenseWorkerDetail({required this.allocation, required this.person});

  final ExpenseWorker allocation;
  final Person person;
}

class FarmExpenseDetail {
  const FarmExpenseDetail({
    required this.expense,
    required this.category,
    required this.paidAmountPaise,
    required this.payments,
    required this.workers,
    this.person,
    this.season,
  });

  final FarmExpense expense;
  final ExpenseCategory category;
  final int paidAmountPaise;
  final List<CashTransaction> payments;
  final List<ExpenseWorkerDetail> workers;
  final Person? person;
  final Season? season;

  int get outstandingPaise => (expense.totalAmountPaise - paidAmountPaise)
      .clamp(0, expense.totalAmountPaise);

  String get paymentStatus {
    if (paidAmountPaise <= 0) return 'Unpaid';
    if (paidAmountPaise >= expense.totalAmountPaise) return 'Paid';
    return 'Partial';
  }
}

class CashAccountBalance {
  const CashAccountBalance({required this.account, required this.balancePaise});

  final CashAccount account;
  final int balancePaise;
}

class CashTransactionWithMeta {
  const CashTransactionWithMeta({
    required this.transaction,
    this.farmName,
    this.personName,
    this.accountName,
    this.toAccountName,
  });

  final CashTransaction transaction;
  final String? farmName;
  final String? personName;
  final String? accountName;
  final String? toAccountName;
}

class LoanSummary {
  const LoanSummary({
    required this.loan,
    required this.person,
    required this.repaidPaise,
    required this.repayments,
  });

  final Loan loan;
  final Person person;
  final int repaidPaise;
  final List<LoanRepayment> repayments;

  int get outstandingPaise =>
      (loan.principalPaise - repaidPaise).clamp(0, loan.principalPaise);

  bool get isSettled => outstandingPaise == 0;
  bool get isBorrowed => loan.direction == 'borrowed';
}

class PersonSummary {
  const PersonSummary({
    required this.person,
    required this.totalGivenPaise,
    required this.totalReceivedPaise,
    required this.outstandingPayablePaise,
    required this.outstandingReceivablePaise,
  });

  final Person person;
  final int totalGivenPaise;
  final int totalReceivedPaise;
  final int outstandingPayablePaise;
  final int outstandingReceivablePaise;
}

class PersonDetailData {
  const PersonDetailData({
    required this.summary,
    required this.labourTransactions,
    required this.loans,
    required this.unpaidExpenses,
    required this.relatedFarms,
    required this.allTransactions,
  });

  final PersonSummary summary;
  final List<CashTransactionWithMeta> labourTransactions;
  final List<LoanSummary> loans;
  final List<FarmExpenseDetail> unpaidExpenses;
  final List<Farm> relatedFarms;
  final List<CashTransactionWithMeta> allTransactions;
}

class CategoryExpenseSummary {
  const CategoryExpenseSummary({
    required this.categoryName,
    required this.totalPaise,
  });

  final String categoryName;
  final int totalPaise;
}

class MonthlyExpenseSummary {
  const MonthlyExpenseSummary({required this.month, required this.totalPaise});

  final DateTime month;
  final int totalPaise;
}

class SeasonReportSummary {
  const SeasonReportSummary({
    required this.farmName,
    required this.seasonName,
    required this.totalCostPaise,
    required this.totalIncomePaise,
  });

  final String farmName;
  final String seasonName;
  final int totalCostPaise;
  final int totalIncomePaise;

  int get netProfitPaise => totalIncomePaise - totalCostPaise;
}

class ReportsData {
  const ReportsData({
    required this.overallIncomePaise,
    required this.overallExpensesPaise,
    required this.totalCashBalancePaise,
    required this.totalFarmingCostPaise,
    required this.outstandingPayablesPaise,
    required this.receivablesPaise,
    required this.farmSummaries,
    required this.categoryExpenses,
    required this.monthlyExpenses,
    required this.seasonReports,
  });

  final int overallIncomePaise;
  final int overallExpensesPaise;
  final int totalCashBalancePaise;
  final int totalFarmingCostPaise;
  final int outstandingPayablesPaise;
  final int receivablesPaise;
  final List<FarmSummary> farmSummaries;
  final List<CategoryExpenseSummary> categoryExpenses;
  final List<MonthlyExpenseSummary> monthlyExpenses;
  final List<SeasonReportSummary> seasonReports;
}

class PersonSpendingSummary {
  const PersonSpendingSummary({required this.name, required this.totalPaise});

  final String name;
  final int totalPaise;
}

class SpendingBreakdownData {
  const SpendingBreakdownData({
    required this.totalSpentPaise,
    required this.farmSpentPaise,
    required this.homeAndGeneralSpentPaise,
    required this.categoryTotals,
    required this.personTotals,
    required this.transactions,
  });

  final int totalSpentPaise;
  final int farmSpentPaise;
  final int homeAndGeneralSpentPaise;
  final List<CategoryExpenseSummary> categoryTotals;
  final List<PersonSpendingSummary> personTotals;
  final List<CashTransactionWithMeta> transactions;
}
