import 'package:apiary/data/database.dart';
import 'package:apiary/data/fin_accounts.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/screens/fin_transfers_screen.dart';
import 'package:apiary/ui/fin_account_field.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// «Новий переказ»: усе над клавіатурою, клавіатура відкривається сама.
void main() {
  late Repository repo;
  const sum = ValueKey('fin-transfer-sum');
  const from = ValueKey('fin-transfer-from');
  const to = ValueKey('fin-transfer-to-account');

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.init();
    await repo.defaultFinAccountId();
    await repo.addFinAccount('Картка', startBalance: 1000);
    await repo.addFinAccount('Скарбничка');
    AppTextScale.value.value = AppTextScale.levels.last;
  });
  tearDown(() async {
    AppTextScale.value.value = AppTextScale.levels.first;
    await repo.db.close();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> open(WidgetTester tester, {Size size = const Size(360, 800), double kb = 0}) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size * 2;
    tester.view.viewInsets = FakeViewPadding(bottom: kb * 2);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => AppTextScale.apply(child!),
      home: Builder(
          builder: (context) => TextButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => FinTransferScreen(repo: repo))),
              child: const Text('відкрити'))),
    ));
    await tester.tap(find.text('відкрити'));
    await settle(tester);
  }

  bool typing(WidgetTester tester) =>
      tester.widget<TextField>(find.byKey(sum)).focusNode!.hasFocus && tester.testTextInput.isVisible;
  bool shows(Key row, String name) => find.descendant(of: find.byKey(row), matching: find.text(name)).evaluate().isNotEmpty;

  Future<void> pick(WidgetTester tester, Key row, String name) async {
    await tester.tap(find.byKey(row));
    await settle(tester);
    expect(typing(tester), isFalse, reason: 'вибір рахунку - без клавіатури');
    await tester.tap(find.text(name).last);
    await settle(tester);
  }

  testWidgets('спершу порожньо; клавіатура - лише дотиком по сумі', (tester) async {
    await open(tester);
    expect(shows(from, 'Обери рахунок') && shows(to, 'Обери рахунок'), isTrue);
    expect(typing(tester), isFalse);
    await pick(tester, from, 'Скарбничка');
    expect(shows(from, 'Скарбничка'), isTrue);
    expect(typing(tester), isFalse);
    await pick(tester, to, 'Картка');
    expect(shows(to, 'Картка'), isTrue);
    expect(typing(tester), isFalse, reason: 'обрано обидва, але суми ще не торкались');
    await tester.tap(find.byKey(sum));
    await settle(tester);
    expect(typing(tester), isTrue);
    // змінили рахунок - клавіатура сховалась і сама не вертається
    await pick(tester, from, 'Скарбничка');
    expect(typing(tester), isFalse);
    await tester.tap(find.byKey(const ValueKey('fin-transfer-swap')));
    await settle(tester);
    expect(shows(from, 'Картка') && shows(to, 'Скарбничка'), isTrue);
  });

  testWidgets('того самого рахунку з іншого боку не обрати', (tester) async {
    await open(tester);
    await pick(tester, from, 'Картка');
    await tester.tap(find.byKey(to));
    await settle(tester);
    expect(find.text('Картка'), findsOneWidget, reason: 'лише в самій картці, у списку немає');
    expect(find.text('Скарбничка'), findsOneWidget);
  });

  testWidgets('без одного з рахунків переказ не додається', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(sum), '500');
    await pick(tester, from, 'Картка');
    await tester.tap(find.text('Додати'));
    await settle(tester);
    expect(find.text(tr.finPickAccounts), findsOneWidget);
    final n = await tester.runAsync(() => repo.db.query('fin_transfers'));
    expect(n, isEmpty);
  });

  testWidgets('сума, коментар і «Додати» - переказ записано', (tester) async {
    await open(tester);
    await pick(tester, from, 'Картка');
    await pick(tester, to, 'Скарбничка');
    await tester.enterText(find.byKey(sum), '500');
    await tester.tap(find.byKey(const ValueKey('fin-transfer-comment')));
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('fin-transfer-comment-field')), 'На вощину');
    await tester.tap(find.text('Зберегти'));
    await settle(tester);
    expect(find.text('На вощину'), findsOneWidget);
    await tester.tap(find.text('Додати'));
    await settle(tester);
    expect(find.byType(FinTransferScreen), findsNothing);
    final now = DateTime.now();
    final list = (await tester.runAsync(() => repo.listFinTransfers(
        from: now.subtract(const Duration(days: 1)), to: now.add(const Duration(days: 1)))))!;
    expect(list.single.amount, 500);
    expect(list.single.comment, 'На вощину');
  });

  testWidgets('клавіатура виїхала - вигляд компактніший, а курсор у сумі лишається', (tester) async {
    await open(tester);
    await pick(tester, from, 'Картка');
    await pick(tester, to, 'Скарбничка');
    await tester.tap(find.byKey(sum));
    await settle(tester);
    expect(typing(tester), isTrue);
    final field = tester.state(find.byType(EditableText));
    var sides = false, line = false;
    // клавіатура їде вгору, а тоді вниз
    for (final kb in [for (var k = 0; k <= 480; k += 40) k, for (var k = 480; k >= 0; k -= 40) k]) {
      tester.view.viewInsets = FakeViewPadding(bottom: kb * 2.0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      final w = tester.getSize(find.byKey(const ValueKey('fin-transfer-date'))).width;
      if (w < 60) sides = true;
      if (tester.widget<FinTransferCard>(find.byType(FinTransferCard)).line) line = true;
      expect(typing(tester), isTrue, reason: 'клавіатура $kb');
      expect(tester.state(find.byType(EditableText)), same(field), reason: 'клавіатура $kb');
    }
    expect(sides && line, isTrue, reason: 'перевірено всі вигляди');
  });

  testWidgets('«Додати» - над клавіатурою', (tester) async {
    // клавіатура 293 і смужка «Натисни й скажи число» 56; що все вміщується без прокрутки (справжній
    // шрифт) - test_bench/lesson_inputs_shots_test.dart
    for (final s in const [Size(360, 763), Size(393, 814), Size(412, 875)]) {
      await open(tester, size: s, kb: 349);
      expect(tester.getRect(find.text('Додати')).bottom, lessThan(s.height - 349), reason: '$s');
      expect(tester.takeException(), isNull, reason: '$s');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
