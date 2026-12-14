// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';
import 'package:apiary/l10n/l10n.dart';
import 'dart:ui' as ui;
import 'package:apiary/screens/apiary_list_screen.dart';
import 'package:apiary/tutorial/auto_lessons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:flutter/rendering.dart';
import 'package:apiary/data/database.dart';
import 'package:apiary/data/models.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/screens/finance_screen.dart';
import 'package:apiary/screens/map_screen.dart';
import 'package:apiary/screens/stock_screen.dart';
import 'package:apiary/tutorial/guided.dart';
import 'package:apiary/screens/parameters_screen.dart';
import 'package:apiary/screens/settings_screen.dart';
import 'package:apiary/screens/template_editor_screen.dart';
import 'package:apiary/screens/tutorial_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/ui/common.dart';
import 'package:apiary/ui/first_hints.dart';
import 'package:apiary/ui/grid_view.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:apiary/ui/characteristics_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// ЗНІМКИ ВСІХ УРОКІВ ПО КРОКАХ. Кожного разу, коли пасічник каже щось нове,
/// екран знімається (412×915; звичайний і найбільший шрифт).
/// Основа - ті самі проходження, що в test/lessons_test.dart.
/// Запуск: SHOTS_OUT=/tmp/lesson_shots flutter test test_bench/lesson_shots_test.dart
void main() {
  final out = Platform.environment['SHOTS_OUT'] ?? '${Directory.systemTemp.path}/lesson_shots';
  Directory(out).createSync(recursive: true);
  final index = File('$out/index.jsonl');
  if (index.existsSync()) index.deleteSync();
  final boundary = GlobalKey();
  var curLesson = 'x';
  var curLevel = 0;
  var counter = 0;
  var lastSaid = '';
  var capturing = false; // знімаємо лише з початку уроку (не «Навчання»)

  late Repository repo;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
    await _loadFonts();
    Hints.enabled = false;
    WhatsNewScreen.enabled = false;
    HomeScreen.mapBackdrop = false;
    HomeScreen.autoIntro = false;
  });

  setUp(() async {
    final db = await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
    repo = Repository(db);
    await repo.init();
  });

  tearDown(() async {
    AppTextScale.value.value = AppTextScale.levels.first;
    await repo.db.close();
  });

  void beginLesson(String id, int level) {
    curLesson = id;
    curLevel = level;
    counter = 0;
    lastSaid = '';
    capturing = false;
    AppTextScale.value.value = AppTextScale.levels[level];
    Directory('$out/f$level/$id').createSync(recursive: true);
  }

  String said(WidgetTester tester) => [
        for (final e in find.byType(RichText).evaluate())
          (e.widget as RichText).text.toPlainText()
      ].where((t) => t.length > 25).join(' | ');

  /// Знімок, коли сказане на екрані змінилось (новий крок або новий екран).
  Future<void> snap(WidgetTester tester, {bool force = false}) async {
    if (!capturing && !force) return;
    final now = said(tester);
    if (!force && now == lastSaid) return;
    lastSaid = now;
    final b = boundary.currentContext?.findRenderObject();
    if (b is! RenderRepaintBoundary) return;
    counter++;
    final name = '${counter.toString().padLeft(3, '0')}.png';
    final path = '$out/f$curLevel/$curLesson/$name';
    await tester.runAsync(() async {
      final img = await b.toImage(pixelRatio: 1);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      if (data != null) File(path).writeAsBytesSync(data.buffer.asUint8List());
      img.dispose();
    });
    index.writeAsStringSync(
        '${jsonEncode({'lesson': curLesson, 'font': curLevel, 'file': 'f$curLevel/$curLesson/$name', 'said': now})}\n',
        mode: FileMode.append);
  }

  Future<void> settle(WidgetTester tester, [int n = 5]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(Duration(milliseconds: n >= 8 ? 200 : 50));
    }
    await snap(tester);
  }

  /// Текст кроку: якщо його немає, лише повідомляємо (знімок усе одно робимо) і йдемо далі.
  Future<void> soft(WidgetTester tester, Finder f) async {
    if (f.evaluate().isEmpty) {
      print('УВАГА ${curLesson}/f$curLevel: немає тексту кроку ${f.description}');
      await snap(tester, force: true);
    }
  }

  /// Гортає найглибший список, поки ціль не з'явиться в дереві.
  Future<void> reveal(WidgetTester tester, Finder f) async {
    for (var i = 0; i < 20 && f.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -200));
      await settle(tester, 1);
    }
  }

  Widget wrap(Widget child) => RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          builder: (_, c) => AppTextScale.apply(c!),
          home: child,
        ),
      );

  Future<Repository> sandbox() async {
    final r = Repository(await AppDatabase.openSandbox(databaseFactoryFfiNoIsolate));
    await r.prepareLikeFreshInstall();
    return r;
  }

  Future<void> phone(WidgetTester tester, [Size size = const Size(412, 915)]) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  Future<void> openTutorial(WidgetTester tester) async {
    await tester.pumpWidget(wrap(TutorialScreen(realRepo: repo, openSandbox: sandbox)));
    await settle(tester);
  }

  /// Плитка вже в дереві (список лінивий): гортаємо вниз, поки не з'явиться.
  Future<bool> scrollFind(WidgetTester tester, String title) async {
    final min = title == 'Налаштування' ? 2 : 1; // ще й заголовок розділу
    final list = find.byType(Scrollable).first;
    for (var i = 0; i < 20; i++) {
      if (find.text(title).evaluate().length >= min) return true;
      await tester.drag(list, const Offset(0, -250));
      await settle(tester, 1);
    }
    return find.text(title).evaluate().length >= min;
  }

  Future<void> toTop(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 6000));
    await settle(tester, 3);
  }

  Future<void> openSectionWith(WidgetTester tester, String title) async {
    for (final sec in ['rounds', 'settings', 'modules']) {
      if (await scrollFind(tester, title)) return;
      await toTop(tester);
      final header = find.descendant(
          of: find.byKey(ValueKey('lessons-section-$sec')), matching: find.byType(InkWell));
      await tester.ensureVisible(header.first);
      await settle(tester, 3);
      await tester.tap(header.first);
      await settle(tester, 2);
      if (find.text('Меню навігації').evaluate().isNotEmpty) {
        await tester.binding.handlePopRoute(); // тап влучив у плашку меню - закрити
        await settle(tester, 3);
      }
    }
  }

  Future<void> startLesson(WidgetTester tester, String title) async {
    await openSectionWith(tester, title);
    await tester.ensureVisible(find.text(title).last);
    await settle(tester, 2);
    await tester.tap(find.text(title).last);
    capturing = true;
    for (var i = 0; i < 8 && find.byType(MapScreen).evaluate().isEmpty && find.byType(TemplateEditorScreen).evaluate().isEmpty && find.byType(SettingsScreen).evaluate().isEmpty; i++) {
      await settle(tester, 12);
    }
    await settle(tester, 12);
  }

  void expectLit(WidgetTester tester, Finder target) {
    final scrimF = find.byType(LessonScrim).last;
    final holes = tester.state<LessonScrimState>(scrimF).holes;
    final box = tester.renderObject<RenderBox>(scrimF);
    final c = box.globalToLocal(tester.getCenter(target));
    expect(holes.any((h) => h.contains(c)), isTrue, reason: 'ціль притемнена');
  }

  bool ringOn(WidgetTester tester, Finder target) => tester
      .widgetList<HoneyRing>(find.ancestor(of: target, matching: find.byType(HoneyRing)))
      .any((r) => r.on);

  Future<void> longDrag(WidgetTester tester, Finder from, Finder to) async {
    final g = await tester.startGesture(tester.getCenter(from));
    await tester.pump(const Duration(milliseconds: 400));
    await g.moveBy(const Offset(0, -8));
    await tester.pump(const Duration(milliseconds: 20));
    await g.moveTo(tester.getCenter(to));
    await tester.pump(const Duration(milliseconds: 20));
    await g.moveBy(const Offset(0, 2));
    await tester.pump(const Duration(milliseconds: 20));
    await g.up();
    await settle(tester, 3);
  }

  Finder backArrow() =>
      find.byWidgetPredicate((w) => w is CircleIconButton && w.icon == 'back_arrow');

  Future<void> startGuided(WidgetTester tester, String title) async {
    await openSectionWith(tester, title);
    await tester.ensureVisible(find.text(title).last);
    await settle(tester, 2);
    await tester.tap(find.text(title).last);
    capturing = true;
    for (var i = 0; i < 8 && find.byType(GuideHost).evaluate().isEmpty; i++) {
      await settle(tester, 12);
    }
    expect(find.byType(GuideHost), findsOneWidget, reason: said(tester));
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.descendant(of: find.byType(GuideHost), matching: find.text('Далі')).last);
    await settle(tester, 8);
  }

  int step(WidgetTester tester) => tester.state<GuideHostState>(find.byType(GuideHost)).step;

  // Уроки з повним проходженням (копії тестів із test/lessons_test.dart).
  for (final lv in [0, AppTextScale.levels.length - 1]) {
  testWidgets('stock ' '${AppTextScale.levels[lv]}', timeout: const Timeout(Duration(minutes: 10)), (tester) async {
    beginLesson('stock', lv);
    await phone(tester);
    await openTutorial(tester);
    await startGuided(tester, 'Склад');
    expect(find.byType(StockScreen), findsOneWidget);
    await soft(tester, find.textContaining('Тут усе твоє добро'));
    expect(find.text('Апістан'), findsOneWidget); // приклад у пісочниці
    expect(find.text('Час докупити'), findsOneWidget);
    // поза підсвіченим - нічого (завіса): «Переоблік» не відкривається
    await tester.tap(find.text('Переоблік'), warnIfMissed: false);
    await settle(tester);
    expect(find.text('Списком'), findsNothing);
    await next(tester);
    await soft(tester, find.textContaining('Купив щось нове'));
    await tester.tap(find.text('+ Номенклатура'));
    await settle(tester, 8);
    await soft(tester, find.textContaining('мінімальний залишок'));
    // «Скасувати» - не глухий кут: урок повертається на «+ Номенклатура»
    await tester.tap(find.text('Скасувати'));
    for (var i = 0; i < 4; i++) {
      await settle(tester, 8);
    }
    await soft(tester, find.textContaining('Купив щось нове'));
    await tester.tap(find.text('+ Номенклатура'));
    await settle(tester, 8);
    await soft(tester, find.textContaining('мінімальний залишок'));
    await tester.enterText(find.byType(TextField).first, 'Вощина');
    await tester.tap(find.text('кг').last);
    await settle(tester);
    await tester.tap(find.text('Зберегти'));
    await settle(tester, 8);
    expect(find.text('Вощина'), findsOneWidget);
    await soft(tester, find.textContaining('Нова позиція вже на складі'));
    await tester.tap(find.widgetWithText(PillButton, 'Списати').first);
    await settle(tester, 8);
    expect(step(tester), 4, reason: said(tester));
    await tester.enterText(find.byType(TextField).first, '2');
    await tester.tap(find.widgetWithText(PillButton, 'Списати').last);
    await settle(tester, 8);
    await soft(tester, find.textContaining('Вкажи кількість'));
    await next(tester);
    await tester.tap(find.text('Переоблік'));
    await settle(tester);
    await tester.tap(find.text('Списком'));
    await settle(tester);
    expect(find.text('Зберегти переоблік'), findsOneWidget);
    await soft(tester, find.textContaining('Розбіжності я виправлю'));
    await next(tester);
    await soft(tester, find.textContaining('сама робить прихід'));
    await tester.tap(find.text('Завершити'));
    await settle(tester, 8);
    expect(find.byType(GuideHost), findsNothing);
    // повернулись до «Навчання»: розгорнутий розділ «Модулі», «Обходи» треба розгорнути
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
    await settle(tester, 2);
    await openSectionWith(tester, 'Базові поняття');
    expect(find.text('Базові поняття'), findsOneWidget);
    // справжній склад не змінився
    expect((await tester.runAsync(() => repo.listStockItems()))!, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets('qr ' '${AppTextScale.levels[lv]}', timeout: const Timeout(Duration(minutes: 10)), (tester) async {
    beginLesson('qr', lv);
    await phone(tester);
    await openTutorial(tester);
    await startGuided(tester, 'QR-код');
    await soft(tester, find.textContaining('QR-наліпка на вулику'));
    await next(tester);
    await tester.tap(find.text('Згенерувати (3)'));
    await settle(tester, 12);
    await soft(tester, find.textContaining('Наліпки готові'));
    await next(tester);
    await next(tester);
    await soft(tester, find.textContaining('камера одразу чекає'));
    await tester.tap(find.text('Завершити'));
    await settle(tester, 8);
    expect(find.byType(GuideHost), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('finance ' '${AppTextScale.levels[lv]}', timeout: const Timeout(Duration(minutes: 10)), (tester) async {
    beginLesson('finance', lv);
    await phone(tester);
    await openTutorial(tester);
    await startGuided(tester, 'Фінанси');
    expect(find.byType(FinanceScreen), findsOneWidget);
    await next(tester);
    await next(tester);
    await next(tester);
    expect(step(tester), 3, reason: said(tester));
    await tester.tap(find.byTooltip('Нова операція'));
    await settle(tester, 8);
    // на екрані нової операції: камера й галерея вгорі праворуч
    expect(step(tester), 4, reason: said(tester));
    await soft(tester, find.textContaining('камера й галерея'));
    expect(TourTarget.rectOf('fin-add-scan'), isNotNull, reason: 'ціль кроку - на екрані');
    await next(tester);
    // далі - заповнити форму: усе на одному екрані
    expect(step(tester), 5, reason: said(tester));
    await soft(tester, find.textContaining('обери категорію'));
    // повернулись без запису - урок іде далі, щойно знову видно кільце
    await tester.tap(backArrow());
    await settle(tester, 8);
    final leave = find.text('Вийти');
    if (leave.evaluate().isNotEmpty) {
      await tester.tap(leave);
      await settle(tester, 8);
    }
    expect(step(tester), 6, reason: said(tester));
    expect(find.textContaining('камера] вгорі праворуч'.replaceAll(']', '')), findsOneWidget, reason: said(tester));
    await next(tester);
    await tester.tap(find.text('Завершити'));
    await settle(tester, 8);
    expect(find.byType(GuideHost), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('params ' '${AppTextScale.levels[lv]}', timeout: const Timeout(Duration(minutes: 10)), (tester) async {
    beginLesson('params', lv);
    await phone(tester);
    await openTutorial(tester);
    await startLesson(tester, 'Групи показників');

    // 1. натисни на вулик
    expect(find.byType(MapScreen), findsOneWidget, reason: said(tester));
    await soft(tester, find.textContaining('натисни на вулик'));
    final glow = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('lesson-pick-glow-'));
    expect(glow, findsWidgets);
    expectLit(tester, glow.first);
    // поза вулика - нічого не відкривається (завіса)
    await tester.tapAt(const Offset(40, 400));
    await settle(tester);
    await soft(tester, find.textContaining('натисни на вулик'));
    await tester.tapAt(tester.getCenter(glow.first));
    await settle(tester, 8);

    // 2. панель вулика, «Параметри» в ободку й не притемнені
    await soft(tester, find.textContaining('геть не густо'));
    final paramsBtn = find.widgetWithText(PillButton, 'Додати параметри');
    expect(ringOn(tester, paramsBtn), isTrue);
    expectLit(tester, paramsBtn);
    await tester.tap(paramsBtn);
    await settle(tester, 8);

    // 3. «Створити параметр»
    expect(find.byType(ParametersScreen), findsOneWidget, reason: said(tester));
    expect(find.text('Таблиця параметрів'), findsOneWidget);
    await soft(tester, find.textContaining('В цьому меню'));
    final create = find.byTooltip('Створити параметр');
    expectLit(tester, create);
    // перемикач «Застосувати до» з'являється лише на своєму кроці
    expect(find.byType(ApplyScopeSwitch), findsNothing, reason: said(tester));
    await tester.tap(create);
    await settle(tester);

    // 4. форма - пояснення з «Продовжити»
    await soft(tester, find.textContaining('Тут ти можеш назвати'));
    await tester.tap(find.text('Далі'));
    await settle(tester);
    // 5. заповнити; «Скасувати» закриває форму - урок на крок назад («Створити параметр»)
    await soft(tester, find.textContaining('Створи свій параметр'));
    await tester.tap(find.text('Скасувати'));
    await settle(tester);
    await soft(tester, find.textContaining('В цьому меню'));
    await tester.tap(create);
    await settle(tester);
    await tester.tap(find.text('Далі'));
    await settle(tester);
    await soft(tester, find.textContaining('Створи свій параметр'));
    await tester.enterText(find.byType(TextField).first, 'Сила сім\'ї');
    await settle(tester);
    // 6. «Не забудь зберегти»
    await soft(tester, find.textContaining('Не забудь'));
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester, 8);

    // 7. відкрий конструктор
    await soft(tester, find.textContaining('вже додано до конструктора'));
    expect(find.textContaining('«Сила сім\'ї»'), findsOneWidget, reason: said(tester));
    await tester.tap(find.text('Конструктор'));
    await settle(tester);

    // 8. нова група
    await soft(tester, find.textContaining('який безлад'));
    await tester.tap(find.text('+ Група'));
    await settle(tester);
    // 9. назва - лише «Обходи»
    await soft(tester, find.textContaining('Назви її'));
    await tester.enterText(find.byType(TextField).first, 'Огляд');
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester);
    await soft(tester, find.textContaining('Назви групу «Обходи»'));
    await tester.enterText(find.byType(TextField).first, 'Обходи');
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester, 8);

    // 10. перетягнути три характеристики обходу в «Обходи»
    await soft(tester, find.textContaining('до нової групи'));
    for (final name in ['Періодичність обходу', 'Кількість днів до обходу', 'Дата останнього обходу']) {
      final chip = find.descendant(
          of: find.byType(LongPressDraggable<String>), matching: find.textContaining(name));
      await reveal(tester, chip);
      if (chip.evaluate().isEmpty) continue;
      await tester.ensureVisible(chip.first);
      await settle(tester, 2);
      for (var i = 0; i < 20 && find.text('Обходи').evaluate().isEmpty; i++) {
        await tester.drag(find.byType(Scrollable).last, const Offset(0, 200));
        await settle(tester, 1);
      }
      if (find.text('Обходи').evaluate().isEmpty) {
        print('УВАГА params/f$curLevel: «Обходи» поза екраном, перетягування пропущено');
        continue;
      }
      await tester.ensureVisible(find.text('Обходи'));
      await settle(tester, 2);
      await longDrag(tester, chip.first, find.text('Обходи'));
    }
    await settle(tester, 4);
    final groups = (await tester.runAsync(() => repo.paramGroups()))!;
    expect(groups, isEmpty); // справжні дані не чіпаємо - усе в пісочниці

    // 11. «Застосувати до» - з «Продовжити»
    await soft(tester, find.textContaining('За потреби можна застосувати'));
    expect(find.byType(ApplyScopeSwitch), findsOneWidget, reason: said(tester));
    await tester.tap(find.text('Далі'));
    await settle(tester);

    // 12. вимкнути зайве - свій параметр
    await soft(tester, find.textContaining('Вимкни все зайве'));
    await tester.pump(const Duration(milliseconds: 500)); // список доїхав до параметра
    final check = find.descendant(
        of: find.widgetWithText(ListCard, 'Сила сім\'ї'), matching: find.byType(CheckToggle));
    expect(ringOn(tester, check), isTrue);
    await tester.tap(check);
    await settle(tester);

    // 13. назад до вулика
    await soft(tester, find.textContaining('Повернімось до'));
    await tester.tap(backArrow().first);
    await settle(tester, 10);

    // 14. таблиця на панелі - з групою «Обходи»; «Завершити»
    expect(find.byType(ParametersScreen), findsNothing, reason: said(tester));
    await soft(tester, find.textContaining('вона ідеальна'));
    expect(find.textContaining('Обходи'), findsWidgets);
    expect(find.text('Сила сім\'ї'), findsNothing);
    await tester.tap(find.text('Завершити'));
    await settle(tester, 8);
    expect(find.byType(MapScreen), findsNothing, reason: said(tester));
    expect(find.text('Обходи'), findsOneWidget);
    // пройдено - наступного разу спочатку, без питання
    expect(await tester.runAsync(() => repo.getMeta('lesson_params')), isNull);
    expect(tester.takeException(), isNull);
  });
  testWidgets('templates ' '${AppTextScale.levels[lv]}', timeout: const Timeout(Duration(minutes: 10)), (tester) async {
    beginLesson('templates', lv);
    await phone(tester);
    await openTutorial(tester);
    await startLesson(tester, 'Шаблони');

    await soft(tester, find.textContaining('це знову ти'));
    await tester.tap(find.text('Далі'));
    await settle(tester);
    // налаштування - у меню ☰ (в уроці меню немає): пасічник відкриває їх сам
    await soft(tester, find.textContaining('в меню ☰'));
    expect(find.byTooltip('Налаштування'), findsNothing);
    await tester.tap(find.text('Далі'));
    await settle(tester, 8);

    expect(find.byType(SettingsScreen), findsOneWidget, reason: said(tester));
    expect(find.text('Характеристики'), findsNothing);
    await soft(tester, find.textContaining('загальні налаштування застосунку'));
    await tester.tap(find.text('Далі'));
    await settle(tester);
    await soft(tester, find.textContaining('Те, що треба'));
    await tester.tap(find.text('Створити шаблон'));
    await settle(tester, 8);

    expect(find.byType(TemplateEditorScreen), findsOneWidget, reason: said(tester));
    await soft(tester, find.textContaining('Час малювати'));
    await tester.tap(find.byTooltip('Додати'));
    await settle(tester);
    await soft(tester, find.textContaining('свайпни картку'));
    // за замовчуванням - іконки вуликів; вулик зараз не можна - лише перешкоду
    expect(find.byTooltip('Стільник'), findsOneWidget);
    await tester.tap(find.byTooltip('Вулик'), warnIfMissed: false);
    await settle(tester);
    await soft(tester, find.textContaining('свайпни картку'));
    // свайп картки вліво - перешкоди
    await tester.drag(find.byType(PageView), const Offset(-250, 0));
    await settle(tester);
    await soft(tester, find.textContaining('Обери будь-яку'));
    await tester.pump(const Duration(milliseconds: 500)); // вікно доїхало до перешкод
    await tester.tap(find.byTooltip(AppIcons.obstacleVariants.first.$2).last);
    await settle(tester);

    await soft(tester, find.textContaining('постав одну плитку'));
    // у режимі додавання «+» - червоний хрестик
    expect(find.byTooltip('Завершити додавання'), findsOneWidget);
    final gridRect = tester.getRect(find.byType(InfiniteGrid));
    final first = gridRect.topLeft + Offset(gridRect.width * 0.3, gridRect.height * 0.25);
    await tester.tapAt(first);
    await settle(tester);
    await soft(tester, find.textContaining('заповни квадрат'));
    // квадрат у медовій рамці - ще три порожні клітинки
    final square = find.byWidgetPredicate((w) =>
        w is DecoratedBox &&
        w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).border is Border &&
        ((w.decoration as BoxDecoration).border! as Border).top.color == AppColors.create &&
        ((w.decoration as BoxDecoration).border! as Border).top.width == 3);
    final r = tester.getRect(square.last).deflate(3);
    expect(r.contains(first), isTrue);
    expectLit(tester, square.last);
    for (final c in [
      r.topLeft + Offset(r.width / 4, r.height / 4),
      r.topLeft + Offset(r.width * 3 / 4, r.height / 4),
      r.topLeft + Offset(r.width / 4, r.height * 3 / 4),
      r.topLeft + Offset(r.width * 3 / 4, r.height * 3 / 4),
    ]) {
      if ((c - first).distance < r.width / 4) continue; // перша плитка вже стоїть
      await tester.tapAt(c);
      await settle(tester, 2);
    }
    await soft(tester, find.textContaining('закінчити малювання'));
    await tester.tap(find.byTooltip('Завершити додавання'));
    await settle(tester);
    await soft(tester, find.textContaining('можна пересунути'));
    await tester.tap(find.byTooltip('Переміщення'));
    await settle(tester);
    await soft(tester, find.textContaining('Стрілки навколо'));
    // перетягуємо квадрат на клітинку вниз
    final from = r.center;
    final g = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 50));
    await g.moveBy(Offset(0, r.height));
    await tester.pump(const Duration(milliseconds: 50));
    await g.up();
    await settle(tester);
    await soft(tester, find.textContaining('Готово! Тепер'));
    await tester.tap(find.byTooltip('Зберегти'));
    await settle(tester);
    await soft(tester, find.textContaining('Дай шаблону назву'));
    // системне «назад» - знову крок «зберегти»
    await tester.binding.handlePopRoute();
    await settle(tester);
    await soft(tester, find.textContaining('Готово! Тепер'));
    await tester.tap(find.byTooltip('Зберегти'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'Скеля');
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester, 8);

    expect(find.byType(TemplateEditorScreen), findsNothing, reason: said(tester));
    await soft(tester, find.textContaining('швидко вчишся'));
    await soft(tester, find.textContaining('«Скеля»'));
    await tester.tap(find.text('Завершити'));
    await settle(tester, 8);
    expect(find.byType(SettingsScreen), findsNothing, reason: said(tester));
    final real = (await tester.runAsync(() => repo.listTemplates()))!;
    final t = real.where((t) => t.name == 'Скеля').single;
    expect(t.cells.length, 4);
    expect(await tester.runAsync(() => repo.getMeta('lesson_templates')), isNull);
    expect(tester.takeException(), isNull);
  });
  }

  // Решта екскурсій: крок за кроком, де можливо (кроки з формою - лише перший кадр).
  for (final lv in [0, AppTextScale.levels.length - 1]) {
    for (final e in {
      'apiaries': 'Мої пасіки',
      'assistant': 'ШІ-помічник',
      'settings': 'Налаштування',
      'feedback': "Зворотний зв'язок",
    }.entries) {
      testWidgets('${e.key} ${AppTextScale.levels[lv]}', timeout: const Timeout(Duration(minutes: 10)), (tester) async {
        beginLesson(e.key, lv);
        await phone(tester);
        await openTutorial(tester);
        await startGuided(tester, e.value);
        final lesson = guidedLessonById(e.key)!;
        final steps = lesson.steps();
        for (var i = 0; i < steps.length + 3; i++) {
          if (find.byType(GuideHost).evaluate().isEmpty) break;
          final s = steps[step(tester)];
          await snap(tester);
          if (s.done) {
            await tester.tap(find.text('Завершити'));
            await settle(tester, 8);
            break;
          }
          if (s.free) {
            print('${e.key}: крок ${step(tester)} - форма, знято лише перший кадр');
            break;
          }
          if (s.tap) {
            final r = TourTarget.rectOf(s.target!);
            if (r == null) break;
            await tester.tapAt(r.center);
            await settle(tester, 8);
          } else {
            await next(tester);
          }
        }
      });
    }
  }

  // «Базові поняття» - повний прохід (за test/widget_test.dart): привітання, карта,
  // шаблон, вулик, картка, огляд, параметри, основа.
  for (final lv in [0, AppTextScale.levels.length - 1]) {
    testWidgets('basics ${AppTextScale.levels[lv]}', timeout: const Timeout(Duration(minutes: 10)), (tester) async {
      beginLesson('basics', lv);
      await phone(tester);
      await openTutorial(tester);
      await startLesson(tester, 'Базові поняття');
      await settle(tester, 8);
      await tester.tap(find.text('+ Карта'));
      for (var i = 0; i < 4; i++) {
        await settle(tester);
      }
      await tester.tap(find.byTooltip('Редагування'));
      await settle(tester);
      await soft(tester, find.textContaining('Обери «Вулик»'));
      await tester.tap(find.byTooltip('Вулик (1×1)'));
      await settle(tester);
      final spot = tester.getCenter(find.byType(InfiniteGrid)) - const Offset(100, 100);
      await tester.tapAt(spot);
      for (var i = 0; i < 3; i++) {
        await settle(tester);
      }
      final target = tester.getCenter(find.byKey(const ValueKey('lesson-target')));
      await tester.timedDragFrom(spot, target - spot, const Duration(milliseconds: 400));
      for (var i = 0; i < 3; i++) {
        await settle(tester);
      }
      await tester.tap(find.byTooltip('Робочий режим'));
      await settle(tester);
      await tester.tapAt(target);
      for (var i = 0; i < 3; i++) {
        await settle(tester);
      }
      await tester.tap(find.text('Оглянути'));
      for (var i = 0; i < 3; i++) {
        await settle(tester);
      }
      await tester.tap(find.byKey(const ValueKey('tile-queen')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('queen-color-Білий')));
      await settle(tester);
      final frames = find.byKey(const ValueKey('tile-frames'));
      if (frames.evaluate().isNotEmpty) {
        for (var i = 0; i < 8; i++) {
          await tester.tap(find.descendant(of: frames, matching: find.byIcon(TablerIcons.plus)));
          await tester.pump();
        }
        await settle(tester);
      }
      await tester.tap(find.byKey(const ValueKey('fill-save-inspection')));
      for (var i = 0; i < 3; i++) {
        await settle(tester);
      }
      await tester.tap(find.text('Пізніше'));
      await settle(tester);
      await snap(tester, force: true);
      await tester.tap(find.text('Завершити'));
      for (var i = 0; i < 5; i++) {
        await settle(tester);
      }
    });
  }
}

/// Справжні шрифти: Roboto (як на Android), значки Material і Tabler.
Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  ByteData bytes(File f) => ByteData.sublistView(f.readAsBytesSync());
  if (root != null) {
    final dir = Directory('$root/bin/cache/artifacts/material_fonts');
    if (dir.existsSync()) {
      final roboto = FontLoader('Roboto');
      for (final f in dir.listSync().whereType<File>()) {
        final n = f.uri.pathSegments.last;
        if (n.startsWith('Roboto-') && n.endsWith('.ttf') && !n.contains('Italic') && !n.contains('Condensed')) {
          roboto.addFont(Future.value(bytes(f)));
        }
      }
      await roboto.load();
      final mi = File('${dir.path}/MaterialIcons-Regular.otf');
      if (mi.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(bytes(mi)))).load();
    }
  }
  final home = Platform.environment['HOME'] ?? '';
  final caches = [Platform.environment['PUB_CACHE'], '$home/.pub-cache'].whereType<String>();
  for (final pc in caches) {
    final f = File('$pc/hosted/pub.dev/flutter_tabler_icons-1.43.0/assets/fonts/tabler-icons.ttf');
    if (f.existsSync()) {
      await (FontLoader('packages/flutter_tabler_icons/tabler-icons')..addFont(Future.value(bytes(f)))).load();
      break;
    }
  }
}

