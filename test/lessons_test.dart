import 'dart:convert';

import 'package:apiary/data/database.dart';
import 'package:apiary/data/models.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/screens/feedback_screen.dart';
import 'package:apiary/data/fin_accounts.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/screens/finance_screen.dart';
import 'package:apiary/screens/map_screen.dart';
import 'package:apiary/screens/stock_screen.dart';
import 'package:apiary/tutorial/auto_lessons.dart';
import 'package:apiary/tutorial/guided.dart';
import 'package:apiary/tutorial/lessons.dart';
import 'package:apiary/tutorial/lesson.dart';
import 'package:apiary/screens/parameters_screen.dart';
import 'package:apiary/screens/apiary_list_screen.dart';
import 'package:apiary/screens/notify_settings_screen.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/screens/settings_screen.dart';
import 'package:apiary/screens/template_editor_screen.dart';
import 'package:apiary/screens/tutorial_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/ui/common.dart';
import 'package:apiary/ui/nav_drawer.dart';
import 'package:apiary/ui/first_hints.dart';
import 'package:apiary/ui/grid_view.dart';
import 'package:apiary/ui/guide_bubble.dart';
import 'package:apiary/ui/lesson_blink.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:apiary/ui/characteristics_panel.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Уроки з «Навчання» (крок за кроком, як їх проходить людина) і нові дрібниці
/// таблиці параметрів: перейменування тапом, перемикач «Застосувати до», свайп.
void main() {
  late Repository repo;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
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
    AppTextScale.lessons.value = 0; // урок (найбільший шрифт) не переходить у наступний тест
    await repo.db.close();
  });

  /// Ручка ⋮⋮ рядка параметра [name].
  Finder grip(String name) => find.descendant(
      of: find.widgetWithText(ParamRow, name), matching: find.byIcon(TablerIcons.grip_vertical));

  /// Узяти за ручку й перетягнути на папку [folder] ('drop-…'); [hold] - потримати,
  /// поки папка розкриється, і відпустити в кінці її списку.
  Future<void> dragTo(WidgetTester tester, Finder handle, String folder, {bool hold = false}) async {
    final g = await tester.startGesture(tester.getCenter(handle));
    await tester.pump();
    await g.moveBy(const Offset(0, 12));
    await tester.pump();
    final target = find.byKey(ValueKey(folder));
    await g.moveTo(tester.getCenter(target));
    await tester.pump();
    if (hold) {
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump();
      await g.moveTo(tester.getBottomLeft(find.byKey(ValueKey(folder))) + const Offset(40, -12));
      await tester.pump();
    }
    await g.up();
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester, [int n = 5]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      // довгі кроки - з переходами між екранами (анімація до ~0,8 с)
      await tester.pump(Duration(milliseconds: n >= 8 ? 200 : 50));
    }
  }

  Widget wrap(Widget child) => MaterialApp(theme: buildAppTheme(), home: child);

  Future<Repository> sandbox() async {
    final r = Repository(await AppDatabase.openSandbox(databaseFactoryFfiNoIsolate));
    await r.prepareLikeFreshInstall();
    return r;
  }

  /// Екран як у телефона.
  Future<void> phone(WidgetTester tester, [Size size = const Size(412, 915)]) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  Future<void> openTutorial(WidgetTester tester) async {
    await tester.pumpWidget(wrap(TutorialScreen(realRepo: repo, openSandbox: sandbox)));
    await settle(tester);
  }

  /// «Навчання» - розділи-гармошки: розгортає той, де є плитка [title].
  Future<void> openSectionWith(WidgetTester tester, String title) async {
    for (final sec in ['rounds', 'settings', 'modules']) {
      if (find.text(title).evaluate().isNotEmpty) return;
      final header = find.descendant(
          of: find.byKey(ValueKey('lessons-section-$sec')), matching: find.byType(InkWell));
      // список міг бути прокручений до плитки попереднього уроку
      await tester.ensureVisible(header.first);
      await settle(tester, 2);
      await tester.tap(header.first);
      await settle(tester, 2);
    }
  }

  Future<void> startLesson(WidgetTester tester, String title) async {
    await openSectionWith(tester, title);
    // назва може збігатися із заголовком розділу: плитка йде після нього
    await tester.ensureVisible(find.text(title).last);
    await settle(tester, 2);
    await tester.tap(find.text(title).last);
    await settle(tester, 12);
  }

  /// Ціль у «вікні» затемнення (не притемнена).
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

  /// Що зараз каже пасічник (для повідомлень про помилку).
  String said(WidgetTester tester) => [
        for (final e in find.byType(RichText).evaluate())
          (e.widget as RichText).text.toPlainText()
      ].where((t) => t.length > 25).join(' | ');

  Finder backArrow() =>
      find.byWidgetPredicate((w) => w is CircleIconButton && w.icon == 'back_arrow');

  testWidgets('навчання: три розділи-гармошки, відкритий один, плитки без «скоро»', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    Finder inSection(String sec, String text) => find.descendant(
        of: find.byKey(ValueKey('lessons-section-$sec')), matching: find.text(text));
    Future<void> toggle(String sec) async {
      await tester.tap(find.descendant(
              of: find.byKey(ValueKey('lessons-section-$sec')), matching: find.byType(InkWell))
          .first);
      await settle(tester, 2);
    }

    // спершу відкрито «Обходи», решта згорнуті
    for (final t in ['Базові поняття', 'Мої пасіки']) {
      expect(inSection('rounds', t), findsOneWidget, reason: t);
    }
    expect(inSection('rounds', 'Групи показників'), findsOneWidget);
    expect(find.text('Шаблони'), findsNothing);
    expect(find.text('Склад'), findsNothing);
    await toggle('settings');
    for (final t in ['Шаблони', 'Зворотний зв\'язок']) {
      expect(inSection('settings', t), findsOneWidget, reason: t);
    }
    expect(find.text('Базові поняття'), findsNothing); // «Обходи» згорнулись
    await toggle('modules');
    for (final t in ['QR-код', 'Склад', 'Фінанси']) {
      expect(inSection('modules', t), findsOneWidget, reason: t);
    }
    expect(find.text('Шаблони'), findsNothing);
    expect(find.text('Історія'), findsNothing); // розділ «Історія» сховано
    expect(find.text('скоро'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  /// Урок-екскурсія: плитка [title] з «Навчання».
  Future<void> startGuided(WidgetTester tester, String title) async {
    await openSectionWith(tester, title);
    await tester.scrollUntilVisible(find.text(title).last, 200,
        scrollable: find.byType(Scrollable).first);
    await settle(tester, 2);
    await tester.tap(find.text(title).last);
    await settle(tester, 12);
    expect(find.byType(GuideHost), findsOneWidget, reason: said(tester));
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.descendant(of: find.byType(GuideHost), matching: find.text('Далі')).last);
    await settle(tester, 8);
  }

  int step(WidgetTester tester) => tester.state<GuideHostState>(find.byType(GuideHost)).step;

  testWidgets('урок «Мої пасіки»: картка не перекриває «Додати карту» (і з панеллю навігації телефона)',
      (tester) async {
    await phone(tester);
    // системна панель навігації знизу (48 логічних пікселів)
    tester.view.padding = FakeViewPadding(bottom: 48 * tester.view.devicePixelRatio);
    tester.view.viewPadding = FakeViewPadding(bottom: 48 * tester.view.devicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    await openTutorial(tester);
    await startGuided(tester, 'Мої пасіки');
    for (var i = 0; i < 4 && find.textContaining('Нова пасіка').evaluate().isEmpty; i++) {
      await next(tester);
    }
    expect(find.textContaining('Нова пасіка'), findsOneWidget, reason: said(tester));
    await settle(tester, 4);
    final add = tester.getRect(find.byTooltip('Додати карту').last);
    final card = tester.getRect(find.byKey(const ValueKey('lesson-bubble')).last);
    expect(card.bottom, lessThanOrEqualTo(add.top), reason: 'картка $card, кнопка $add');
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок «Мої пасіки»: дотик по «Навчанню» в меню - 100%, далі пропозиція «Групи показників»',
      (tester) async {
    await phone(tester);
    await openTutorial(tester);
    await startGuided(tester, 'Мої пасіки');
    // кроки 0-3 - «Далі»; 4 - «Зазирни туди»; 5 - дотик по «Навчанню»
    for (var i = 0; i < 4; i++) {
      await next(tester);
    }
    expect(find.textContaining('Зазирни туди'), findsOneWidget, reason: said(tester));
    final menu = TourTarget.rectOf('apiaries-menu');
    expect(menu, isNotNull, reason: 'плашка меню - ціль кроку');
    await tester.tapAt(menu!.center);
    await settle(tester, 8);
    expect(find.textContaining('Пройди «Навчання»'), findsOneWidget, reason: said(tester));
    final nav = TourTarget.rectOf('nav-tutorial');
    expect(nav, isNotNull, reason: 'у меню є ціль «Навчання»');
    await settle(tester, 8);
    final nav2 = TourTarget.rectOf('nav-tutorial')!;
    final host = tester.getRect(find.byType(GuideHost));
    await tester.tapAt(nav2.center);
    await settle(tester, 12);
    // урок пройдено: «Навчання» знову, пасічник пропонує «Групи показників»
    expect(find.byType(GuideHost), findsNothing,
        reason: 'ціль $nav2 (було $nav), хост $host, ${said(tester)}');
    expect(find.textContaining('Не вистачає параметрів'), findsOneWidget, reason: said(tester));
    expect(find.text('Пізніше'), findsOneWidget);
    expect(find.text('Почати'), findsNothing, reason: 'у пропозиції одна кнопка «Пізніше», урок - плитка');
    // поки є пропозиція, список уроків не гортається
    expect(tester.widget<ListView>(find.byType(ListView).first).physics, isA<NeverScrollableScrollPhysics>());
    await tester.tap(find.text('Пізніше'));
    await settle(tester);
    expect(tester.widget<ListView>(find.byType(ListView).first).physics, isNot(isA<NeverScrollableScrollPhysics>()));
    expect(find.textContaining('Не вистачає параметрів'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок «Склад»: нова позиція, списання, прихід, переоблік', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    await startGuided(tester, 'Склад');
    expect(find.byType(StockScreen), findsOneWidget);
    expect(find.textContaining('Тут усі твої матеріали'), findsOneWidget, reason: said(tester));
    expect(find.text('Апістан'), findsOneWidget); // приклад у пісочниці
    expect(find.text('Час докупити'), findsOneWidget);
    // поза підсвіченим - нічого (завіса): «Переоблік» не відкривається
    await tester.tap(find.text('Переоблік'), warnIfMissed: false);
    await settle(tester);
    expect(find.text('Списком'), findsNothing);
    await next(tester);
    expect(find.textContaining('дійшов до мінімуму'), findsOneWidget, reason: said(tester));
    // плитка цілком над карткою, назва не схована під вкладками
    final tile = find.byWidgetPredicate((w) => w is TourTarget && w.name == 'stock-tile-0');
    expect(tester.getRect(tile).bottom, lessThanOrEqualTo(tester.getRect(find.byType(LessonCard)).top + 1));
    expect(tester.getRect(find.text('Апістан')).top,
        greaterThanOrEqualTo(tester.getRect(find.text('Прихід і списання')).bottom));
    await next(tester);
    expect(find.textContaining('Купив щось нове'), findsOneWidget, reason: said(tester));
    await tester.tap(find.byTooltip('Додати номенклатуру'));
    await settle(tester, 8);
    // картка пасічника внизу, вікно - над нею (одна картка на екрані)
    expect(find.byKey(const ValueKey('lesson-hint')), findsNothing);
    expect(find.byType(LessonCard), findsOneWidget);
    expect(find.textContaining('Корпус 300-й'), findsOneWidget, reason: said(tester));
    expect(tester.getRect(find.byType(AlertDialog)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(LessonCard)).top + 1));
    // «Скасувати» - не глухий кут: урок повертається на «+ Номенклатура»
    await tester.tap(find.text('Скасувати'));
    for (var i = 0; i < 4; i++) {
      await settle(tester, 8);
    }
    expect(find.textContaining('Купив щось нове'), findsOneWidget, reason: said(tester));
    expect(find.byType(LessonCard), findsOneWidget);
    await tester.tap(find.byTooltip('Додати номенклатуру'));
    await settle(tester, 8);
    // інша назва - не далі: з нею урок завів би в глухий кут
    await tester.enterText(find.byType(TextField).first, 'Абв');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.text('Введи «Корпус 300-й»'), findsOneWidget, reason: said(tester));
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Корпус 300-й');
    await settle(tester);
    expect(find.textContaining('Обери «шт»'), findsOneWidget, reason: said(tester));
    await tester.tap(find.text('шт').last);
    await settle(tester);
    expect(find.textContaining('Натисни «Зберегти»'), findsOneWidget, reason: said(tester));
    expect(ringOn(tester, find.widgetWithText(PillButton, 'Зберегти').last), isTrue);
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester, 8);
    expect(find.text('Корпус 300-й'), findsOneWidget);
    expect(find.textContaining('Позиція на складі'), findsOneWidget, reason: said(tester));
    await next(tester);
    expect(find.textContaining('Пішли ліки'), findsOneWidget, reason: said(tester));
    await tester.tap(find.widgetWithText(PillButton, 'Списати').first);
    await settle(tester, 8);
    expect(find.textContaining('Вкажи 5 шт'), findsOneWidget, reason: said(tester));
    // «Скасувати» - нічого не списано: урок на крок назад, без «Списано!»
    await tester.tap(find.text('Скасувати'));
    for (var i = 0; i < 4; i++) {
      await settle(tester, 8);
    }
    expect(find.textContaining('Пішли ліки'), findsOneWidget, reason: said(tester));
    expect(find.textContaining('Списано!'), findsNothing, reason: said(tester));
    await tester.tap(find.widgetWithText(PillButton, 'Списати').first);
    await settle(tester, 8);
    // лише 5: інше число не списується, вікно лишається з червоною підказкою
    await tester.enterText(find.byType(TextField).first, '1');
    await settle(tester);
    expect(find.text('Вкажи «5 шт»'), findsOneWidget, reason: said(tester));
    await tester.tap(find.widgetWithText(PillButton, 'Списати').last);
    await settle(tester, 8);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('Вкажи 5 шт'), findsOneWidget, reason: said(tester));
    // кнопками −/+: до 5 і не більше
    final plus = find.descendant(
        of: find.byKey(const ValueKey('stock-move-stepper')), matching: find.byIcon(TablerIcons.plus));
    for (var i = 0; i < 6; i++) {
      await tester.tap(plus);
      await tester.pump();
    }
    await settle(tester);
    expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, '5');
    expect(find.text('Вкажи «5 шт»'), findsNothing);
    expect(find.textContaining('Натисни «Списати»'), findsOneWidget, reason: said(tester));
    expect(ringOn(tester, find.widgetWithText(PillButton, 'Списати').last), isTrue);
    await tester.tap(find.widgetWithText(PillButton, 'Списати').last);
    await settle(tester, 8);
    expect(find.textContaining('Списано!'), findsOneWidget, reason: said(tester));
    await next(tester);
    // «Прихід» - справжній дотик (без «Далі»)
    expect(find.textContaining('Докупив?'), findsOneWidget, reason: said(tester));
    expect(find.text('Далі'), findsNothing);
    await tester.tap(find.widgetWithText(PillButton, 'Прихід').first);
    await settle(tester, 8);
    expect(find.textContaining('Вкажи 10 шт'), findsOneWidget, reason: said(tester));
    await tester.enterText(find.byType(TextField).first, '7');
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester, 8);
    expect(find.text('Вкажи «10 шт»'), findsOneWidget, reason: said(tester));
    await tester.enterText(find.byType(TextField).first, '10');
    await settle(tester);
    expect(find.textContaining('Натисни «Зберегти»'), findsOneWidget, reason: said(tester));
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester, 8);
    expect(find.textContaining('Прихід записано'), findsOneWidget, reason: said(tester));
    await next(tester);
    // «Переоблік» - справжній дотик
    expect(find.textContaining('Раз на сезон'), findsOneWidget, reason: said(tester));
    expect(find.text('Далі'), findsNothing);
    await tester.tap(find.text('Переоблік'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('stock-view-list')));
    await settle(tester);
    expect(find.text('Зберегти переоблік'), findsOneWidget);
    expect(find.textContaining('Впиши, скільки є'), findsOneWidget, reason: said(tester));
    // без виділення: лише «Далі»
    expect(ringOn(tester, find.widgetWithText(PillButton, 'Зберегти переоблік')), isFalse);
    await next(tester);
    expect(find.textContaining('сама робить прихід'), findsOneWidget, reason: said(tester));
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

  testWidgets('урок «QR-код»: згенерувати наліпки й дійти до кінця', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    await startGuided(tester, 'QR-код');
    expect(find.textContaining('Наліпка з QR-кодом'), findsOneWidget, reason: said(tester));
    await next(tester);
    expect(find.textContaining('коду ще немає'), findsOneWidget, reason: said(tester));
    await next(tester);
    await tester.tap(find.text('Згенерувати (3)'));
    await settle(tester, 12);
    expect(find.textContaining('Наліпки готові'), findsOneWidget, reason: said(tester));
    await next(tester);
    expect(find.textContaining('Наклей наліпки'), findsOneWidget, reason: said(tester));
    await next(tester);
    await next(tester);
    expect(find.textContaining('камера на наліпку'), findsOneWidget, reason: said(tester));
    await tester.tap(find.text('Завершити'));
    await settle(tester, 8);
    expect(find.byType(GuideHost), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('вийти з уроку (значок виходу) - не пройдено; «Завершити» в кінці - 100%', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    await startGuided(tester, 'QR-код');
    // у фіналі кнопки виходу немає, на інших кроках - є
    expect(find.byKey(const ValueKey('lesson-finish')), findsOneWidget);
    await next(tester);
    // спершу «Вийти з уроку?»: «Лишитися» - урок іде далі на тому ж кроці
    await tester.tap(find.byKey(const ValueKey('lesson-finish')));
    await settle(tester, 4);
    expect(find.text('Вийти з уроку?'), findsOneWidget);
    expect(find.text('Прогрес збережеться.'), findsOneWidget);
    final at = step(tester);
    await tester.tap(find.widgetWithText(PillButton, 'Лишитися'));
    await settle(tester, 8);
    expect(find.text('Вийти з уроку?'), findsNothing);
    expect(find.byType(GuideHost), findsOneWidget);
    expect(step(tester), at);
    // «Вийти» - урок закрито, не пройдено
    await tester.tap(find.byKey(const ValueKey('lesson-finish')));
    await settle(tester, 4);
    await tester.tap(find.widgetWithText(PillButton, 'Вийти'));
    await settle(tester, 8);
    expect(find.byType(GuideHost), findsNothing);
    expect((await tester.runAsync(() => lessonProgress(repo, 'qr')))!, lessThan(100));
    await startGuided(tester, 'QR-код');
    await next(tester);
    await next(tester);
    await tester.tap(find.text('Згенерувати (3)'));
    await settle(tester, 12);
    for (var i = 0; i < 3; i++) {
      await next(tester);
    }
    expect(find.byKey(const ValueKey('lesson-finish')), findsNothing, reason: said(tester));
    await tester.tap(find.text('Завершити'));
    await settle(tester, 8);
    expect((await tester.runAsync(() => lessonProgress(repo, 'qr')))!, 100);
  });

  testWidgets('урок «Налаштування»: меню справжнє - відкрити й обрати «Загальне»; «Назад» закриває меню',
      (tester) async {
    await phone(tester);
    await openTutorial(tester);
    // заголовок розділу «Налаштування» збігається з назвою уроку - спершу розгорнути розділ
    final header = find.descendant(
        of: find.byKey(const ValueKey('lessons-section-settings')), matching: find.byType(InkWell));
    await tester.ensureVisible(header.first);
    await settle(tester, 2);
    await tester.tap(header.first);
    await settle(tester, 2);
    await startGuided(tester, 'Налаштування');
    // урок починається в «Моїх пасіках»
    expect(find.byType(ApiaryListScreen), findsOneWidget);
    expect(step(tester), 0, reason: said(tester));
    expect(find.textContaining('поговоримо про налаштування'), findsOneWidget, reason: said(tester));
    // перший крок уроку - без «Назад»
    expect(find.byKey(const ValueKey('lesson-back')), findsNothing);
    final menu = find.byWidgetPredicate((w) => w is TourTarget && w.name == 'apiaries-menu');
    await tester.tap(menu);
    await settle(tester, 8);
    expect(step(tester), 1, reason: said(tester));
    expect(find.byType(Drawer), findsOneWidget);
    // «Назад» на картці - меню закривається, знову крок «Торкнись меню»
    await tester.tap(find.byKey(const ValueKey('lesson-back')));
    await settle(tester, 8);
    expect(find.byType(Drawer), findsNothing);
    expect(step(tester), 0, reason: said(tester));
    // системна «назад» - так само
    await tester.tap(menu);
    await settle(tester, 8);
    expect(find.byType(Drawer), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester, 8);
    expect(find.byType(Drawer), findsNothing);
    expect(step(tester), 0, reason: said(tester));
    await tester.tap(menu);
    await settle(tester, 8);
    // «Налаштування» в меню розгортає підрозділи
    await tester.tap(find.byWidgetPredicate((w) => w is TourTarget && w.name == 'nav-settings-row'));
    await settle(tester, 8);
    expect(step(tester), 2, reason: said(tester));
    await tester.tap(find.byWidgetPredicate((w) => w is TourTarget && w.name == 'nav-set-look'));
    await settle(tester, 8);
    expect(find.byType(Drawer), findsNothing);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(step(tester), 3, reason: said(tester));
    expect(find.textContaining('мова'), findsWidgets, reason: said(tester));
    expect(AppTextScale.effective, AppTextScale.levels.last, reason: 'урок - на найбільшому шрифті');
    await next(tester);
    // новий крок - початковий екран
    expect(step(tester), 4, reason: said(tester));
    expect(find.textContaining('Початковий екран'), findsWidgets, reason: said(tester));
    await next(tester);
    expect(find.textContaining('розмір шрифту'), findsNothing, reason: said(tester));
    expect(step(tester), 5, reason: said(tester));
    expect(find.text('Вимкнено'), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is TourTarget && w.name == 'settings-notifications'));
    await settle(tester, 8);
    expect(step(tester), 6, reason: said(tester));
    expect(find.byKey(const ValueKey('notif-enabled')), findsOneWidget);
    // вимкнено - час і дні сховані, лише перемикач
    expect(find.byKey(const ValueKey('notif-morning')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('notif-enabled')));
    await settle(tester, 8);
    expect(find.byKey(const ValueKey('notif-morning')), findsOneWidget);
    // увімкнув - «Зранку», «Удень» (кожне окремим кроком), «У які дні», календар
    expect(step(tester), 7, reason: said(tester));
    expect(find.textContaining('Зранку'), findsOneWidget, reason: said(tester));
    await next(tester);
    expect(step(tester), 8, reason: said(tester));
    expect(find.textContaining('Удень'), findsOneWidget, reason: said(tester));
    await next(tester);
    expect(step(tester), 9, reason: said(tester));
    // календар - завжди, і на «Щодня»
    expect(find.byKey(const ValueKey('notif-day-1')), findsOneWidget);
    await next(tester);
    expect(step(tester), 10, reason: said(tester));
    expect(find.textContaining('календарі'), findsOneWidget, reason: said(tester));
    await next(tester);
    expect(step(tester), 11, reason: said(tester));
    expect(find.textContaining('налаштувати під себе'), findsOneWidget, reason: said(tester));
    await next(tester);
    expect(step(tester), 12, reason: said(tester));
    await tester.tap(find.byKey(const ValueKey('notif-save')));
    await settle(tester, 8);
    expect(find.byType(NotifySettingsScreen), findsNothing);
    expect(step(tester), 13, reason: said(tester));
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок «Фінанси»: рахунок, категорія, дохід, витрата - і залишок сходиться', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    await startGuided(tester, 'Фінанси');
    expect(find.byType(FinanceScreen), findsOneWidget);
    Finder tour(String n) => find.byWidgetPredicate((w) => w is TourTarget && w.name == n);
    Finder key(String k) => find.byKey(ValueKey(k));
    Future<void> tap(String target) async {
      await tester.tap(tour(target).last);
      await settle(tester, 14); // кадри в тесті рідкі (200 мс): список має стати на місце до дотику
    }

    Future<void> press(String target) async {
      await tester.tap(find.descendant(of: tour(target), matching: find.byType(PillButton)).last);
      await settle(tester, 8);
    }

    Future<void> type(String field, String text) async {
      await tester.enterText(key(field), text);
      await settle(tester, 8);
    }

    // рахунок
    await tap('fin-menu');
    await tap('nav-fin-accounts');
    await tap('fin-acc-add');
    expect(step(tester), 3, reason: said(tester));
    // не та назва - крок той самий, на місці підпису підказка; решта форми чекає свого кроку
    await type('fin-account-name', 'Банка');
    expect(step(tester), 3, reason: said(tester));
    expect(find.text('Введи «Картка»'), findsOneWidget);
    await tester.tap(find.byType(Switch).first, warnIfMissed: false);
    await settle(tester);
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isTrue);
    await type('fin-account-name', 'картка');
    expect(step(tester), 4, reason: said(tester));
    await type('fin-account-sum', '1500');
    expect(step(tester), 4, reason: said(tester));
    expect(find.text('Вкажи «1000»'), findsOneWidget);
    await type('fin-account-sum', '1000');
    expect(step(tester), 5, reason: said(tester));
    // форму закрили стрілкою - крок назад («+»), а не глухий кут
    await tester.tap(find.descendant(of: tour('fin-acc-form'), matching: backArrow()));
    await settle(tester, 16);
    expect(step(tester), 2, reason: said(tester));
    await tap('fin-acc-add');
    await type('fin-account-name', 'Картка');
    await type('fin-account-sum', '1000');
    await press('fin-acc-save');
    expect(step(tester), 6, reason: said(tester));
    // категорія
    await tap('fin-accounts-menu');
    await tap('nav-fin-categories');
    await tap('fin-cat-add');
    await type('fin-category-name', 'Вощина');
    await press('fin-cat-save');
    expect(step(tester), 11, reason: said(tester));
    await next(tester);
    // «Далі» - знову головна фінансів
    expect(step(tester), 12, reason: said(tester));
    expect(tour('fin-add'), findsOneWidget);
    // дохід і витрата
    await tap('fin-add');
    await tap('fin-seg-income');
    await type('fin-sum', '2000');
    await tap('fin-account');
    await tap('fin-acc-pick');
    await tap('fin-op-cat');
    await press('fin-op-save');
    expect(step(tester), 19, reason: said(tester));
    expect(find.textContaining('Продаж меду'), findsOneWidget); // щойно записане - на екрані
    await tap('fin-add');
    await type('fin-sum', '500');
    await tap('fin-account');
    await tap('fin-acc-pick');
    await tap('fin-op-cat');
    await press('fin-op-save');
    expect(step(tester), 25, reason: said(tester));
    await next(tester);
    // рахунок: 1000 + 2000 - 500
    expect(step(tester), 26, reason: said(tester));
    expect(find.descendant(of: tour('fin-acc-card'), matching: find.textContaining(RegExp(r'2\s500'))), findsOneWidget);
    // уся картка рахунку - над карткою пасічника
    expect(tester.getRect(tour('fin-acc-card')).bottom - 10,
        lessThanOrEqualTo(tester.getRect(find.byType(LessonCard).last).top + 1));
    await tester.tap(find.text('Завершити'));
    await settle(tester, 8);
    expect(find.byType(GuideHost), findsNothing);
    // справжніх фінансів урок не зачепив
    expect(await tester.runAsync(() => repo.listFinEntries(from: DateTime(2000), to: DateTime(2100))), isEmpty);
    expect((await tester.runAsync(() => repo.listFinAccounts()))!.where((a) => a.name == 'Картка'), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('блимає те, що натискають: ціль - на кроці з дією, «Далі» - на кроці-розповіді', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    LessonBlink.enabled = true;
    addTearDown(() => LessonBlink.enabled = false);
    bool ring() => tester
        .widget<LessonBlinker>(find.descendant(
            of: find.byType(LessonTargetBlinker).last, matching: find.byType(LessonBlinker)))
        .active;
    await startGuided(tester, 'Фінанси');
    await settle(tester, 4);
    expect(find.byType(LessonNextButton), findsNothing);
    expect(ring(), isTrue);
    // торкнулись картки пасічника - крок той самий, ціль блимає швидше
    final n = LessonBlink.nudges.value;
    await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('lesson-bubble')).last));
    await settle(tester, 2);
    expect(LessonBlink.nudges.value, n + 1);
    expect(step(tester), 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await settle(tester, 2);
    await openTutorial(tester);
    await startGuided(tester, 'Склад');
    await settle(tester, 4);
    expect(find.byType(LessonNextButton), findsOneWidget);
    expect(ring(), isFalse);
    await tester.pumpWidget(const SizedBox());
    await settle(tester, 2);
    expect(LessonBlink.nextButtons.value, 0);
  });

  testWidgets('урок «Фінанси»: довгий дотик - теж натискання, гортання - ні; форму закрито - у меню не втекти',
      (tester) async {
    await phone(tester);
    await openTutorial(tester);
    await startGuided(tester, 'Фінанси');
    Finder tour(String n) => find.byWidgetPredicate((w) => w is TourTarget && w.name == n);
    // палець ковзнув по плашці меню - меню не відкрилось, крок той самий
    await tester.drag(tour('fin-menu').last, const Offset(40, 0), warnIfMissed: false);
    await settle(tester, 8);
    expect(step(tester), 0, reason: said(tester));
    await tester.tap(tour('fin-menu').last);
    await settle(tester, 8);
    await tester.tap(tour('nav-fin-accounts').last);
    await settle(tester, 8);
    expect(step(tester), 2, reason: said(tester));
    // «+» притримали довго: підказка кнопки не забирає дотик - форма відкрилась
    await tester.longPress(tour('fin-acc-add').last);
    await settle(tester, 8);
    expect(step(tester), 3, reason: said(tester));
    expect(tour('fin-acc-form'), findsOneWidget);
    // форму закрито: меню під нею не відкрити (так потрапляли в «Операції» з реплікою «Введи «Картка»»)
    Navigator.of(tester.element(tour('fin-acc-form'))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(step(tester), 3, reason: said(tester));
    await tester.tap(tour('fin-accounts-menu').last, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tour('nav-fin-ops'), findsNothing);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(step(tester), 2, reason: 'знову «Натисни «+»»: ${said(tester)}');
    await tester.tap(tour('fin-acc-add').last);
    await settle(tester, 8);
    expect(step(tester), 3, reason: said(tester));
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок «Склад»: клавіатура ховається - вікно не стискається й не смикається', (tester) async {
    await phone(tester, const Size(360, 640));
    final ratio = tester.view.devicePixelRatio;
    addTearDown(tester.view.reset);
    await openTutorial(tester);
    await startGuided(tester, 'Склад');
    await next(tester);
    await next(tester);
    await tester.tap(find.byTooltip('Додати номенклатуру'));
    await settle(tester, 10);
    // саме вікно, без зсуву над клавіатурою
    double height() => tester
        .getSize(find.descendant(of: find.byType(AlertDialog), matching: find.byType(Material)).first)
        .height;
    final was = height();
    tester.view.viewInsets = FakeViewPadding(bottom: 230 * ratio);
    await settle(tester, 8);
    expect(height(), closeTo(was, 1));
    await tester.enterText(find.byType(TextField).first, 'Корпус 300-й');
    tester.view.viewInsets = FakeViewPadding.zero;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(height(), closeTo(was, 1), reason: 'кадр $i');
    }
    // список зупинився (~0,6 с) - «шт» натискається, урок іде далі
    await tester.tap(find.text('шт').last);
    await settle(tester);
    expect(find.textContaining('Натисни «Зберегти»'), findsOneWidget, reason: said(tester));
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок «Статистика»: збиток, найбільша категорія, її покупки - і 100%', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    await startGuided(tester, 'Статистика');
    Finder tour(String n) => find.byWidgetPredicate((w) => w is TourTarget && w.name == n);
    Future<void> tap(String t) async {
      await tester.tap(tour(t).last);
      await settle(tester, 10);
    }

    await tap('fin-menu');
    await tap('nav-fin-stats');
    // репліка - про те, що на екрані: збиток, нижче за звичайне
    expect(find.text('Збиток'), findsOneWidget);
    expect(find.descendant(of: tour('stat-result'), matching: find.textContaining('Нижче за звичайне')), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await next(tester);
    }
    await tap('stat-expense');
    expect(find.descendant(of: tour('stat-top'), matching: find.text('Ліки')), findsOneWidget);
    await tap('stat-top');
    expect(find.byKey(const ValueKey('stat-picked')), findsOneWidget);
    await next(tester);
    await tap('stat-top-again');
    // ободок не лежить на шапці екрана
    expect(TourTarget.shapeOf('stat-ops')!.$1.top - 5,
        greaterThanOrEqualTo(tester.getRect(find.byType(TopBar).last).bottom));
    expect(find.descendant(of: tour('stat-ops'), matching: find.textContaining('Ліки')), findsNWidgets(2));
    await next(tester);
    await tester.tap(find.textContaining('Завершити').last);
    await settle(tester, 10);
    expect(await tester.runAsync(() => repo.getMeta('lesson_stats_done')), '1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок «Фінанси»: форма не стрибає - ціль ціла між шапкою й карткою, без зайвої прокрутки', (tester) async {
    await phone(tester, const Size(360, 800));
    final ratio = tester.view.devicePixelRatio;
    // панель навігації телефона
    tester.view.padding = FakeViewPadding(bottom: 44 * ratio);
    tester.view.viewPadding = FakeViewPadding(bottom: 44 * ratio);
    addTearDown(tester.view.reset);
    await openTutorial(tester);
    await startGuided(tester, 'Фінанси');
    Finder tour(String n) => find.byWidgetPredicate((w) => w is TourTarget && w.name == n);
    Rect card() => tester.getRect(find.byType(LessonCard).last);
    double scrolled(String form) => tester
        .state<ScrollableState>(find.descendant(of: tour(form), matching: find.byType(Scrollable)).first)
        .position
        .pixels;
    Future<void> tap(String t) async {
      await tester.tap(tour(t).last);
      await settle(tester, 10);
    }

    Future<void> keyboard(bool on) async {
      tester.view.viewInsets = FakeViewPadding(bottom: on ? 280 * ratio : 0);
      await settle(tester, 10);
    }

    await tap('fin-menu');
    // картка - одразу над «+», відступ панелі навігації не рахується двічі
    await tap('nav-fin-accounts');
    expect(card().bottom, closeTo(tester.getRect(tour('fin-acc-add')).top - 8, 2));
    await tap('fin-acc-add');
    await keyboard(true);
    await tester.enterText(find.byKey(const ValueKey('fin-account-name')), 'Картка');
    await settle(tester, 10);
    // курсор уже в сумі, поле - цілим над карткою
    expect(tester.widget<TextField>(find.byKey(const ValueKey('fin-account-sum'))).focusNode!.hasFocus, isTrue);
    expect(tester.getRect(tour('fin-acc-sum')).bottom, lessThanOrEqualTo(card().top));
    await keyboard(false);
    expect(scrolled('fin-acc-form'), 0, reason: 'клавіатури немає - форма знову з початку');
    await tester.enterText(find.byKey(const ValueKey('fin-account-sum')), '1000');
    await settle(tester, 10);
    await tester.tap(find.descendant(of: tour('fin-acc-save'), matching: find.byType(PillButton)).last);
    await settle(tester, 10);
    await tap('fin-accounts-menu');
    await tap('nav-fin-categories');
    await tap('fin-cat-add');
    await tester.enterText(find.byKey(const ValueKey('fin-category-name')), 'Вощина');
    await settle(tester, 10);
    await tester.tap(find.descendant(of: tour('fin-cat-save'), matching: find.byType(PillButton)).last);
    await settle(tester, 10);
    await next(tester);
    await tap('fin-add');
    await tap('fin-seg-income');
    await keyboard(true);
    await tester.enterText(find.byKey(const ValueKey('fin-sum')), '2000');
    await keyboard(false);
    // «Рахунок»: ободок (5) не заходить на шапку
    expect(step(tester), 15, reason: said(tester));
    final head = tester.getRect(find.descendant(of: tour('fin-op-form'), matching: find.byType(TopBar)));
    expect(TourTarget.shapeOf('fin-account')!.$1.top - 5, greaterThanOrEqualTo(head.bottom));
    expect(scrolled('fin-op-form'), 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок «Групи показників» - від вулика до ідеальної таблиці', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    await startLesson(tester, 'Групи показників');

    // 1. натисни на вулик
    expect(find.byType(MapScreen), findsOneWidget, reason: said(tester));
    expect(find.textContaining('Натисни на вулик'), findsOneWidget, reason: said(tester));
    final glow = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('lesson-pick-glow-'));
    expect(glow, findsWidgets);
    expectLit(tester, glow.first);
    // поза вулика - нічого не відкривається (завіса)
    await tester.tapAt(const Offset(40, 400));
    await settle(tester);
    expect(find.textContaining('Натисни на вулик'), findsOneWidget, reason: said(tester));
    await tester.tapAt(tester.getCenter(glow.first));
    await settle(tester, 8);

    // 2. панель вулика, «Параметри» в ободку й не притемнені
    expect(find.textContaining('кіт наплакав'), findsOneWidget, reason: said(tester));
    final paramsBtn = find.widgetWithText(PillButton, 'Додати параметри');
    expect(ringOn(tester, paramsBtn), isTrue);
    expectLit(tester, paramsBtn);
    await tester.tap(paramsBtn);
    await settle(tester, 8);

    // 3. «Створити параметр»
    expect(find.byType(ParametersScreen), findsOneWidget, reason: said(tester));
    expect(find.text('Параметри вулика'), findsOneWidget);
    expect(find.textContaining('Це редактор параметрів'), findsOneWidget, reason: said(tester));
    final create = find.byTooltip('Створити параметр');
    expectLit(tester, create);
    // перемикач «Застосувати до» з'являється лише на своєму кроці
    expect(find.byType(ApplyScopeSwitch), findsNothing, reason: said(tester));
    await tester.tap(create);
    await settle(tester);

    // 4. етап «назва»: «Далі» без назви - форма каже, чого бракує
    expect(find.textContaining('Введи «Медові рамки»'), findsOneWidget, reason: said(tester));
    expect(find.textContaining('Медові рамки'), findsOneWidget, reason: said(tester));
    // «Далі» в цьому кроці немає; порожня назва й «Готово» - крок той самий
    expect(find.text('Далі'), findsNothing);
    await tester.tap(find.byType(TextField).first);
    // клавіатура ще відкривається (відступ 0): фокус із поля не знімається -
    // інакше назву не вписати (клавіатура з'являлась і зникала)
    tester.binding.handleMetricsChanged();
    await tester.pump();
    expect(tester.widget<EditableText>(find.byType(EditableText).first).focusNode.hasFocus, isTrue,
        reason: 'фокус на назві лишився');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.textContaining('Введи «Медові рамки»'), findsOneWidget, reason: said(tester));
    // «Скасувати» закриває форму - урок на крок назад («Створити параметр»)
    await tester.tap(find.text('Скасувати'));
    await settle(tester);
    expect(find.textContaining('Це редактор параметрів'), findsOneWidget, reason: said(tester));
    await tester.tap(create);
    await settle(tester);
    expect(find.textContaining('Введи «Медові рамки»'), findsOneWidget, reason: said(tester));
    await tester.enterText(find.byType(TextField).first, 'Сила сім\'ї');
    await settle(tester);
    // вписано не ту назву - крок той самий, і «Готово» не веде далі: під полем підказка
    expect(find.textContaining('Введи «Медові рамки»'), findsOneWidget, reason: said(tester));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.textContaining('Обери «Ціле число»'), findsNothing, reason: said(tester));
    expect(find.text('Введи «Медові рамки»'), findsOneWidget, reason: 'підказка під полем');
    // саме та назва - одразу далі
    await tester.enterText(find.byType(TextField).first, 'Медові рамки');
    await settle(tester);
    // 5. етап «тип даних»
    expect(find.textContaining('Обери «Ціле число»'), findsOneWidget, reason: said(tester));
    await tester.ensureVisible(find.text('Ціле число'));
    await tester.tap(find.text('Ціле число'));
    await settle(tester);
    // 5б. одиниці виміру - «шт»
    expect(find.textContaining('Введи шт'), findsOneWidget, reason: said(tester));
    await tester.enterText(find.byType(TextField).last, 'ва');
    await settle(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    // не «шт» - крок той самий, під полем підказка
    expect(find.textContaining('Не забудь'), findsNothing, reason: said(tester));
    expect(find.text('Введи «шт»'), findsOneWidget, reason: 'підказка під полем одиниць');
    await tester.enterText(find.byType(TextField).last, 'шт');
    await settle(tester);
    // 6. «Не забудь зберегти»
    expect(find.textContaining('Не забудь'), findsOneWidget, reason: said(tester));
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester, 8);

    // 7. параметр уже в картці - «Далі»
    expect(find.textContaining('вже в картці вулика'), findsOneWidget, reason: said(tester));
    expect(find.textContaining('«Медові рамки»'), findsOneWidget, reason: said(tester));
    expect(find.text('Конструктор'), findsNothing); // вкладок більше немає
    await tester.tap(find.text('Далі'));
    await settle(tester);

    // 8. «Без групи» - папка в куті
    expect(find.textContaining('який безлад'), findsOneWidget, reason: said(tester));
    expect(find.text('+ Група'), findsNothing); // рядка «+ Група» більше немає
    final cardBottom8 = tester.getRect(find.byType(LessonCard).last).bottom;
    expect(find.byKey(const ValueKey('loose-panel')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('loose-folder')));
    await settle(tester);
    // 9. створений параметр - узяти за ⋮⋮ (вікно «Без групи» відкрите)
    expect(find.byKey(const ValueKey('loose-panel')), findsOneWidget, reason: said(tester));
    expect(find.textContaining('Візьми за ручку ліворуч параметр «Медові рамки»'), findsOneWidget,
        reason: said(tester));
    // поруч - параметр, який уже був (його вимкнуть на кроці 14); обов'язкові - лише в «Загальному»
    expect(find.text('Кількість відкритого розплоду'), findsOneWidget);
    final paramGrip = grip('Медові рамки');
    expect(ringOn(tester, paramGrip), isTrue);
    // рядок у уроці вікна дій і вибору групи не відкриває
    await tester.tap(find.widgetWithText(ParamRow, 'Медові рамки'), warnIfMissed: false);
    await settle(tester);
    expect(find.text('Перенести в групу'), findsNothing);
    // 10. узяв - папки; відпустив повз папки чи на іншу папку - знову крок 9
    for (final where in [null, 'drop-+', 'drop-']) {
      final g = await tester.startGesture(tester.getCenter(grip('Медові рамки')));
      await tester.pump();
      await g.moveBy(const Offset(0, 12));
      await tester.pump();
      expect(find.textContaining('Тягни на «Загальне»'), findsOneWidget, reason: said(tester));
      await g.moveTo(where == null ? const Offset(4, 4) : tester.getCenter(find.byKey(ValueKey(where))));
      await tester.pump();
      await g.up();
      await settle(tester);
      expect(find.textContaining('Візьми за ручку'), findsOneWidget, reason: '$where: ${said(tester)}');
    }
    // відпустив на «Загальне» - параметр там
    await dragTo(tester, grip('Медові рамки'), 'drop-$kGeneralGroupId');
    await settle(tester, 8);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('param-section-$kGeneralGroupId')),
            matching: find.text('Медові рамки')),
        findsOneWidget);
    final groups = (await tester.runAsync(() => repo.paramGroups()))!;
    expect(groups, isEmpty); // справжні дані не чіпаємо - усе в пісочниці
    expect(tester.getRect(find.byType(LessonCard).last).bottom, closeTo(cardBottom8, 2),
        reason: 'картка на кроці 13 - на рівні кроку 8');

    // 13. «Застосувати до» - з «Продовжити»
    expect(find.textContaining('За потреби можна застосувати'), findsOneWidget, reason: said(tester));
    expect(find.byType(ApplyScopeSwitch), findsOneWidget, reason: said(tester));
    await tester.tap(find.text('Далі'));
    await settle(tester);

    // 14. вимкнути зайве - параметр, що вже був
    expect(find.textContaining('Вимкни все зайве'), findsOneWidget, reason: said(tester));
    await tester.pump(const Duration(milliseconds: 500)); // список доїхав до параметра
    final check = find.descendant(
        of: find.widgetWithText(ParamRow, 'Кількість відкритого розплоду'), matching: find.byType(Switch));
    expect(ringOn(tester, check), isTrue);
    await tester.tap(check);
    await settle(tester);

    // 15. назад до вулика
    expect(find.textContaining('Повернімось до'), findsOneWidget, reason: said(tester));
    await tester.tap(backArrow().first);
    await settle(tester, 10);

    // 16. картка вулика - з групою «Загальне» і новим параметром, без вимкненого; «Завершити»
    expect(find.byType(ParametersScreen), findsNothing, reason: said(tester));
    expect(find.textContaining('вона ідеальна'), findsOneWidget, reason: said(tester));
    // новий параметр - плитка на всю ширину серед головних, в ободку й цілою над карткою; рядка групи немає
    expect(find.textContaining('Загальне'), findsNothing);
    final own = find.textContaining('Медові рамки');
    expect(own, findsOneWidget, reason: said(tester));
    expect(ringOn(tester, own), isTrue);
    final ownRing = tester.getRect(find.ancestor(of: own, matching: find.byType(HoneyRing)).first);
    expect(ownRing.width, greaterThan(tester.getSize(find.byKey(const ValueKey('panel-tile-queen_mark'))).width * 1.8));
    expect(ownRing.bottom, lessThanOrEqualTo(tester.getRect(find.byType(LessonCard).last).top));
    expect(find.textContaining('відкритого розплоду'), findsNothing);
    await tester.tap(find.text('Завершити'));
    await settle(tester, 8);
    expect(find.byType(MapScreen), findsNothing, reason: said(tester));
    expect(find.text('Обходи'), findsOneWidget);
    // пройдено - наступного разу спочатку, без питання
    expect(await tester.runAsync(() => repo.getMeta('lesson_params')), isNull);
    expect(tester.takeException(), isNull);
  });

  // «Назад» на картці - у всіх уроках, крім першого кроку: крок повертається з тим, що він відкрив
  // чи змінив, і на екрані знову картка пасічника (без глухих станів)
  for (final (id, title, steps, data) in [
    ('params', 'Групи показників', [3, 7, 8, 9, 13, 14, 15, 16], {'param': 'Сила сім\'ї'}),
    ('templates', 'Шаблони', [2, 3, 4, 5, 15], {'template': 'Гора'}),
  ]) {
    for (final n in steps) {
      testWidgets('урок «$title»: «Назад» з кроку $n - попередній крок, картка на місці', (tester) async {
        await phone(tester);
        await tester.runAsync(() => repo.setMeta('lesson_$id', jsonEncode({'step': n, 'data': data})));
        await openTutorial(tester);
        await openSectionWith(tester, title);
        await tester.ensureVisible(find.text(title).last);
        await tester.tap(find.text(title).last);
        await settle(tester);
        await tester.tap(find.text('Продовжити'));
        await settle(tester, 15);
        LessonController lesson() => tester.widget<LessonLayer>(find.byType(LessonLayer).last).lesson;
        expect(lesson().step, n, reason: said(tester));
        // картка на екрані зверху (не на закритому іншим екраном маршруті)
        int cards() => find
            .byKey(const ValueKey('lesson-bubble'))
            .evaluate()
            .where((e) => ModalRoute.of(e)?.isCurrent ?? true)
            .length;
        Matcher one(String why) => predicate((_) => cards() == 1, why);
        expect(null, one('крок $n: картка'), reason: said(tester));
        final back = find.byKey(const ValueKey('lesson-back')).hitTestable();
        expect(back, findsOneWidget, reason: 'крок $n: «Назад»');
        final to = kLessons.firstWhere((d) => d.id == id).back!(n)!.to;
        await tester.tap(back);
        for (var i = 0; i < 4; i++) {
          await settle(tester, 8);
        }
        expect(lesson().step, to, reason: said(tester));
        expect(null, one('після «Назад» з кроку $n - картка пасічника на екрані'), reason: said(tester));
        // перший крок уроку - без «Назад»
        if (to == 1) expect(back, findsNothing);
        // ціль кроку в ободку - не під карткою пасічника
        final card = tester.getRect(find.byType(LessonCard).last);
        for (final e in find.byWidgetPredicate((w) => w is HoneyRing && w.on).evaluate()) {
          if (!(ModalRoute.of(e)?.isCurrent ?? true)) continue;
          final r = tester.getRect(find.byElementPredicate((x) => identical(x, e)));
          expect(r.top < card.bottom - 1 && r.bottom > card.top + 1, isFalse,
              reason: 'після «Назад» з кроку $n ціль $r під карткою $card');
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  // «Назад» усередині вікон уроків: вікно, яке відкрив крок, закривається (чи вертається
  // на свою сторінку), крок - попередній, картка пасічника на екрані
  Future<LessonController Function()> resumeAt(WidgetTester tester, String id, String title, int n,
      Map<String, String> data) async {
    await phone(tester);
    await tester.runAsync(() => repo.setMeta('lesson_$id', jsonEncode({'step': n, 'data': data})));
    await openTutorial(tester);
    await openSectionWith(tester, title);
    await tester.ensureVisible(find.text(title).last);
    await tester.tap(find.text(title).last);
    await settle(tester);
    await tester.tap(find.text('Продовжити'));
    await settle(tester, 15);
    LessonController lesson() => tester.widget<LessonLayer>(find.byType(LessonLayer).last).lesson;
    expect(lesson().step, n, reason: said(tester));
    return lesson;
  }

  Future<void> tapBack(WidgetTester tester, LessonController Function() lesson, int to) async {
    final from = lesson().step;
    await tester.tap(find.byKey(const ValueKey('lesson-back')).hitTestable());
    for (var i = 0; i < 4; i++) {
      await settle(tester, 8);
    }
    expect(lesson().step, to, reason: 'з кроку $from: ${said(tester)}');
    // картка пасічника, а у формі з полями - рядок-підказка вгорі
    final cards = [
      ...find.byKey(const ValueKey('lesson-bubble')).evaluate(),
      ...find.byKey(const ValueKey('lesson-hint')).evaluate(),
    ].where((e) => ModalRoute.of(e)?.isCurrent ?? true);
    expect(cards.length, 1, reason: 'з кроку $from - картка пасічника на екрані');
  }

  // «Назад» - рівно на одну дію: на кожному кроці кожного уроку-екскурсії - попередня
  // репліка, дію можна повторити; потім - від кінця до початку без стрибків
  Finder tour(String name) => find.byWidgetPredicate((w) => w is TourTarget && w.name == name);
  Future<void> save(WidgetTester tester, String target) async {
    await tester.tap(find.descendant(of: tour(target), matching: find.byType(PillButton)).last);
  }

  final manual = <String, Map<int, Future<void> Function(WidgetTester)>>{
    'Мої пасіки': {},
    'Склад': {
      3: (t) => t.enterText(find.byType(TextField).first, 'Корпус 300-й'),
      4: (t) => t.tap(find.text('шт').last),
      5: (t) => save(t, 'stock-item-save'),
      8: (t) => t.enterText(find.byType(TextField).first, '5'),
      9: (t) => save(t, 'stock-move-save'),
      12: (t) => t.enterText(find.byType(TextField).first, '10'),
      13: (t) => save(t, 'stock-move-save'),
    },
    'QR-код': {},
    'Фінанси': {
      3: (t) => t.enterText(find.byKey(const ValueKey('fin-account-name')), 'Картка'),
      4: (t) => t.enterText(find.byKey(const ValueKey('fin-account-sum')), '1000'),
      5: (t) => save(t, 'fin-acc-save'),
      9: (t) => t.enterText(find.byKey(const ValueKey('fin-category-name')), 'Вощина'),
      10: (t) => save(t, 'fin-cat-save'),
      14: (t) => t.enterText(find.byKey(const ValueKey('fin-sum')), '2000'),
      18: (t) => save(t, 'fin-op-save'),
      20: (t) => t.enterText(find.byKey(const ValueKey('fin-sum')), '500'),
      24: (t) => save(t, 'fin-op-save'),
    },
    'Статистика': {},
    'ШІ-помічник': {},
    'Налаштування': {
      5: (t) => t.tap(tour('settings-notifications')),
      6: (t) => t.tap(find.byKey(const ValueKey('notif-enabled'))),
      12: (t) => t.tap(find.byKey(const ValueKey('notif-save'))),
    },
    'Зворотний зв\'язок': {},
  };
  for (final title in manual.keys) {
    testWidgets('урок «$title»: «Назад» - рівно на одну дію на кожному кроці', (tester) async {
      await phone(tester);
      await openTutorial(tester);
      if (title == 'Налаштування') {
        final header = find.descendant(
            of: find.byKey(const ValueKey('lessons-section-settings')), matching: find.byType(InkWell));
        await tester.ensureVisible(header.first);
        await settle(tester, 2);
        await tester.tap(header.first);
        await settle(tester, 2);
      }
      await startGuided(tester, title);
      final steps = tester.widget<GuideHost>(find.byType(GuideHost)).steps;
      String card() => [
            for (final e in find.descendant(of: find.byType(LessonCard).last, matching: find.byType(RichText)).evaluate())
              (e.widget as RichText).text.toPlainText()
          ].join(' | ');
      Future<void> act(int i) async {
        final f = manual[title]![i];
        if (f != null) {
          await f(tester);
        } else if (steps[i].tap) {
          await tester.tap(tour(steps[i].target!).last);
        } else {
          await tester.tap(find.text('Далі').last);
        }
        await settle(tester, 12);
        expect(step(tester), i + 1, reason: 'дія кроку $i: ${said(tester)}');
      }

      Future<void> back(int from, String was) async {
        await tester.tap(find.byKey(const ValueKey('lesson-back')).last);
        await settle(tester, 12);
        expect(step(tester), from - 1, reason: '«Назад» з кроку $from: ${said(tester)}');
        expect(card(), was, reason: '«Назад» з кроку $from - попередня репліка');
        final target = steps[from - 1].target;
        if (target != null) expect(TourTarget.rectOf(target), isNotNull, reason: 'ціль кроку ${from - 1} на екрані');
      }

      final cards = <String>[card()];
      for (var i = 0; i + 1 < steps.length; i++) {
        await act(i);
        cards.add(card());
        await back(i + 1, cards[i]);
        await act(i); // дію можна повторити
      }
      for (var i = steps.length - 1; i > 0; i--) {
        await back(i, cards[i - 1]);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('урок «Групи показників»: «Назад» у формі параметра й групи', (tester) async {
    final lesson = await resumeAt(tester, 'params', 'Групи показників', 3, {});
    final create = find.byTooltip('Створити параметр');
    await tester.tap(create);
    await settle(tester);
    expect(lesson().step, 4, reason: said(tester));
    await tapBack(tester, lesson, 3);
    expect(find.byType(ParamForm), findsNothing); // форму закрито
    await tester.tap(create);
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'Медові рамки');
    await settle(tester);
    expect(lesson().step, 5, reason: said(tester));
    await tapBack(tester, lesson, 4);
    expect(find.byType(ParamForm), findsOneWidget); // форма та сама
    // «Назад» скасовує дію кроку: назва стерта
    expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, isEmpty);
    await tester.enterText(find.byType(TextField).first, 'Медові рамки');
    await settle(tester);
    expect(lesson().step, 5, reason: said(tester));
    await tester.ensureVisible(find.text('Ціле число'));
    await tester.tap(find.text('Ціле число'));
    await settle(tester);
    // «Назад» на етапі одиниць - вибір типу знято, крок той самий (знову «Обери «Ціле число»»)
    await tapBack(tester, lesson, 5);
    expect(find.textContaining('Введи шт'), findsNothing, reason: said(tester));
    expect(find.byType(TextField), findsOneWidget, reason: 'поле одиниць сховане - тип не обрано');
    await tester.tap(find.text('Ціле число'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'шт');
    await settle(tester);
    expect(lesson().step, 6, reason: said(tester));
    await tapBack(tester, lesson, 5);
    // «Назад» з «Не забудь зберегти» - одиниця стерта, тип лишився
    expect(tester.widget<TextField>(find.byType(TextField).last).controller!.text, isEmpty);
    await tester.enterText(find.byType(TextField).last, 'шт');
    await settle(tester);
    expect(lesson().step, 6, reason: said(tester));
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester, 8);
    expect(lesson().step, 7, reason: said(tester));
    // «Назад» після «Зберегти» - та сама форма, заповнена; параметр ще не збережений
    await tapBack(tester, lesson, 6);
    expect(find.byType(ParamForm), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, 'Медові рамки');
    await tapBack(tester, lesson, 5);
    await tester.enterText(find.byType(TextField).last, 'шт');
    await settle(tester);
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester, 8);
    expect(lesson().step, 7, reason: said(tester));
    await tester.tap(find.text('Далі'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);
    expect(lesson().step, 8, reason: said(tester));
    await tester.tap(find.byKey(const ValueKey('loose-folder')));
    await settle(tester);
    expect(lesson().step, 9, reason: said(tester));
    expect(find.byKey(const ValueKey('loose-panel')), findsOneWidget);
    await tapBack(tester, lesson, 8);
    expect(find.byKey(const ValueKey('loose-panel')), findsNothing); // вікно «Без групи» закрите
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок «Зворотний зв\'язок»: «Завершити» - справжня розмова, а не «Навчання»', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    await startGuided(tester, 'Зворотний зв\'язок');
    await next(tester);
    await next(tester);
    await tester.tap(find.text('Завершити'));
    await settle(tester, 12);
    expect(find.byType(GuideHost), findsNothing);
    expect(find.byType(FeedbackScreen), findsOneWidget, reason: said(tester));
    expect((await tester.runAsync(() => lessonProgress(repo, 'feedback')))!, 100);
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок «Групи показників»: «Назад» після «Загального» - параметр знову в «Без групи»', (tester) async {
    final lesson = await resumeAt(tester, 'params', 'Групи показників', 13, {'param': 'Сила сім\'ї'});
    await tapBack(tester, lesson, 9);
    expect(find.descendant(of: find.byKey(const ValueKey('loose-panel')), matching: find.text('Сила сім\'ї')),
        findsOneWidget);
    await dragTo(tester, grip('Сила сім\'ї'), 'drop-$kGeneralGroupId'); // дію можна повторити
    await settle(tester, 8);
    expect(lesson().step, 13, reason: said(tester));
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок «Групи показників»: тягнення - повз папки нічого, лише «Загальне» - далі', (tester) async {
    final lesson = await resumeAt(tester, 'params', 'Групи показників', 9, {'param': 'Сила сім\'ї'});
    expect(find.byKey(const ValueKey('loose-panel')), findsOneWidget, reason: said(tester));
    // узяв і відпустив повз папки - крок знову 9
    final g = await tester.startGesture(tester.getCenter(grip('Сила сім\'ї')));
    await tester.pump();
    expect(lesson().step, 10, reason: said(tester));
    await g.moveTo(const Offset(4, 4));
    await tester.pump();
    await g.up();
    await settle(tester);
    expect(lesson().step, 9, reason: said(tester));
    // інший параметр у уроці не тягнеться
    final other = await tester.startGesture(tester.getCenter(grip('Кількість відкритого розплоду')));
    await tester.pump();
    expect(lesson().step, 9, reason: said(tester));
    expect(find.byKey(const ValueKey('drop-+')), findsNothing);
    await other.up();
    await settle(tester);
    // обов'язкові не переносять - ручки в них немає
    expect(grip('Мітка матки'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок «Шаблони»: «Назад» у вікні вибору й на полотні редактора', (tester) async {
    final lesson = await resumeAt(tester, 'templates', 'Шаблони', 5, {});
    await tester.tap(find.byTooltip('Додати'));
    await settle(tester);
    expect(lesson().step, 6, reason: said(tester));
    await tapBack(tester, lesson, 5);
    expect(find.byType(PageView), findsNothing); // вікно вибору закрито
    await tester.tap(find.byTooltip('Додати'));
    await settle(tester);
    await tester.drag(find.byType(PageView), const Offset(-250, 0));
    await settle(tester);
    expect(lesson().step, 7, reason: said(tester));
    await tapBack(tester, lesson, 6);
    expect(find.byTooltip('Стільник'), findsOneWidget); // знову вулики
    await tester.drag(find.byType(PageView), const Offset(-250, 0));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip(AppIcons.obstacleVariants.first.$2).last);
    await settle(tester);
    expect(lesson().step, 8, reason: said(tester));
    await tapBack(tester, lesson, 7);
    // вікно вибору знову відкрите - на перешкодах
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip(AppIcons.obstacleVariants.first.$2).last);
    await settle(tester);
    expect(lesson().step, 8, reason: said(tester));
    final gridRect = tester.getRect(find.byType(InfiniteGrid));
    await tester.tapAt(gridRect.topLeft + Offset(gridRect.width * 0.3, gridRect.height * 0.25));
    await settle(tester);
    expect(lesson().step, 9, reason: said(tester));
    await tapBack(tester, lesson, 8);
    // плитку прибрано: поставити можна знову
    await tester.tapAt(gridRect.topLeft + Offset(gridRect.width * 0.3, gridRect.height * 0.25));
    await settle(tester);
    expect(lesson().step, 9, reason: said(tester));
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок перервали - «Продовжити» з того місця або «Спочатку»', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    await startLesson(tester, 'Групи показників');
    final glow = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('lesson-pick-glow-'));
    await tester.tapAt(tester.getCenter(glow.first));
    await settle(tester, 8);
    await tester.tap(find.widgetWithText(PillButton, 'Додати параметри'));
    await settle(tester, 8);
    await tester.tap(find.byTooltip('Створити параметр'));
    await settle(tester);
    // системне «назад» у формі - знову крок «Створити параметр», а не глухий кут
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.textContaining('Це редактор параметрів'), findsOneWidget, reason: said(tester));
    // «назад» на екрані - вихід з уроку
    await tester.binding.handlePopRoute();
    await settle(tester, 8);
    expect(find.byType(MapScreen), findsNothing, reason: said(tester));
    expect(await tester.runAsync(() => repo.getMeta('lesson_params')), isNotNull);

    // знову урок - питання
    await openSectionWith(tester, 'Групи показників');
    await tester.tap(find.text('Групи показників').last);
    await settle(tester);
    expect(find.text('Продовжити'), findsOneWidget);
    expect(find.text('Спочатку'), findsOneWidget);
    await tester.tap(find.text('Продовжити'));
    await settle(tester, 15);
    // одразу «Параметри вулика» уроку
    expect(find.byType(ParametersScreen), findsOneWidget, reason: said(tester));
    expect(find.textContaining('Це редактор параметрів'), findsOneWidget, reason: said(tester));
    await tester.binding.handlePopRoute();
    await settle(tester, 8);

    await openSectionWith(tester, 'Групи показників');
    await tester.tap(find.text('Групи показників').last);
    await settle(tester);
    await tester.tap(find.text('Спочатку'));
    await settle(tester, 12);
    expect(find.byType(ParametersScreen), findsNothing, reason: said(tester));
    expect(find.textContaining('Натисни на вулик'), findsOneWidget, reason: said(tester));
    // вихід з уроку - значком у картці (угорі на карті плашка, як поза уроком)
    await tester.tap(find.byKey(const ValueKey('lesson-finish')));
    await settle(tester);
    await tester.tap(find.widgetWithText(PillButton, 'Вийти'));
    await settle(tester, 8);
    expect(find.byType(MapScreen), findsNothing, reason: said(tester));
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок «Налаштування» - шаблон-перешкода 2×2 і він у своїх шаблонах', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    await startLesson(tester, 'Шаблони');

    expect(find.textContaining('вчимось робити шаблони'), findsOneWidget, reason: said(tester));
    await tester.tap(find.text('Далі'));
    await settle(tester);
    // налаштування - у меню ☰: без «Далі», людина сама торкається плашки меню
    expect(find.textContaining('Відкрий меню'), findsOneWidget, reason: said(tester));
    expect(find.text('Далі'), findsNothing, reason: said(tester));
    await tester.tap(find.byIcon(TablerIcons.menu_2).first);
    await settle(tester, 8);
    // меню відкрилось, «Налаштування» розкриті - людина сама обирає «Шаблони» (ободок)
    expect(find.byType(SettingsScreen), findsNothing, reason: 'одразу в розділ не перекидає');
    expect(find.textContaining('Обери'), findsOneWidget, reason: said(tester));
    final menuTpl = find.descendant(of: find.byType(NavDrawer), matching: find.text('Шаблони'));
    expect(menuTpl, findsOneWidget);
    // пункт в ободку - цілий над карткою пасічника
    expect(tester.getRect(menuTpl).bottom + 12, lessThan(tester.getRect(find.byType(LessonCard).last).top));
    // «Назад» закриває меню - знову «Торкнись плашки меню»
    await tester.tap(find.byKey(const ValueKey('lesson-back')).last);
    await settle(tester);
    expect(find.byType(NavDrawer), findsNothing);
    expect(find.textContaining('Відкрий меню'), findsOneWidget, reason: said(tester));
    await tester.tap(find.byIcon(TablerIcons.menu_2).first);
    await settle(tester, 8);
    await tester.tap(menuTpl);
    await settle(tester, 8);

    expect(find.byType(SettingsScreen), findsOneWidget, reason: said(tester));
    expect(find.text('Характеристики'), findsNothing);
    expect(find.textContaining('Ось твої шаблони'), findsOneWidget, reason: said(tester));
    // справжній розділ «Шаблони», без старих вкладок «Головне / Шаблони»
    expect(find.text('Головне'), findsNothing);
    expect(find.byTooltip('Створити шаблон'), findsOneWidget);
    await tester.tap(find.text('Далі'));
    await settle(tester);
    expect(find.textContaining('Новий шаблон - натисни «+»'), findsOneWidget, reason: said(tester));
    await tester.tap(find.byTooltip('Створити шаблон'));
    await settle(tester, 8);

    expect(find.byType(TemplateEditorScreen), findsOneWidget, reason: said(tester));
    expect(find.textContaining('Час малювати'), findsOneWidget, reason: said(tester));
    await tester.tap(find.byTooltip('Додати'));
    await settle(tester);
    expect(find.textContaining('свайпни картку'), findsOneWidget, reason: said(tester));
    // за замовчуванням - іконки вуликів; вулик зараз не можна - лише перешкоду
    expect(find.byTooltip('Стільник'), findsOneWidget);
    await tester.tap(find.byTooltip('Вулик'), warnIfMissed: false);
    await settle(tester);
    expect(find.textContaining('свайпни картку'), findsOneWidget, reason: said(tester));
    // свайп картки вліво - перешкоди
    await tester.drag(find.byType(PageView), const Offset(-250, 0));
    await settle(tester);
    expect(find.textContaining('Обери будь-яку'), findsOneWidget, reason: said(tester));
    await tester.pump(const Duration(milliseconds: 500)); // вікно доїхало до перешкод
    await tester.tap(find.byTooltip(AppIcons.obstacleVariants.first.$2).last);
    await settle(tester);

    expect(find.textContaining('постав одну плитку'), findsOneWidget, reason: said(tester));
    // у режимі додавання «+» - червоний хрестик
    expect(find.byTooltip('Завершити додавання'), findsOneWidget);
    final gridRect = tester.getRect(find.byType(InfiniteGrid));
    final first = gridRect.topLeft + Offset(gridRect.width * 0.3, gridRect.height * 0.25);
    await tester.tapAt(first);
    await settle(tester);
    expect(find.textContaining('заповни квадрат'), findsOneWidget, reason: said(tester));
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
      // перша плитка вже стоїть: та сама клітинка квадрата (не за відстанню - на
      // великому шрифті перша плитка буває біля краю своєї клітинки)
      Offset cell(Offset p) => Offset(((p.dx - r.left) / (r.width / 2)).floorToDouble(),
          ((p.dy - r.top) / (r.height / 2)).floorToDouble());
      if (cell(c) == cell(first)) continue;
      await tester.tapAt(c);
      await settle(tester, 2);
    }
    expect(find.textContaining('закінчити малювання'), findsOneWidget, reason: said(tester));
    await tester.tap(find.byTooltip('Завершити додавання'));
    await settle(tester);
    expect(find.textContaining('можна пересунути'), findsOneWidget, reason: said(tester));
    await tester.tap(find.byTooltip('Переміщення'));
    await settle(tester);
    expect(find.textContaining('Візьми перешкоду'), findsOneWidget, reason: said(tester));
    // перетягуємо квадрат на клітинку вниз
    final from = r.center;
    final g = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 50));
    await g.moveBy(Offset(0, r.height));
    await tester.pump(const Duration(milliseconds: 50));
    await g.up();
    await settle(tester);
    expect(find.textContaining('Готово! Тепер'), findsOneWidget, reason: said(tester));
    await tester.tap(find.byTooltip('Зберегти'));
    await settle(tester);
    expect(find.textContaining('Дай шаблону назву'), findsOneWidget, reason: said(tester));
    // системне «назад» - знову крок «зберегти»
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.textContaining('Готово! Тепер'), findsOneWidget, reason: said(tester));
    await tester.tap(find.byTooltip('Зберегти'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'Скеля');
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester, 8);

    expect(find.byType(TemplateEditorScreen), findsNothing, reason: said(tester));
    expect(find.textContaining('швидко вчишся'), findsOneWidget, reason: said(tester));
    expect(find.textContaining('Шаблон готовий!'), findsOneWidget, reason: said(tester));
    await tester.tap(find.text('Завершити'));
    await settle(tester, 8);
    // шаблон з уроку - собі лише за згодою
    expect(find.text('Зберегти цей шаблон?'), findsOneWidget, reason: said(tester));
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти'));
    await settle(tester, 8);
    expect(find.byType(SettingsScreen), findsNothing, reason: said(tester));
    final real = (await tester.runAsync(() => repo.listTemplates()))!;
    final t = real.where((t) => t.name == 'Скеля').single;
    expect(t.cells.length, 4);
    expect(await tester.runAsync(() => repo.getMeta('lesson_templates')), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('урок «Шаблони»: «Ні» - шаблон з уроку у свої не потрапляє', (tester) async {
    await phone(tester);
    final before = (await repo.listTemplates()).length;
    // урок перервано на останньому кроці: шаблон «Скеля» вже зроблено
    await repo.setMeta('lesson_templates', '{"step":15,"data":{"template":"Скеля"}}');
    await openTutorial(tester);
    await openSectionWith(tester, 'Шаблони');
    await tester.ensureVisible(find.text('Шаблони').last);
    await settle(tester, 2);
    await tester.tap(find.text('Шаблони').last);
    await settle(tester);
    await tester.tap(find.text('Продовжити'));
    await settle(tester, 12);
    expect(find.textContaining('швидко вчишся'), findsOneWidget, reason: said(tester));
    await tester.tap(find.text('Завершити'));
    await settle(tester, 8);
    expect(find.text('Зберегти цей шаблон?'), findsOneWidget, reason: said(tester));
    await tester.tap(find.widgetWithText(PillButton, 'Ні'));
    await settle(tester, 8);
    expect(find.byType(SettingsScreen), findsNothing, reason: said(tester));
    final real = (await tester.runAsync(() => repo.listTemplates()))!;
    expect(real.where((t) => t.name.startsWith('Скеля')), isEmpty);
    expect(real.length, before);
    // урок однаково пройдено
    expect(await tester.runAsync(() => repo.getMeta(lessonDoneKey('templates'))), '1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('уроки на малому екрані (360×640): без переповнень, вікна вміщуються', (tester) async {
    await phone(tester, const Size(360, 640));
    await openTutorial(tester);
    await startLesson(tester, 'Групи показників');
    final glow = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('lesson-pick-glow-'));
    await tester.tapAt(tester.getCenter(glow.first));
    await settle(tester, 8);
    expect(find.textContaining('кіт наплакав'), findsOneWidget, reason: said(tester));
    // картка прокручується з-під хмарки (як і людина, прокручуємо вміст угору)
    final list = find.descendant(of: find.byType(CharacteristicsPanel), matching: find.byType(Scrollable)).first;
    await tester.dragFrom(tester.getTopLeft(list) + const Offset(180, 60), const Offset(0, -240));
    await settle(tester);
    // кнопка стала 48 і на 640 стоїть біля хмарки: тут перевіряється лише дія кнопки,
    // а вміщення вікон - наступними кроками
    tester.widget<PillButton>(find.widgetWithText(PillButton, 'Додати параметри')).onPressed!();
    await settle(tester, 8);
    await tester.tap(find.byTooltip('Створити параметр'));
    await settle(tester);
    // «Зберегти» форми видно (прикріплена до низу, картка пасічника - над нею)
    final save = find.widgetWithText(PillButton, 'Зберегти').last;
    final card = find.byType(LessonCard);
    expect(tester.getRect(save).bottom, lessThanOrEqualTo(640));
    expect(tester.getRect(card).bottom, lessThanOrEqualTo(tester.getRect(save).top));
    await tester.enterText(find.byType(TextField).first, 'Медові рамки');
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 600)); // тип даних доїхав над картку
    await tester.ensureVisible(find.text('Ціле число'));
    await tester.tap(find.text('Ціле число'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'шт');
    await settle(tester);
    await tester.tap(save);
    await settle(tester, 8);
    await tester.tap(find.text('Далі'));
    await settle(tester);
    // папка «Без групи» в ободку (кут екрана)
    await tester.tap(find.byKey(const ValueKey('loose-folder')));
    await settle(tester, 8);
    expect(find.textContaining('Візьми за ручку ліворуч параметр «Медові рамки»'), findsOneWidget, reason: said(tester));
    // ціль уроку - у вікні «Без групи», у полі зору й не під карткою
    final row = find.widgetWithText(ParamRow, 'Медові рамки');
    expect(tester.getRect(row).bottom, lessThanOrEqualTo(tester.getRect(find.byType(LessonCard)).top));
    // під час тягнення «Загальне» - над карткою
    final g = await tester.startGesture(tester.getCenter(grip('Медові рамки')));
    await tester.pump();
    await g.moveBy(const Offset(0, 12));
    await settle(tester, 3);
    expect(find.byKey(const ValueKey('loose-panel')), findsNothing, reason: 'тягнення не почалось; ${said(tester)}');
    final nw = find.byKey(const ValueKey('drop-$kGeneralGroupId'));
    expect(tester.getRect(nw).bottom, lessThanOrEqualTo(tester.getRect(find.byType(LessonCard).last).top));
    await g.moveTo(tester.getCenter(nw));
    await tester.pump();
    await g.up();
    await settle(tester, 8);
    expect(find.textContaining('За потреби можна застосувати'), findsOneWidget, reason: said(tester));
    expect(tester.takeException(), isNull);
    await tester.binding.handlePopRoute();
    await settle(tester, 8);

    await startLesson(tester, 'Шаблони');
    await tester.tap(find.text('Далі'));
    await settle(tester);
    await tester.tap(find.byIcon(TablerIcons.menu_2).first); // людина сама торкається плашки меню
    await settle(tester, 8);
    await tester.tap(find.descendant(of: find.byType(NavDrawer), matching: find.text('Шаблони')));
    await settle(tester, 8);
    await tester.tap(find.text('Далі'));
    await settle(tester);
    await tester.tap(find.byTooltip('Створити шаблон'));
    await settle(tester, 8);
    await tester.tap(find.byTooltip('Додати'));
    await settle(tester);
    // перемикач на малому екрані з великим тестовим шрифтом - у два ряди,
    // «Перешкоди» може бути прокручено: спершу показати
    await tester.ensureVisible(find.text('Перешкоди'));
    await settle(tester);
    await tester.tap(find.text('Перешкоди'));
    await settle(tester);
    expect(find.textContaining('Обери будь-яку'), findsOneWidget, reason: said(tester));
    await tester.pump(const Duration(milliseconds: 500)); // вікно доїхало до перешкод
    await tester.tap(find.byTooltip(AppIcons.obstacleVariants.first.$2).last);
    await settle(tester);
    expect(find.textContaining('постав одну плитку'), findsOneWidget, reason: said(tester));
    expect(tester.takeException(), isNull);
  });

  testWidgets('параметри: тап по рядку - вікно дій; «Змінити назву» - поки немає записів', (tester) async {
    await phone(tester, const Size(412, 1500));
    final aid = (await tester.runAsync(() => repo.addApiary('П')))!;
    final gid = (await tester.runAsync(
        () => repo.addGroup(aid, {'0,0': 'hive'}, 0, 0, groupLabel: 'Вулик 1')))!;
    final (used, free) = (await tester.runAsync(() async {
      final a = await repo.addParameter('Вага', unit: 'кг', dataType: DataTypes.float_);
      await repo.addParameterRecord(a, '12', EntityRef.group(gid));
      final b = await repo.addParameter('Настрій');
      return (a, b);
    }))!;
    final hive = (await tester.runAsync(() => repo.getGroupElements(gid)))!.first;
    await tester.pumpWidget(wrap(ParametersScreen.forElement(repo: repo, element: hive)));
    await settle(tester);
    // параметри без групи - у папці в куті
    await tester.tap(find.byKey(const ValueKey('loose-folder')));
    await settle(tester);
    await tester.tap(find.text('Вага'));
    await settle(tester);
    expect(find.text('Історія записів'), findsOneWidget);
    expect(find.text('Перенести в групу'), findsOneWidget);
    expect(find.text('Змінити назву'), findsNothing); // записи вже є
    await tester.tapAt(const Offset(200, 80)); // поза вікном - закрити
    await settle(tester);
    expect(find.text('Історія записів'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    // вікно низьке - решта рядків гортається
    await tester.drag(find.byKey(const ValueKey('loose-panel')), const Offset(0, -150));
    await settle(tester);
    await tester.tap(find.text('Настрій'));
    await settle(tester);
    expect(find.text('Змінити назву'), findsOneWidget, reason: find.byType(Text).evaluate().map((e) => (e.widget as Text).data).join(' | '));
    await tester.tap(find.text('Змінити назву'));
    await settle(tester);
    expect(find.text('Редагувати параметр'), findsOneWidget);
    expect(find.text('Видалити параметр'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Настрій бджіл');
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester);
    expect(find.text('Настрій бджіл'), findsOneWidget);
    expect((await tester.runAsync(() => repo.getParameter(free)))!.name, 'Настрій бджіл');
    expect((await tester.runAsync(() => repo.getParameter(used)))!.name, 'Вага');

    // «Перенести в групу» → «Нова група…»: група з'являється з параметром
    await tester.tap(find.text('Настрій бджіл'));
    await settle(tester);
    await tester.tap(find.text('Перенести в групу'));
    await settle(tester);
    expect(find.text('Перенести «Настрій бджіл» у групу'), findsOneWidget);
    // поза уроком у «Загальне» не переносять
    expect(find.byKey(const ValueKey('move-$kGeneralGroupId')), findsNothing);
    await tester.tap(find.text('Нова група…'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'Настрої');
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester);
    final groups = (await tester.runAsync(() => repo.paramGroups()))!;
    expect(groups.map((g) => g.name), ['Загальне', 'Настрої']); // «Загальне» - завжди перша
    expect(groups.last.ids, [free]);
    expect(
        tester.getTopLeft(find.text('Настрої')).dy, lessThan(tester.getTopLeft(find.text('Настрій бджіл')).dy));
    // порядок і групи - перетягуванням за ⋮⋮ (окремої дії «Змінити порядок» немає)
    await tester.tap(find.text('Настрій бджіл'));
    await settle(tester);
    expect(find.text('Змінити порядок'), findsNothing);
    await tester.binding.handlePopRoute();
    await settle(tester);
    // перетягнув у «Без групи» - група порожня; «Скасувати» повертає
    await dragTo(tester, grip('Настрій бджіл'), 'drop-');
    await settle(tester);
    expect((await tester.runAsync(() => repo.paramGroups()))!.last.ids, isEmpty);
    expect(find.text('«Настрій бджіл» - в «Без групи»'), findsOneWidget);
    await tester.tap(find.text('Скасувати'));
    await settle(tester);
    expect((await tester.runAsync(() => repo.paramGroups()))!.last.ids, [free]);
    // повз папки - нічого не змінилось; «Загального» серед папок немає
    final g = await tester.startGesture(tester.getCenter(grip('Настрій бджіл')));
    await tester.pump();
    expect(find.byKey(const ValueKey('drop-$kGeneralGroupId')), findsNothing);
    expect(find.byKey(const ValueKey('drop-+')), findsOneWidget);
    await g.moveTo(const Offset(4, 4));
    await tester.pump();
    await g.up();
    await settle(tester);
    expect((await tester.runAsync(() => repo.paramGroups()))!.last.ids, [free]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('новий параметр: без «Кольору», одиниця - лише для чисел', (tester) async {
    await phone(tester);
    await tester.pumpWidget(wrap(ParametersScreen.catalog(repo: repo)));
    await settle(tester);
    await tester.tap(find.byTooltip('Створити параметр'));
    await settle(tester);
    expect(find.text('Новий параметр'), findsOneWidget);
    expect(find.text('Колір'), findsNothing);
    expect(find.text('Одиниця виміру'), findsNothing); // «Текст» - без одиниці
    await tester.tap(find.text('Ціле число'));
    await settle(tester);
    expect(find.text('Одиниця виміру'), findsOneWidget);
    // кнопки прикріплені до низу екрана
    expect(tester.getRect(find.widgetWithText(PillButton, 'Зберегти')).bottom, greaterThan(915 - 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('«Застосувати до»: лише такі самі вулики (той самий клас)', (tester) async {
    await phone(tester);
    final (hive, lezhak2, vulyk) = (await tester.runAsync(() async {
      final aid = await repo.addApiary('П');
      final g1 = await repo.addGroup(aid, {'0,0': 'hive'}, 0, 0, groupLabel: 'Лежак 1');
      final g2 = await repo.addGroup(aid, {'0,0': 'hive'}, 3, 0, groupLabel: 'Лежак 2');
      final g3 = await repo.addGroup(aid, {'0,0': 'hive'}, 6, 0, groupLabel: 'Вулик 1');
      final h = (await repo.getGroupElements(g1)).first;
      return (h, g2, g3);
    }))!;
    final p = (await tester.runAsync(() => repo.addParameter('Сила')))!;
    await tester.pumpWidget(wrap(ParametersScreen.forElement(repo: repo, element: hive)));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('loose-folder')));
    await settle(tester);
    await tester.tap(find.descendant(
        of: find.widgetWithText(ParamRow, 'Сила'), matching: find.byType(Switch)));
    await settle(tester);
    expect(find.text('Усі «Лежак»'), findsOneWidget);
    await tester.tap(find.text('Усі «Лежак»'));
    await settle(tester);
    await tester.tap(backArrow().first);
    await settle(tester);
    final a = (await tester.runAsync(() => repo.attachedParameterIds(EntityRef.group(lezhak2), elType: 'hive')))!;
    final b = (await tester.runAsync(() => repo.attachedParameterIds(EntityRef.group(vulyk), elType: 'hive')))!;
    expect(a, contains(p));
    expect(b, isNot(contains(p)));
  });

  testWidgets('параметри - один екран: «Застосувати до» вгорі, групи розділами', (tester) async {
    await phone(tester);
    final hive = (await tester.runAsync(() async {
      final aid = await repo.addApiary('П');
      final g = await repo.addGroup(aid, {'0,0': 'hive'}, 0, 0, groupLabel: 'Вулик 1');
      return (await repo.getGroupElements(g)).first;
    }))!;
    await tester.pumpWidget(wrap(ParametersScreen.forElement(repo: repo, element: hive)));
    await settle(tester);
    expect(find.byType(TabSwipe), findsNothing);
    expect(find.text('+ Група'), findsNothing); // нова група - лише перетягуванням чи вибором групи
    expect(find.text('Без групи'), findsNothing); // «Без групи» - папка в куті, не розділ
    expect(find.byKey(const ValueKey('loose-folder')), findsOneWidget);
    expect(find.text('Загальне'), findsOneWidget); // закріплена група
    expect(tester.getTopLeft(find.byType(ApplyScopeSwitch)).dy,
        lessThan(tester.getTopLeft(find.text('Загальне')).dy));
    // у «Загальному» - обов'язкові параметри із замочком; розділ згортається й розгортається
    expect(find.byType(ParamRow), findsWidgets);
    expect(find.byIcon(TablerIcons.lock), findsWidgets);
    await tester.tap(find.text('Загальне'));
    await settle(tester);
    expect(find.byType(ParamRow), findsNothing);
    await tester.tap(find.text('Загальне'));
    await settle(tester);
    expect(find.byType(ParamRow), findsWidgets);
    // папка в куті відкриває вікно «Без групи»
    await tester.tap(find.byKey(const ValueKey('loose-folder')));
    await settle(tester);
    expect(find.byKey(const ValueKey('loose-panel')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
