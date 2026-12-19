import 'package:apiary/data/database.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/screens/notify_settings_screen.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Repository repo;
  setUpAll(sqfliteFfiInit);
  setUp(() async {
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.init();
    await repo.setMeta('notif_enabled', '1'); // типово вимкнені
  });
  tearDown(() async => repo.db.close());

  Future<double> overflow(WidgetTester tester, Size size, String? mode) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: NotifySettingsScreen(repo: repo)));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 200));
    if (mode != null) {
      await tester.tap(find.byKey(ValueKey('notif-mode-$mode')));
      await tester.pump(const Duration(milliseconds: 200));
    }
    final s = tester.state<ScrollableState>(find.byType(Scrollable).first);
    // ignore: avoid_print
    print('NOTIFY $size ${mode ?? 'daily'} overflow=${s.position.maxScrollExtent}');
    return s.position.maxScrollExtent;
  }

  testWidgets('сповіщення: режими 2×2, «Щодня» без календаря й без прокрутки', (tester) async {
    expect(await overflow(tester, const Size(412, 915), null), 0);
    expect(find.byKey(const ValueKey('notif-day-1')), findsNothing);
    for (final m in ['daily', 'w52', 'w22', 'custom']) {
      expect(find.byKey(ValueKey('notif-mode-$m')), findsOneWidget);
    }
  });

  testWidgets('сповіщення: календар у режимах 5/2, 2/2, довільно - повного розміру', (tester) async {
    for (final m in ['w52', 'w22', 'custom']) {
      await overflow(tester, const Size(412, 915), m);
      expect(find.byKey(const ValueKey('notif-day-1')), findsOneWidget);
      expect(tester.getSize(find.byKey(const ValueKey('notif-day-1'))).height, greaterThanOrEqualTo(36));
    }
  });
}
