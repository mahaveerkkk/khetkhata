import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/accounting_repository.dart';
import '../../core/database/app_database.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final accountingRepositoryProvider = Provider<AccountingRepository>((ref) {
  return AccountingRepository(ref.watch(appDatabaseProvider));
});
