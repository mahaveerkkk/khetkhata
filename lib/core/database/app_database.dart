import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../constants/app_constants.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    CashAccounts,
    Farms,
    Seasons,
    ExpenseCategories,
    People,
    FarmExpenses,
    ExpenseWorkers,
    IncomeEntries,
    Loans,
    LoanRepayments,
    CashTransactions,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => AppConstants.databaseSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await seedDefaults();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.addColumn(seasons, seasons.status);
        await m.addColumn(seasons, seasons.completedAt);
        await customStatement(
          "UPDATE seasons SET status = CASE WHEN is_active = 1 THEN 'active' ELSE 'completed' END",
        );
      }
      if (from < 3) {
        await m.addColumn(farmExpenses, farmExpenses.affectsCash);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  Future<void> seedDefaults() async {
    final existingAccounts = await select(cashAccounts).get();
    if (existingAccounts.isEmpty) {
      await into(cashAccounts).insert(
        CashAccountsCompanion.insert(
          name: 'Cash in Hand',
          type: const Value('cash'),
          isDefault: const Value(true),
        ),
      );
    }

    final existingCats = await select(expenseCategories).get();
    if (existingCats.isEmpty) {
      await batch((b) {
        b.insertAll(
          expenseCategories,
          AppConstants.defaultExpenseCategories
              .map(
                (c) => ExpenseCategoriesCompanion.insert(
                  name: c['name']!,
                  iconKey: Value(c['icon']!),
                  isCustom: const Value(false),
                ),
              )
              .toList(),
        );
      });
    }
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'khetkhata.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
