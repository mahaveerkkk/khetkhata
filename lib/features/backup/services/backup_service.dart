import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utilities/date_formatter.dart';

class BackupService {
  BackupService(this.db);

  final AppDatabase db;

  Future<String> exportToJsonString() async {
    final accounts = await db.select(db.cashAccounts).get();
    final farms = await db.select(db.farms).get();
    final seasons = await db.select(db.seasons).get();
    final categories = await db.select(db.expenseCategories).get();
    final people = await db.select(db.people).get();
    final expenses = await db.select(db.farmExpenses).get();
    final workers = await db.select(db.expenseWorkers).get();
    final incomes = await db.select(db.incomeEntries).get();
    final loans = await db.select(db.loans).get();
    final repayments = await db.select(db.loanRepayments).get();
    final transactions = await db.select(db.cashTransactions).get();

    final payload = {
      'app': AppConstants.appName,
      'packageId': AppConstants.packageId,
      'backupVersion': AppConstants.backupFormatVersion,
      'schemaVersion': AppConstants.databaseSchemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'data': {
        'cashAccounts': accounts.map((e) => e.toJson()).toList(),
        'farms': farms.map((e) => e.toJson()).toList(),
        'seasons': seasons.map((e) => e.toJson()).toList(),
        'expenseCategories': categories.map((e) => e.toJson()).toList(),
        'people': people.map((e) => e.toJson()).toList(),
        'farmExpenses': expenses.map((e) => e.toJson()).toList(),
        'expenseWorkers': workers.map((e) => e.toJson()).toList(),
        'incomeEntries': incomes.map((e) => e.toJson()).toList(),
        'loans': loans.map((e) => e.toJson()).toList(),
        'loanRepayments': repayments.map((e) => e.toJson()).toList(),
        'cashTransactions': transactions.map((e) => e.toJson()).toList(),
      },
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<File> exportBackupFile() async {
    final jsonString = await exportToJsonString();
    final dir = await getApplicationDocumentsDirectory();
    final fileName =
        'khetkhata_backup_${DateFormatter.fileTimestamp(DateTime.now())}.json';
    final file = File(p.join(dir.path, fileName));
    return file.writeAsString(jsonString, flush: true);
  }

  Map<String, dynamic> validateBackupJson(String rawJson) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(rawJson);
    } catch (e) {
      throw BackupException('Invalid backup file: not valid JSON.', e);
    }

    if (decoded is! Map<String, dynamic>) {
      throw const BackupException('Invalid backup structure.');
    }
    if (decoded['app'] != AppConstants.appName) {
      throw const BackupException('This file is not a KhetKhata backup.');
    }

    final backupVersion = decoded['backupVersion'];
    final schemaVersion = decoded['schemaVersion'];
    if (backupVersion is! int ||
        backupVersion > AppConstants.backupFormatVersion) {
      throw const BackupException('Unsupported backup version.');
    }
    if (schemaVersion is! int ||
        schemaVersion > AppConstants.databaseSchemaVersion) {
      throw const BackupException(
        'Backup was created by a newer version of KhetKhata.',
      );
    }

    final data = decoded['data'];
    if (data is! Map<String, dynamic>) {
      throw const BackupException(
        'Backup data section is missing or corrupted.',
      );
    }

    const requiredKeys = [
      'cashAccounts',
      'farms',
      'seasons',
      'expenseCategories',
      'people',
      'farmExpenses',
      'expenseWorkers',
      'incomeEntries',
      'loans',
      'loanRepayments',
      'cashTransactions',
    ];
    for (final key in requiredKeys) {
      if (data[key] is! List) {
        throw BackupException('Backup is missing required table: $key.');
      }
    }

    return decoded;
  }

  Future<void> restoreFromJsonString(String rawJson) async {
    final decoded = validateBackupJson(rawJson);
    final data = decoded['data'] as Map<String, dynamic>;

    try {
      await db.transaction(() async {
        // Delete in reverse dependency order
        await db.delete(db.cashTransactions).go();
        await db.delete(db.loanRepayments).go();
        await db.delete(db.loans).go();
        await db.delete(db.incomeEntries).go();
        await db.delete(db.expenseWorkers).go();
        await db.delete(db.farmExpenses).go();
        await db.delete(db.seasons).go();
        await db.delete(db.farms).go();
        await db.delete(db.people).go();
        await db.delete(db.expenseCategories).go();
        await db.delete(db.cashAccounts).go();

        await _insertList(
          db.cashAccounts,
          data['cashAccounts'] as List,
          CashAccount.fromJson,
        );
        await _insertList(
          db.expenseCategories,
          data['expenseCategories'] as List,
          ExpenseCategory.fromJson,
        );
        await _insertList(db.people, data['people'] as List, Person.fromJson);
        await _insertList(db.farms, data['farms'] as List, Farm.fromJson);
        final normalizedSeasons = (data['seasons'] as List).map((raw) {
          final m = Map<String, dynamic>.from(raw as Map);
          m.putIfAbsent(
            'status',
            () => (m['isActive'] == false) ? 'completed' : 'active',
          );
          return m;
        }).toList();
        await _insertList(db.seasons, normalizedSeasons, Season.fromJson);
        final normalizedExpenses = (data['farmExpenses'] as List).map((raw) {
          final m = Map<String, dynamic>.from(raw as Map);
          m.putIfAbsent('affectsCash', () => true);
          return m;
        }).toList();
        await _insertList(
          db.farmExpenses,
          normalizedExpenses,
          FarmExpense.fromJson,
        );
        await _insertList(
          db.expenseWorkers,
          data['expenseWorkers'] as List,
          ExpenseWorker.fromJson,
        );
        await _insertList(
          db.incomeEntries,
          data['incomeEntries'] as List,
          IncomeEntry.fromJson,
        );
        await _insertList(db.loans, data['loans'] as List, Loan.fromJson);
        await _insertList(
          db.loanRepayments,
          data['loanRepayments'] as List,
          LoanRepayment.fromJson,
        );
        await _insertList(
          db.cashTransactions,
          data['cashTransactions'] as List,
          CashTransaction.fromJson,
        );
      });
    } catch (e) {
      if (e is BackupException) rethrow;
      throw BackupException('Failed to restore backup: $e', e);
    }
  }

  Future<void> _insertList<T extends Table, D extends Insertable<D>>(
    TableInfo<T, D> table,
    List<dynamic> rawList,
    D Function(Map<String, dynamic>) fromJson,
  ) async {
    if (rawList.isEmpty) return;
    final items = rawList
        .map((e) => fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    await db.batch((b) {
      b.insertAll(table, items, mode: InsertMode.insertOrReplace);
    });
  }
}
