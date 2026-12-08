import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:khetkhata/core/database/app_database.dart';
import 'package:sqlite3/open.dart';

bool _sqliteConfigured = false;

void configureTestSqlite() {
  if (_sqliteConfigured) return;
  _sqliteConfigured = true;

  if (Platform.isLinux) {
    open.overrideFor(OperatingSystem.linux, () {
      const candidates = [
        'libsqlite3.so',
        'libsqlite3.so.0',
        '/lib/aarch64-linux-gnu/libsqlite3.so.0',
        '/usr/lib/aarch64-linux-gnu/libsqlite3.so.0',
        '/lib/x86_64-linux-gnu/libsqlite3.so.0',
        '/usr/lib/x86_64-linux-gnu/libsqlite3.so.0',
      ];
      for (final path in candidates) {
        try {
          return DynamicLibrary.open(path);
        } catch (_) {
          // Try next candidate
        }
      }
      throw StateError('Could not load libsqlite3 on Linux.');
    });
  }
}

AppDatabase openTestDatabase() {
  configureTestSqlite();
  return AppDatabase.forTesting(NativeDatabase.memory());
}
