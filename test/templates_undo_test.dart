import 'package:apiary/data/database.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/screens/templates_screen.dart';
import 'package:apiary/ui/theme.dart';
import 'package:apiary/ui/map_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Шаблони: видалення без підтвердження, «Відмінити» повертає шаблон разом
/// із клітинками; без «Відмінити» - шаблон видаляється.
void main() {
  late Repository repo;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
  });

  setUp(() async {
    final db = await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
    repo = Repository(db);
    await repo.init();
  });

  tearDown(() async => repo.db.close());

  Future<void> settle(WidgetTester tester, [int n = 5]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<String> open(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final id = (await tester.runAsync(() => repo.addTemplate('Гора', 2, 2, {
          '0,0': 'obstacle:mountain',
          '1,0': 'obstacle:mountain',
          '0,1': 'hive',
        })))!;
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: TemplatesScreen(repo: repo)));
    await settle(tester);
    expect(find.text('Гора'), findsOneWidget);
    return id;
  }

  Future<void> deleteGora(WidgetTester tester) async {
    final tile = find.byWidgetPredicate((w) => w is MapTile && w.name == 'Гора');
    await tester.tap(find.descendant(of: tile, matching: find.text('Змінити')));
    await settle(tester);
    await tester.tap(find.text('Видалити').last);
    await settle(tester);
    await settle(tester);
    expect(find.text('Гора'), findsNothing);
    expect(find.text('Шаблон «Гора» видалено'), findsOneWidget);
  }

  testWidgets('«Відмінити» повертає видалений шаблон разом із клітинками', (tester) async {
    final id = await open(tester);
    await deleteGora(tester);
    await tester.tap(find.text('Відмінити'));
    await settle(tester);
    expect(find.text('Гора'), findsOneWidget);
    // і після того, як повідомлення зникло б, шаблон лишається
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
    final t = (await tester.runAsync(() => repo.getTemplate(id)))!;
    expect((await tester.runAsync(() => repo.listTemplates()))!.any((x) => x.id == id), isTrue);
    expect(t.cells.length, 3);
    expect(find.text('Гора'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('без «Відмінити» шаблон видаляється за 5 с', (tester) async {
    final id = await open(tester);
    await deleteGora(tester);
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
    expect((await tester.runAsync(() => repo.listTemplates()))!.any((x) => x.id == id), isFalse);
    expect(find.text('Гора'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
