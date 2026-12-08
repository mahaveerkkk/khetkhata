import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:khetkhata/core/database/accounting_repository.dart';
import 'package:khetkhata/core/database/app_database.dart';
import 'package:khetkhata/core/errors/app_exception.dart';
import 'package:khetkhata/core/utilities/money_formatter.dart';
import 'package:khetkhata/features/backup/services/backup_service.dart';
import 'package:khetkhata/shared/models/accounting_models.dart';

import 'test_db_helper.dart';

void main() {
  late AppDatabase db;
  late AccountingRepository repo;

  setUp(() async {
    db = openTestDatabase();
    repo = AccountingRepository(db);
    await repo.getDefaultAccountId();
  });

  tearDown(() async {
    await db.close();
  });

  test('MoneyFormatter parses and formats exact integer paise', () {
    expect(MoneyFormatter.parseRupeesToPaise('5000'), 500000);
    expect(MoneyFormatter.parseRupeesToPaise('1,250.50'), 125050);
    expect(MoneyFormatter.parseRupeesToPaise('0'), 0);
    expect(MoneyFormatter.parseRupeesToPaise('-10'), isNull);
    expect(MoneyFormatter.format(500000), '₹5,000');
    expect(MoneyFormatter.format(125050), '₹1,250.50');
  });

  test('Farm expense, unpaid -> partial payment -> full settlement', () async {
    final farmId = await repo.createFarm(name: 'Purab Khet');
    final cats = await repo.getExpenseCategories();
    final harvestingCat = cats.firstWhere((c) => c.name.contains('Harvesting'));

    // 1. Record ₹5,000 harvesting expense with ₹0 paid now
    final expenseId = await repo.addFarmExpense(
      farmId: farmId,
      categoryId: harvestingCat.id,
      title: 'Wheat Harvesting',
      totalAmountPaise: 500000,
      workDate: DateTime(2026, 4, 10),
      paidNowPaise: 0,
    );

    var dash = await repo.getDashboardSummary();
    expect(dash.totalFarmingCostPaise, 500000);
    expect(dash.cashBalancePaise, 0); // Cash did not decrease
    expect(dash.outstandingPayablesPaise, 500000);

    // 2. Pay ₹2,000 partial payment
    await repo.recordExpensePayment(
      farmExpenseId: expenseId,
      amountPaise: 200000,
      date: DateTime(2026, 4, 12),
      idempotencyKey: 'pay-1',
    );

    dash = await repo.getDashboardSummary();
    expect(dash.totalFarmingCostPaise, 500000); // Still ₹5,000!
    expect(dash.cashBalancePaise, -200000); // Cash decreased by ₹2,000
    expect(dash.outstandingPayablesPaise, 300000); // ₹3,000 remaining

    final details = await repo.getFarmExpenseDetails(farmId);
    expect(details.single.paidAmountPaise, 200000);
    expect(details.single.outstandingPaise, 300000);
    expect(details.single.paymentStatus, 'Partial');

    // 3. Duplicate payment with same idempotencyKey is prevented
    await expectLater(
      repo.recordExpensePayment(
        farmExpenseId: expenseId,
        amountPaise: 100000,
        date: DateTime(2026, 4, 12),
        idempotencyKey: 'pay-1',
      ),
      throwsA(isA<DuplicateOperationException>()),
    );

    // 4. Overpayment is prevented
    await expectLater(
      repo.recordExpensePayment(
        farmExpenseId: expenseId,
        amountPaise: 400000,
        date: DateTime(2026, 4, 13),
      ),
      throwsA(isA<ValidationException>()),
    );

    // 5. Pay remaining ₹3,000
    await repo.recordExpensePayment(
      farmExpenseId: expenseId,
      amountPaise: 300000,
      date: DateTime(2026, 4, 15),
    );

    dash = await repo.getDashboardSummary();
    expect(dash.totalFarmingCostPaise, 500000);
    expect(dash.cashBalancePaise, -500000);
    expect(dash.outstandingPayablesPaise, 0);

    // 6. Paying again after full payment throws DuplicateOperationException
    await expectLater(
      repo.recordExpensePayment(
        farmExpenseId: expenseId,
        amountPaise: 100,
        date: DateTime(2026, 4, 16),
      ),
      throwsA(isA<DuplicateOperationException>()),
    );
  });

  test('Multiple workers with individual wages in one expense', () async {
    final farmId = await repo.createFarm(name: 'Dakshin Khet');
    final cats = await repo.getExpenseCategories();
    final rameshId = await repo.createPerson(name: 'Ramesh', role: 'Worker');
    final sureshId = await repo.createPerson(name: 'Suresh', role: 'Worker');

    await repo.addFarmExpense(
      farmId: farmId,
      categoryId: cats.first.id,
      title: 'Field Prep Labour',
      totalAmountPaise: 120000, // ₹1,200
      workDate: DateTime(2026, 5, 1),
      paidNowPaise: 120000,
      workers: [
        WorkerAllocationInput(personId: rameshId, wageAmountPaise: 70000),
        WorkerAllocationInput(personId: sureshId, wageAmountPaise: 50000),
      ],
    );

    final details = await repo.getFarmExpenseDetails(farmId);
    expect(details.single.workers.length, 2);
    expect(details.single.workers[0].allocation.wageAmountPaise, 70000);
    expect(details.single.workers[1].allocation.wageAmountPaise, 50000);
  });

  test(
    'Loans increase/decrease cash without counting as income or expense',
    () async {
      final lenderId = await repo.createPerson(
        name: 'Mahajan Ji',
        role: 'Lender',
      );

      // Borrow ₹10,000
      final loanId = await repo.recordLoan(
        personId: lenderId,
        direction: 'borrowed',
        principalPaise: 1000000,
        loanDate: DateTime(2026, 3, 1),
      );

      var dash = await repo.getDashboardSummary();
      expect(dash.cashBalancePaise, 1000000);
      expect(dash.totalIncomePaise, 0); // NOT income!
      expect(dash.outstandingPayablesPaise, 1000000);

      // Repay ₹4,000
      await repo.recordLoanRepayment(
        loanId: loanId,
        amountPaise: 400000,
        repaymentDate: DateTime(2026, 3, 15),
      );

      dash = await repo.getDashboardSummary();
      expect(dash.cashBalancePaise, 600000);
      expect(dash.totalExpensesPaise, 0); // NOT expense!
      expect(dash.outstandingPayablesPaise, 600000);
    },
  );

  test('Crop income, farm profit, seasons, and account transfers', () async {
    final farmId = await repo.createFarm(name: 'Nadi Wala Khet');
    final seasonId = await repo.createSeason(
      farmId: farmId,
      name: 'Wheat 2026-27',
    );
    final cats = await repo.getExpenseCategories();

    await repo.addFarmExpense(
      farmId: farmId,
      seasonId: seasonId,
      categoryId: cats.first.id,
      title: 'Sowing',
      totalAmountPaise: 300000, // ₹3,000
      workDate: DateTime(2026, 11, 1),
      paidNowPaise: 300000,
    );

    await repo.addIncomeEntry(
      farmId: farmId,
      seasonId: seasonId,
      title: 'Wheat Sale',
      category: 'Crop Sale',
      amountPaise: 1500000, // ₹15,000
      incomeDate: DateTime(2027, 4, 1),
    );

    final bankId = await repo.createCashAccount(name: 'SBI Bank', type: 'bank');
    final cashId = await repo.getDefaultAccountId();
    await repo.recordTransfer(
      fromAccountId: cashId,
      toAccountId: bankId,
      amountPaise: 500000,
      date: DateTime(2027, 4, 2),
    );

    final dash = await repo.getDashboardSummary();
    expect(dash.totalIncomePaise, 1500000);
    expect(dash.totalFarmingCostPaise, 300000);
    expect(
      dash.cashBalancePaise,
      1200000,
    ); // Transfer did not change total cash!
    expect(dash.farmSummaries.single.netProfitPaise, 1200000);
  });

  test('Editing and deleting transactions recalculates totals', () async {
    final farmId = await repo.createFarm(name: 'Test Khet');
    final cats = await repo.getExpenseCategories();

    final expId = await repo.addFarmExpense(
      farmId: farmId,
      categoryId: cats.first.id,
      title: 'Seeds',
      totalAmountPaise: 200000,
      workDate: DateTime(2026, 6, 1),
      paidNowPaise: 100000,
    );

    await repo.updateFarmExpense(
      expenseId: expId,
      categoryId: cats.first.id,
      title: 'Seeds Updated',
      totalAmountPaise: 250000,
      workDate: DateTime(2026, 6, 1),
    );

    var dash = await repo.getDashboardSummary();
    expect(dash.totalFarmingCostPaise, 250000);
    expect(dash.outstandingPayablesPaise, 150000);

    await repo.deleteFarmExpense(expId);
    dash = await repo.getDashboardSummary();
    expect(dash.totalFarmingCostPaise, 0);
    expect(dash.cashBalancePaise, 0);
    expect(dash.outstandingPayablesPaise, 0);
  });

  test(
    'Backup export, validation, and restore maintain relationships',
    () async {
      final farmId = await repo.createFarm(name: 'Backup Farm');
      final cats = await repo.getExpenseCategories();
      await repo.addFarmExpense(
        farmId: farmId,
        categoryId: cats.first.id,
        title: 'Fertilizer',
        totalAmountPaise: 450000,
        workDate: DateTime(2026, 7, 1),
        paidNowPaise: 200000,
      );

      final backupService = BackupService(db);
      final jsonStr = await backupService.exportToJsonString();

      // Corrupted JSON check
      expect(
        () => backupService.validateBackupJson('{bad json'),
        throwsA(isA<BackupException>()),
      );
      expect(
        () => backupService.validateBackupJson(jsonEncode({'app': 'OtherApp'})),
        throwsA(isA<BackupException>()),
      );

      // Restore into a brand-new database
      final db2 = openTestDatabase();
      addTearDown(db2.close);
      await BackupService(db2).restoreFromJsonString(jsonStr);

      final dash2 = await AccountingRepository(db2).getDashboardSummary();
      expect(dash2.farmCount, 1);
      expect(dash2.totalFarmingCostPaise, 450000);
      expect(dash2.cashBalancePaise, -200000);
      expect(dash2.outstandingPayablesPaise, 250000);
    },
  );
}
