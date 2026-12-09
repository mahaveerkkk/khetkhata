import 'package:drift/drift.dart';

import '../../shared/models/accounting_models.dart';
import '../errors/app_exception.dart';
import 'app_database.dart';

class AccountingRepository {
  AccountingRepository(this.db);

  final AppDatabase db;

  // ---------------------------------------------------------------------------
  // Cash Accounts
  // ---------------------------------------------------------------------------

  Future<List<CashAccount>> getCashAccounts() {
    return (db.select(db.cashAccounts)..orderBy([
          (t) => OrderingTerm.desc(t.isDefault),
          (t) => OrderingTerm.asc(t.id),
        ]))
        .get();
  }

  Future<int> getDefaultAccountId() async {
    final accounts = await getCashAccounts();
    if (accounts.isEmpty) {
      return db
          .into(db.cashAccounts)
          .insert(
            CashAccountsCompanion.insert(
              name: 'Cash in Hand',
              type: const Value('cash'),
              isDefault: const Value(true),
            ),
          );
    }
    return accounts.first.id;
  }

  Future<int> createCashAccount({
    required String name,
    String type = 'bank',
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Account name is required.');
    }
    return db
        .into(db.cashAccounts)
        .insert(CashAccountsCompanion.insert(name: trimmed, type: Value(type)));
  }

  Future<List<CashAccountBalance>> getAccountBalances() async {
    final accounts = await getCashAccounts();
    final txs = await db.select(db.cashTransactions).get();

    final balances = <int, int>{for (final a in accounts) a.id: 0};
    for (final tx in txs) {
      if (tx.type == 'money_in') {
        balances[tx.accountId] = (balances[tx.accountId] ?? 0) + tx.amountPaise;
      } else if (tx.type == 'money_out') {
        balances[tx.accountId] = (balances[tx.accountId] ?? 0) - tx.amountPaise;
      } else if (tx.type == 'transfer') {
        balances[tx.accountId] = (balances[tx.accountId] ?? 0) - tx.amountPaise;
        if (tx.toAccountId != null) {
          balances[tx.toAccountId!] =
              (balances[tx.toAccountId!] ?? 0) + tx.amountPaise;
        }
      }
    }

    return accounts
        .map(
          (a) =>
              CashAccountBalance(account: a, balancePaise: balances[a.id] ?? 0),
        )
        .toList();
  }

  Future<int> getTotalCashBalancePaise() async {
    final balances = await getAccountBalances();
    return balances.fold<int>(0, (sum, b) => sum + b.balancePaise);
  }

  // ---------------------------------------------------------------------------
  // Farms & Seasons
  // ---------------------------------------------------------------------------

  Future<int> createFarm({
    required String name,
    String? areaText,
    String? location,
    String? notes,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Farm name is required.');
    }
    return db
        .into(db.farms)
        .insert(
          FarmsCompanion.insert(
            name: trimmed,
            areaText: Value(_nullIfEmpty(areaText)),
            location: Value(_nullIfEmpty(location)),
            notes: Value(_nullIfEmpty(notes)),
          ),
        );
  }

  Future<void> updateFarm({
    required int id,
    required String name,
    String? areaText,
    String? location,
    String? notes,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Farm name is required.');
    }
    await (db.update(db.farms)..where((t) => t.id.equals(id))).write(
      FarmsCompanion(
        name: Value(trimmed),
        areaText: Value(_nullIfEmpty(areaText)),
        location: Value(_nullIfEmpty(location)),
        notes: Value(_nullIfEmpty(notes)),
      ),
    );
  }

  Future<void> deleteFarm(int id) async {
    await (db.delete(db.farms)..where((t) => t.id.equals(id))).go();
  }

  Future<List<Farm>> getFarms() {
    return (db.select(db.farms)
          ..where((t) => t.isArchived.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  Future<Farm?> getFarmById(int id) {
    return (db.select(
      db.farms,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<int> createSeason({
    required int farmId,
    required String name,
    String? cropName,
    DateTime? startDate,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Season name is required.');
    }
    return db
        .into(db.seasons)
        .insert(
          SeasonsCompanion.insert(
            farmId: farmId,
            name: trimmed,
            cropName: Value(_nullIfEmpty(cropName)),
            startDate: Value(startDate),
            isActive: const Value(true),
            status: const Value('active'),
          ),
        );
  }

  Future<void> completeCropCycle(int seasonId) async {
    final now = DateTime.now();
    await (db.update(db.seasons)..where((t) => t.id.equals(seasonId))).write(
      SeasonsCompanion(
        isActive: const Value(false),
        status: const Value('completed'),
        completedAt: Value(now),
        endDate: Value(now),
      ),
    );
  }

  Future<List<Season>> getSeasonsForFarm(int farmId) {
    return (db.select(db.seasons)
          ..where((t) => t.farmId.equals(farmId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.isActive),
            (t) => OrderingTerm.desc(t.createdAt),
          ]))
        .get();
  }

  Future<List<CropCycleSummary>> getCropCycleSummaries(int farmId) async {
    final farmSeasons = await getSeasonsForFarm(farmId);
    if (farmSeasons.isEmpty) return [];

    final expenses = await (db.select(
      db.farmExpenses,
    )..where((t) => t.farmId.equals(farmId))).get();
    final incomes = await (db.select(
      db.incomeEntries,
    )..where((t) => t.farmId.equals(farmId))).get();
    final txs =
        await (db.select(db.cashTransactions)..where(
              (t) =>
                  t.farmId.equals(farmId) &
                  t.type.equals('money_out') &
                  t.farmExpenseId.isNotNull(),
            ))
            .get();

    final paidByExpense = <int, int>{};
    for (final tx in txs) {
      paidByExpense[tx.farmExpenseId!] =
          (paidByExpense[tx.farmExpenseId!] ?? 0) + tx.amountPaise;
    }

    return farmSeasons.map((season) {
      final sExpenses = expenses.where((e) => e.seasonId == season.id).toList();
      final sIncomes = incomes.where((i) => i.seasonId == season.id).toList();

      var cost = 0;
      var paid = 0;
      for (final e in sExpenses) {
        cost += e.totalAmountPaise;
        final expPaid = e.affectsCash
            ? (paidByExpense[e.id] ?? 0).clamp(0, e.totalAmountPaise)
            : e.totalAmountPaise;
        paid += expPaid;
      }
      final income = sIncomes.fold<int>(0, (s, i) => s + i.amountPaise);

      return CropCycleSummary(
        season: season,
        totalCostPaise: cost,
        totalPaidPaise: paid,
        outstandingPaise: (cost - paid).clamp(0, cost),
        totalIncomePaise: income,
        expenseCount: sExpenses.length,
        incomeCount: sIncomes.length,
      );
    }).toList();
  }

  Future<FarmLifetimeSummary?> getFarmLifetimeSummary(int farmId) async {
    final farm = await getFarmById(farmId);
    if (farm == null) return null;

    final cropCycles = await getCropCycleSummaries(farmId);
    final expenses = await (db.select(
      db.farmExpenses,
    )..where((t) => t.farmId.equals(farmId))).get();
    final incomes = await (db.select(
      db.incomeEntries,
    )..where((t) => t.farmId.equals(farmId))).get();
    final txs =
        await (db.select(db.cashTransactions)..where(
              (t) =>
                  t.farmId.equals(farmId) &
                  t.type.equals('money_out') &
                  t.farmExpenseId.isNotNull(),
            ))
            .get();

    final paidByExpense = <int, int>{};
    for (final tx in txs) {
      paidByExpense[tx.farmExpenseId!] =
          (paidByExpense[tx.farmExpenseId!] ?? 0) + tx.amountPaise;
    }

    var totalCost = 0;
    var totalPaid = 0;
    for (final e in expenses) {
      totalCost += e.totalAmountPaise;
      final expPaid = e.affectsCash
          ? (paidByExpense[e.id] ?? 0).clamp(0, e.totalAmountPaise)
          : e.totalAmountPaise;
      totalPaid += expPaid;
    }
    final totalIncome = incomes.fold<int>(0, (s, i) => s + i.amountPaise);

    return FarmLifetimeSummary(
      farm: farm,
      totalCostPaise: totalCost,
      totalPaidPaise: totalPaid,
      outstandingPaise: (totalCost - totalPaid).clamp(0, totalCost),
      totalIncomePaise: totalIncome,
      cropCycles: cropCycles,
    );
  }

  Future<List<FarmSummary>> getFarmSummaries({
    DateTime? from,
    DateTime? to,
  }) async {
    final farms = await getFarms();
    final expenses = await db.select(db.farmExpenses).get();
    final incomes = await db.select(db.incomeEntries).get();
    final txs = await db.select(db.cashTransactions).get();

    final paidByExpense = <int, int>{};
    for (final tx in txs) {
      if (tx.type == 'money_out' && tx.farmExpenseId != null) {
        paidByExpense[tx.farmExpenseId!] =
            (paidByExpense[tx.farmExpenseId!] ?? 0) + tx.amountPaise;
      }
    }

    return farms.map((farm) {
      final farmExpenses = expenses.where((e) {
        if (e.farmId != farm.id) return false;
        if (from != null && e.workDate.isBefore(from)) return false;
        if (to != null && e.workDate.isAfter(to)) return false;
        return true;
      });
      final farmIncomes = incomes.where((i) {
        if (i.farmId != farm.id) return false;
        if (from != null && i.incomeDate.isBefore(from)) return false;
        if (to != null && i.incomeDate.isAfter(to)) return false;
        return true;
      });

      var totalCost = 0;
      var totalPaid = 0;
      for (final e in farmExpenses) {
        totalCost += e.totalAmountPaise;
        final paid = e.affectsCash
            ? (paidByExpense[e.id] ?? 0).clamp(0, e.totalAmountPaise)
            : e.totalAmountPaise;
        totalPaid += paid;
      }
      final totalIncome = farmIncomes.fold<int>(
        0,
        (sum, i) => sum + i.amountPaise,
      );

      return FarmSummary(
        farm: farm,
        totalCostPaise: totalCost,
        totalPaidPaise: totalPaid,
        outstandingPaise: (totalCost - totalPaid).clamp(0, totalCost),
        totalIncomePaise: totalIncome,
      );
    }).toList();
  }

  // ---------------------------------------------------------------------------
  // Expense Categories
  // ---------------------------------------------------------------------------

  Future<List<ExpenseCategory>> getExpenseCategories() {
    return (db.select(
      db.expenseCategories,
    )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
  }

  Future<int> createCustomCategory(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Category name is required.');
    }
    return db
        .into(db.expenseCategories)
        .insert(
          ExpenseCategoriesCompanion.insert(
            name: trimmed,
            iconKey: const Value('label'),
            isCustom: const Value(true),
          ),
        );
  }

  // ---------------------------------------------------------------------------
  // Farm Expenses & Linked Payments
  // ---------------------------------------------------------------------------

  Future<int> addFarmExpense({
    required int farmId,
    required int categoryId,
    required String title,
    required int totalAmountPaise,
    required DateTime workDate,
    int paidNowPaise = 0,
    int? accountId,
    int? seasonId,
    int? personId,
    int? workerCount,
    String? description,
    List<WorkerAllocationInput> workers = const [],
    String? idempotencyKey,
    bool affectsCash = true,
  }) async {
    if (totalAmountPaise <= 0) {
      throw const ValidationException('Expense amount must be greater than 0.');
    }
    if (paidNowPaise < 0 || paidNowPaise > totalAmountPaise) {
      throw const ValidationException(
        'Paid amount must be between 0 and total expense amount.',
      );
    }
    if (workers.isNotEmpty) {
      final workerSum = workers.fold<int>(
        0,
        (sum, w) => sum + w.wageAmountPaise,
      );
      if (workerSum > totalAmountPaise) {
        throw const ValidationException(
          'Sum of worker wages cannot exceed total expense amount.',
        );
      }
    }

    final resolvedAccountId = accountId ?? await getDefaultAccountId();

    return db.transaction(() async {
      if (idempotencyKey != null) {
        final dup =
            await (db.select(db.cashTransactions)
                  ..where((t) => t.idempotencyKey.equals(idempotencyKey)))
                .getSingleOrNull();
        if (dup != null) {
          throw const DuplicateOperationException(
            'This payment has already been recorded.',
          );
        }
      }

      final expenseId = await db
          .into(db.farmExpenses)
          .insert(
            FarmExpensesCompanion.insert(
              farmId: farmId,
              seasonId: Value(seasonId),
              categoryId: categoryId,
              title: title.trim(),
              totalAmountPaise: totalAmountPaise,
              workDate: workDate,
              workerCount: Value(
                workerCount ?? (workers.isNotEmpty ? workers.length : null),
              ),
              personId: Value(personId),
              description: Value(_nullIfEmpty(description)),
              affectsCash: Value(affectsCash),
            ),
          );

      if (workers.isNotEmpty) {
        await db.batch((b) {
          b.insertAll(
            db.expenseWorkers,
            workers
                .map(
                  (w) => ExpenseWorkersCompanion.insert(
                    expenseId: expenseId,
                    personId: w.personId,
                    wageAmountPaise: w.wageAmountPaise,
                    notes: Value(_nullIfEmpty(w.notes)),
                  ),
                )
                .toList(),
          );
        });
      }

      if (affectsCash && paidNowPaise > 0) {
        await db
            .into(db.cashTransactions)
            .insert(
              CashTransactionsCompanion.insert(
                type: 'money_out',
                sourceType: 'farm_expense_payment',
                accountId: resolvedAccountId,
                amountPaise: paidNowPaise,
                category: 'Farm Expense',
                title: title.trim(),
                date: workDate,
                farmId: Value(farmId),
                farmExpenseId: Value(expenseId),
                personId: Value(personId),
                idempotencyKey: Value(idempotencyKey),
                description: Value(_nullIfEmpty(description)),
              ),
            );
      }

      return expenseId;
    });
  }

  Future<void> updateFarmExpense({
    required int expenseId,
    required int categoryId,
    required String title,
    required int totalAmountPaise,
    required DateTime workDate,
    int? seasonId,
    int? personId,
    int? workerCount,
    String? description,
  }) async {
    if (totalAmountPaise <= 0) {
      throw const ValidationException('Expense amount must be greater than 0.');
    }

    await db.transaction(() async {
      final paidRows =
          await (db.select(db.cashTransactions)..where(
                (t) =>
                    t.farmExpenseId.equals(expenseId) &
                    t.type.equals('money_out'),
              ))
              .get();
      final paidSoFar = paidRows.fold<int>(
        0,
        (sum, tx) => sum + tx.amountPaise,
      );

      if (totalAmountPaise < paidSoFar) {
        throw const ValidationException(
          'Total expense cannot be less than already paid amount.',
        );
      }

      await (db.update(
        db.farmExpenses,
      )..where((t) => t.id.equals(expenseId))).write(
        FarmExpensesCompanion(
          categoryId: Value(categoryId),
          title: Value(title.trim()),
          totalAmountPaise: Value(totalAmountPaise),
          workDate: Value(workDate),
          seasonId: Value(seasonId),
          personId: Value(personId),
          workerCount: Value(workerCount),
          description: Value(_nullIfEmpty(description)),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  Future<void> deleteFarmExpense(int expenseId) async {
    await db.transaction(() async {
      await (db.delete(
        db.cashTransactions,
      )..where((t) => t.farmExpenseId.equals(expenseId))).go();
      await (db.delete(
        db.expenseWorkers,
      )..where((t) => t.expenseId.equals(expenseId))).go();
      await (db.delete(
        db.farmExpenses,
      )..where((t) => t.id.equals(expenseId))).go();
    });
  }

  /// Records a full or partial payment against an existing farm expense.
  /// Can be initiated from Farm Expense Details OR from the Money tab.
  Future<int> recordExpensePayment({
    required int farmExpenseId,
    required int amountPaise,
    required DateTime date,
    int? accountId,
    int? personId,
    String? description,
    String? idempotencyKey,
  }) async {
    if (amountPaise <= 0) {
      throw const ValidationException('Payment amount must be greater than 0.');
    }
    final resolvedAccountId = accountId ?? await getDefaultAccountId();

    return db.transaction(() async {
      if (idempotencyKey != null) {
        final existing =
            await (db.select(db.cashTransactions)
                  ..where((t) => t.idempotencyKey.equals(idempotencyKey)))
                .getSingleOrNull();
        if (existing != null) {
          throw const DuplicateOperationException(
            'Duplicate payment prevented.',
          );
        }
      }

      final expense = await (db.select(
        db.farmExpenses,
      )..where((t) => t.id.equals(farmExpenseId))).getSingleOrNull();
      if (expense == null) {
        throw const ValidationException('Farm expense record not found.');
      }

      final priorPayments =
          await (db.select(db.cashTransactions)..where(
                (t) =>
                    t.farmExpenseId.equals(farmExpenseId) &
                    t.type.equals('money_out'),
              ))
              .get();
      final alreadyPaid = priorPayments.fold<int>(
        0,
        (sum, tx) => sum + tx.amountPaise,
      );
      final outstanding = expense.totalAmountPaise - alreadyPaid;

      if (outstanding <= 0) {
        throw const DuplicateOperationException(
          'This expense is already fully paid.',
        );
      }
      if (amountPaise > outstanding) {
        throw const ValidationException(
          'Payment exceeds the remaining outstanding balance.',
        );
      }

      return db
          .into(db.cashTransactions)
          .insert(
            CashTransactionsCompanion.insert(
              type: 'money_out',
              sourceType: 'farm_expense_payment',
              accountId: resolvedAccountId,
              amountPaise: amountPaise,
              category: 'Farm Expense Payment',
              title: expense.title,
              date: date,
              farmId: Value(expense.farmId),
              farmExpenseId: Value(expense.id),
              personId: Value(personId ?? expense.personId),
              idempotencyKey: Value(idempotencyKey),
              description: Value(_nullIfEmpty(description)),
            ),
          );
    });
  }

  Future<List<FarmExpenseDetail>> getFarmExpenseDetails(
    int farmId, {
    int? seasonId,
  }) async {
    final query = db.select(db.farmExpenses)
      ..where((t) => t.farmId.equals(farmId));
    if (seasonId != null) {
      query.where((t) => t.seasonId.equals(seasonId));
    }
    query.orderBy([(t) => OrderingTerm.desc(t.workDate)]);

    final expenses = await query.get();
    return _hydrateExpenseDetails(expenses);
  }

  Future<List<FarmExpenseDetail>> getUnpaidFarmExpenses({int? personId}) async {
    final allExpenses = await (db.select(
      db.farmExpenses,
    )..orderBy([(t) => OrderingTerm.desc(t.workDate)])).get();
    final hydrated = await _hydrateExpenseDetails(allExpenses);
    return hydrated.where((d) {
      if (d.outstandingPaise <= 0) return false;
      if (personId != null) {
        final matchesPrimary = d.expense.personId == personId;
        final matchesWorker = d.workers.any((w) => w.person.id == personId);
        return matchesPrimary || matchesWorker;
      }
      return true;
    }).toList();
  }

  Future<List<FarmExpenseDetail>> _hydrateExpenseDetails(
    List<FarmExpense> expenses,
  ) async {
    if (expenses.isEmpty) return [];

    final categories = {
      for (final c in await db.select(db.expenseCategories).get()) c.id: c,
    };
    final people = {for (final p in await db.select(db.people).get()) p.id: p};
    final seasons = {
      for (final s in await db.select(db.seasons).get()) s.id: s,
    };
    final expenseIds = expenses.map((e) => e.id).toList();
    final payments =
        await (db.select(db.cashTransactions)
              ..where(
                (t) =>
                    t.farmExpenseId.isIn(expenseIds) &
                    t.type.equals('money_out'),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.date)]))
            .get();
    final workers = await (db.select(
      db.expenseWorkers,
    )..where((w) => w.expenseId.isIn(expenseIds))).get();

    return expenses.map((e) {
      final expPayments = payments
          .where((p) => p.farmExpenseId == e.id)
          .toList();
      final paidAmount = e.affectsCash
          ? expPayments.fold<int>(0, (sum, p) => sum + p.amountPaise)
          : e.totalAmountPaise;
      final expWorkers = workers
          .where((w) => w.expenseId == e.id && people.containsKey(w.personId))
          .map(
            (w) =>
                ExpenseWorkerDetail(allocation: w, person: people[w.personId]!),
          )
          .toList();

      return FarmExpenseDetail(
        expense: e,
        category:
            categories[e.categoryId] ??
            ExpenseCategory(
              id: e.categoryId,
              name: 'Expense',
              iconKey: 'receipt_long',
              isCustom: false,
              createdAt: e.createdAt,
            ),
        paidAmountPaise: paidAmount,
        payments: expPayments,
        workers: expWorkers,
        person: e.personId != null ? people[e.personId] : null,
        season: e.seasonId != null ? seasons[e.seasonId] : null,
      );
    }).toList();
  }

  // ---------------------------------------------------------------------------
  // Income Entries (Crop Sales & General Income)
  // ---------------------------------------------------------------------------

  Future<int> addIncomeEntry({
    required String title,
    required String category,
    required int amountPaise,
    required DateTime incomeDate,
    int? receivedPaise,
    int? farmId,
    int? seasonId,
    int? personId,
    int? accountId,
    String? description,
  }) async {
    if (amountPaise <= 0) {
      throw const ValidationException('Income amount must be greater than 0.');
    }
    final actualReceived = receivedPaise ?? amountPaise;
    if (actualReceived < 0 || actualReceived > amountPaise) {
      throw const ValidationException(
        'Received amount must be between 0 and total income amount.',
      );
    }
    final resolvedAccountId = accountId ?? await getDefaultAccountId();
    final sourceType = farmId != null ? 'farm_income' : 'general_income';

    return db.transaction(() async {
      final incomeId = await db
          .into(db.incomeEntries)
          .insert(
            IncomeEntriesCompanion.insert(
              farmId: Value(farmId),
              seasonId: Value(seasonId),
              personId: Value(personId),
              accountId: resolvedAccountId,
              title: title.trim(),
              category: category,
              amountPaise: amountPaise,
              receivedPaise: actualReceived,
              incomeDate: incomeDate,
              description: Value(_nullIfEmpty(description)),
            ),
          );

      if (actualReceived > 0) {
        await db
            .into(db.cashTransactions)
            .insert(
              CashTransactionsCompanion.insert(
                type: 'money_in',
                sourceType: sourceType,
                accountId: resolvedAccountId,
                amountPaise: actualReceived,
                category: category,
                title: title.trim(),
                date: incomeDate,
                farmId: Value(farmId),
                incomeEntryId: Value(incomeId),
                personId: Value(personId),
                description: Value(_nullIfEmpty(description)),
              ),
            );
      }

      return incomeId;
    });
  }

  Future<List<IncomeEntry>> getFarmIncomeEntries(int farmId, {int? seasonId}) {
    final q = db.select(db.incomeEntries)
      ..where((t) => t.farmId.equals(farmId));
    if (seasonId != null) {
      q.where((t) => t.seasonId.equals(seasonId));
    }
    q.orderBy([(t) => OrderingTerm.desc(t.incomeDate)]);
    return q.get();
  }

  Future<void> deleteIncomeEntry(int id) async {
    await db.transaction(() async {
      await (db.delete(
        db.cashTransactions,
      )..where((t) => t.incomeEntryId.equals(id))).go();
      await (db.delete(db.incomeEntries)..where((t) => t.id.equals(id))).go();
    });
  }

  // ---------------------------------------------------------------------------
  // Money In / Money Out / Transfer (Cash Ledger)
  // ---------------------------------------------------------------------------

  Future<int> recordGeneralMoneyIn({
    required String title,
    required String category,
    required int amountPaise,
    required DateTime date,
    int? accountId,
    int? personId,
    int? farmId,
    String? description,
  }) async {
    return addIncomeEntry(
      title: title,
      category: category,
      amountPaise: amountPaise,
      receivedPaise: amountPaise,
      incomeDate: date,
      accountId: accountId,
      personId: personId,
      farmId: farmId,
      description: description,
    );
  }

  Future<int> recordGeneralMoneyOut({
    required String title,
    required String category,
    required int amountPaise,
    required DateTime date,
    int? accountId,
    int? personId,
    String? description,
  }) async {
    if (amountPaise <= 0) {
      throw const ValidationException('Amount must be greater than 0.');
    }
    final resolvedAccountId = accountId ?? await getDefaultAccountId();
    final sourceType = category == 'Household Expenses'
        ? 'household_expense'
        : category == 'Personal Expenses'
        ? 'personal_expense'
        : 'general_expense';

    return db
        .into(db.cashTransactions)
        .insert(
          CashTransactionsCompanion.insert(
            type: 'money_out',
            sourceType: sourceType,
            accountId: resolvedAccountId,
            amountPaise: amountPaise,
            category: category,
            title: title.trim(),
            date: date,
            personId: Value(personId),
            description: Value(_nullIfEmpty(description)),
          ),
        );
  }

  Future<int> recordTransfer({
    required int fromAccountId,
    required int toAccountId,
    required int amountPaise,
    required DateTime date,
    String? description,
  }) async {
    if (fromAccountId == toAccountId) {
      throw const ValidationException(
        'Source and destination accounts must be different.',
      );
    }
    if (amountPaise <= 0) {
      throw const ValidationException(
        'Transfer amount must be greater than 0.',
      );
    }
    return db
        .into(db.cashTransactions)
        .insert(
          CashTransactionsCompanion.insert(
            type: 'transfer',
            sourceType: 'transfer',
            accountId: fromAccountId,
            toAccountId: Value(toAccountId),
            amountPaise: amountPaise,
            category: 'Transfer',
            title: 'Account Transfer',
            date: date,
            description: Value(_nullIfEmpty(description)),
          ),
        );
  }

  Future<void> updateCashTransaction({
    required int transactionId,
    required String title,
    required int amountPaise,
    required DateTime date,
    String? description,
  }) async {
    if (amountPaise <= 0) {
      throw const ValidationException('Amount must be greater than 0.');
    }

    await db.transaction(() async {
      final existing = await (db.select(
        db.cashTransactions,
      )..where((t) => t.id.equals(transactionId))).getSingleOrNull();
      if (existing == null) {
        throw const ValidationException('Transaction not found.');
      }

      if (existing.farmExpenseId != null) {
        final expense =
            await (db.select(db.farmExpenses)
                  ..where((t) => t.id.equals(existing.farmExpenseId!)))
                .getSingleOrNull();
        if (expense != null) {
          final others =
              await (db.select(db.cashTransactions)..where(
                    (t) =>
                        t.farmExpenseId.equals(expense.id) &
                        t.id.isNotValue(transactionId) &
                        t.type.equals('money_out'),
                  ))
                  .get();
          final otherPaid = others.fold<int>(
            0,
            (sum, tx) => sum + tx.amountPaise,
          );
          if (otherPaid + amountPaise > expense.totalAmountPaise) {
            throw const ValidationException(
              'Updated payment exceeds total farm expense amount.',
            );
          }
        }
      }

      if (existing.incomeEntryId != null) {
        await (db.update(
          db.incomeEntries,
        )..where((t) => t.id.equals(existing.incomeEntryId!))).write(
          IncomeEntriesCompanion(
            title: Value(title.trim()),
            amountPaise: Value(amountPaise),
            receivedPaise: Value(amountPaise),
            incomeDate: Value(date),
            description: Value(_nullIfEmpty(description)),
          ),
        );
      }

      await (db.update(
        db.cashTransactions,
      )..where((t) => t.id.equals(transactionId))).write(
        CashTransactionsCompanion(
          title: Value(title.trim()),
          amountPaise: Value(amountPaise),
          date: Value(date),
          description: Value(_nullIfEmpty(description)),
        ),
      );
    });
  }

  Future<void> deleteCashTransaction(int transactionId) async {
    await db.transaction(() async {
      final tx = await (db.select(
        db.cashTransactions,
      )..where((t) => t.id.equals(transactionId))).getSingleOrNull();
      if (tx == null) return;

      if (tx.incomeEntryId != null) {
        await (db.delete(
          db.incomeEntries,
        )..where((t) => t.id.equals(tx.incomeEntryId!))).go();
      } else if (tx.loanRepaymentId != null) {
        await (db.delete(
          db.loanRepayments,
        )..where((t) => t.id.equals(tx.loanRepaymentId!))).go();
      } else if (tx.loanId != null &&
          (tx.sourceType == 'loan_borrowed' || tx.sourceType == 'loan_lent')) {
        await (db.delete(db.loans)..where((t) => t.id.equals(tx.loanId!))).go();
      } else {
        await (db.delete(
          db.cashTransactions,
        )..where((t) => t.id.equals(transactionId))).go();
      }
    });
  }

  Future<List<CashTransactionWithMeta>> getCashTransactions({
    String? typeFilter,
    int limit = 100,
  }) async {
    final q = db.select(db.cashTransactions)
      ..orderBy([
        (t) => OrderingTerm.desc(t.date),
        (t) => OrderingTerm.desc(t.id),
      ])
      ..limit(limit);
    if (typeFilter != null) {
      q.where((t) => t.type.equals(typeFilter));
    }
    final txs = await q.get();
    return _hydrateTransactions(txs);
  }

  Future<List<CashTransactionWithMeta>> _hydrateTransactions(
    List<CashTransaction> txs,
  ) async {
    if (txs.isEmpty) return [];
    final farms = {for (final f in await db.select(db.farms).get()) f.id: f};
    final people = {for (final p in await db.select(db.people).get()) p.id: p};
    final accounts = {
      for (final a in await db.select(db.cashAccounts).get()) a.id: a,
    };

    return txs
        .map(
          (tx) => CashTransactionWithMeta(
            transaction: tx,
            farmName: tx.farmId != null ? farms[tx.farmId]?.name : null,
            personName: tx.personId != null ? people[tx.personId]?.name : null,
            accountName: accounts[tx.accountId]?.name,
            toAccountName: tx.toAccountId != null
                ? accounts[tx.toAccountId]?.name
                : null,
          ),
        )
        .toList();
  }

  // ---------------------------------------------------------------------------
  // People & Loans
  // ---------------------------------------------------------------------------

  Future<int> createPerson({
    required String name,
    String? phone,
    String? role,
    String? notes,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Person name is required.');
    }
    return db
        .into(db.people)
        .insert(
          PeopleCompanion.insert(
            name: trimmed,
            phone: Value(_nullIfEmpty(phone)),
            role: Value(_nullIfEmpty(role)),
            notes: Value(_nullIfEmpty(notes)),
          ),
        );
  }

  Future<int> findOrCreatePerson(String name, {String role = 'Worker'}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Person name is required.');
    }
    final existing = await getPeople();
    final lower = trimmed.toLowerCase();
    for (final p in existing) {
      if (p.name.trim().toLowerCase() == lower) {
        return p.id;
      }
    }
    return createPerson(name: trimmed, role: role);
  }

  Future<List<Person>> getPeople() {
    return (db.select(
      db.people,
    )..orderBy([(t) => OrderingTerm.asc(t.name)])).get();
  }

  Future<int> recordLoan({
    required int personId,
    required String direction, // 'borrowed' | 'lent'
    required int principalPaise,
    required DateTime loanDate,
    int? accountId,
    String? notes,
  }) async {
    if (principalPaise <= 0) {
      throw const ValidationException('Loan amount must be greater than 0.');
    }
    if (direction != 'borrowed' && direction != 'lent') {
      throw const ValidationException('Invalid loan direction.');
    }
    final resolvedAccountId = accountId ?? await getDefaultAccountId();

    return db.transaction(() async {
      final person = await (db.select(
        db.people,
      )..where((t) => t.id.equals(personId))).getSingleOrNull();
      if (person == null) {
        throw const ValidationException('Person not found.');
      }

      final loanId = await db
          .into(db.loans)
          .insert(
            LoansCompanion.insert(
              personId: personId,
              direction: direction,
              principalPaise: principalPaise,
              accountId: resolvedAccountId,
              loanDate: loanDate,
              notes: Value(_nullIfEmpty(notes)),
            ),
          );

      final isBorrowed = direction == 'borrowed';
      await db
          .into(db.cashTransactions)
          .insert(
            CashTransactionsCompanion.insert(
              type: isBorrowed ? 'money_in' : 'money_out',
              sourceType: isBorrowed ? 'loan_borrowed' : 'loan_lent',
              accountId: resolvedAccountId,
              amountPaise: principalPaise,
              category: isBorrowed ? 'Loan Borrowed' : 'Loan Lent',
              title: isBorrowed
                  ? 'Borrowed from ${person.name}'
                  : 'Lent to ${person.name}',
              date: loanDate,
              personId: Value(personId),
              loanId: Value(loanId),
              description: Value(_nullIfEmpty(notes)),
            ),
          );

      return loanId;
    });
  }

  Future<int> recordLoanRepayment({
    required int loanId,
    required int amountPaise,
    required DateTime repaymentDate,
    int? accountId,
    String? notes,
    String? idempotencyKey,
  }) async {
    if (amountPaise <= 0) {
      throw const ValidationException(
        'Repayment amount must be greater than 0.',
      );
    }
    final resolvedAccountId = accountId ?? await getDefaultAccountId();

    return db.transaction(() async {
      if (idempotencyKey != null) {
        final dup =
            await (db.select(db.cashTransactions)
                  ..where((t) => t.idempotencyKey.equals(idempotencyKey)))
                .getSingleOrNull();
        if (dup != null) {
          throw const DuplicateOperationException(
            'Duplicate loan repayment prevented.',
          );
        }
      }

      final loan = await (db.select(
        db.loans,
      )..where((t) => t.id.equals(loanId))).getSingleOrNull();
      if (loan == null) {
        throw const ValidationException('Loan record not found.');
      }

      final person = await (db.select(
        db.people,
      )..where((t) => t.id.equals(loan.personId))).getSingle();

      final existingReps = await (db.select(
        db.loanRepayments,
      )..where((t) => t.loanId.equals(loanId))).get();
      final repaidSoFar = existingReps.fold<int>(
        0,
        (sum, r) => sum + r.amountPaise,
      );
      final outstanding = loan.principalPaise - repaidSoFar;

      if (outstanding <= 0) {
        throw const DuplicateOperationException('Loan is already settled.');
      }
      if (amountPaise > outstanding) {
        throw const ValidationException(
          'Repayment exceeds remaining loan balance.',
        );
      }

      final repId = await db
          .into(db.loanRepayments)
          .insert(
            LoanRepaymentsCompanion.insert(
              loanId: loanId,
              amountPaise: amountPaise,
              accountId: resolvedAccountId,
              repaymentDate: repaymentDate,
              notes: Value(_nullIfEmpty(notes)),
            ),
          );

      final isBorrowed = loan.direction == 'borrowed';
      await db
          .into(db.cashTransactions)
          .insert(
            CashTransactionsCompanion.insert(
              type: isBorrowed ? 'money_out' : 'money_in',
              sourceType: isBorrowed
                  ? 'loan_repayment_out'
                  : 'loan_repayment_in',
              accountId: resolvedAccountId,
              amountPaise: amountPaise,
              category: 'Loan Repayment',
              title: isBorrowed
                  ? 'Loan Repaid to ${person.name}'
                  : 'Loan Received from ${person.name}',
              date: repaymentDate,
              personId: Value(loan.personId),
              loanId: Value(loanId),
              loanRepaymentId: Value(repId),
              idempotencyKey: Value(idempotencyKey),
              description: Value(_nullIfEmpty(notes)),
            ),
          );

      return repId;
    });
  }

  Future<List<PersonSummary>> getPeopleSummaries() async {
    final people = await getPeople();
    final txs = await db.select(db.cashTransactions).get();
    final loans = await db.select(db.loans).get();
    final repayments = await db.select(db.loanRepayments).get();
    final unpaidExpenses = await getUnpaidFarmExpenses();
    final incomes = await db.select(db.incomeEntries).get();

    final repaidByLoan = <int, int>{};
    for (final r in repayments) {
      repaidByLoan[r.loanId] = (repaidByLoan[r.loanId] ?? 0) + r.amountPaise;
    }

    return people.map((p) {
      var given = 0;
      var received = 0;
      for (final tx in txs) {
        if (tx.personId != p.id) continue;
        if (tx.type == 'money_out') given += tx.amountPaise;
        if (tx.type == 'money_in') received += tx.amountPaise;
      }

      var payable = 0;
      var receivable = 0;

      // Unpaid farm expenses directly assigned to person or via ExpenseWorkers
      for (final exp in unpaidExpenses) {
        if (exp.workers.isNotEmpty) {
          final matchingWorkers = exp.workers
              .where((w) => w.person.id == p.id)
              .toList();
          if (matchingWorkers.isNotEmpty) {
            final workerSum = matchingWorkers.fold<int>(
              0,
              (s, w) => s + w.allocation.wageAmountPaise,
            );
            payable += workerSum.clamp(0, exp.outstandingPaise);
          }
        } else if (exp.expense.personId == p.id) {
          payable += exp.outstandingPaise;
        }
      }

      // Unreceived income receivables from person
      for (final inc in incomes) {
        if (inc.personId == p.id && inc.amountPaise > inc.receivedPaise) {
          receivable += (inc.amountPaise - inc.receivedPaise);
        }
      }

      // Loans
      for (final l in loans) {
        if (l.personId != p.id) continue;
        final rem = (l.principalPaise - (repaidByLoan[l.id] ?? 0)).clamp(
          0,
          l.principalPaise,
        );
        if (l.direction == 'borrowed') {
          payable += rem;
        } else {
          receivable += rem;
        }
      }

      return PersonSummary(
        person: p,
        totalGivenPaise: given,
        totalReceivedPaise: received,
        outstandingPayablePaise: payable,
        outstandingReceivablePaise: receivable,
      );
    }).toList();
  }

  Future<PersonDetailData?> getPersonDetail(int personId) async {
    final summaries = await getPeopleSummaries();
    final summary = summaries.where((s) => s.person.id == personId).firstOrNull;
    if (summary == null) return null;

    final txs =
        await (db.select(db.cashTransactions)
              ..where((t) => t.personId.equals(personId))
              ..orderBy([(t) => OrderingTerm.desc(t.date)]))
            .get();
    final hydratedTxs = await _hydrateTransactions(txs);

    final labourTxs = hydratedTxs
        .where(
          (t) =>
              t.transaction.sourceType == 'farm_expense_payment' ||
              t.transaction.sourceType == 'general_expense',
        )
        .toList();

    final personLoans =
        await (db.select(db.loans)
              ..where((t) => t.personId.equals(personId))
              ..orderBy([(t) => OrderingTerm.desc(t.loanDate)]))
            .get();
    final allReps = await db.select(db.loanRepayments).get();

    final loanSummaries = personLoans.map((l) {
      final reps = allReps.where((r) => r.loanId == l.id).toList();
      final repaid = reps.fold<int>(0, (sum, r) => sum + r.amountPaise);
      return LoanSummary(
        loan: l,
        person: summary.person,
        repaidPaise: repaid,
        repayments: reps,
      );
    }).toList();

    final unpaidExpenses = await getUnpaidFarmExpenses(personId: personId);
    final farmIds = <int>{
      ...hydratedTxs
          .where((t) => t.transaction.farmId != null)
          .map((t) => t.transaction.farmId!),
      ...unpaidExpenses.map((e) => e.expense.farmId),
    };
    final relatedFarms = farmIds.isEmpty
        ? <Farm>[]
        : await (db.select(db.farms)..where((f) => f.id.isIn(farmIds))).get();

    return PersonDetailData(
      summary: summary,
      labourTransactions: labourTxs,
      loans: loanSummaries,
      unpaidExpenses: unpaidExpenses,
      relatedFarms: relatedFarms,
      allTransactions: hydratedTxs,
    );
  }

  // ---------------------------------------------------------------------------
  // Dashboard & Reports
  // ---------------------------------------------------------------------------

  Future<DashboardSummary> getDashboardSummary() async {
    final cashBalance = await getTotalCashBalancePaise();
    final farmSummaries = await getFarmSummaries();
    final incomes = await db.select(db.incomeEntries).get();
    final txs = await db.select(db.cashTransactions).get();
    final loans = await db.select(db.loans).get();
    final repayments = await db.select(db.loanRepayments).get();

    final totalIncome = incomes.fold<int>(0, (sum, i) => sum + i.amountPaise);
    final totalFarmingCost = farmSummaries.fold<int>(
      0,
      (sum, f) => sum + f.totalCostPaise,
    );
    final farmOutstanding = farmSummaries.fold<int>(
      0,
      (sum, f) => sum + f.outstandingPaise,
    );

    final nonFarmExpenses = txs
        .where(
          (tx) =>
              tx.type == 'money_out' &&
              (tx.sourceType == 'household_expense' ||
                  tx.sourceType == 'personal_expense' ||
                  tx.sourceType == 'general_expense'),
        )
        .fold<int>(0, (sum, tx) => sum + tx.amountPaise);

    final repaidByLoan = <int, int>{};
    for (final r in repayments) {
      repaidByLoan[r.loanId] = (repaidByLoan[r.loanId] ?? 0) + r.amountPaise;
    }

    var borrowedOutstanding = 0;
    var lentOutstanding = 0;
    for (final l in loans) {
      final rem = (l.principalPaise - (repaidByLoan[l.id] ?? 0)).clamp(
        0,
        l.principalPaise,
      );
      if (l.direction == 'borrowed') {
        borrowedOutstanding += rem;
      } else {
        lentOutstanding += rem;
      }
    }

    final incomeReceivables = incomes.fold<int>(
      0,
      (sum, i) =>
          sum + (i.amountPaise - i.receivedPaise).clamp(0, i.amountPaise),
    );

    final recentTxs = await getCashTransactions(limit: 8);

    return DashboardSummary(
      cashBalancePaise: cashBalance,
      totalIncomePaise: totalIncome,
      totalExpensesPaise: totalFarmingCost + nonFarmExpenses,
      totalFarmingCostPaise: totalFarmingCost,
      outstandingPayablesPaise: farmOutstanding + borrowedOutstanding,
      receivablesPaise: incomeReceivables + lentOutstanding,
      farmCount: farmSummaries.length,
      farmSummaries: farmSummaries,
      recentTransactions: recentTxs,
    );
  }

  Future<ReportsData> getReportsData({DateTime? from, DateTime? to}) async {
    final cashBalance = await getTotalCashBalancePaise();
    final farmSummaries = await getFarmSummaries(from: from, to: to);
    final allExpenses = await db.select(db.farmExpenses).get();
    final allIncomes = await db.select(db.incomeEntries).get();
    final categories = {
      for (final c in await db.select(db.expenseCategories).get()) c.id: c.name,
    };
    final seasons = await db.select(db.seasons).get();
    final farms = {
      for (final f in await db.select(db.farms).get()) f.id: f.name,
    };
    final txs = await db.select(db.cashTransactions).get();
    final loans = await db.select(db.loans).get();
    final repayments = await db.select(db.loanRepayments).get();

    final filteredExpenses = allExpenses.where((e) {
      if (from != null && e.workDate.isBefore(from)) return false;
      if (to != null && e.workDate.isAfter(to)) return false;
      return true;
    }).toList();

    final filteredIncomes = allIncomes.where((i) {
      if (from != null && i.incomeDate.isBefore(from)) return false;
      if (to != null && i.incomeDate.isAfter(to)) return false;
      return true;
    }).toList();

    final filteredNonFarmOut = txs.where((tx) {
      if (tx.type != 'money_out') return false;
      if (tx.sourceType != 'household_expense' &&
          tx.sourceType != 'personal_expense' &&
          tx.sourceType != 'general_expense') {
        return false;
      }
      if (from != null && tx.date.isBefore(from)) return false;
      if (to != null && tx.date.isAfter(to)) return false;
      return true;
    });

    final totalFarmingCost = filteredExpenses.fold<int>(
      0,
      (s, e) => s + e.totalAmountPaise,
    );
    final totalIncome = filteredIncomes.fold<int>(
      0,
      (s, i) => s + i.amountPaise,
    );
    final nonFarmTotal = filteredNonFarmOut.fold<int>(
      0,
      (s, tx) => s + tx.amountPaise,
    );

    // Category-wise expenses
    final catMap = <String, int>{};
    for (final e in filteredExpenses) {
      final name = categories[e.categoryId] ?? 'Other';
      catMap[name] = (catMap[name] ?? 0) + e.totalAmountPaise;
    }
    final categoryExpenses =
        catMap.entries
            .map(
              (e) => CategoryExpenseSummary(
                categoryName: e.key,
                totalPaise: e.value,
              ),
            )
            .toList()
          ..sort((a, b) => b.totalPaise.compareTo(a.totalPaise));

    // Monthly expense summary
    final monthMap = <DateTime, int>{};
    for (final e in filteredExpenses) {
      final key = DateTime(e.workDate.year, e.workDate.month);
      monthMap[key] = (monthMap[key] ?? 0) + e.totalAmountPaise;
    }
    final monthlyExpenses =
        monthMap.entries
            .map(
              (e) => MonthlyExpenseSummary(month: e.key, totalPaise: e.value),
            )
            .toList()
          ..sort((a, b) => b.month.compareTo(a.month));

    // Season-wise reports
    final seasonReports = seasons.map((s) {
      final cost = filteredExpenses
          .where((e) => e.seasonId == s.id)
          .fold<int>(0, (sum, e) => sum + e.totalAmountPaise);
      final income = filteredIncomes
          .where((i) => i.seasonId == s.id)
          .fold<int>(0, (sum, i) => sum + i.amountPaise);
      return SeasonReportSummary(
        farmName: farms[s.farmId] ?? 'Farm',
        seasonName: s.name,
        totalCostPaise: cost,
        totalIncomePaise: income,
      );
    }).toList();

    final repaidByLoan = <int, int>{};
    for (final r in repayments) {
      repaidByLoan[r.loanId] = (repaidByLoan[r.loanId] ?? 0) + r.amountPaise;
    }
    final borrowedOutstanding = loans
        .where((l) => l.direction == 'borrowed')
        .fold<int>(
          0,
          (s, l) =>
              s +
              (l.principalPaise - (repaidByLoan[l.id] ?? 0)).clamp(
                0,
                l.principalPaise,
              ),
        );
    final lentOutstanding = loans
        .where((l) => l.direction == 'lent')
        .fold<int>(
          0,
          (s, l) =>
              s +
              (l.principalPaise - (repaidByLoan[l.id] ?? 0)).clamp(
                0,
                l.principalPaise,
              ),
        );
    final farmOutstanding = farmSummaries.fold<int>(
      0,
      (s, f) => s + f.outstandingPaise,
    );
    final incomeReceivables = allIncomes.fold<int>(
      0,
      (s, i) => s + (i.amountPaise - i.receivedPaise).clamp(0, i.amountPaise),
    );

    return ReportsData(
      overallIncomePaise: totalIncome,
      overallExpensesPaise: totalFarmingCost + nonFarmTotal,
      totalCashBalancePaise: cashBalance,
      totalFarmingCostPaise: totalFarmingCost,
      outstandingPayablesPaise: farmOutstanding + borrowedOutstanding,
      receivablesPaise: incomeReceivables + lentOutstanding,
      farmSummaries: farmSummaries,
      categoryExpenses: categoryExpenses,
      monthlyExpenses: monthlyExpenses,
      seasonReports: seasonReports,
    );
  }

  Future<int> setOpeningCashBalance({
    required int amountPaise,
    int? accountId,
    DateTime? date,
  }) async {
    if (amountPaise <= 0) {
      throw const ValidationException(
        'Opening cash amount must be greater than 0.',
      );
    }
    final resolvedAccountId = accountId ?? await getDefaultAccountId();
    return db
        .into(db.cashTransactions)
        .insert(
          CashTransactionsCompanion.insert(
            type: 'money_in',
            sourceType: 'opening_balance',
            accountId: resolvedAccountId,
            amountPaise: amountPaise,
            category: 'Opening Balance',
            title: 'Opening Cash Balance',
            date: date ?? DateTime.now(),
          ),
        );
  }

  Future<int> collectIncomeReceipt({
    required int incomeEntryId,
    required int amountPaise,
    required DateTime date,
    int? accountId,
    String? description,
    String? idempotencyKey,
  }) async {
    if (amountPaise <= 0) {
      throw const ValidationException('Receipt amount must be greater than 0.');
    }
    final resolvedAccountId = accountId ?? await getDefaultAccountId();

    return db.transaction(() async {
      if (idempotencyKey != null) {
        final dup =
            await (db.select(db.cashTransactions)
                  ..where((t) => t.idempotencyKey.equals(idempotencyKey)))
                .getSingleOrNull();
        if (dup != null) {
          throw const DuplicateOperationException(
            'Duplicate receipt prevented.',
          );
        }
      }

      final income = await (db.select(
        db.incomeEntries,
      )..where((t) => t.id.equals(incomeEntryId))).getSingleOrNull();
      if (income == null) {
        throw const ValidationException('Income record not found.');
      }
      final remaining = income.amountPaise - income.receivedPaise;
      if (remaining <= 0) {
        throw const DuplicateOperationException(
          'This income is already fully received.',
        );
      }
      if (amountPaise > remaining) {
        throw const ValidationException(
          'Amount exceeds remaining receivable balance.',
        );
      }

      await (db.update(
        db.incomeEntries,
      )..where((t) => t.id.equals(incomeEntryId))).write(
        IncomeEntriesCompanion(
          receivedPaise: Value(income.receivedPaise + amountPaise),
        ),
      );

      return db
          .into(db.cashTransactions)
          .insert(
            CashTransactionsCompanion.insert(
              type: 'money_in',
              sourceType: income.farmId != null
                  ? 'farm_income'
                  : 'general_income',
              accountId: resolvedAccountId,
              amountPaise: amountPaise,
              category: income.category,
              title: 'Received: ${income.title}',
              date: date,
              farmId: Value(income.farmId),
              incomeEntryId: Value(income.id),
              personId: Value(income.personId),
              idempotencyKey: Value(idempotencyKey),
              description: Value(_nullIfEmpty(description)),
            ),
          );
    });
  }

  Future<int> recordSugarcaneParchi({
    required int farmId,
    required String parchiNumber,
    required DateTime date,
    required double weightQuintals,
    required int ratePerQuintalPaise,
    required int totalSalePaise,
    required int receivedPaise,
    int? seasonId,
    int? accountId,
    String? buyerName,
    int? labourCount,
    int labourWagePaise = 0,
    int labourPaidNowPaise = 0,
    String? labourWorkerName,
    String? notes,
  }) async {
    if (totalSalePaise <= 0) {
      throw const ValidationException('Sale amount must be greater than 0.');
    }
    if (receivedPaise < 0 || receivedPaise > totalSalePaise) {
      throw const ValidationException(
        'Received amount must be between 0 and total sale amount.',
      );
    }
    if (labourWagePaise < 0 ||
        labourPaidNowPaise < 0 ||
        labourPaidNowPaise > labourWagePaise) {
      throw const ValidationException('Invalid labour payment amounts.');
    }

    final resolvedAccountId = accountId ?? await getDefaultAccountId();
    final pNum = parchiNumber.trim().isEmpty ? 'Mill' : parchiNumber.trim();
    final weightStr = weightQuintals > 0
        ? '${weightQuintals.toStringAsFixed(weightQuintals.truncateToDouble() == weightQuintals ? 0 : 2)}Q'
        : '';
    final title = weightStr.isNotEmpty
        ? 'Parchi #$pNum ($weightStr)'
        : 'Parchi #$pNum';

    final buyerId = (buyerName != null && buyerName.trim().isNotEmpty)
        ? await findOrCreatePerson(buyerName.trim(), role: 'Buyer')
        : null;
    final workerId =
        (labourWorkerName != null && labourWorkerName.trim().isNotEmpty)
        ? await findOrCreatePerson(labourWorkerName.trim(), role: 'Worker')
        : null;

    final cats = await getExpenseCategories();
    final harvestCat = cats.firstWhere(
      (c) =>
          c.name.toLowerCase().contains('harvest') ||
          c.name.toLowerCase().contains('labour'),
      orElse: () => cats.first,
    );

    return db.transaction(() async {
      final descParts = <String>[
        if (weightQuintals > 0) 'Weight: $weightQuintals Q',
        if (ratePerQuintalPaise > 0)
          'Rate: ₹${(ratePerQuintalPaise / 100).toStringAsFixed(0)}/Q',
        if (notes != null && notes.trim().isNotEmpty) notes.trim(),
      ];

      final incomeId = await db
          .into(db.incomeEntries)
          .insert(
            IncomeEntriesCompanion.insert(
              farmId: Value(farmId),
              seasonId: Value(seasonId),
              personId: Value(buyerId),
              accountId: resolvedAccountId,
              title: title,
              category: 'Sugarcane Parchi',
              amountPaise: totalSalePaise,
              receivedPaise: receivedPaise,
              incomeDate: date,
              description: Value(
                descParts.isEmpty ? null : descParts.join(' • '),
              ),
            ),
          );

      if (receivedPaise > 0) {
        await db
            .into(db.cashTransactions)
            .insert(
              CashTransactionsCompanion.insert(
                type: 'money_in',
                sourceType: 'farm_income',
                accountId: resolvedAccountId,
                amountPaise: receivedPaise,
                category: 'Sugarcane Parchi',
                title: title,
                date: date,
                farmId: Value(farmId),
                incomeEntryId: Value(incomeId),
                personId: Value(buyerId),
                description: Value(
                  descParts.isEmpty ? null : descParts.join(' • '),
                ),
              ),
            );
      }

      if (labourWagePaise > 0) {
        final expTitle = 'Parchi #$pNum Labour';
        final expId = await db
            .into(db.farmExpenses)
            .insert(
              FarmExpensesCompanion.insert(
                farmId: farmId,
                seasonId: Value(seasonId),
                categoryId: harvestCat.id,
                title: expTitle,
                totalAmountPaise: labourWagePaise,
                workDate: date,
                workerCount: Value(labourCount),
                personId: Value(workerId),
                description: Value(
                  labourCount != null ? '$labourCount workers' : null,
                ),
                affectsCash: const Value(true),
              ),
            );

        if (labourPaidNowPaise > 0) {
          await db
              .into(db.cashTransactions)
              .insert(
                CashTransactionsCompanion.insert(
                  type: 'money_out',
                  sourceType: 'farm_expense_payment',
                  accountId: resolvedAccountId,
                  amountPaise: labourPaidNowPaise,
                  category: 'Labour & Wages',
                  title: expTitle,
                  date: date,
                  farmId: Value(farmId),
                  farmExpenseId: Value(expId),
                  personId: Value(workerId),
                ),
              );
        }
      }

      return incomeId;
    });
  }

  Future<SpendingBreakdownData> getSpendingBreakdown({
    DateTime? from,
    DateTime? to,
  }) async {
    final farmExpenses = await db.select(db.farmExpenses).get();
    final categories = {
      for (final c in await db.select(db.expenseCategories).get()) c.id: c.name,
    };
    final people = {
      for (final p in await db.select(db.people).get()) p.id: p.name,
    };
    final txs = await db.select(db.cashTransactions).get();

    final filteredFarmExp = farmExpenses.where((e) {
      if (from != null && e.workDate.isBefore(from)) return false;
      if (to != null && e.workDate.isAfter(to)) return false;
      return true;
    }).toList();

    final filteredHomeOut = txs.where((tx) {
      if (tx.type != 'money_out') return false;
      if (tx.sourceType != 'household_expense' &&
          tx.sourceType != 'personal_expense' &&
          tx.sourceType != 'general_expense') {
        return false;
      }
      if (from != null && tx.date.isBefore(from)) return false;
      if (to != null && tx.date.isAfter(to)) return false;
      return true;
    }).toList();

    final catMap = <String, int>{};
    final personMap = <String, int>{};

    var farmSpent = 0;
    for (final e in filteredFarmExp) {
      farmSpent += e.totalAmountPaise;
      final catName = categories[e.categoryId] ?? 'Farm Expense';
      catMap[catName] = (catMap[catName] ?? 0) + e.totalAmountPaise;
      if (e.personId != null && people.containsKey(e.personId)) {
        final pName = people[e.personId]!;
        personMap[pName] = (personMap[pName] ?? 0) + e.totalAmountPaise;
      }
    }

    var homeSpent = 0;
    for (final tx in filteredHomeOut) {
      homeSpent += tx.amountPaise;
      catMap[tx.category] = (catMap[tx.category] ?? 0) + tx.amountPaise;
      if (tx.personId != null && people.containsKey(tx.personId)) {
        final pName = people[tx.personId]!;
        personMap[pName] = (personMap[pName] ?? 0) + tx.amountPaise;
      }
    }

    final categoryTotals =
        catMap.entries
            .map(
              (e) => CategoryExpenseSummary(
                categoryName: e.key,
                totalPaise: e.value,
              ),
            )
            .toList()
          ..sort((a, b) => b.totalPaise.compareTo(a.totalPaise));

    final personTotals =
        personMap.entries
            .map((e) => PersonSpendingSummary(name: e.key, totalPaise: e.value))
            .toList()
          ..sort((a, b) => b.totalPaise.compareTo(a.totalPaise));

    final allOutTxs = txs.where((tx) {
      if (tx.type != 'money_out') return false;
      if (tx.sourceType == 'loan_lent' ||
          tx.sourceType == 'loan_repayment_out') {
        return false;
      }
      if (from != null && tx.date.isBefore(from)) return false;
      if (to != null && tx.date.isAfter(to)) return false;
      return true;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));

    final hydratedTxs = await _hydrateTransactions(allOutTxs);

    return SpendingBreakdownData(
      totalSpentPaise: farmSpent + homeSpent,
      farmSpentPaise: farmSpent,
      homeAndGeneralSpentPaise: homeSpent,
      categoryTotals: categoryTotals,
      personTotals: personTotals,
      transactions: hydratedTxs,
    );
  }

  String? _nullIfEmpty(String? v) {
    if (v == null) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }
}
