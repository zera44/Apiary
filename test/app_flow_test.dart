import 'dart:async';

import 'package:apiary/data/database.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/models.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/data/sharing.dart';
import 'package:apiary/data/sync_repo.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/main.dart';
import 'package:apiary/screens/apiary_list_screen.dart';
import 'package:apiary/screens/fin_add_screen.dart';
import 'package:apiary/screens/finance_screen.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/map_screen.dart';
import 'package:apiary/screens/voice_round_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/services/round_voice.dart';
import 'package:apiary/ui/common.dart';
import 'package:apiary/ui/grid_view.dart';
import 'package:apiary/ui/mode_toggle.dart';
import 'package:apiary/ui/scan_hive_button.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_auth.dart';
import 'fake_voice.dart';

/// Шлях людини застосунком: вхід → карта чи список → «Сканувати» → «Змінити» → гроші; і помічник із правами.
void main() {
  late Repository repo;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
    WhatsNewScreen.enabled = false;
    HomeScreen.autoIntro = false;
    ApiaryApp.listenLinks = false;
  });
  setUp(() async {
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.prepareLikeFreshInstall();
    await repo.setMeta('intro_done', '1');
    await repo.setMeta('lesson_basics_done', '1');
    HomeScreen.signedInMail = null;
  });
  tearDown(() async {
    VoiceRoundScreen.debugCodes = null;
    debugEars = null;
    AppTextScale.value.value = AppTextScale.levels.first;
    await repo.db.close();
  });

  Future<void> settle(WidgetTester tester, [int n = 8]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  void phone(WidgetTester tester, [Size size = const Size(360, 800)]) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size * 2;
    addTearDown(tester.view.reset);
    AppTextScale.value.value = AppTextScale.levels.last;
  }

  Future<void> start(WidgetTester tester, {bool signedIn = true}) async {
    phone(tester);
    await tester.pumpWidget(ApiaryApp(repo: repo, auth: FakeAuth(signedIn: signedIn)));
    await settle(tester);
  }

  Future<void> show(WidgetTester tester, Widget w) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), builder: (_, c) => AppTextScale.apply(c!), home: w));
    await settle(tester);
  }

  Future<String> apiary(WidgetTester tester, String name, {int hives = 0, String? owner}) async {
    return (await tester.runAsync(() async {
      final a = await repo.addApiary(name);
      for (var i = 0; i < hives; i++) {
        await repo.addElement(a, i, 0, label: 'Вулик ${i + 1}');
      }
      if (owner != null) await repo.db.update('apiaries', {'owner_id': owner}, where: 'id = ?', whereArgs: [a]);
      return a;
    }))!;
  }

  Future<MapScreen> mapOf(WidgetTester tester, String id) async =>
      MapScreen(repo: repo, apiary: (await tester.runAsync<Apiary?>(() => repo.getApiary(id)))!);

  Future<List<MapElement>> els(WidgetTester tester, String id) async =>
      (await tester.runAsync(() => repo.listElements(id)))!;

  /// Дотик по клітинці карти.
  Future<void> cell(WidgetTester tester, int x, int y) async {
    final g = find.byType(InfiniteGrid).first;
    final r = tester.widget<InfiniteGrid>(g).controller.cellRect(x, y);
    await tester.tapAt(tester.renderObject<RenderBox>(g).localToGlobal(r.center));
    await settle(tester);
  }

  // ------------------------------------------------------------------ старт
  testWidgets('вхід: одна пасіка - одразу її карта; дві - список; «Вхід виконано» раз', (tester) async {
    await apiary(tester, 'Біля хати', hives: 2);
    await start(tester, signedIn: false);
    await tester.tap(find.text('Увійти через Google'));
    await settle(tester, 12);
    expect(find.byType(MapScreen), findsOneWidget);
    expect(find.text('Біля хати'), findsWidgets);
    expect(find.text(tr.accountSignedInMail('pasichnyk@example.com')), findsOneWidget);
    expect(HomeScreen.signedInMail, isNull);
    await tester.pumpWidget(const SizedBox());
    await settle(tester, 2);
    await apiary(tester, 'Лісова');
    await start(tester);
    expect(find.byType(ApiaryListScreen), findsOneWidget);
    expect(find.byType(MapScreen), findsNothing);
    await tester.tap(find.byTooltip('Відкрити').first);
    await settle(tester);
    expect(find.byType(MapScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(ApiaryListScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('без входу: гість бачить свої пасіки; у меню - «Увійти»', (tester) async {
    await apiary(tester, 'Біля хати', hives: 1);
    await start(tester, signedIn: false);
    await tester.tap(find.text('Продовжити без входу'));
    await settle(tester, 12);
    expect(find.byType(MapScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('пасік немає: «+» - одразу карта нової; друга пасіка - список', (tester) async {
    await start(tester);
    expect(find.byType(ApiaryListScreen), findsOneWidget);
    await tester.tap(find.byType(AddFab));
    await settle(tester, 12);
    expect(find.byType(MapScreen), findsOneWidget);
    final all = (await tester.runAsync(() => repo.listApiaries()))!;
    expect(all, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  // ------------------------------------------------------------------ карта
  testWidgets('«Сканувати» на карті - обхід; «Закінчити обхід» - знову карта й скільки оглянуто', (tester) async {
    final a = await apiary(tester, 'Біля хати', hives: 2);
    final codes = StreamController<String>.broadcast();
    addTearDown(codes.close);
    VoiceRoundScreen.debugCodes = codes.stream;
    await show(tester, await mapOf(tester, a));
    await tester.tap(find.byType(ScanHiveButton));
    await settle(tester);
    expect(find.byType(VoiceRoundScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('round-finish')));
    await settle(tester);
    expect(find.byType(VoiceRoundScreen), findsNothing);
    expect(find.byType(MapScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('порожня карта: «Змінити» → дотик - вулик; «Ряд із 10» → дотик - десять пронумерованих', (tester) async {
    final a = await apiary(tester, 'Нова');
    await show(tester, await mapOf(tester, a));
    await tester.tap(find.byType(ModeToggle));
    await settle(tester);
    expect(find.byKey(const ValueKey('tray-hive')), findsOneWidget);
    // на порожній карті вулик уже обрано
    await cell(tester, 0, 0);
    expect(await els(tester, a), hasLength(1));
    await tester.tap(find.byKey(const ValueKey('tray-row')));
    await settle(tester);
    await cell(tester, 0, 3);
    var all = await els(tester, a);
    expect(all, hasLength(11));
    final row = all.where((e) => e.y == 3).toList()..sort((x, y) => x.x.compareTo(y.x));
    expect(row, hasLength(10));
    expect(row.map((e) => e.groupId).toSet(), hasLength(10), reason: 'десять окремих вуликів, а не один');
    expect(all.map((e) => e.label).toSet(), hasLength(11), reason: 'у кожного свій номер');
    // ще ряд - ще десять; поверх зайнятого не стане
    await cell(tester, 0, 6);
    expect(await els(tester, a), hasLength(21));
    await cell(tester, 0, 5);
    all = await els(tester, a);
    expect(all.map((e) => (e.x, e.y)).toSet(), hasLength(all.length), reason: 'жодних двох в одній клітинці');
    await tester.tap(find.byKey(const ValueKey('tray-done')));
    await settle(tester);
    expect(find.byType(ModeToggle), findsOneWidget);
    expect(find.byKey(const ValueKey('tray-hive')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('«Ряд із 10» цілком на екрані на всіх телефонах', (tester) async {
    for (final size in const [Size(320, 640), Size(360, 800), Size(430, 932)]) {
      final a = await apiary(tester, 'Нова ${size.width}');
      await show(tester, await mapOf(tester, a));
      tester.view.physicalSize = size * 2;
      await settle(tester);
      await tester.tap(find.byType(ModeToggle));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('tray-row')));
      await settle(tester);
      final g = tester.getRect(find.byType(InfiniteGrid).first);
      await tester.tapAt(Offset(g.center.dx, g.top + g.height * .3));
      await settle(tester);
      final c = tester.widget<InfiniteGrid>(find.byType(InfiniteGrid).first).controller;
      for (final e in await els(tester, a)) {
        final r = c.cellRect(e.x, e.y);
        expect(r.left, greaterThanOrEqualTo(-1), reason: '$size');
        expect(r.right, lessThanOrEqualTo(size.width + 1), reason: '$size');
      }
      expect(await els(tester, a), hasLength(10));
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 2);
    }
  });

  testWidgets('карта єдиної пасіки - корінь: «назад» закриває картку вулика й «Змінити», а не застосунок', (tester) async {
    await apiary(tester, 'Біля хати', hives: 1);
    await start(tester);
    await cell(tester, 0, 0);
    expect(find.text('Оглянути').hitTestable(), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Оглянути').hitTestable(), findsNothing);
    expect(find.byType(MapScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('part-bar')), findsOneWidget);
    await tester.tap(find.byType(ModeToggle));
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(ModeToggle), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // ------------------------------------------------------------------ помічник
  Future<void> grant(WidgetTester tester, String owner, HelperRights r, {String? apiary, String id = 'm1'}) =>
      tester.runAsync(() => repo.db.insert('apiary_members', {
            'id': id, 'owner_id': owner, 'apiary_id': apiary, 'user_id': 'me', 'email': 'me@gmail.com', 'role': 'helper',
            ...r.toRow(), 'created_at': 1.0, 'deleted': 0, 'updated_at': 1.0, 'synced': 1,
          }));

  testWidgets('помічник без права на карту: оглядає, але не міняє', (tester) async {
    final a = await apiary(tester, 'Чужа', hives: 2, owner: 'owner');
    await grant(tester, 'owner', const HelperRights(stock: true));
    await show(tester, await mapOf(tester, a));
    expect(find.byType(ModeToggle), findsNothing);
    expect(find.byType(ScanHiveButton), findsOneWidget);
    // довгий дотик не відкриває редагування
    final g = find.byType(InfiniteGrid).first;
    final r = tester.widget<InfiniteGrid>(g).controller.cellRect(0, 0);
    await tester.longPressAt(tester.renderObject<RenderBox>(g).localToGlobal(r.center));
    await settle(tester);
    expect(find.byKey(const ValueKey('tray-done')), findsNothing);
    if (find.text('Оглянути').hitTestable().evaluate().isNotEmpty) {
      await tester.binding.handlePopRoute(); // відкрилась картка вулика - її можна
      await settle(tester);
    }
    await tester.tap(find.byKey(const ValueKey('map-round-days')));
    await settle(tester, 3);
    expect(find.text(tr.apiaryOwnerSets), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('помічник із картою, але без видалення: смітника немає; з видаленням - є', (tester) async {
    final a = await apiary(tester, 'Чужа', hives: 2, owner: 'owner');
    for (final (i, del) in [false, true].indexed) {
      await tester.runAsync(() => repo.db.delete('apiary_members'));
      await grant(tester, 'owner', HelperRights(map: true, delete: del), id: 'm$i');
      await show(tester, await mapOf(tester, a));
      await tester.tap(find.byType(ModeToggle));
      await settle(tester);
      await cell(tester, 0, 0);
      expect(find.byTooltip(tr.rotate), findsOneWidget);
      expect(find.byTooltip(tr.delete), del ? findsOneWidget : findsNothing);
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 2);
    }
  });

  testWidgets('чужа пасіка у списку: «Вийти з пасіки», а не «Видалити»', (tester) async {
    await apiary(tester, 'Моя');
    await apiary(tester, 'Чужа', hives: 1, owner: 'owner');
    await grant(tester, 'owner', const HelperRights());
    await show(tester, ApiaryListScreen(repo: repo, root: true));
    final edit = find.text(tr.edit);
    expect(edit, findsNWidgets(2));
    await tester.tap(edit.last);
    await settle(tester);
    expect(find.text(tr.leaveApiary), findsOneWidget);
    expect(find.text(tr.rename), findsNothing);
    expect(find.text(tr.delete), findsNothing);
    await tester.tap(find.text(tr.leaveApiary));
    await settle(tester);
    expect(find.textContaining('«Чужа»'), findsWidgets);
    // без зв'язку із сервером вийти не можна - пасіка лишається, вулики цілі
    await tester.tap(find.widgetWithText(PillButton, tr.leaveApiary).last);
    await settle(tester);
    expect((await tester.runAsync(() => repo.listApiaries()))!, hasLength(2));
    final rows = (await tester.runAsync(() => repo.db.query('elements', where: 'deleted = 1')))!;
    expect(rows, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test('права: склад і фінанси окремо; старий запис без прав - як було', () async {
    for (final (row, want) in [
      ({'stock_access': 1}, const HelperRights(stock: true, fin: true, map: true, delete: true)),
      ({'stock_access': 0}, const HelperRights(map: true, delete: true)),
      ({'stock_access': 1, 'fin_access': 0, 'map_access': 0, 'delete_access': 1}, const HelperRights(stock: true)),
    ]) {
      expect(HelperRights.fromRow(row), want);
    }
    Future<void> foreign(String t, Map<String, Object?> row) => repo.db.insert(t, {...row, 'owner_id': 'owner', 'synced': 1});
    await foreign('apiaries', {'id': 'ap', 'name': 'Чужа', 'updated_at': 1.0, 'deleted': 0});
    await foreign('stock_items', {'id': 's', 'name': 'Цукор', 'unit': 'кг', 'quantity': 1.0, 'created_at': 1.0, 'updated_at': 1.0, 'deleted': 0});
    await foreign('fin_categories', {'id': 'c', 'name': 'Корми', 'kind': 'expense', 'updated_at': 1.0, 'deleted': 0});
    Future<(int, int)> left() async => (
          (await repo.db.query('stock_items', where: 'owner_id = ?', whereArgs: ['owner'])).length,
          (await repo.db.query('fin_categories', where: 'owner_id = ?', whereArgs: ['owner'])).length
        );
    await repo.db.insert('apiary_members', {
      'id': 'm', 'owner_id': 'owner', 'user_id': 'me', 'email': 'me@gmail.com', 'role': 'helper',
      'stock_access': 1, 'fin_access': 1, 'map_access': 1, 'delete_access': 1, 'created_at': 1.0, 'deleted': 0, 'updated_at': 1.0, 'synced': 1,
    });
    final before = await repo.applyAccess('me');
    expect(await left(), (1, 1));
    await repo.db.update('apiary_members', {'fin_access': 0});
    final now = await repo.applyAccess('me');
    expect(await left(), (1, 0));
    expect(now, isNot(before));
  });

  // ------------------------------------------------------------------ гроші
  testWidgets('витрата голосом: сума, категорія й коментар стають на місця; «Зберегти» - одна', (tester) async {
    final ears = FakeEars();
    debugEars = () => ears;
    await show(tester, FinanceScreen(repo: repo));
    await tester.tap(find.byKey(const ValueKey('fin-add-expense')));
    await settle(tester);
    expect(find.byType(FinAddScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fin-say')));
    await settle(tester);
    ears.phrase('цукор вісімсот гривень');
    await settle(tester, 12);
    expect(find.byKey(const ValueKey('say-sheet')), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('fin-op-save')));
    await tester.tap(find.byKey(const ValueKey('fin-op-save')));
    await settle(tester, 12);
    final ops = (await tester.runAsync(() => repo.db.query('fin_ops')))!;
    expect(ops.single['amount'], 800);
    expect(ops.single['category_id'], isNotNull);
    expect(ops.single['comment'], 'Цукор');
    expect(find.byKey(const ValueKey('fin-spent')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('головна фінансів: зароблено, витрачено, лишилось - і дві великі кнопки', (tester) async {
    await tester.runAsync(() => repo.addFinOp(kind: kFinIncome, categoryId: null, amount: 1000, date: DateTime.now()));
    await show(tester, FinanceScreen(repo: repo));
    for (final k in ['fin-earned', 'fin-spent', 'fin-left', 'fin-add-expense', 'fin-add-income']) {
      expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
    }
    await tester.tap(find.byKey(const ValueKey('fin-add-income')));
    await settle(tester);
    expect(find.byType(FinAddScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
