import 'package:apiary/data/database.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/screens/fin_categories_screen.dart';
import 'package:apiary/screens/fin_pick_category_screen.dart';
import 'package:apiary/ui/fin_category_row.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Категорії списком: «Часто» вгорі, порядок - як розставила людина.
void main() {
  late Repository repo;
  final ids = <String, String>{};

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.init();
    await repo.db.delete('fin_categories');
    ids.clear();
    var i = 0;
    for (final n in ['Мед', 'Їжа', 'Ліки', 'Одяг', 'Вода', 'Зв’язок', 'Дім', 'Інше']) {
      ids[n] = await repo.addFinCategory(n, kFinExpense, sortOrder: i++);
    }
    AppTextScale.value.value = AppTextScale.levels.last;
  });
  tearDown(() async {
    AppTextScale.value.value = AppTextScale.levels.first;
    await repo.db.close();
  });

  Future<void> op(String name, int times) async {
    for (var i = 0; i < times; i++) {
      await repo.addFinOp(kind: kFinExpense, categoryId: ids[name], amount: 10, date: DateTime.now());
    }
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  List<String> rows(WidgetTester tester) =>
      [for (final r in tester.widgetList<FinCategoryRow>(find.byType(FinCategoryRow))) r.category.name];

  test('часті - за кількістю записів, скасовані не рахуються', () async {
    await op('Мед', 1);
    await op('Ліки', 3);
    await op('Одяг', 2);
    for (var i = 0; i < 4; i++) {
      await op('Вода', 1);
    }
    await repo.db.update('fin_ops', {'cancelled': 1}, where: 'category_id = ?', whereArgs: [ids['Вода']]);
    expect(await repo.oftenFinCategories(), [ids['Ліки'], ids['Одяг'], ids['Мед']]);
  });

  testWidgets('вибір: «Часто», увесь список у своєму порядку, пошук', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 1400);
    addTearDown(tester.view.reset);
    final cats = (await tester.runAsync(() => repo.listFinCategories(kind: kFinExpense)))!;
    String? picked;
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => AppTextScale.apply(child!),
      home: Builder(
          builder: (context) => TextButton(
              onPressed: () async => picked = await Navigator.of(context).push<String>(MaterialPageRoute(
                  builder: (_) => FinPickCategoryScreen(
                      categories: cats, selected: ids['Дім'], often: [ids['Ліки']!, ids['Дім']!, ids['Мед']!]))),
              child: const Text('відкрити'))),
    ));
    await tester.tap(find.text('відкрити'));
    await settle(tester);
    expect(find.text('Часто'), findsOneWidget);
    expect(tester.getRect(find.byKey(const ValueKey('fin-cat-often-2'))).right, closeTo(344, 2), reason: 'на всю ширину');
    expect(rows(tester), [for (final c in cats) c.name]);
    expect(find.byIcon(TablerIcons.check), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('fin-cat-search')), 'о');
    await settle(tester);
    expect(find.text('Часто'), findsNothing);
    expect(rows(tester), ['Одяг', 'Вода', 'Зв’язок']);
    await tester.enterText(find.byKey(const ValueKey('fin-cat-search')), 'щщщ');
    await settle(tester);
    expect(find.text('Нічого не знайдено'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('fin-cat-search')), '');
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('fin-cat-often-0')));
    await settle(tester);
    expect(picked, ids['Ліки']);
  });

  testWidgets('розділ «Категорії»: ручкою перенесли - порядок збережено', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 1400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        builder: (context, child) => AppTextScale.apply(child!),
        home: FinCategoriesScreen(repo: repo)));
    await settle(tester);
    expect(rows(tester).first, 'Мед');
    final g = await tester.startGesture(tester.getCenter(find.byIcon(TablerIcons.grip_vertical).first));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 15; i++) {
      await g.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await g.up();
    await settle(tester);
    expect(rows(tester).first, 'Їжа');
    final saved = (await tester.runAsync(() => repo.listFinCategories(kind: kFinExpense)))!;
    expect([for (final c in saved) c.name], rows(tester));
    expect(saved.indexWhere((c) => c.name == 'Мед'), greaterThan(0));
  });
}
