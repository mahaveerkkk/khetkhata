import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;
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

  test('Crop cycles: multiple crops, completion, independent accounting & farm lifetime summary', () async {
    final farmId = await repo.createFarm(name: 'Nahar Wala Khet');
    final cats = await repo.getExpenseCategories();

    // Crop 1: Wheat 2026-27
    final wheatId = await repo.createSeason(
      farmId: farmId,
      name: 'Wheat 2026–27',
      cropName: 'Wheat',
      startDate: DateTime(2026, 11, 10),
    );

    await repo.addFarmExpense(
      farmId: farmId,
      seasonId: wheatId,
      categoryId: cats.first.id,
      title: 'Wheat Ploughing',
      totalAmountPaise: 400000, // ₹4,000
      workDate: DateTime(2026, 11, 12),
      paidNowPaise: 300000, // ₹3,000 paid, ₹1,000 due
    );
    await repo.addIncomeEntry(
      farmId: farmId,
      seasonId: wheatId,
      title: 'Wheat Harvest Sale',
      category: 'Crop Sale',
      amountPaise: 1200000, // ₹12,000
      incomeDate: DateTime(2027, 4, 5),
    );

    // Mark Crop 1 as Completed
    await repo.completeCropCycle(wheatId);

    // Crop 2: Paddy 2027 (starts with 0 expenses and 0 income)
    final paddyId = await repo.createSeason(
      farmId: farmId,
      name: 'Paddy 2027',
      cropName: 'Paddy',
      startDate: DateTime(2027, 6, 15),
    );

    var cycles = await repo.getCropCycleSummaries(farmId);
    final paddyInitial = cycles.firstWhere((c) => c.season.id == paddyId);
    expect(paddyInitial.totalCostPaise, 0);
    expect(paddyInitial.totalIncomePaise, 0);
    expect(paddyInitial.isActive, isTrue);

    // Record expenses & income on Paddy 2027
    await repo.addFarmExpense(
      farmId: farmId,
      seasonId: paddyId,
      categoryId: cats.first.id,
      title: 'Paddy Transplanting',
      totalAmountPaise: 250000, // ₹2,500
      workDate: DateTime(2027, 6, 20),
      paidNowPaise: 250000,
    );

    cycles = await repo.getCropCycleSummaries(farmId);
    final wheatCycle = cycles.firstWhere((c) => c.season.id == wheatId);
    final paddyCycle = cycles.firstWhere((c) => c.season.id == paddyId);

    expect(wheatCycle.isCompleted, isTrue);
    expect(wheatCycle.totalCostPaise, 400000);
    expect(wheatCycle.totalPaidPaise, 300000);
    expect(wheatCycle.outstandingPaise, 100000);
    expect(wheatCycle.totalIncomePaise, 1200000);
    expect(wheatCycle.netProfitPaise, 800000);

    expect(paddyCycle.isActive, isTrue);
    expect(paddyCycle.totalCostPaise, 250000);
    expect(paddyCycle.totalIncomePaise, 0);
    expect(paddyCycle.netProfitPaise, -250000);

    // Farm Lifetime Summary aggregates both without duplicating
    final lifetime = await repo.getFarmLifetimeSummary(farmId);
    expect(lifetime, isNotNull);
    expect(lifetime!.cropCycleCount, 2);
    expect(lifetime.activeCrops.length, 1);
    expect(lifetime.completedCrops.length, 1);
    expect(lifetime.totalCostPaise, 650000);
    expect(lifetime.totalPaidPaise, 550000);
    expect(lifetime.outstandingPaise, 100000);
    expect(lifetime.totalIncomePaise, 1200000);
    expect(lifetime.netProfitPaise, 550000);

    // Safe editing of historical completed crop record recalculates lifetime
    final wheatExpenses = await repo.getFarmExpenseDetails(
      farmId,
      seasonId: wheatId,
    );
    await repo.updateFarmExpense(
      expenseId: wheatExpenses.single.expense.id,
      categoryId: cats.first.id,
      title: 'Wheat Ploughing Updated',
      totalAmountPaise: 500000,
      workDate: DateTime(2026, 11, 12),
      seasonId: wheatId,
    );

    final updatedLifetime = await repo.getFarmLifetimeSummary(farmId);
    expect(updatedLifetime!.totalCostPaise, 750000);
    expect(updatedLifetime.netProfitPaise, 450000);
  });

  test(
    'Database migration from v1 to v2 preserves farms, seasons, and expenses',
    () async {
      configureTestSqlite();
      final tempDir = await Directory.systemTemp.createTemp('khetkhata_mig_');
      final dbFile = File('${tempDir.path}/test_v1.sqlite');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      // Simulate an existing v1 SQLite database before schema v2
      final rawDb = raw_sqlite.sqlite3.open(dbFile.path);
      rawDb.execute('''
      PRAGMA user_version = 1;
      CREATE TABLE cash_accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL DEFAULT 'cash',
        is_default INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now'))
      );
      CREATE TABLE farms (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        area_text TEXT,
        location TEXT,
        notes TEXT,
        is_archived INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now'))
      );
      CREATE TABLE seasons (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        farm_id INTEGER NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        crop_name TEXT,
        start_date INTEGER,
        end_date INTEGER,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now'))
      );
      CREATE TABLE expense_categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        icon_key TEXT NOT NULL DEFAULT 'receipt_long',
        is_custom INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now'))
      );
      CREATE TABLE people (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT,
        role TEXT,
        notes TEXT,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now'))
      );
      CREATE TABLE farm_expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        farm_id INTEGER NOT NULL REFERENCES farms(id) ON DELETE CASCADE,
        season_id INTEGER REFERENCES seasons(id) ON DELETE SET NULL,
        category_id INTEGER NOT NULL REFERENCES expense_categories(id),
        title TEXT NOT NULL,
        total_amount_paise INTEGER NOT NULL,
        work_date INTEGER NOT NULL,
        worker_count INTEGER,
        person_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
        description TEXT,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now')),
        updated_at INTEGER NOT NULL DEFAULT (strftime('%s','now'))
      );
      CREATE TABLE expense_workers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        expense_id INTEGER NOT NULL REFERENCES farm_expenses(id) ON DELETE CASCADE,
        person_id INTEGER NOT NULL REFERENCES people(id),
        wage_amount_paise INTEGER NOT NULL,
        notes TEXT
      );
      CREATE TABLE income_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        farm_id INTEGER REFERENCES farms(id) ON DELETE CASCADE,
        season_id INTEGER REFERENCES seasons(id) ON DELETE SET NULL,
        person_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
        account_id INTEGER NOT NULL REFERENCES cash_accounts(id),
        title TEXT NOT NULL,
        category TEXT NOT NULL,
        amount_paise INTEGER NOT NULL,
        received_paise INTEGER NOT NULL,
        income_date INTEGER NOT NULL,
        description TEXT,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now'))
      );
      CREATE TABLE loans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        person_id INTEGER NOT NULL REFERENCES people(id),
        direction TEXT NOT NULL,
        principal_paise INTEGER NOT NULL,
        account_id INTEGER NOT NULL REFERENCES cash_accounts(id),
        loan_date INTEGER NOT NULL,
        notes TEXT,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now'))
      );
      CREATE TABLE loan_repayments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        loan_id INTEGER NOT NULL REFERENCES loans(id) ON DELETE CASCADE,
        amount_paise INTEGER NOT NULL,
        account_id INTEGER NOT NULL REFERENCES cash_accounts(id),
        repayment_date INTEGER NOT NULL,
        notes TEXT,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now'))
      );
      CREATE TABLE cash_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        source_type TEXT NOT NULL,
        account_id INTEGER NOT NULL REFERENCES cash_accounts(id),
        to_account_id INTEGER REFERENCES cash_accounts(id),
        amount_paise INTEGER NOT NULL,
        category TEXT NOT NULL,
        title TEXT NOT NULL,
        date INTEGER NOT NULL,
        farm_id INTEGER REFERENCES farms(id) ON DELETE CASCADE,
        farm_expense_id INTEGER REFERENCES farm_expenses(id) ON DELETE CASCADE,
        income_entry_id INTEGER REFERENCES income_entries(id) ON DELETE CASCADE,
        person_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
        loan_id INTEGER REFERENCES loans(id) ON DELETE CASCADE,
        loan_repayment_id INTEGER REFERENCES loan_repayments(id) ON DELETE CASCADE,
        idempotency_key TEXT UNIQUE,
        description TEXT,
        created_at INTEGER NOT NULL DEFAULT (strftime('%s','now'))
      );
      INSERT INTO cash_accounts (id, name, type, is_default) VALUES (1, 'Cash in Hand', 'cash', 1);
      INSERT INTO expense_categories (id, name) VALUES (1, 'Ploughing');
      INSERT INTO farms (id, name) VALUES (1, 'Legacy Farm');
      INSERT INTO seasons (id, farm_id, name, crop_name, is_active) VALUES (1, 1, 'Wheat 2025-26', 'Wheat', 1);
      INSERT INTO seasons (id, farm_id, name, crop_name, is_active) VALUES (2, 1, 'Paddy 2025', 'Paddy', 0);
      INSERT INTO farm_expenses (id, farm_id, season_id, category_id, title, total_amount_paise, work_date) VALUES (1, 1, 1, 1, 'Old Ploughing', 200000, 1760000000);
    ''');
      rawDb.dispose();

      // Open with AppDatabase v2 -> triggers onUpgrade
      final migratedDb = AppDatabase.forTesting(NativeDatabase(dbFile));
      addTearDown(migratedDb.close);
      final migratedRepo = AccountingRepository(migratedDb);

      final cycles = await migratedRepo.getCropCycleSummaries(1);
      expect(cycles.length, 2);
      final wheat = cycles.firstWhere((c) => c.season.id == 1);
      final paddy = cycles.firstWhere((c) => c.season.id == 2);
      expect(wheat.isActive, isTrue);
      expect(wheat.season.status, 'active');
      expect(wheat.totalCostPaise, 200000);
      expect(paddy.isCompleted, isTrue);
      expect(paddy.season.status, 'completed');
    },
  );

  test('Backup v1 JSON restores cleanly into v2 schema', () async {
    final v1Json = jsonEncode({
      'app': 'KhetKhata',
      'backupVersion': 1,
      'schemaVersion': 1,
      'data': {
        'cashAccounts': [
          {
            'id': 1,
            'name': 'Cash in Hand',
            'type': 'cash',
            'isDefault': true,
            'createdAt': 1760000000000,
          },
        ],
        'expenseCategories': [
          {
            'id': 1,
            'name': 'Seeds',
            'iconKey': 'spa',
            'isCustom': false,
            'createdAt': 1760000000000,
          },
        ],
        'people': [],
        'farms': [
          {
            'id': 1,
            'name': 'V1 Farm',
            'isArchived': false,
            'createdAt': 1760000000000,
          },
        ],
        'seasons': [
          {
            'id': 1,
            'farmId': 1,
            'name': 'Wheat 2025',
            'isActive': true,
            'createdAt': 1760000000000,
          },
        ],
        'farmExpenses': [],
        'expenseWorkers': [],
        'incomeEntries': [],
        'loans': [],
        'loanRepayments': [],
        'cashTransactions': [],
      },
    });

    final db2 = openTestDatabase();
    addTearDown(db2.close);
    await BackupService(db2).restoreFromJsonString(v1Json);

    final cycles = await AccountingRepository(db2).getCropCycleSummaries(1);
    expect(cycles.length, 1);
    expect(cycles.single.isActive, isTrue);
  });

  test(
    'findOrCreatePerson auto-creates new worker and reuses existing',
    () async {
      final id1 = await repo.findOrCreatePerson('Mohan Lal');
      final id2 = await repo.findOrCreatePerson('  mohan lal  ');
      final id3 = await repo.findOrCreatePerson('Kishan');
      expect(id1, id2);
      expect(id3, isNot(id1));
      final all = await repo.getPeople();
      expect(all.length, 2);
    },
  );

  test('Mid-season crop (8 Bigha Ganna): Opening Cash + Purana Kharch + Parchi + Collect Mill Due', () async {
    await repo.setOpeningCashBalance(amountPaise: 2000000);
    var dash = await repo.getDashboardSummary();
    expect(dash.cashBalancePaise, 2000000);
    expect(dash.totalIncomePaise, 0);

    final farmId = await repo.createFarm(
      name: 'Ganna Khet',
      areaText: '8 Bigha',
    );
    final seasonId = await repo.createSeason(
      farmId: farmId,
      name: 'Sugarcane 2026-27',
      cropName: 'Sugarcane',
    );
    final cats = await repo.getExpenseCategories();
    await repo.addFarmExpense(
      farmId: farmId,
      seasonId: seasonId,
      categoryId: cats.last.id,
      title: 'Purana Kharch',
      totalAmountPaise: 3000000,
      workDate: DateTime(2026, 10, 1),
      affectsCash: false,
    );

    dash = await repo.getDashboardSummary();
    expect(dash.cashBalancePaise, 2000000);
    expect(dash.totalFarmingCostPaise, 3000000);
    expect(dash.outstandingPayablesPaise, 0);

    final incomeId = await repo.recordSugarcaneParchi(
      farmId: farmId,
      seasonId: seasonId,
      parchiNumber: '1042',
      date: DateTime(2026, 12, 9),
      weightQuintals: 50,
      ratePerQuintalPaise: 37000,
      totalSalePaise: 1850000,
      receivedPaise: 0,
      labourCount: 4,
      labourWagePaise: 200000,
      labourPaidNowPaise: 200000,
      labourWorkerName: 'Ramesh',
    );

    dash = await repo.getDashboardSummary();
    expect(dash.totalIncomePaise, 1850000);
    expect(dash.receivablesPaise, 1850000);
    expect(dash.totalFarmingCostPaise, 3200000);
    expect(dash.cashBalancePaise, 1800000);

    await repo.collectIncomeReceipt(
      incomeEntryId: incomeId,
      amountPaise: 1850000,
      date: DateTime(2026, 12, 20),
    );

    dash = await repo.getDashboardSummary();
    expect(dash.receivablesPaise, 0);
    expect(dash.cashBalancePaise, 3650000);

    await repo.recordGeneralMoneyOut(
      title: 'Rashan',
      category: 'Household Expenses',
      amountPaise: 150000,
      date: DateTime(2026, 12, 10),
    );
    final spending = await repo.getSpendingBreakdown();
    expect(spending.farmSpentPaise, 3200000);
    expect(spending.homeAndGeneralSpentPaise, 150000);
    expect(spending.totalSpentPaise, 3350000);
  });
}
