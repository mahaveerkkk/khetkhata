import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khetkhata/app/app.dart';
import 'package:khetkhata/shared/providers/database_provider.dart';

import 'test_db_helper.dart';

void main() {
  testWidgets('KhetKhata renders 5 navigation tabs and navigates offline', (
    tester,
  ) async {
    final testDb = openTestDatabase();
    addTearDown(testDb.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(testDb)],
        child: const KhetKhataApp(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('खेत'), findsOneWidget);
    expect(find.text('पैसे'), findsOneWidget);
    expect(find.text('खर्च'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('Available Cash Balance'), findsOneWidget);

    await tester.tap(find.text('खेत'));
    await tester.pumpAndSettle();
    expect(find.text('खेत (Farms)'), findsOneWidget);

    await tester.tap(find.text('पैसे'));
    await tester.pumpAndSettle();
    expect(find.text('पैसे (Cash Ledger)'), findsOneWidget);

    await tester.tap(find.text('खर्च'));
    await tester.pumpAndSettle();
    expect(find.text('खर्च (Where Spent)'), findsOneWidget);

    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Overall Income'), findsOneWidget);
  });
}
