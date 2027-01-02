import 'package:apiary/data/database.dart';
import 'package:apiary/data/fin_accounts.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/logic/fin_period.dart';
import 'package:apiary/screens/fin_ops_screen.dart';
import 'package:apiary/ui/common.dart';
import 'package:apiary/ui/fin_category_row.dart';
import 'package:apiary/ui/fin_ops_parts.dart';
import 'package:apiary/ui/fin_style.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// «Операції» випискою: фільтр за рахунком і категорією, пошук за весь час.
void main() {
  late Repository repo;
  late String cash, card, food, sugar, honey;

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    finSessionReset();
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.init();
    await repo.db.delete('fin_categories');
    await repo.db.delete('fin_accounts');
    cash = await repo.addFinAccount('Готівка');
    card = await repo.addFinAccount('Картка');
    food = await repo.addFinCategory('Продукти харчування', kFinExpense, sortOrder: 0);
    sugar = await repo.addFinCategory('Цукор', kFinExpense, sortOrder: 1);
    honey = await repo.addFinCategory('Продаж меду', kFinIncome, sortOrder: 2);
    final now = DateTime.now();
    Future<void> op(String kind, String cat, String acc, double sum, DateTime d, [String? note]) =>
        repo.addFinOp(kind: kind, categoryId: cat, accountId: acc, amount: sum, date: d, comment: note);
    await op(kFinExpense, food, card, 430, now, 'молоко, хліб');
    await op(kFinExpense, sugar, cash, 100, now);
    await op(kFinExpense, sugar, card, 250, now);
    await op(kFinIncome, honey, cash, 1750, now, '5 банок');
    // торік: у періоді її немає, знаходить лише пошук
    await op(kFinExpense, sugar, cash, 77, DateTime(now.year - 1, 3, 4), 'Сироп на весну');
  });
  tearDown(() async {
    finSessionReset();
    await repo.db.close();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> open(WidgetTester tester, {Size size = const Size(360, 800), double? scale}) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale ?? 1)), child: child!),
      home: FinHistoryScreen.thisMonth(repo: repo),
    ));
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester);
  }

  List<double> sums(WidgetTester tester) =>
      [for (final t in tester.widgetList<FinEntryTile>(find.byType(FinEntryTile))) t.entry.amount]..sort();

  Finder inside(String key, String text) =>
      find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(text));

  testWidgets('рахунок і категорія разом; суми - за обраним; хрестик скидає', (tester) async {
    await open(tester);
    expect(sums(tester), [100, 250, 430, 1750]);
    expect(find.byType(AddFab), findsNothing);
    expect(inside('ops-kind-expense', signedUah(780, plus: false)), findsOneWidget);

    await tap(tester, 'ops-filter-account');
    await tap(tester, 'ops-pick-acc-$card');
    expect(sums(tester), [250, 430]);
    expect(inside('ops-filter-account', 'Картка'), findsOneWidget);
    expect(inside('ops-kind-expense', signedUah(680, plus: false)), findsOneWidget);
    expect(inside('ops-kind-income', uah(0)), findsOneWidget);

    await tap(tester, 'ops-filter-category');
    await tap(tester, 'ops-pick-cat-$sugar');
    expect(sums(tester), [250]);

    await tap(tester, 'ops-filter-account-clear');
    expect(sums(tester), [100, 250]);
    await tap(tester, 'ops-filter-category-clear');
    expect(sums(tester), [100, 250, 430, 1750]);

    // «Усі» у вікні - теж скидає
    await tap(tester, 'ops-filter-account');
    await tap(tester, 'ops-pick-acc-$cash');
    expect(sums(tester), [100, 1750]);
    await tap(tester, 'ops-filter-account');
    await tap(tester, 'ops-pick-acc-');
    expect(sums(tester), [100, 250, 430, 1750]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('«Дохід» лишає доходи; у виборі категорії - лише того ж виду; чужа категорія знімається',
      (tester) async {
    await open(tester);
    await tap(tester, 'ops-filter-category');
    await tap(tester, 'ops-pick-cat-$sugar');
    await tap(tester, 'ops-kind-income');
    expect(sums(tester), [1750], reason: 'категорія витрат не лишає порожнього списку доходів');
    await tap(tester, 'ops-filter-category');
    expect([for (final r in tester.widgetList<FinCategoryRow>(find.byType(FinCategoryRow))) r.category.name],
        [tr.finAllCategories, 'Продаж меду']);
    await tap(tester, 'ops-pick-cat-$honey');
    expect(sums(tester), [1750]);
    await tap(tester, 'ops-kind-income');
    expect(sums(tester), [1750], reason: 'категорія лишилась');
    expect(tester.takeException(), isNull);
  });

  testWidgets('пошук - за весь час, у назві й коментарі; закрили - виписка як була', (tester) async {
    await open(tester);
    await tap(tester, 'ops-filter-account');
    await tap(tester, 'ops-pick-acc-$card');
    await tap(tester, 'ops-search');
    expect(find.byKey(const ValueKey('ops-period')), findsNothing);
    final field = find.byKey(const ValueKey('ops-search-field'));
    await tester.enterText(field, 'сироп');
    await settle(tester);
    expect(sums(tester), [77]);
    expect(find.textContaining('${DateTime.now().year - 1}'), findsOneWidget, reason: 'торішній день - з роком');
    await tester.enterText(field, 'ЦУКОР');
    await settle(tester);
    expect(sums(tester), [77, 100, 250]);
    await tester.enterText(field, 'немає такого');
    await settle(tester);
    expect(find.text(tr.stockNothingFound), findsOneWidget);
    await tap(tester, 'ops-search-close');
    expect(sums(tester), [250, 430]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('вибір періоду: рік; той самий вид не скидає догортаного', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip(tr.earlier));
    await settle(tester);
    final before = finSessionSel.title;
    await tap(tester, 'ops-period');
    await tester.tap(find.text('Місяць').last);
    await settle(tester);
    expect(finSessionSel.title, before);
    await tap(tester, 'ops-period');
    await tester.tap(find.text('Рік').last);
    await settle(tester);
    expect(find.text('${DateTime.now().year}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(320, 596), Size(360, 640), Size(360, 719), Size(412, 830)]) {
    testWidgets('${size.width.round()}×${size.height.round()}, найбільший шрифт: довгі назви, великі суми, валюта',
        (tester) async {
      final long = (await tester.runAsync(() => repo.addFinAccount('Побутові витрати родини')))!;
      final eur = (await tester.runAsync(() => repo.addFinAccount('Заощадження', currency: 'EUR')))!;
      await tester.runAsync(() async {
        final now = DateTime.now();
        await repo.addFinOp(
            kind: kFinExpense, categoryId: food, accountId: long, amount: 1234, date: now, comment: 'дуже ' * 20);
        await repo.addFinOp(
            kind: kFinExpense, categoryId: food, accountId: eur, amount: 5000, accountAmount: 100, date: now);
      });
      await open(tester, size: size, scale: AppTextScale.levels.last);
      expect(tester.takeException(), isNull);
      await tap(tester, 'ops-filter-account');
      await tester.ensureVisible(find.byKey(ValueKey('ops-pick-acc-$long')));
      await settle(tester);
      await tap(tester, 'ops-pick-acc-$long');
      await tap(tester, 'ops-filter-category');
      await tap(tester, 'ops-pick-cat-$food');
      expect(tester.takeException(), isNull);
      // хрестик і кнопки не менші за 48
      for (final k in ['ops-filter-account', 'ops-filter-account-clear', 'ops-filter-category', 'ops-search']) {
        final s = tester.getSize(find.byKey(ValueKey(k)));
        expect(s.height, greaterThanOrEqualTo(48), reason: k);
        expect(s.width, greaterThanOrEqualTo(48), reason: k);
      }
      await tester.drag(find.byKey(const ValueKey('ops-list')), const Offset(0, -300));
      await settle(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
