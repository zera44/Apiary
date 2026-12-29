import 'dart:async';

import 'package:apiary/data/database.dart';
import 'package:apiary/data/fin_accounts.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/logic/fz2/fz2.dart';
import 'package:apiary/logic/fz2/receipt_rows.dart';
import 'package:apiary/logic/receipt_parser.dart';
import 'package:apiary/screens/fin_add_screen.dart';
import 'package:apiary/screens/fin_category_screen.dart';
import 'package:apiary/screens/finance_screen.dart'
    show FinEntryTile, FinHistoryScreen, FinanceScreen, openFinEntry;
import 'package:apiary/screens/receipt_markup_screen.dart';
import 'package:apiary/services/receipt_ocr.dart';
import 'package:apiary/ui/common.dart' show PillButton;
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:flutter/rendering.dart';
import 'package:apiary/tutorial/guided.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeOcr implements ReceiptOcr {
  final String text;
  _FakeOcr(this.text);
  @override
  bool get supported => true;
  @override
  Future<String> read(String imagePath) async => text;
  @override
  Future<MarkedReceipt?> mark(String imagePath) async => null;
}

/// Розпізнавач, що чекає: відповідь - коли скаже тест.
class _SlowOcr implements ReceiptOcr {
  final done = Completer<String>();
  @override
  bool get supported => true;
  @override
  Future<String> read(String imagePath) => done.future;
  @override
  Future<MarkedReceipt?> mark(String imagePath) async => null;
}

/// Розпізнавач із нечіткою розміткою: позиції й підсумок уже зібрано.
class _MarkOcr implements ReceiptOcr {
  final MarkedReceipt marked;
  final String text;
  final bool fails;
  _MarkOcr(this.marked, {this.text = '', this.fails = false});
  @override
  bool get supported => true;
  @override
  Future<String> read(String imagePath) async => text;
  @override
  Future<MarkedReceipt?> mark(String imagePath) async => fails ? throw StateError('boom') : marked;
}

Labeled _l(String cls, String text, double y, double x) =>
    Labeled(Frag(text: text, x: x, y: y, w: 100, h: 30, xLeft: x - 50, xRight: x + 50), cls);

MarkedReceipt _marked(String total) => MarkedReceipt(
    assemble([
      _l('NAME', 'Вощина пасічна', 100, 200),
      _l('QTY', '5', 140, 100),
      _l('PRICE', '120,00', 140, 300),
      _l('ITEM', '600,00', 140, 700),
      _l('NAME', 'Мед липовий 0.5кг', 200, 200),
      _l('ITEM', '150,00', 200, 700),
      _l('TOTAL', 'СУМА', 300, 200),
      _l('TOTAL', total, 300, 700),
    ]),
    null,
    0);

const _receipt = '''
Цукор білий 1кг
2.000 х 45.50  91.00 А
Сироп 1л  3 x 80.00
СУМА 331.00
ГОТІВКА 400.00
''';

void main() {
  late Repository repo;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    final db = await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
    repo = Repository(db);
    await repo.init();
  });

  tearDown(() async => repo.db.close());

  DateTime from() => DateTime(2000);
  DateTime to() => DateTime(2100);

  Future<FinCategory> cat(String name) async =>
      (await repo.listFinCategories()).firstWhere((c) => c.name == name);

  test('порядок рахунків зберігається після перетягування', () async {
    final a = await repo.addFinAccount('Аа');
    final b = await repo.addFinAccount('Бб');
    final c = await repo.addFinAccount('Вв');
    await repo.reorderFinAccounts([c, a, b]);
    final names = [for (final x in await repo.listFinAccounts().then((l) => l.where((x) => [a, b, c].contains(x.id)))) x.id];
    expect(names, [c, a, b]);
  });

  test('зміна валюти рахунку перераховує залишок, операції й перекази за курсом', () async {
    await repo.setMeta('fin_rates', '{"at": ${DateTime.now().millisecondsSinceEpoch}, "rates": {"USD": 40.0, "EUR": 50.0}}');
    final uah = await repo.addFinAccount('Гривня', startBalance: 4000);
    final other = await repo.addFinAccount('Інший', startBalance: 100);
    await repo.addFinTransfer(fromId: uah, toId: other, amount: 400, date: DateTime(2026, 1, 5));
    expect((await repo.finAccountBalances())[uah], 3600);
    expect(await repo.changeFinAccountCurrency(uah, 'USD'), isTrue);
    final bal = await repo.finAccountBalances();
    expect(bal[uah], 90); // 3600 / 40
    expect(bal[other], 500); // інша сторона переказу не змінилась
    expect((await repo.listFinAccounts()).firstWhere((a) => a.id == uah).currency, 'USD');
    // USD -> EUR: 90 * 40 / 50
    expect(await repo.changeFinAccountCurrency(uah, 'EUR'), isTrue);
    expect((await repo.finAccountBalances())[uah], 72);
    // курсу немає - нічого не змінюється
    expect(await repo.changeFinAccountCurrency(uah, 'PLN'), isFalse);
  });

  test('початкові категорії створюються один раз, «Корми» йдуть на склад', () async {
    await repo.init();
    final all = await repo.listFinCategories();
    expect(all.where((c) => c.name == 'Корми').length, 1);
    expect((await cat('Корми')).toStock, isTrue);
    expect((await cat('Дорога')).toStock, isFalse);
    expect(all.any((c) => c.kind == kFinIncome), isTrue);
  });

  test('витрата з рядками «на склад»: прихід на складі й зв\'язок', () async {
    final known = await repo.addStockItem('Вощина', 'шт');
    await repo.receiveStock(known, 10, total: 100);
    final korm = await cat('Корми');
    await repo.addFinOp(
      kind: kFinExpense,
      categoryId: korm.id,
      amount: 1200,
      date: DateTime(2026, 10, 8),
      lines: const [
        FinLineInput(name: 'Цукор', qty: 50, unit: 'кг', price: 24, toStock: true),
        FinLineInput(name: 'вощина', qty: 5, unit: 'шт', price: 0, toStock: true),
        FinLineInput(name: 'Дорога', qty: 1, unit: 'шт', price: 100),
      ],
    );
    final items = {for (final i in await repo.listStockItems()) i.name: i};
    expect(items['Цукор']!.quantity, 50);
    expect(items['Вощина']!.quantity, 15); // наявна поповнена, а не продубльована
    expect(items.containsKey('вощина'), isFalse);
    expect(items.containsKey('Дорога'), isFalse); // не на склад - лише гроші

    final entries = await repo.listFinEntries(from: from(), to: to());
    final e = entries.singleWhere((x) => !x.fromStock);
    expect(e.amount, 1200); // сума введена вручну (знижка), а не сума таблиці
    expect(e.lineCount, 3);
    expect(e.categoryId, korm.id);
    final s = FinSummary.of(entries);
    expect(s.expense, 1300); // 1200 витрата + 100 ручний прихід Вощини на складі
    expect(s.balance, -1300);
    // той самий прихід не задвоюється як «внесено на складі»
    expect(entries.where((x) => x.fromStock).length, 1); // лише ручний прихід Вощини (100 ₴)
    expect(entries.singleWhere((x) => x.fromStock).amount, 100);
  });

  test('зміна запису: категорія, сума, дата й коментар; з рядками — сума незмінна', () async {
    final korm = await cat('Корми');
    final inc = (await repo.listFinCategories(kind: kFinIncome)).first;
    // проста операція без рядків — змінюється все
    await repo.addFinOp(
        kind: kFinIncome, categoryId: inc.id, amount: 1000, date: DateTime(2026, 10, 1));
    var e = (await repo.listFinEntries(from: from(), to: to())).single;
    await repo.updateFinOp(e.id,
        categoryId: inc.id, date: DateTime(2026, 10, 5), amount: 1200, comment: ' Мед ');
    e = (await repo.listFinEntries(from: from(), to: to())).single;
    expect(e.amount, 1200);
    expect(e.date, DateTime(2026, 10, 5));
    expect(e.comment, 'Мед');
    // відʼємна сума не приймається
    expect(
        () => repo.updateFinOp(e.id,
            categoryId: inc.id, date: DateTime(2026, 10, 5), amount: -1),
        throwsArgumentError);

    // операція з рядками: суму змінити не можна, дату й категорію — можна
    await repo.addFinOp(
      kind: kFinExpense,
      categoryId: korm.id,
      amount: 100,
      date: DateTime(2026, 10, 2),
      lines: const [FinLineInput(name: 'Цукор', qty: 4, unit: 'кг', price: 25, toStock: true)],
    );
    final op = (await repo.listFinEntries(from: from(), to: to()))
        .singleWhere((x) => !x.fromStock && x.isExpense);
    expect(
        () => repo.updateFinOp(op.id,
            categoryId: korm.id, date: DateTime(2026, 10, 2), amount: 999),
        throwsStateError);
    await repo.updateFinOp(op.id,
        categoryId: korm.id, date: DateTime(2026, 10, 9), amount: 100);
    final after = (await repo.listFinEntries(from: from(), to: to()))
        .singleWhere((x) => x.id == op.id);
    expect(after.date, DateTime(2026, 10, 9));
    // скасований запис не змінюють
    await repo.cancelFinEntry(after);
    expect(
        () => repo.updateFinOp(op.id,
            categoryId: korm.id, date: DateTime(2026, 10, 9), amount: 100),
        throwsStateError);
  });

  test('скасування витрати у фінансах скасовує прихід на складі', () async {
    final korm = await cat('Корми');
    await repo.addFinOp(
      kind: kFinExpense,
      categoryId: korm.id,
      amount: 100,
      date: DateTime.now(),
      lines: const [FinLineInput(name: 'Цукор', qty: 4, unit: 'кг', price: 25, toStock: true)],
    );
    var e = (await repo.listFinEntries(from: from(), to: to())).single;
    await repo.cancelFinEntry(e);
    e = (await repo.listFinEntries(from: from(), to: to())).single;
    expect(e.cancelled, isTrue);
    expect(FinSummary.of([e]).expense, 0);
    expect((await repo.listStockItems()).single.quantity, 0);
    expect(() => repo.cancelFinEntry(e), throwsStateError);
  });

  test('якщо частину вже списано - витрату скасувати не можна, нічого не змінюється', () async {
    final korm = await cat('Корми');
    await repo.addFinOp(
      kind: kFinExpense,
      categoryId: korm.id,
      amount: 100,
      date: DateTime.now(),
      lines: const [
        FinLineInput(name: 'Цукор', qty: 4, unit: 'кг', price: 25, toStock: true),
        FinLineInput(name: 'Сироп', qty: 2, unit: 'л', price: 10, toStock: true),
      ],
    );
    final sugar = (await repo.listStockItems()).firstWhere((i) => i.name == 'Цукор');
    await repo.writeOffStock(sugar.id, 3);
    final e = (await repo.listFinEntries(from: from(), to: to())).single;
    await expectLater(repo.cancelFinEntry(e), throwsStateError);
    expect((await repo.listFinEntries(from: from(), to: to())).single.cancelled, isFalse);
    final items = {for (final i in await repo.listStockItems()) i.name: i.quantity};
    expect(items['Сироп'], 2); // другий рядок теж не скасовано
    expect(items['Цукор'], 1);
  });

  test('прихід, внесений на складі, видно у фінансах; скасування працює в обидва боки', () async {
    final id = await repo.addStockItem('Рамка', 'шт');
    await repo.receiveStock(id, 20, total: 400);
    var entries = await repo.listFinEntries(from: from(), to: to());
    expect(entries.length, 1);
    expect(entries.first.fromStock, isTrue);
    expect(entries.first.amount, 400);
    expect(entries.first.title, 'Рамка');
    await repo.cancelFinEntry(entries.first);
    expect((await repo.getStockItem(id))!.quantity, 0);
    expect((await repo.listFinEntries(from: from(), to: to())).first.cancelled, isTrue);

    // і навпаки: скасували у фінансах-операції приход на складі -> операція скасована
    final korm = await cat('Корми');
    await repo.addFinOp(
      kind: kFinExpense,
      categoryId: korm.id,
      amount: 50,
      date: DateTime.now(),
      lines: const [FinLineInput(name: 'Цукор', qty: 2, unit: 'кг', price: 25, toStock: true)],
    );
    final sugar = (await repo.listStockItems()).firstWhere((i) => i.name == 'Цукор');
    final moves = await repo.stockMoves(sugar.id);
    await repo.cancelStockMove(moves.single['id'] as String);
    entries = await repo.listFinEntries(from: from(), to: to());
    expect(entries.where((e) => !e.fromStock).single.cancelled, isTrue);
  });

  test('дохід - лише гроші, на склад не потрапляє; період фільтрується', () async {
    final inc = await cat('Продаж меду');
    await repo.addFinOp(
      kind: kFinIncome,
      categoryId: inc.id,
      amount: 3000,
      date: DateTime(2026, 7, 10),
      lines: const [FinLineInput(name: 'Мед', qty: 10, unit: 'кг', price: 300)],
    );
    expect(await repo.listStockItems(), isEmpty);
    expect(await repo.listFinEntries(from: DateTime(2026, 8), to: DateTime(2026, 9)), isEmpty);
    final july = await repo.listFinEntries(from: DateTime(2026, 7), to: DateTime(2026, 8));
    expect(FinSummary.of(july).income, 3000);
  });

  test('продаж меду: відкачали (прихід) -> продали (списання зі складу), різні ціни', () async {
    final honey = await repo.addStockItem('Мед липовий', 'кг');
    await repo.receiveStock(honey, 100, total: 0);
    final inc = await cat('Продаж меду');
    expect(inc.toStock, isTrue);
    await repo.addFinOp(
      kind: kFinIncome,
      categoryId: inc.id,
      amount: 4750,
      date: DateTime.now(),
      lines: const [
        FinLineInput(name: 'Мед липовий', qty: 10, unit: 'кг', price: 300, toStock: true),
        FinLineInput(name: 'мед липовий', qty: 5, unit: 'кг', price: 350, toStock: true),
      ],
    );
    expect((await repo.getStockItem(honey))!.quantity, 85);
    var e = (await repo.listFinEntries(from: from(), to: to())).firstWhere((x) => !x.isExpense);
    expect(e.amount, 4750);
    // скасування продажу повертає мед на склад
    await repo.cancelFinEntry(e);
    expect((await repo.getStockItem(honey))!.quantity, 100);
    e = (await repo.listFinEntries(from: from(), to: to())).firstWhere((x) => !x.isExpense);
    expect(e.cancelled, isTrue);
  });

  test('продаж у літрах списує кг (1 л = 1,4 кг)', () async {
    final honey = await repo.addStockItem('Мед', 'кг');
    await repo.receiveStock(honey, 10, total: 0);
    final inc = await cat('Продаж меду');
    await repo.addFinOp(
      kind: kFinIncome,
      categoryId: inc.id,
      amount: 600,
      date: DateTime.now(),
      lines: const [FinLineInput(name: 'Мед', qty: 3, unit: 'л', price: 200, toStock: true)],
    );
    expect((await repo.getStockItem(honey))!.quantity, closeTo(10 - 4.2, 1e-9));
  });

  test('продаж більше за залишок - коригування (надлишок) і списання; скасовуються разом', () async {
    final honey = await repo.addStockItem('Мед', 'кг');
    await repo.receiveStock(honey, 5, total: 0);
    final inc = await cat('Продаж меду');
    await repo.addFinOp(
      kind: kFinIncome,
      categoryId: inc.id,
      amount: 120,
      date: DateTime.now(),
      lines: const [FinLineInput(name: 'Мед', qty: 6, unit: 'кг', price: 20, toStock: true)],
    );
    expect((await repo.getStockItem(honey))!.quantity, 0);
    final moves = await repo.stockMoves(honey);
    final fix = moves.singleWhere((m) => m['kind'] == 'inv');
    expect((fix['amount'] as num).toDouble(), 1); // надлишок +1 кг
    expect(moves.where((m) => m['kind'] == 'out').single['amount'], 6);

    final e = (await repo.listFinEntries(from: from(), to: to())).firstWhere((x) => !x.isExpense);
    await repo.cancelFinEntry(e);
    // і продаж, і коригування скасовано: залишок як був
    expect((await repo.getStockItem(honey))!.quantity, 5);
  });

  test('продаж товару, якого немає на складі, чи в інших одиницях - не записується', () async {
    final honey = await repo.addStockItem('Мед', 'кг');
    await repo.receiveStock(honey, 5, total: 0);
    final inc = await cat('Продаж меду');
    Future<void> sell(String n, String u) => repo.addFinOp(
          kind: kFinIncome,
          categoryId: inc.id,
          amount: 100,
          date: DateTime.now(),
          lines: [FinLineInput(name: n, qty: 1, unit: u, price: 20, toStock: true)],
        );
    await expectLater(sell('Віск', 'кг'), throwsStateError);
    await expectLater(sell('Мед', 'шт'), throwsStateError);
    expect((await repo.getStockItem(honey))!.quantity, 5);
    expect((await repo.listFinEntries(from: from(), to: to())).every((x) => x.fromStock), isTrue);
  });

  test('нова категорія й видалення (старі записи зберігають назву)', () async {
    final id = await repo.addFinCategory('Бочки', kFinExpense, toStock: true, icon: 'jar');
    expect((await repo.listFinCategories(kind: kFinExpense)).any((c) => c.id == id), isTrue);
    await repo.deleteFinCategory(id);
    expect((await repo.listFinCategories()).any((c) => c.id == id), isFalse);
    expect((await repo.finCategoryMap())[id]!.name, 'Бочки');
    expect(() => repo.addFinCategory('  ', kFinExpense), throwsArgumentError);
  });

  test('невалідний рядок не пише нічого', () async {
    final korm = await cat('Корми');
    expect(
      () => repo.addFinOp(
        kind: kFinExpense,
        categoryId: korm.id,
        amount: 10,
        date: DateTime.now(),
        lines: const [FinLineInput(name: 'Цукор', qty: 0, unit: 'кг', price: 5, toStock: true)],
      ),
      throwsArgumentError,
    );
    expect(await repo.listFinEntries(from: from(), to: to()), isEmpty);
  });

  test('сума, надрукована на чеку', () {
    expect(receiptDeclaredTotal(_receipt), 331);
    expect(receiptDeclaredTotal('Мед\nРАЗОМ\n1 250,00 грн'), 1250);
    expect(receiptDeclaredTotal('Мед 1 шт'), isNull);
  });

  group('екран нової витрати', () {
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 80));
      }
    }

    Future<void> open(WidgetTester tester, Widget screen) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  Navigator.of(ctx).push(MaterialPageRoute<String>(builder: (_) => screen)),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await settle(tester);
    }

    testWidgets('нова категорія: значки й кольори компактні, без прокрутки; усі - за кнопкою',
        (tester) async {
      for (final size in const [Size(412, 915), Size(360, 780), Size(393, 851)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(MaterialApp(
            theme: buildAppTheme(), home: FinCategoryScreen(repo: repo)));
        await settle(tester);
        final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
        expect(list.position.maxScrollExtent, 0, reason: '$size');
      }
      addTearDown(() => tester.binding.setSurfaceSize(null));
      // Обраний рідкісний колір - з «+» - стає видно серед популярних.
      await tester.tap(find.byKey(const ValueKey('fin-colors-all')));
      await settle(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
      // Пошук значків.
      await tester.tap(find.byKey(const ValueKey('fin-icons-all')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('fin-icons-search')), 'honey');
      await tester.pump();
      await tester.tap(find.byType(GestureDetector).last);
      await settle(tester);
      expect(find.byKey(const ValueKey('fin-icon-honey')), findsOneWidget);
    });

    testWidgets('поки чек розпізнається - кружечок замість суми, вписати й додати не можна; далі - сума', (tester) async {
      Future<void> frames(WidgetTester t) async {
        for (var i = 0; i < 12; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await t.pump(const Duration(milliseconds: 50));
        }
      }

      final sum = find.byKey(const ValueKey('fin-sum'));
      final wait = find.byKey(const Key('fin-sum-wait'));
      double divider() => tester.getTopLeft(find.byType(Divider).first).dy;
      bool canAdd() => tester.widget<PillButton>(find.widgetWithText(PillButton, 'Додати')).onPressed != null;

      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final slow = _SlowOcr();
      await tester.pumpWidget(MaterialApp(
          theme: buildAppTheme(), home: FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: slow)));
      expect(sum, findsNothing); // з першого ж кадру
      await frames(tester);
      expect(wait, findsOneWidget);
      expect(find.text('Розпізнаю чек…'), findsOneWidget);
      expect(sum, findsNothing);
      expect(find.text('Товар'), findsNothing); // таблиці ще немає
      expect(canAdd(), isFalse);
      final at = divider();
      await tester.tap(find.text('Корми')); // категорію обрати вже можна
      await tester.pump();
      slow.done.complete(_receipt);
      await frames(tester);
      expect(wait, findsNothing);
      expect(tester.widget<TextField>(sum).controller!.text, '331');
      expect(canAdd(), isTrue);
      expect(divider(), closeTo(at, 1)); // екран не стрибає

      // не прочитався - порожня сума з підказкою, доки не впишуть
      final bad = _SlowOcr();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(
          theme: buildAppTheme(), home: FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: bad)));
      await frames(tester);
      bad.done.completeError(StateError('boom'));
      await frames(tester);
      expect(wait, findsNothing);
      expect(find.byKey(const Key('fin-sum-failed')), findsOneWidget);
      expect(canAdd(), isTrue);
      await tester.enterText(sum, '50');
      await tester.pump();
      expect(find.byKey(const Key('fin-sum-failed')), findsNothing);

      // розпізнавання зависло - форма не лишається заблокованою
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(
          theme: buildAppTheme(), home: FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: _SlowOcr())));
      await frames(tester);
      expect(wait, findsOneWidget);
      await tester.pump(const Duration(seconds: 91));
      await frames(tester);
      expect(wait, findsNothing);
      expect(find.byKey(const Key('fin-sum-failed')), findsOneWidget);
      expect(canAdd(), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('чек заповнює таблицю, сума з таблиці, запис іде на склад', (tester) async {
      await open(tester, FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: _FakeOcr(_receipt)));
      expect(find.textContaining('сума збігається'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Цукор білий 1кг'), findsOneWidget);
      expect(find.widgetWithText(TextField, '331'), findsOneWidget); // сума з таблиці

      await tester.tap(find.text('Корми'));
      await tester.pump();
      await tester.scrollUntilVisible(find.text('Додати'), 300,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
      await tester.tap(find.text('Додати'));
      await settle(tester);
      await settle(tester);

      final items = (await tester.runAsync(() => repo.listStockItems()))!;
      final byName = {for (final i in items) i.name: i.quantity};
      expect(byName['Цукор білий 1кг'], 2);
      expect(byName['Сироп 1л'], 3);
      final entries =
          (await tester.runAsync(() => repo.listFinEntries(from: from(), to: to())))!;
      expect(entries.where((e) => !e.fromStock).single.amount, 331);
      expect(tester.takeException(), isNull);
    });

    Future<void> saveAs(WidgetTester tester, String category) async {
      await tester.tap(find.text(category));
      await tester.pump();
      await tester.scrollUntilVisible(find.text('Додати'), 300,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
      await tester.tap(find.text('Додати'));
      await settle(tester);
      await settle(tester);
    }

    testWidgets('сума не зійшлась (позицій менше): жовте «не зійшлась», рядок «Корегування» +різниця, сума з чека',
        (tester) async {
      await open(tester,
          FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: _FakeOcr(_receipt.replaceFirst('331.00', '351.00'))));
      expect(find.textContaining('Сума не зійшлась'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Корегування'), findsOneWidget);
      expect(find.widgetWithText(TextField, '20'), findsOneWidget);
      expect(find.widgetWithText(TextField, '351'), findsOneWidget); // сума операції - з чека

      await saveAs(tester, 'Корми');
      final entries =
          (await tester.runAsync(() => repo.listFinEntries(from: from(), to: to())))!;
      expect(entries.where((e) => !e.fromStock).single.amount, 351);
      final items = (await tester.runAsync(() => repo.listStockItems()))!;
      expect(items.map((i) => i.name), isNot(contains('Корегування'))); // корегування не йде на склад
      expect(tester.takeException(), isNull);
    });

    testWidgets('сума не зійшлась (позицій більше): «Корегування» з мінусом, записується', (tester) async {
      await open(tester,
          FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: _FakeOcr(_receipt.replaceFirst('331.00', '300.00'))));
      expect(find.textContaining('Сума не зійшлась'), findsOneWidget);
      expect(find.widgetWithText(TextField, '-31'), findsOneWidget);
      expect(find.widgetWithText(TextField, '300'), findsOneWidget);

      await saveAs(tester, 'Корми');
      final entries =
          (await tester.runAsync(() => repo.listFinEntries(from: from(), to: to())))!;
      expect(entries.where((e) => !e.fromStock).single.amount, 300);
      expect(tester.takeException(), isNull);
    });

    testWidgets('нечітка розмітка: позиції з неї, «Корегування» і перегляд розмітки', (tester) async {
      await open(tester, FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: _MarkOcr(_marked('770,00'))));
      expect(find.widgetWithText(TextField, '770'), findsOneWidget);
      expect(find.textContaining('Сума не зійшлась'), findsOneWidget);
      // таблиця товарів - нижче за чеком (у тестовому шрифті дати стають двома рядами)
      await tester.scrollUntilVisible(find.widgetWithText(TextField, 'Корегування'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.widgetWithText(TextField, 'Вощина пасічна'), findsOneWidget);
      expect(find.widgetWithText(TextField, '120'), findsOneWidget); // ціна за одиницю, 5 x 120 = 600
      expect(find.widgetWithText(TextField, 'Мед липовий 0.5кг'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Корегування'), findsOneWidget);
      expect(find.widgetWithText(TextField, '20'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('receipt-markup')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('receipt-markup')));
      await settle(tester);
      expect(find.byType(ReceiptMarkupScreen), findsOneWidget);
      expect(find.text('Розмітка чека'), findsOneWidget);
      expect(find.text('600'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('розмітка не вийшла: причина в примітці, розбір тексту працює', (tester) async {
      await open(tester,
          FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: _MarkOcr(_marked('0'), text: _receipt, fails: true)));
      expect(find.textContaining('Розмітка не вийшла'), findsOneWidget);
      expect(find.textContaining('boom'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, -200)); // таблиця - нижче
      await tester.pump();
      expect(find.widgetWithText(TextField, 'Цукор білий 1кг'), findsOneWidget);
      expect(find.byKey(const Key('receipt-markup')), findsNothing);
    });

    testWidgets('нечітка розмітка: сума зійшлась - без «Корегування»', (tester) async {
      await open(tester, FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: _MarkOcr(_marked('750,00'))));
      expect(find.textContaining('сума збігається'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Корегування'), findsNothing);
      expect(find.widgetWithText(TextField, '750'), findsOneWidget);
    });

    testWidgets('виправили позицію - «Корегування» перераховується і зникає, коли сума зійшлась',
        (tester) async {
      await open(tester,
          FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: _FakeOcr(_receipt.replaceFirst('331.00', '351.00'))));
      // цукор насправді 2 x 55.50 = 111 (+20): корегування більше не потрібне
      await tester.enterText(find.widgetWithText(TextField, '45,50'), '55,50');
      await tester.pump();
      expect(find.widgetWithText(TextField, 'Корегування'), findsNothing);
      expect(find.textContaining('сума збігається'), findsOneWidget);
      expect(find.widgetWithText(TextField, '351'), findsOneWidget);
    });

    testWidgets('запис журналу: «Скасувати запис» - лише після підтвердження', (tester) async {
      final inc = (await tester.runAsync(() => repo.listFinCategories(kind: kFinIncome)))!.first;
      await tester.runAsync(() => repo.addFinOp(
          kind: kFinIncome, categoryId: inc.id, amount: 500, date: DateTime(2026, 10, 3)));
      final e = (await tester.runAsync(() => repo.listFinEntries(from: from(), to: to())))!.single;
      final cats = {
        for (final c in (await tester.runAsync(() => repo.listFinCategories()))!) c.id: c
      };
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var changed = true;
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () async => changed = await openFinEntry(ctx, repo, e, cats),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      Future<bool> cancelled() async =>
          (await tester.runAsync(() => repo.listFinEntries(from: from(), to: to())))!.single.cancelled;
      // передумали: «Закрити» у підтвердженні - запис лишається
      await tester.tap(find.text('open'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('fin-entry-cancel')));
      await settle(tester);
      expect(find.text('Скасувати запис?'), findsOneWidget);
      await tester.tap(find.text('Закрити'));
      await settle(tester);
      await settle(tester);
      expect(changed, isFalse);
      expect(await cancelled(), isFalse);
      // підтвердили - скасовано
      await tester.tap(find.text('open'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('fin-entry-cancel')));
      await settle(tester);
      await tester.tap(find.widgetWithText(PillButton, 'Скасувати запис'));
      await settle(tester);
      await settle(tester);
      expect(changed, isTrue);
      expect(await cancelled(), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('запис журналу: «Змінити» змінює суму й категорію', (tester) async {
      final inc = (await tester.runAsync(() => repo.listFinCategories(kind: kFinIncome)))!.first;
      await tester.runAsync(() => repo.addFinOp(
          kind: kFinIncome, categoryId: inc.id, amount: 500, date: DateTime(2026, 10, 3)));
      final e = (await tester.runAsync(() => repo.listFinEntries(from: from(), to: to())))!.single;
      final cats = {
        for (final c in (await tester.runAsync(() => repo.listFinCategories()))!) c.id: c
      };
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var changed = false;
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () async => changed = await openFinEntry(ctx, repo, e, cats),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await settle(tester);
      expect(find.text('Змінити'), findsOneWidget);
      await tester.tap(find.text('Змінити'));
      await settle(tester);
      expect(find.text('Змінити запис'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, '500'), '750');
      await tester.tap(find.text('Зберегти'));
      await settle(tester);
      await settle(tester);
      expect(changed, isTrue);
      final after =
          (await tester.runAsync(() => repo.listFinEntries(from: from(), to: to())))!.single;
      expect(after.amount, 750);
      expect(tester.takeException(), isNull);
    });

    testWidgets('запис журналу: у картці й у рядку видно рахунок', (tester) async {
      final inc = (await tester.runAsync(() => repo.listFinCategories(kind: kFinIncome)))!.first;
      await tester.runAsync(() => repo.addFinOp(
          kind: kFinIncome, categoryId: inc.id, amount: 500, date: DateTime(2026, 10, 3)));
      final e = (await tester.runAsync(() => repo.listFinEntries(from: from(), to: to())))!.single;
      final cats = {
        for (final c in (await tester.runAsync(() => repo.listFinCategories()))!) c.id: c
      };
      final accounts = (await tester.runAsync(() => repo.finAccountMap()))!;
      expect(e.accountId, isNotNull);
      final accName = accounts[e.accountId]!.name;
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Column(children: [
              FinEntryTile(entry: e, cats: cats, accounts: accounts, onTap: () {}),
              TextButton(
                onPressed: () => openFinEntry(ctx, repo, e, cats, accounts: accounts),
                child: const Text('open'),
              ),
            ]),
          ),
        ),
      ));
      // у рядку журналу: назва рахунку в підрядку
      expect(find.textContaining(accName), findsOneWidget);
      await tester.tap(find.text('open'));
      await settle(tester);
      // у картці: окремий блок рахунку
      expect(find.byKey(const ValueKey('fin-entry-account')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('fin-entry-account')), matching: find.text(accName)),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('«Змінити»: екран як у новій витраті, заповнений; рядки зі складом - лише перегляд', (tester) async {
      final cats = (await tester.runAsync(() => repo.listFinCategories(kind: kFinExpense)))!;
      final a = cats.firstWhere((c) => !c.toStock), b = cats.firstWhere((c) => !c.toStock && c.id != a.id);
      await tester.runAsync(() => repo.addFinOp(
          kind: kFinExpense,
          categoryId: a.id,
          amount: 120,
          date: DateTime(2026, 10, 3),
          comment: 'моя примітка',
          lines: const [FinLineInput(name: 'Цвяхи', qty: 2, unit: 'шт', price: 60)]));
      final e = (await tester.runAsync(() => repo.listFinEntries(from: from(), to: to())))!.single;
      await open(tester, FinAddScreen(repo: repo, edit: e));
      // як екран витрати, але з назвою зміни, без перемикача «Витрати/Дохід»
      expect(find.text('Змінити запис'), findsOneWidget);
      expect(find.text('Дохід'), findsNothing);
      expect(find.text('Сфотографувати чек'), findsNothing);
      // заповнено: категорія, коментар, рядок таблиці
      expect(find.text('моя примітка'), findsOneWidget);
      expect(find.text('Цвяхи'), findsOneWidget);
      // сума з рядків - не редагується
      final sum = tester.widget<TextField>(find.byKey(const ValueKey('fin-sum')));
      expect(sum.enabled, isFalse);
      await tester.tap(find.text(b.name));
      await tester.pump();
      await tester.tap(find.text('Зберегти'));
      await settle(tester);
      await settle(tester);
      final after = (await tester.runAsync(() => repo.listFinEntries(from: from(), to: to())))!.single;
      expect(after.categoryId, b.id);
      expect(after.amount, 120);
      expect(after.comment, 'моя примітка');
      expect(tester.takeException(), isNull);
    });

    testWidgets('без категорії не записується', (tester) async {
      await open(tester, FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: _FakeOcr(_receipt)));
      await tester.scrollUntilVisible(find.text('Додати'), 300,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
      await tester.tap(find.text('Додати'));
      await settle(tester);
      expect(find.textContaining('Обери категорію'), findsOneWidget);
      expect((await tester.runAsync(() => repo.listStockItems()))!, isEmpty);
    });

    testWidgets('вручну: сума вводиться без таблиці, категорія не складська', (tester) async {
      await open(tester, FinAddScreen(repo: repo));
      await tester.tap(find.text('Дорога'));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextField, '0').first, '250');
      await tester.pump();
      await tester.scrollUntilVisible(find.text('Додати'), 300,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
      await tester.tap(find.text('Додати'));
      await settle(tester);
      await settle(tester);
      final entries =
          (await tester.runAsync(() => repo.listFinEntries(from: from(), to: to())))!;
      expect(entries.single.amount, 250);
      expect(entries.single.lineCount, 0);
      expect((await tester.runAsync(() => repo.listStockItems()))!, isEmpty);
    });

    testWidgets('вручну: клавіатура сама не відкривається (лише за тапом по сумі), категорія не обрана наперед', (tester) async {
      bool sumFocused() {
        final f = tester.widget<EditableText>(
            find.descendant(of: find.byKey(const ValueKey('fin-sum')), matching: find.byType(EditableText)));
        return f.focusNode.hasFocus;
      }

      await open(tester, FinAddScreen(repo: repo));
      expect(sumFocused(), isFalse, reason: 'екран має бути видно цілим, без клавіатури');
      await tester.tap(find.text('Дорога'));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('fin-sum')), '250');
      // поле суми в фокусі: дати списку докрутити до курсора, інакше він повертає
      // список угору вже після нашої прокрутки до «Додати» (під таблицею тепер коментар)
      await tester.pump(const Duration(seconds: 1));
      await tester.scrollUntilVisible(find.text('Додати'), 300,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
      await tester.tap(find.text('Додати'));
      await settle(tester);
      await settle(tester);

      // наступна витрата: категорія не обрана наперед - щоразу вручну
      await tester.tap(find.text('open'));
      await settle(tester);
      expect(sumFocused(), isFalse);
      await tester.tap(find.text('Дорога'));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('fin-sum')), '90');
      // поле суми в фокусі: дати списку докрутити до курсора, інакше він повертає
      // список угору вже після нашої прокрутки до «Додати» (під таблицею тепер коментар)
      await tester.pump(const Duration(seconds: 1));
      await tester.scrollUntilVisible(find.text('Додати'), 300,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
      await tester.tap(find.text('Додати'));
      await settle(tester);
      await settle(tester);
      final entries =
          (await tester.runAsync(() => repo.listFinEntries(from: from(), to: to())))!;
      expect(entries.map((e) => e.amount).toSet(), {250, 90});
      expect(entries.map((e) => e.categoryId).toSet().length, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('з чека клавіатура не відкривається', (tester) async {
      await open(tester, FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: _FakeOcr(_receipt)));
      final f = tester.widget<EditableText>(
          find.descendant(of: find.byKey(const ValueKey('fin-sum')), matching: find.byType(EditableText)));
      expect(f.focusNode.hasFocus, isFalse);
    });

    testWidgets('головна фінансів: угорі праворуч лише камера, галереї немає', (tester) async {
      await open(tester, FinanceScreen(repo: repo));
      final cam = tester.getCenter(find.byKey(const ValueKey('fin-receipt-camera')));
      expect(find.byIcon(TablerIcons.photo), findsNothing);
      expect(cam.dy, lessThan(80));
      expect(cam.dx, greaterThan(tester.getSize(find.byType(Scaffold).last).width - 80));
      expect(tester.takeException(), isNull);
    });

    testWidgets('нова операція: лише камера вгорі праворуч, галереї й великої кнопки чека немає', (tester) async {
      await open(tester, FinAddScreen(repo: repo));
      final cam = tester.getCenter(find.byKey(const Key('fin-scan-receipt')));
      expect(find.byTooltip('З галереї'), findsNothing);
      final size = tester.getSize(find.byType(Scaffold).last);
      expect(cam.dy, lessThan(80), reason: 'у шапці');
      expect(cam.dx, greaterThan(size.width - 80), reason: 'скраю праворуч');
      expect(find.text('Сфотографувати чек'), findsNothing);
      expect(find.text('або обрати з галереї'), findsNothing);
      expect(find.text('Вчора'), findsOneWidget);
      // після розпізнаного чека кнопки лишаються: можна перезняти
      await tester.pumpWidget(const SizedBox());
      await open(tester, FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: _FakeOcr(_receipt)));
      expect(find.byKey(const Key('fin-scan-receipt')), findsOneWidget);
      expect(find.textContaining('сума збігається'), findsOneWidget);
    });

    // Головна вимога до екрана: усе потрібне - під одною, без прокрутки.
    for (final e in {
      'телефон 412×915': const Size(412, 915),
      'телефон 360×780': const Size(360, 780),
      'телефон 393×851': const Size(393, 851),
    }.entries) {
      for (final kind in [kFinExpense, kFinIncome]) {
        testWidgets('${e.key}, ${kind == kFinExpense ? 'витрата' : 'дохід'}: усе без прокрутки, «Додати» видно', (tester) async {
          await tester.binding.setSurfaceSize(e.value);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: FinAddScreen(repo: repo, kind: kind)));
          await settle(tester);
          final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
          expect(list.position.maxScrollExtent, 0, reason: 'екран має вміщатися без прокрутки');
          // усе по порядку: сума, рахунок?, категорії, дата, коментар, «Додати»
          double y(Finder f) => tester.getTopLeft(f).dy;
          expect(y(find.byKey(const ValueKey('fin-sum'))), lessThan(y(find.text('Сьогодні'))));
          expect(y(find.text('Сьогодні')), lessThan(y(find.byKey(const ValueKey('fin-note')))),
              reason: 'коментар - під датою');
          expect(find.text('Додати'), findsOneWidget);
          expect(tester.getBottomLeft(find.text('Додати')).dy, lessThanOrEqualTo(e.value.height));
          expect(find.byKey(const Key('fin-scan-receipt')), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('таблиця товарів схована, доки не торкнутись «Товари» (4-та плитка біля дати)', (tester) async {
      await open(tester, FinAddScreen(repo: repo));
      // «Товари» - у ряду дат, а коментар на всю ширину під ним
      expect(find.descendant(of: find.byKey(const Key('fin-table-toggle')), matching: find.text('Товари')),
          findsOneWidget);
      expect(tester.getTopLeft(find.byKey(const Key('fin-table-toggle'))).dy,
          lessThan(tester.getTopLeft(find.byKey(const ValueKey('fin-note'))).dy));
      expect(find.text('+ Рядок'), findsNothing);
      await tester.tap(find.byKey(const Key('fin-table-toggle')));
      await tester.pump();
      expect(find.text('+ Рядок'), findsOneWidget);
      await tester.tap(find.byKey(const Key('fin-table-toggle')));
      await tester.pump();
      expect(find.text('+ Рядок'), findsNothing);
    });

    testWidgets('категорій на екрані шість у два ряди по три: п\'ять і «Більше»', (tester) async {
      await open(tester, FinAddScreen(repo: repo));
      final cats = (await tester.runAsync(() => repo.listFinCategories(kind: kFinExpense)))!;
      if (cats.length > 5) {
        expect(find.text('Більше'), findsOneWidget);
        final first = tester.getTopLeft(find.text(cats.first.name)).dy;
        final fourth = tester.getTopLeft(find.text(cats[3].name)).dy;
        expect(fourth, greaterThan(first), reason: 'четверта категорія - у другому ряду');
        final third = tester.getTopLeft(find.text(cats[2].name)).dy;
        expect(third, first, reason: 'у ряду три категорії');
        expect(find.text(cats[5].name), findsNothing, reason: 'шоста - за «Більше»');
      }
    });

    testWidgets('дата: «Сьогодні», «Вчора» і «Обрати дату», без «Позавчора»', (tester) async {
      await open(tester, FinAddScreen(repo: repo));
      expect(find.text('Сьогодні'), findsOneWidget);
      expect(find.text('Вчора'), findsOneWidget);
      expect(find.text('Обрати дату'), findsOneWidget);
      expect(find.text('Позавчора'), findsNothing);
      // календар - вікно знизу: тап по дню одразу ставить дату
      await tester.tap(find.text('Обрати дату'));
      await settle(tester);
      expect(find.byKey(const ValueKey('date-sheet-calendar')), findsOneWidget);
      expect(find.text('Готово'), findsNothing);
      expect(find.text('Скасувати'), findsOneWidget);
      await tester.tap(find.text('Скасувати'));
      await settle(tester);
      expect(find.byKey(const ValueKey('date-sheet-calendar')), findsNothing);
    });

    testWidgets('категорія обрана - у чеку вона стає компактним рядком', (tester) async {
      await open(tester, FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: _FakeOcr(_receipt)));
      await tester.tap(find.text('Корми'));
      await tester.pump();
      expect(find.text('Корми'), findsOneWidget);
      expect(find.text('Категорія'), findsOneWidget);
      expect(find.text('Дорога'), findsNothing);
    });
  });

  group('екран фінансів: період', () {
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 80));
      }
    }

    bool forwardEnabled(WidgetTester tester) => tester
        .widget<IconButton>(find.widgetWithIcon(IconButton, TablerIcons.chevron_right))
        .onPressed != null;

    testWidgets('відкривається на дні; у майбутнє не гортається в жодному періоді, в доході теж',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: FinanceScreen(repo: repo)));
      await settle(tester);
      final now = DateTime.now();
      String dd(int v) => v.toString().padLeft(2, '0');
      expect(find.text('${dd(now.day)}.${dd(now.month)}.${now.year}'), findsOneWidget);
      for (final kind in ['Витрати', 'Дохід']) {
        await tester.tap(find.text(kind));
        await settle(tester);
        for (final period in ['День', 'Тиждень', 'Місяць', 'Рік']) {
          await tester.tap(find.text(period));
          await settle(tester);
          expect(forwardEnabled(tester), isFalse, reason: '$kind / $period: сьогодні далі не можна');
          // назад - можна, і звідти вперед знову можна
          await tester.tap(find.byTooltip('Раніше'));
          await settle(tester);
          expect(forwardEnabled(tester), isTrue, reason: '$kind / $period: назад і вперед');
          await tester.tap(find.byTooltip('Пізніше'));
          await settle(tester);
          expect(forwardEnabled(tester), isFalse, reason: '$kind / $period: знову на сьогодні');
        }
      }
    });

    testWidgets('сума в кільці: звичайний шрифт - всередині, найбільший - над кільцем, не стиснута',
        (tester) async {
      await tester.runAsync(() async {
        final cat = (await repo.listFinCategories()).firstWhere((c) => c.kind == kFinExpense);
        await repo.addFinOp(kind: kFinExpense, categoryId: cat.id, amount: 12, date: DateTime.now()); // «12 ₴»: у тестовому шрифті вміщується лише на звичайному
      });
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final scale in [1.0, AppTextScale.levels.last]) {
        await tester.pumpWidget(MaterialApp(
          theme: buildAppTheme(),
          builder: (c, child) =>
              MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
          home: FinanceScreen(repo: repo),
        ));
        await settle(tester);
        final sum = find.byKey(const ValueKey('fin-total'));
        expect(sum, findsOneWidget);
        final ring = tester.getRect(find.byWidgetPredicate((w) => w is TourTarget && w.name == 'fin-donut').first);
        final r = tester.getRect(sum);
        // текст не стиснутий: розмір як у стилі (28 × масштаб)
        expect(tester.renderObject<RenderParagraph>(find.descendant(of: sum, matching: find.byType(RichText)).first)
                .textScaler.scale(28), closeTo(28 * scale, 0.01));
        if (scale == 1.0) {
          expect(find.byKey(const ValueKey('fin-bar')), findsNothing);
          expect(ring.contains(r.center), isTrue, reason: 'звичайний шрифт - сума в кільці');
        } else {
          expect(r.bottom, lessThanOrEqualTo(ring.top + 1), reason: 'найбільший шрифт - сума над смугою');
          expect(find.byKey(const ValueKey('fin-bar')), findsOneWidget, reason: 'найбільший шрифт - смуга замість кільця');
        }
        expect(tester.takeException(), isNull);
      }
    });
    testWidgets('рядок категорії: до 1.3 - як було; найбільший - назва зверху, під нею сума, смужка частки',
        (tester) async {
      await tester.runAsync(() async {
        final id = await repo.addFinCategory('Продукти харчування', kFinExpense, icon: 'cart', color: 'teal');
        await repo.addFinOp(kind: kFinExpense, categoryId: id, amount: 82704.56, date: DateTime.now());
      });
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final scale in [1.15, AppTextScale.levels.last]) {
        await tester.pumpWidget(MaterialApp(
          theme: buildAppTheme(),
          builder: (c, child) =>
              MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
          home: FinanceScreen(repo: repo),
        ));
        await settle(tester);
        final stack = find.byWidgetPredicate(
            (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('fin-cat-stack-'));
        // малий шрифт (до 1.3) - як було, без стовпця; великий - стовпцем
        if (scale < 1.3) {
          expect(stack, findsNothing, reason: 'малий шрифт - як було');
        } else {
          // список ліниво будується: на великому шрифті рядок категорії нижче екрана
          await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
          await settle(tester);
          expect(stack, findsWidgets, reason: 'найбільший шрифт - розкладка стовпцем');
          expect(find.descendant(of: stack.first, matching: find.byType(LinearProgressIndicator)), findsOneWidget);
          final name = tester.getRect(find.descendant(of: stack.first, matching: find.byType(Tooltip)).first);
          final sum = tester.getRect(find.descendant(of: stack.first, matching: find.textContaining('₴')).first);
          expect(sum.top, greaterThanOrEqualTo(name.bottom - 1), reason: 'сума під назвою');
        }
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('екран «Операції»: період і експорт', () {
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 80));
      }
    }

    testWidgets('операції на великому шрифті - категорія зверху, під нею дата й сума; на звичайному як було',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.runAsync(() async {
        final cat = (await repo.listFinCategories()).firstWhere((c) => c.kind == kFinExpense);
        await repo.addFinOp(kind: kFinExpense, categoryId: cat.id, amount: 412.5, date: DateTime.now());
      });
      for (final scale in [1.0, AppTextScale.levels.last]) {
        await tester.pumpWidget(MaterialApp(
          theme: buildAppTheme(),
          builder: (c, child) =>
              MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
          home: FinHistoryScreen.thisMonth(repo: repo),
        ));
        await settle(tester);
        final stack = find.byWidgetPredicate(
            (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('fin-entry-stack-'));
        if (scale == 1.0) {
          expect(stack, findsNothing);
          expect(find.byType(FinEntryTile), findsWidgets);
        } else {
          // список ліниво будується: на великому шрифті запис нижче шапки
          await tester.dragUntilVisible(stack.first, find.byType(Scrollable).last, const Offset(0, -200));
          await settle(tester);
          expect(stack, findsWidgets);
          final name = tester.getRect(find.descendant(of: stack.first, matching: find.byType(Tooltip)).first);
          final sum = tester.getRect(find.descendant(of: stack.first, matching: find.textContaining('412')).first);
          expect(sum.top, greaterThanOrEqualTo(name.bottom - 1), reason: 'сума під назвою');
        }
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('коригування рахунків за день згорнуті в один рядок', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final a = await tester.runAsync(() => repo.addFinAccount('Банк'));
      await tester.runAsync(() async {
        await repo.setFinAccountBalance(a!, 10, inStats: false);
        await repo.setFinAccountBalance(a, 12, inStats: false);
      });
      await tester.pumpWidget(
          MaterialApp(theme: buildAppTheme(), home: FinHistoryScreen.thisMonth(repo: repo)));
      await settle(tester);
      expect(find.text(tr.finAdjustGroup(2)), findsOneWidget);
      expect(find.text(tr.finAdjustNotInStats), findsOneWidget);
      expect(find.text('Коригування рахунку'), findsNothing);
      await tester.tap(find.textContaining('Коригування рахунків'));
      await settle(tester);
      expect(find.text('Коригування рахунку'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('вкладки періоду, гортання, «Період» відкриває вибір, експорт - панель', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.runAsync(() => repo.addFinOp(
          kind: kFinExpense,
          categoryId: null,
          amount: 100,
          date: DateTime.now(),
          comment: 'тест'));
      await tester.pumpWidget(
          MaterialApp(theme: buildAppTheme(), home: FinHistoryScreen.thisMonth(repo: repo)));
      await settle(tester);
      final now = DateTime.now();
      expect(find.text('Місяць'), findsOneWidget);
      expect(find.text('День'), findsNothing);
      expect(find.textContaining('100'), findsWidgets);
      // як у статистиці: перемикач, картка результату з розкриттям, дні
      expect(find.byKey(const ValueKey('ops-tabs')), findsOneWidget);
      expect(find.text(tr.finDayHeader(now.day, now.month)), findsOneWidget);
      expect(find.byKey(const ValueKey('stat-summary')), findsOneWidget);
      expect(find.byKey(const ValueKey('ops-kind-expense')), findsOneWidget);
      expect(find.byKey(const ValueKey('ops-kind-income')), findsOneWidget);

      // рік: підпис і та сама операція; назад - операцій немає
      await tester.tap(find.text('Рік'));
      await settle(tester);
      expect(find.text('${now.year}'), findsOneWidget);
      expect(find.textContaining('100'), findsWidgets);
      await tester.tap(find.byTooltip('Раніше'));
      await settle(tester);
      expect(find.text('${now.year - 1}'), findsOneWidget);
      expect(find.text('Операцій немає'), findsOneWidget);
      await tester.tap(find.text('Місяць'));
      await settle(tester);

      // експорт: панель з вибором і кнопкою
      await tester.tap(find.byTooltip('Експорт в Excel'));
      await settle(tester);
      expect(find.text('Усі операції'), findsOneWidget);
      expect(find.textContaining('Рядків: 1'), findsOneWidget);
      expect(find.text('Зберегти й поділитись'), findsOneWidget);
      await tester.tapAt(const Offset(200, 40)); // повз панель - закрити
      await settle(tester);
      expect(find.text('Зберегти й поділитись'), findsNothing);

      // «Період»: нижня панель з діапазонами й підсумком
      await tester.tap(find.text('Період'));
      await settle(tester);
      expect(find.text('Свій період'), findsOneWidget);
      expect(find.byKey(const ValueKey('range-summary')), findsOneWidget);
      // два дотики: початок і кінець
      final d1 = DateTime(now.year, now.month, 1);
      await tester.tap(find.byKey(ValueKey('range-day-${d1.year}-${d1.month}-${d1.day}')));
      await tester.pump();
      expect(find.text(tr.finPickRangeEnd), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('range-day-${now.year}-${now.month}-${now.day}')));
      await settle(tester);
      expect(find.text(tr.finPickRangeEnd), findsNothing);
      expect(find.text('Показати'), findsOneWidget);
      await tester.tap(find.text('Показати'));
      await settle(tester);
      expect(find.textContaining('100'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('екран фінансів: зміна категорії', () {
    testWidgets('нова назва й значок категорії одразу видно в діаграмі', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final korm = await repo.addFinCategory('Стара назва', kFinExpense, icon: 'other', color: 'honey');
      await repo.addFinOp(
          kind: kFinExpense, categoryId: korm, amount: 100, date: DateTime.now());
      await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: FinanceScreen(repo: repo)));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 80));
      }
      await tester.tap(find.text('Місяць'));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(find.text('Стара назва'), findsWidgets);
      await tester.runAsync(() => repo.updateFinCategory(korm, name: 'Нова назва', icon: 'hair'));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(find.text('Стара назва'), findsNothing);
      expect(find.text('Нова назва'), findsWidgets);
      expect(find.byIcon(TablerIcons.scissors), findsWidgets);
    });
  });
}
