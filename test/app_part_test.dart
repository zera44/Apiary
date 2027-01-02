import 'package:apiary/data/database.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/logic/app_part.dart';
import 'package:apiary/logic/modules.dart';
import 'package:apiary/main.dart';
import 'package:apiary/screens/finance_screen.dart';
import 'package:apiary/screens/fin_accounts_screen.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/part_choice_screen.dart';
import 'package:apiary/screens/stock_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/services/backups.dart';
import 'package:apiary/tutorial/auto_lessons.dart';
import 'package:apiary/ui/lesson_sheet.dart';
import 'package:apiary/ui/nav_drawer.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_auth.dart';

/// Частини застосунку: Обходи, Склад, Фінанси - вибір, перемикач, свої меню й уроки, «назад».
void main() {
  late Repository repo;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    defaultSandboxOpener = () async {
      final r = Repository(await AppDatabase.openSandbox(databaseFactoryFfiNoIsolate));
      await r.prepareLikeFreshInstall();
      return r;
    };
    await AppIcons.load();
    WhatsNewScreen.enabled = false;
    HomeScreen.autoIntro = false;
    ApiaryApp.listenLinks = false;
  });

  setUp(() async {
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.prepareLikeFreshInstall();
    await repo.addApiary('Пасіка');
    await repo.setMeta('intro_done', '1');
    await Modules.setAll(repo, AppModule.values.toSet());
    AppParts.ask = true;
    AppParts.repo = repo;
    HomeScreen.partOpened = false;
    resetLessonOpening();
    AppTextScale.value.value = AppTextScale.levels.last;
  });
  tearDown(() async {
    await repo.db.close();
    AppParts.repo = null;
    AppTextScale.value.value = AppTextScale.levels.first;
  });

  Future<void> settle(WidgetTester tester, [int n = 8]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> start(WidgetTester tester, {Size size = const Size(360, 800)}) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size * 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ApiaryApp(repo: repo, auth: FakeAuth(signedIn: true)));
    await settle(tester);
  }

  Future<void> part(WidgetTester tester, AppPart p) async {
    await tester.tap(find.byKey(ValueKey('part-${p.name}')).last);
    await settle(tester);
  }

  Future<String?> saved(WidgetTester tester) => tester.runAsync<String?>(() => repo.getMeta(AppParts.key));

  Future<void> menu(WidgetTester tester, String title) async {
    await tester.tap(find.text(title).first);
    await settle(tester, 5);
  }

  Finder inMenu(String t) => find.descendant(of: find.byType(NavDrawer), matching: find.text(t));

  testWidgets('перший вхід: вибір частини - раз; далі одразу остання', (tester) async {
    await start(tester);
    expect(find.byType(PartChoiceScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('part-choice-stock')));
    await settle(tester);
    expect(find.byType(StockScreen), findsOneWidget);
    expect(AppParts.current.value, AppPart.stock);
    expect(await saved(tester), 'stock');
    // новий запуск - без вибору, одразу склад
    await tester.pumpWidget(const SizedBox());
    HomeScreen.partOpened = false;
    await start(tester);
    expect(find.byType(PartChoiceScreen), findsNothing);
    expect(find.byType(StockScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('вибір: системне «назад» - «Обходи», вдруге не питає', (tester) async {
    await start(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(PartChoiceScreen), findsNothing);
    expect(find.byKey(const ValueKey('part-bar')), findsOneWidget);
    expect(await saved(tester), 'rounds');
  });

  testWidgets('перемикач унизу: склад, фінанси, обходи; «назад» - згорнути застосунок', (tester) async {
    await tester.runAsync(() => repo.setMeta(AppParts.key, 'rounds'));
    await start(tester);
    await part(tester, AppPart.fin);
    expect(find.byType(FinanceScreen), findsOneWidget);
    expect(await saved(tester), 'fin');
    await part(tester, AppPart.stock);
    expect(find.byType(FinanceScreen), findsNothing);
    expect(find.byType(StockScreen), findsOneWidget);
    await part(tester, AppPart.rounds);
    expect(find.byType(StockScreen), findsNothing);
    expect(AppParts.current.value, AppPart.rounds);
    // «назад» телефона на головному екрані частини згортає застосунок, а не веде в «Обходи»
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      calls.add(c.method);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await part(tester, AppPart.stock);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(StockScreen), findsOneWidget);
    expect(calls, contains('SystemNavigator.pop'));
    expect(await saved(tester), 'stock');
    expect(tester.takeException(), isNull);
  });

  testWidgets('меню «Фінансів»: лише свої розділи; «назад» - у «Фінанси»; уроків у меню немає', (tester) async {
    await tester.runAsync(() => repo.setMeta(AppParts.key, 'fin'));
    await start(tester);
    await menu(tester, 'Фінанси');
    for (final t in ['Рахунки', 'Статистика', 'Категорії', 'Операції']) {
      expect(inMenu(t), findsOneWidget, reason: t);
    }
    for (final t in ['Мої пасіки', 'QR-код', 'Склад', 'Навчання', 'Перекази']) {
      expect(inMenu(t), findsNothing, reason: t);
    }
    await tester.tap(inMenu('Рахунки'));
    await settle(tester);
    expect(find.byType(FinAccountsScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(FinanceScreen), findsOneWidget);
    expect(AppParts.current.value, AppPart.fin);
    expect(tester.takeException(), isNull);
  });

  for (final (p, lessons) in const [
    (AppPart.rounds, ['basics', 'round', 'inspect', 'params', 'qr', 'templates']),
    (AppPart.stock, ['stock', 'stock_item', 'inventory']),
    (AppPart.fin, ['finance', 'accounts', 'categories', 'stats']),
  ]) {
    testWidgets('«?» у частині ${p.name}: уроки саме цього екрана, обраний одразу починається', (tester) async {
      await tester.runAsync(() => repo.setMeta(AppParts.key, p.name));
      await start(tester);
      await tester.tap(find.byKey(const ValueKey('lesson-help')));
      await settle(tester);
      final shown = [
        for (final e in find.descendant(of: find.byKey(const ValueKey('lesson-sheet')), matching: find.byType(InkWell)).evaluate())
          (e.widget.key! as ValueKey<String>).value.replaceFirst('lesson-', '')
      ];
      expect(shown, lessons);
      await tester.ensureVisible(find.byKey(ValueKey('lesson-${lessons[1]}')));
      await tester.tap(find.byKey(ValueKey('lesson-${lessons[1]}')));
      await settle(tester, 16);
      expect(find.byKey(const ValueKey('lesson-bubble')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('меню «Складу»: «Переоблік» одразу відкриває вкладку', (tester) async {
    await tester.runAsync(() async {
      await repo.setMeta(AppParts.key, 'stock');
      await repo.receiveStock(await repo.addStockItem('Цукор', 'кг'), 5, total: 100);
    });
    await start(tester);
    await menu(tester, 'Склад');
    expect(inMenu('Переоблік'), findsOneWidget);
    expect(inMenu('Рахунки'), findsNothing);
    await tester.tap(inMenu('Переоблік'));
    await settle(tester);
    expect(find.textContaining('Перерахувати'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('частину сховано в «Модулях»: немає в перемикачі; лишились самі «Обходи» - перемикача немає',
      (tester) async {
    await tester.runAsync(() => repo.setMeta(AppParts.key, 'fin'));
    await tester.runAsync(() => Modules.setAll(repo, {AppModule.stock}));
    await start(tester);
    expect(find.byType(FinanceScreen), findsNothing); // остання частина схована - «Обходи»
    expect(find.byKey(const ValueKey('part-fin')), findsNothing);
    expect(find.byKey(const ValueKey('part-stock')), findsOneWidget);
    await tester.runAsync(() => Modules.setAll(repo, {}));
    await settle(tester);
    expect(find.byKey(const ValueKey('part-bar')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('модулі, вибрані до поділу: склад, фінанси й QR з\'являються один раз', () async {
    await repo.setMeta(Modules.partsKey, null);
    await repo.setMeta(Modules.scanKey, null);
    await repo.setMeta(Modules.metaKey, '');
    await Modules.load(repo);
    expect(Modules.installed, {AppModule.stock, AppModule.fin, AppModule.qr});
    await Modules.remove(repo, AppModule.fin);
    await Modules.load(repo);
    expect(Modules.installed, {AppModule.stock, AppModule.qr});
    await Modules.setAll(repo, AppModule.values.toSet());
  });

  test('остання частина - лише на телефоні', () => expect(BackupService.isDeviceLocalMeta(AppParts.key), isTrue));

  for (final s in const [Size(320, 640), Size(360, 640), Size(412, 915), Size(800, 360)]) {
    testWidgets('вибір і перемикач вміщаються: ${s.width.round()}×${s.height.round()}', (tester) async {
      await start(tester, size: s);
      expect(find.byType(PartChoiceScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const ValueKey('part-choice-fin')));
      await settle(tester, 2);
      await tester.tap(find.byKey(const ValueKey('part-choice-fin')));
      await settle(tester);
      final bar = tester.getRect(find.byKey(const ValueKey('part-bar')));
      expect(bar.bottom, s.height);
      await part(tester, AppPart.rounds);
      expect(tester.takeException(), isNull);
    });
  }
}
