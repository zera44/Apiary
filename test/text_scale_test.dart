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
import 'package:apiary/tutorial/guided.dart';
import 'package:apiary/ui/fin_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

  testWidgets('рівень обирається в Налаштуваннях, діє одразу й зберігається', (tester) async {
    // Налаштування відкрито поверх головного: зміна рівня їх не закриває
    await tester.pumpWidget(app(const Scaffold(body: Text('головний'))));
    Navigator.of(
      tester.element(find.text('головний')),
    ).push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(repo: repo)));
    await settle(tester);
    expect(find.text(tr.textSizeSection), findsOneWidget);
    expect(find.text(tr.textSizeLevels.first), findsOneWidget); // типово - звичайний
    double scaleOf(Finder f) => MediaQuery.textScalerOf(tester.element(f)).scale(10);
    expect(scaleOf(find.text(tr.textSizePreview)), 10);

    await tester.tap(find.byKey(const ValueKey('text-size-3')));
    await settle(tester);
    expect(AppTextScale.value.value, 1.5);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text(tr.textSizeLevels[3]), findsOneWidget);
    expect(scaleOf(find.text(tr.textSizePreview)), closeTo(15, 0.001));
    expect(await tester.runAsync(() => repo.getMeta(AppTextScale.key)), '1.5');

    // п'ятий рівень - на 15% більший за «дуже великий»
    await tester.tap(find.byKey(const ValueKey('text-size-4')));
    await settle(tester);
    expect(AppTextScale.value.value, 1.725);
    expect(find.text(tr.textSizeLevels.last), findsOneWidget);
    expect(scaleOf(find.text(tr.textSizePreview)), closeTo(17.25, 0.001));
    await tester.tap(find.byKey(const ValueKey('text-size-3')));
    await settle(tester);

    // перезапуск: збережений рівень повертається; сміття - звичайний
    AppTextScale.value.value = 1.0;
    await tester.runAsync(() => AppTextScale.load(repo));
    expect(AppTextScale.value.value, 1.5);
    await tester.runAsync(() => repo.setMeta(AppTextScale.key, '7'));
    await tester.runAsync(() => AppTextScale.load(repo));
    expect(AppTextScale.value.value, 1.0);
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
    expect(find.widgetWithText(PillButton, 'Почати'), findsOneWidget);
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
      final start = tester.getRect(find.widgetWithText(PillButton, 'Почати'));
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
      for (final t in ['Почати', 'Навчання', 'Відгук']) {
        expect(tester.getRect(find.text(t).last).bottom, lessThanOrEqualTo(size.height), reason: '$t ($size)');
      }
      expect(tester.takeException(), isNull);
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

  // склад на кожному рівні шрифту: «Нова номенклатура» (одиниці, мінімальний залишок,
  // кількість), списання й переоблік - підписи цілими словами, без «…»
  testWidgets('склад: підписи форм цілими словами на всіх рівнях шрифту', (tester) async {
    tester.view.physicalSize = const Size(360, 780) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final problems = <String>[];
    // вміст вікна (заголовок у тестах малюється тестовим шрифтом, ширшим за справжній)
    Future<void> check(String where) async {
      for (final t in cutTexts(
          tester, find.descendant(of: find.byType(AlertDialog), matching: find.byType(SingleChildScrollView)))) {
        problems.add('${AppTextScale.value.value} $where: $t');
      }
    }

    for (final scale in AppTextScale.levels) {
      AppTextScale.value.value = scale;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(StockScreen(repo: repo)));
      await settle(tester);
      // нова номенклатура, своя одиниця
      await tester.tap(find.byType(AddButton));
      await settle(tester);
      await check('нова номенклатура');
      await tester.tap(find.text(tr.unitOther));
      await settle(tester);
      await check('нова номенклатура, своя одиниця');
      await tester.tap(find.widgetWithText(PillButton, tr.cancel));
      await settle(tester);
      // списання цукру
      final out = find.byWidgetPredicate((w) => w is TourTarget && w.name == 'stock-out-0');
      await tester.ensureVisible(out);
      await tester.tap(find.descendant(of: out, matching: find.byType(PillButton)));
      await settle(tester);
      await check('списання');
      await tester.tap(find.widgetWithText(PillButton, tr.cancel));
      await settle(tester);
      // переоблік списком
      await tester.tap(find.text(tr.stocktake));
      await settle(tester);
      await tester.tap(find.text(tr.asList));
      await settle(tester);
      for (final t in cutTexts(tester, find.byType(StockScreen))) {
        problems.add('$scale переоблік: $t');
      }
    }
    AppTextScale.value.value = 1.0;
    expect(problems, isEmpty, reason: problems.join('\n'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('найбільший шрифт: «Зворотний зв\'язок», «Перешкоди», «Усі «Вулик»» - цілими словами', (tester) async {
    tester.view.physicalSize = const Size(360, 780) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final problems = <String>[];
    for (final scale in AppTextScale.levels) {
      AppTextScale.value.value = scale;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(Scaffold(
        body: SafeArea(
          child: Column(children: [
            TopBar(title: tr.feedbackTitle, onTitleTap: () {}),
            Padding(
              padding: const EdgeInsets.all(12),
              child: ApplyScopeSwitch(value: ApplyScope.kind, kind: 'Вулик', onChanged: (_) {}),
            ),
            // вікно вибору в редакторі карти: 300 у вікні з відступами
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 44),
              child: FinSegment(
                  labels: [tr.hives, tr.obstacles], selected: 1, stackIfTight: true, onChanged: (_) {}),
            ),
          ]),
        ),
      )));
      await settle(tester);
      for (final t in cutTexts(tester, find.byType(Scaffold))) {
        problems.add('$scale: $t');
      }
    }
    AppTextScale.value.value = 1.0;
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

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
/// Тексти всередині [within], що обрізані («…», зайві рядки) або розірвані
/// посеред слова.
List<String> cutTexts(WidgetTester tester, Finder within) {
  final out = <String>[];
  for (final el in find.descendant(of: within, matching: find.byType(RichText)).evaluate()) {
    final p = el.renderObject! as RenderParagraph;
    if (!p.hasSize) continue;
    final text = p.text.toPlainText();
    if (p.didExceedMaxLines) {
      out.add('обрізано «$text»');
      continue;
    }
    if (text.contains('\uFFFC')) continue;
    // початок кожного рядка (крім першого) - за розкладкою самого абзацу
    final tops = {
      for (final b in p.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: text.length)))
        b.top.roundToDouble(),
    }.toList()
      ..sort();
    for (final top in tops.skip(1)) {
      final i = p.getPositionForOffset(Offset(-1000, top + 2)).offset;
      if (i <= 0 || i >= text.length) continue;
      final before = text[i - 1], after = text[i];
      bool sep(String c) => c.trim().isEmpty || '-‑–—/\u200B'.contains(c);
      if (!sep(before) && !sep(after)) out.add('слово розірвано «$text» (${text.substring(0, i)}|)');
    }
  }
  return out;
}

Future<void> _loadRealFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  if (!dir.existsSync()) return;
  final roboto = FontLoader('Roboto');
  for (final f in dir.listSync().whereType<File>()) {
    // у кеші Flutter назви бувають і з малої («roboto-bold.ttf»)
    final name = f.uri.pathSegments.last.toLowerCase();
    if (name.startsWith('roboto-') && name.endsWith('.ttf') && !name.contains('italic')) {
      roboto.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
  }
  await roboto.load();
}
