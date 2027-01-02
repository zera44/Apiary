import 'package:apiary/data/database.dart';
import 'package:apiary/data/models.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/screens/parameters_screen.dart';
import 'package:apiary/ui/common.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// «Що записувати»: один список показників вулика й каталог у налаштуваннях.
void main() {
  late Repository repo;
  setUpAll(sqfliteFfiInit);
  setUp(() async {
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.init();
  });
  tearDown(() async => repo.db.close());

  Future<void> settle(WidgetTester tester, [int n = 5]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> show(WidgetTester tester, Widget w) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(tester.view.reset);
    AppTextScale.value.value = AppTextScale.levels.last;
    await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        builder: (_, c) => AppTextScale.apply(c!),
        home: Builder(builder: (ctx) => Scaffold(body: Center(child: TextButton(onPressed: () => Navigator.push(ctx, MaterialPageRoute<void>(builder: (_) => w)), child: const Text('відкрити')))))));
    await tester.tap(find.text('відкрити'));
    await settle(tester);
  }

  Future<MapElement> hive(String label, int x, String apiary) async {
    final g = await repo.addGroup(apiary, {'0,0': 'hive'}, x, 0, groupLabel: label);
    return (await repo.getGroupElements(g)).first;
  }

  Finder switchOf(String name) =>
      find.descendant(of: find.widgetWithText(ParamRow, name), matching: find.byType(Switch));

  testWidgets('один список: обов\'язкові - із замочком угорі, решта - перемикачем', (tester) async {
    final el = (await tester.runAsync(() async {
      await repo.addParameter('Вага', unit: 'кг', dataType: DataTypes.float_);
      return hive('Вулик 1', 0, await repo.addApiary('П'));
    }))!;
    await show(tester, ParametersScreen.forElement(repo: repo, element: el));
    final locked = find.ancestor(of: find.byType(LockMark), matching: find.byType(ParamRow));
    expect(locked, findsWidgets);
    expect(switchOf('Вага'), findsOneWidget);
    expect(tester.getTopLeft(locked.last).dy, lessThan(tester.getTopLeft(find.text('Вага')).dy));
    await tester.ensureVisible(switchOf('Вага'));
    await settle(tester);
    await tester.tap(switchOf('Вага'));
    await settle(tester);
    await tester.binding.handlePopRoute(); // «назад» зберігає сам
    await settle(tester);
    final names = (await tester.runAsync(() => repo.attachedParameters(el.entity, elType: 'hive')))!.map((p) => p.name);
    expect(names, contains('Вага'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('дотик по показнику: історія; «Змінити назву» - поки немає записів', (tester) async {
    final (el, used, free) = (await tester.runAsync(() async {
      final el = await hive('Вулик 1', 0, await repo.addApiary('П'));
      final a = await repo.addParameter('Вага', unit: 'кг', dataType: DataTypes.float_);
      await repo.addParameterRecord(a, '12', el.entity);
      return (el, a, await repo.addParameter('Настрій'));
    }))!;
    await show(tester, ParametersScreen.forElement(repo: repo, element: el));
    await tester.ensureVisible(find.text('Вага'));
    await settle(tester);
    await tester.tap(find.text('Вага'));
    await settle(tester);
    expect(find.text('Історія записів'), findsOneWidget);
    expect(find.text('Змінити назву'), findsNothing);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.ensureVisible(find.text('Настрій'));
    await settle(tester);
    await tester.tap(find.text('Настрій'));
    await settle(tester);
    await tester.tap(find.text('Змінити назву'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'Настрій бджіл');
    await settle(tester);
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester);
    expect(find.text('Настрій бджіл'), findsOneWidget);
    expect((await tester.runAsync(() => repo.getParameter(free)))!.name, 'Настрій бджіл');
    expect((await tester.runAsync(() => repo.getParameter(used)))!.name, 'Вага');
  });

  testWidgets('новий показник: без «Кольору», одиниця - лише для чисел', (tester) async {
    await show(tester, ParametersScreen.catalog(repo: repo));
    await tester.tap(find.byType(AddFab));
    await settle(tester);
    expect(find.text('Колір'), findsNothing);
    expect(find.text('Одиниця виміру'), findsNothing);
    await tester.tap(find.text('Ціле число'));
    await settle(tester);
    expect(find.text('Одиниця виміру'), findsOneWidget);
    expect(tester.getRect(find.widgetWithText(PillButton, 'Зберегти')).bottom, greaterThan(915 - 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('«Для кого»: усі такі самі вулики - інший клас не зачеплено; уся пасіка - всі', (tester) async {
    for (final (pick, others) in const [('Усі «Лежак»', false), ('Уся пасіка', true)]) {
      final (el, same, other, p) = (await tester.runAsync(() async {
        final a = await repo.addApiary('П');
        final el = await hive('Лежак 1', 0, a);
        return (el, await hive('Лежак 2', 3, a), await hive('Вулик 1', 6, a), await repo.addParameter('Сила $pick'));
      }))!;
      await show(tester, ParametersScreen.forElement(repo: repo, element: el));
      await tester.scrollUntilVisible(find.text('Сила $pick'), 120, scrollable: find.descendant(of: find.byType(ParametersScreen), matching: find.byType(Scrollable)).first);
      await settle(tester, 2);
      await tester.tap(switchOf('Сила $pick'));
      await settle(tester);
      await tester.scrollUntilVisible(find.byKey(const ValueKey('apply-scope')), -200, scrollable: find.descendant(of: find.byType(ParametersScreen), matching: find.byType(Scrollable)).first);
      await tester.tap(find.byKey(const ValueKey('apply-scope')));
      await settle(tester);
      await tester.tap(find.text(pick).last);
      await settle(tester);
      await tester.binding.handlePopRoute();
      await settle(tester, 8);
      expect(await tester.runAsync(() => repo.attachedParameterIds(same.entity, elType: 'hive')), contains(p));
      expect(await tester.runAsync(() => repo.attachedParameterIds(other.entity, elType: 'hive')), others ? contains(p) : isNot(contains(p)));
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 2);
    }
  });
}
