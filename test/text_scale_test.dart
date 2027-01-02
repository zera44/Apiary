import 'dart:io';

import 'package:apiary/data/database.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/models.dart';
import 'package:apiary/data/notes.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/screens/backups_screen.dart';
import 'package:apiary/screens/fin_add_screen.dart';
import 'package:apiary/screens/finance_screen.dart';
import 'package:apiary/screens/history_hub_screen.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/map_screen.dart';
import 'package:apiary/screens/parameters_screen.dart';
import 'package:apiary/screens/settings_screen.dart';
import 'package:apiary/screens/splash_screen.dart';
import 'package:apiary/screens/stock_screen.dart';
import 'package:apiary/screens/templates_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/services/server.dart';
import 'package:apiary/ui/first_hints.dart';
import 'package:apiary/ui/grid_view.dart';
import 'package:apiary/ui/common.dart';
import 'package:apiary/ui/orientation.dart';
import 'package:apiary/ui/start_screen.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:apiary/ui/hive_postbox.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'widget_test.dart' show FakeAuth;

/// «Розмір шрифту» в Налаштуваннях і те, що головні екрани не ламаються
/// на найбільшому розмірі на вузькому телефоні.
void main() {
  late Repository repo;
  late String apiaryId;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
    Hints.enabled = false;
    WhatsNewScreen.enabled = false;
    HomeScreen.mapBackdrop = false;
    await _loadRealFonts();
  });

  setUp(() async {
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.prepareLikeFreshInstall();
    apiaryId = await repo.addApiary('Пасіка біля лісу');
    final cells = {for (var i = 0; i < 6; i++) '$i,0': 'hive'};
    final g = await repo.addGroup(apiaryId, cells, 0, 0, groupLabel: 'Лежак');
    final weight = await repo.addParameter('Вага', unit: 'кг', dataType: DataTypes.float_);
    await repo.addParameterRecord(weight, '44.3', EntityRef.group(g));
    await repo.addHiveNote(EntityRef.group(g), 'Матка сіє добре, розплід суцільний');
    final sugar = await repo.addStockItem('Цукор', 'кг');
    await repo.receiveStock(sugar, 50, total: 1500);
    await repo.addStockItem('Мед соняшниковий', 'кг');
    await repo.addFinOp(kind: kFinIncome, categoryId: null, amount: 12000, date: DateTime.now());
  });

  tearDown(() async {
    AppTextScale.value.value = AppTextScale.levels.first;
    Server.debugAuth = null;
    await repo.db.close();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Widget app(Widget home) =>
      MaterialApp(theme: buildAppTheme(), builder: (_, child) => AppTextScale.apply(child!), home: home);

  testWidgets('шрифт завжди найбільший: вибору в Налаштуваннях немає, збережений менший не діє', (tester) async {
    await tester.pumpWidget(app(const Scaffold(body: Text('головний'))));
    Navigator.of(
      tester.element(find.text('головний')),
    ).push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(repo: repo)));
    await settle(tester);
    expect(find.byKey(const ValueKey('text-size-0')), findsNothing);
    // раніше збережений рівень (звичайний) після запуску не діє - лише найбільший
    await tester.runAsync(() => repo.setMeta(AppTextScale.key, '1.0'));
    AppTextScale.value.value = 1.0;
    await tester.runAsync(() => AppTextScale.load(repo));
    expect(AppTextScale.value.value, AppTextScale.levels.last);
    await settle(tester);
    expect(MediaQuery.textScalerOf(tester.element(find.byType(SettingsScreen))).scale(10), closeTo(17.25, 0.001));
  });

  testWidgets('орієнтація: обирається в «Головному», передається системі й зберігається', (tester) async {
    final calls = <List<String>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'SystemChrome.setPreferredOrientations') {
        calls.add([for (final o in c.arguments as List) '$o']);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    AppOrientation.value.value = ScreenOrientation.auto;
    await tester.pumpWidget(app(SettingsScreen(repo: repo)));
    await settle(tester);
    expect(find.text(tr.orientationSection), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('orientation-portrait')));
    await settle(tester);
    expect(AppOrientation.value.value, ScreenOrientation.portrait);
    expect(calls.last, ['DeviceOrientation.portraitUp']);
    expect(await tester.runAsync(() => repo.getMeta(AppOrientation.key)), 'portrait');
    await tester.tap(find.byKey(const ValueKey('orientation-auto')));
    await settle(tester);
    expect(calls.last, isEmpty); // авто - як дозволяє система
    // перезапуск: збережене повертається; сміття - авто
    await tester.runAsync(() => repo.setMeta(AppOrientation.key, 'landscape'));
    await tester.runAsync(() => AppOrientation.load(repo));
    expect(AppOrientation.value.value, ScreenOrientation.landscape);
    await tester.runAsync(() => repo.setMeta(AppOrientation.key, 'вбік'));
    await tester.runAsync(() => AppOrientation.load(repo));
    expect(AppOrientation.value.value, ScreenOrientation.auto);
  });

  testWidgets('початковий екран: вибір у «Головному», зберігається, при запуску відкривається поверх головної',
      (tester) async {
    AppStartScreen.value.value = StartScreen.home;
    await tester.pumpWidget(app(SettingsScreen(repo: repo)));
    await settle(tester);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('start-screen-change')), 200,
        scrollable: find.byType(Scrollable).last);
    await settle(tester);
    // за замовчуванням - початкова сторінка
    expect(find.text(tr.startScreenSection), findsWidgets);
    expect(find.text(tr.startScreenLevels[0]), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('start-screen-change')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('start-screen-stock')));
    await settle(tester);
    expect(AppStartScreen.value.value, StartScreen.stock);
    expect(await tester.runAsync(() => repo.getMeta(AppStartScreen.key)), 'stock');
    // сміття - початкова сторінка
    expect(AppStartScreen.parse('вбік'), StartScreen.home);

    // запуск: головна, а поверх неї - склад; «назад» - на головну
    AppStartScreen.opened = false;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(HomeScreen(repo: repo, auth: FakeAuth(signedIn: true))));
    await settle(tester);
    expect(find.byType(StockScreen), findsOneWidget);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.pop();
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(StockScreen), findsNothing);
    expect(find.widgetWithText(PillButton, 'Почати обхід'), findsOneWidget);
    // повернення на головну за цей самий запуск склад удруге не відкриває
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(HomeScreen(repo: repo, auth: FakeAuth(signedIn: true))));
    await settle(tester);
    expect(find.byType(StockScreen), findsNothing);
    await tester.runAsync(() => AppStartScreen.set(repo, StartScreen.home));
  });

  testWidgets('головний на телефоні боком: «Почати» видно без прокрутки', (tester) async {
    for (final scale in AppTextScale.levels) {
      tester.view.physicalSize = const Size(914, 411) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      AppTextScale.value.value = scale;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(HomeScreen(repo: repo, auth: FakeAuth(signedIn: true))));
      await settle(tester);
      final start = tester.getRect(find.widgetWithText(PillButton, 'Почати обхід'));
      expect(start.bottom, lessThanOrEqualTo(411), reason: 'шрифт ×$scale');
    }
    AppTextScale.value.value = 1.0;
  });

  testWidgets('головний на найбільшому шрифті: усе видно без прокрутки, без пасічника й поштомата', (tester) async {
    for (final size in const [Size(411, 914), Size(393, 851)]) {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      AppTextScale.value.value = AppTextScale.levels.last;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(HomeScreen(repo: repo, auth: FakeAuth(signedIn: true))));
      await settle(tester);
      expect(find.byKey(const ValueKey('home-logo-row')), findsOneWidget, reason: '$size');
      expect(find.byKey(const ValueKey('home-assistant')), findsNothing, reason: 'без пасічника');
      // без поштомата; усі плитки видно без прокрутки
      expect(find.byType(HivePostbox), findsNothing);
      for (final t in ['Почати обхід', 'Мої пасіки', 'QR-коди', 'ШІ-помічник', 'Навчання']) {
        expect(tester.getRect(find.text(t).last).bottom,
            lessThanOrEqualTo(tester.getRect(find.byKey(const ValueKey('part-bar'))).top), reason: '$t ($size)');
      }
      expect(tester.takeException(), isNull);
    }
    AppTextScale.value.value = 1.0;
  });

  testWidgets('налаштування шрифту телефона (розмір і «Жирний текст») не діють', (tester) async {
    AppTextScale.value.value = AppTextScale.levels.last;
    late MediaQueryData seen;
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(2), boldText: true),
      child: AppTextScale.apply(Builder(builder: (context) {
        seen = MediaQuery.of(context);
        return const SizedBox();
      })),
    ));
    expect(seen.boldText, isFalse);
    expect(seen.textScaler.scale(10), closeTo(17.25, 0.001));
  });

  test('низький чи вузький телефон: шрифт рівно настільки менший, на звичайному - найбільший', () {
    double at(double w, double h, {double bars = 0}) => AppTextScale.fit(
        MediaQueryData(size: Size(w, h), viewPadding: EdgeInsets.only(bottom: bars)), AppTextScale.levels.last);
    for (final (w, h, bars) in const [(360.0, 800.0, 81.0), (384.0, 854.0, 78.0), (393.0, 851.0, 57.0), (430.0, 932.0, 64.0)]) {
      expect(at(w, h, bars: bars), AppTextScale.levels.last, reason: '$w×$h');
    }
    expect(at(360, 640, bars: 72), closeTo(1.3, 0.001));
    expect(at(320, 800), closeTo(1.3, 0.001));
    expect(at(360, 720, bars: 72), inInclusiveRange(1.45, 1.6));
    // боком і менший рівень - без змін
    expect(at(914, 411), AppTextScale.levels.last);
    expect(AppTextScale.fit(const MediaQueryData(size: Size(360, 640)), 1), 1);
  });

  testWidgets('системний шрифт телефона не домножується; «Vulyk» не лягає на вітання', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    AppTextScale.value.value = AppTextScale.levels.last;
    for (final size in const [Size(393, 851), Size(360, 640)]) {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final heights = <double>[];
      for (final system in [1.0, 1.4, 2.0]) {
        AssistantSlot.shown.value = false;
        tester.platformDispatcher.textScaleFactorTestValue = system;
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(app(HomeScreen(repo: repo, auth: FakeAuth(signedIn: true))));
        await settle(tester);
        // помічник з'явився вже після малювання головного
        AssistantSlot.shown.value = true;
        await settle(tester);
        heights.add(tester.getSize(find.text('Vulyk')).height);
        final logo = tester.getRect(find.byKey(const ValueKey('home-logo-row')));
        // прокрутити до кінця: вміст іде під край свого поля, а не під логотип
        await tester.drag(find.text('Почати обхід'), const Offset(0, -400));
        await settle(tester);
        final view = find.ancestor(of: find.text('Почати обхід'), matching: find.byType(SingleChildScrollView)).first;
        expect(tester.getRect(view).top, greaterThanOrEqualTo(logo.bottom), reason: '$size ×$system');
        expect(tester.takeException(), isNull);
      }
      AssistantSlot.shown.value = false;
      expect(heights.toSet(), hasLength(1), reason: '$heights');
    }
    AppTextScale.value.value = 1.0;
  });

  // дисплеї: вузький телефон з найбільшим шрифтом, найменший телефон,
  // планшет вертикально й горизонтально; ще й англійською
  final displays = {
    'телефон 360 dp, найбільший шрифт': (const Size(360, 640), AppTextScale.levels.last, 'uk'),
    'телефон 360 dp, дуже великий шрифт': (const Size(360, 640), 1.5, 'uk'),
    'телефон 320 dp': (const Size(320, 568), 1.0, 'uk'),
    'планшет вертикально, найбільший шрифт': (const Size(800, 1280), AppTextScale.levels.last, 'uk'),
    'планшет горизонтально': (const Size(1280, 800), 1.0, 'uk'),
    // телефон боком (як RMX3867: 914×411 dp)
    'телефон горизонтально': (const Size(914, 411), 1.0, 'uk'),
    'телефон горизонтально, найбільший шрифт': (const Size(914, 411), AppTextScale.levels.last, 'uk'),
    'англійською: телефон 360 dp, найбільший шрифт': (const Size(360, 640), AppTextScale.levels.last, 'en'),
    'англійською: телефон 320 dp': (const Size(320, 568), 1.0, 'en'),
    'англійською: телефон горизонтально, найбільший шрифт': (const Size(914, 411), AppTextScale.levels.last, 'en'),
  };
  for (final d in displays.entries) {
    testWidgets('${d.key}: екрани без переповнень', (tester) async {
      final (size, scale, lang) = d.value;
      L10n.use(lang);
      addTearDown(() => L10n.use('uk'));
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      AppTextScale.value.value = scale;
      Server.debugAuth = FakeAuth(signedIn: true);
      final apiary = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
      final auth = FakeAuth(signedIn: true);

      final hive = (await tester.runAsync(() => repo.listElements(apiaryId)))!.firstWhere((e) => e.isHive);
      final screens = <String, Widget>{
        'вхід': SplashScreen(repo: repo, auth: FakeAuth()),
        'головний': HomeScreen(repo: repo, auth: auth),
        'карта': MapScreen(repo: repo, apiary: apiary),
        'панель вулика': MapScreen(repo: repo, apiary: apiary, focusElementId: hive.id),
        'огляд': MapScreen(repo: repo, apiary: apiary, focusElementId: hive.id, openFill: true),
        'характеристики': ParametersScreen.catalog(repo: repo),
        'нова витрата': FinAddScreen(repo: repo, kind: kFinExpense),
        'шаблони': TemplatesScreen(repo: repo),
        'склад': StockScreen(repo: repo),
        'фінанси': FinanceScreen(repo: repo),
        'історія': HistoryHubScreen(repo: repo),
        'налаштування': SettingsScreen(repo: repo),
        'копії': BackupsScreen(repo: repo),
      };
      final problems = <String>[];
      for (final e in screens.entries) {
        final errors = <String>[];
        final old = FlutterError.onError;
        FlutterError.onError = (d) {
          final s = d.exceptionAsString();
          if (s.contains('overflowed')) {
            errors.add(s.split('\n').first);
          } else if (!s.contains('MissingPluginException')) {
            old?.call(d);
          }
        };
        try {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(app(e.value));
          await settle(tester);
        } finally {
          FlutterError.onError = old;
        }
        if (errors.isNotEmpty) problems.add('${e.key}: ${errors.toSet().join('; ')}');
      }
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }

  testWidgets('планшет: списки й форми - по центру, не на всю ширину', (tester) async {
    tester.view.physicalSize = const Size(1280, 800) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(FinanceScreen(repo: repo)));
    await settle(tester);
    final box = tester.getRect(find.byType(TopBar));
    expect(box.width, lessThanOrEqualTo(kContentMaxWidth));
    expect(box.center.dx, closeTo(640, 1));
    // кнопка «+» - біля вмісту, не в кутку екрана
    expect(tester.getRect(find.byTooltip('Нова операція')).right, lessThan(640 + kContentMaxWidth / 2));
  });

  testWidgets('карта на планшеті: 20×20 клітинок, віддалити можна; на телефоні - як була', (tester) async {
    final apiary = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
    Future<GridController> open(Size size) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(MapScreen(repo: repo, apiary: apiary)));
      await settle(tester);
      return tester.widget<InfiniteGrid>(find.byType(InfiniteGrid)).controller;
    }

    addTearDown(tester.view.reset);
    // планшет вертикально: коротша сторона карти - 20 клітинок
    var grid = await open(const Size(800, 1280));
    expect(grid.viewSize.shortestSide / grid.cellSize, closeTo(20, 0.01));
    expect(grid.zoomTo(grid.minCell), isTrue); // віддалити - як завжди
    expect(grid.viewSize.shortestSide / grid.cellSize, greaterThan(40));
    // горизонтально - теж 20 по коротшій стороні
    grid = await open(const Size(1280, 800));
    expect(grid.viewSize.shortestSide / grid.cellSize, closeTo(20, 0.01));
    // телефон - звичайний масштаб
    grid = await open(const Size(390, 844));
    expect(grid.cellSize, 34);
  });
}

/// Справжній шрифт Roboto (як на Android) замість тестового з квадратиків -
/// інакше ширина тексту не та й переповнення не ті.
Future<void> _loadRealFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  if (!dir.existsSync()) return;
  final roboto = FontLoader('Roboto');
  for (final f in dir.listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    if (name.startsWith('Roboto-') && name.endsWith('.ttf') && !name.contains('Italic')) {
      roboto.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
  }
  await roboto.load();
}
