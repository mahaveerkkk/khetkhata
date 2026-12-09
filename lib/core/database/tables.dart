import 'package:drift/drift.dart';

class CashAccounts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get type => text().withDefault(const Constant('cash'))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Farms extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get areaText => text().nullable()();
  TextColumn get location => text().nullable()();
  TextColumn get notes => text().nullable()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@TableIndex(name: 'idx_seasons_farm', columns: {#farmId})
class Seasons extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get farmId =>
      integer().references(Farms, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get cropName => text().nullable()();
  DateTimeColumn get startDate => dateTime().nullable()();
  DateTimeColumn get endDate => dateTime().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  TextColumn get status => text().withDefault(const Constant('active'))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class ExpenseCategories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get iconKey =>
      text().withDefault(const Constant('receipt_long'))();
  BoolColumn get isCustom => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('Person')
class People extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get phone => text().nullable()();
  TextColumn get role => text().nullable()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@TableIndex(name: 'idx_farm_expenses_farm', columns: {#farmId})
@TableIndex(name: 'idx_farm_expenses_season', columns: {#seasonId})
@TableIndex(name: 'idx_farm_expenses_person', columns: {#personId})
class FarmExpenses extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get farmId =>
      integer().references(Farms, #id, onDelete: KeyAction.cascade)();
  IntColumn get seasonId => integer().nullable().references(
    Seasons,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get categoryId => integer().references(
    ExpenseCategories,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get title => text().withLength(min: 1, max: 120)();
  IntColumn get totalAmountPaise => integer()();
  DateTimeColumn get workDate => dateTime()();
  IntColumn get workerCount => integer().nullable()();
  IntColumn get personId => integer().nullable().references(
    People,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get description => text().nullable()();
  BoolColumn get affectsCash => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

@TableIndex(name: 'idx_expense_workers_expense', columns: {#expenseId})
@TableIndex(name: 'idx_expense_workers_person', columns: {#personId})
class ExpenseWorkers extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get expenseId =>
      integer().references(FarmExpenses, #id, onDelete: KeyAction.cascade)();
  IntColumn get personId =>
      integer().references(People, #id, onDelete: KeyAction.restrict)();
  IntColumn get wageAmountPaise => integer()();
  TextColumn get notes => text().nullable()();
}

@TableIndex(name: 'idx_income_farm', columns: {#farmId})
@TableIndex(name: 'idx_income_person', columns: {#personId})
class IncomeEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get farmId => integer().nullable().references(
    Farms,
    #id,
    onDelete: KeyAction.cascade,
  )();
  IntColumn get seasonId => integer().nullable().references(
    Seasons,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get personId => integer().nullable().references(
    People,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get accountId =>
      integer().references(CashAccounts, #id, onDelete: KeyAction.restrict)();
  TextColumn get title => text().withLength(min: 1, max: 120)();
  TextColumn get category => text()();
  IntColumn get amountPaise => integer()();
  IntColumn get receivedPaise => integer()();
  DateTimeColumn get incomeDate => dateTime()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@TableIndex(name: 'idx_loans_person', columns: {#personId})
class Loans extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get personId =>
      integer().references(People, #id, onDelete: KeyAction.restrict)();
  TextColumn get direction => text()(); // 'borrowed' | 'lent'
  IntColumn get principalPaise => integer()();
  IntColumn get accountId =>
      integer().references(CashAccounts, #id, onDelete: KeyAction.restrict)();
  DateTimeColumn get loanDate => dateTime()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@TableIndex(name: 'idx_loan_repayments_loan', columns: {#loanId})
class LoanRepayments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get loanId =>
      integer().references(Loans, #id, onDelete: KeyAction.cascade)();
  IntColumn get amountPaise => integer()();
  IntColumn get accountId =>
      integer().references(CashAccounts, #id, onDelete: KeyAction.restrict)();
  DateTimeColumn get repaymentDate => dateTime()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@TableIndex(name: 'idx_tx_date', columns: {#date})
@TableIndex(name: 'idx_tx_type', columns: {#type})
@TableIndex(name: 'idx_tx_expense', columns: {#farmExpenseId})
@TableIndex(name: 'idx_tx_person', columns: {#personId})
@TableIndex(name: 'idx_tx_farm', columns: {#farmId})
class CashTransactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get type => text()(); // 'money_in' | 'money_out' | 'transfer'
  TextColumn get sourceType => text()();
  IntColumn get accountId =>
      integer().references(CashAccounts, #id, onDelete: KeyAction.restrict)();
  IntColumn get toAccountId => integer().nullable().references(
    CashAccounts,
    #id,
    onDelete: KeyAction.restrict,
  )();
  IntColumn get amountPaise => integer()();
  TextColumn get category => text()();
  TextColumn get title => text()();
  DateTimeColumn get date => dateTime()();
  IntColumn get farmId => integer().nullable().references(
    Farms,
    #id,
    onDelete: KeyAction.cascade,
  )();
  IntColumn get farmExpenseId => integer().nullable().references(
    FarmExpenses,
    #id,
    onDelete: KeyAction.cascade,
  )();
  IntColumn get incomeEntryId => integer().nullable().references(
    IncomeEntries,
    #id,
    onDelete: KeyAction.cascade,
  )();
  IntColumn get personId => integer().nullable().references(
    People,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get loanId => integer().nullable().references(
    Loans,
    #id,
    onDelete: KeyAction.cascade,
  )();
  IntColumn get loanRepaymentId => integer().nullable().references(
    LoanRepayments,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get idempotencyKey => text().nullable().unique()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}
