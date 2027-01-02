// ignore_for_file: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:apiary/logic/app_part.dart';
import 'package:apiary/data/database.dart';
import 'package:apiary/tutorial/auto_lessons.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:apiary/data/models.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/l10n/l10n.dart';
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
import '../test/part_helper.dart';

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
    final sdk = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final pubCache = Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache';
    Future<ByteData> bytes(String p) async => ByteData.sublistView(File(p).readAsBytesSync());
    final roboto = FontLoader('Roboto');
    for (final w in ['Regular', 'Medium', 'Bold', 'Black']) {
      roboto.addFont(bytes('$sdk/Roboto-$w.ttf'));
    }
    await roboto.load();
    final tablerDir = Directory('$pubCache/hosted/pub.dev').listSync().whereType<Directory>()
        .firstWhere((d) => d.path.contains('flutter_tabler_icons-'));
    await (FontLoader('packages/flutter_tabler_icons/tabler-icons')
          ..addFont(bytes('${tablerDir.path}/assets/fonts/tabler-icons.ttf')))
        .load();
  });

  setUp(() async {
    final db = await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
    repo = Repository(db);
    await repo.init();
  });

  tearDown(() async => repo.db.close());

  final out = Platform.environment['SHOTS_OUT'] ?? '${Directory.systemTemp.path}/lesson_shots';
  Directory(out).createSync(recursive: true);
  final scale = double.tryParse(Platform.environment['SCALE'] ?? '') ?? 1.0;
  final root = GlobalKey();
  var last = '';
  var n = 0;
  String cardText(WidgetTester tester) => [
        for (final e in find
            .descendant(of: find.byKey(const ValueKey('lesson-bubble')), matching: find.byType(RichText))
            .evaluate())
          (e.widget as RichText).text.toPlainText()
      ].where((t) => t.length > 12).join(' ');

  Future<void> snap(WidgetTester tester) async {
    if (root.currentContext == null) return;
    final t = cardText(tester);
    if (t.isEmpty || t == last) return;
    last = t;
    n++;
    final name = tester.testDescription.replaceAll(RegExp(r'^урок «|».*$'), '');
    await tester.runAsync(() async {
      final b = root.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 1);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/${scale}_${name}_${n.toString().padLeft(2, '0')}.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
    // ignore: avoid_print
    final bubble = find.byKey(const ValueKey('lesson-bubble'));
    final bottom = bubble.evaluate().isEmpty ? null : tester.getRect(bubble.last).bottom.round();
    print('SHOT\t$name\t$n\tbottom $bottom\t$t');
  }

  Future<void> settle(WidgetTester tester, [int n = 5]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      // довгі кроки - з переходами між екранами (анімація до ~0,8 с)
      await tester.pump(Duration(milliseconds: n >= 8 ? 200 : 50));
    }
    await snap(tester);
  }

  setUp(() {
    last = '';
    n = 0;
  });

  Widget wrap(Widget child) => RepaintBoundary(
      key: root,
      child: MaterialApp(
          debugShowCheckedModeBanner: false,
          builder: (_, c) {
            AppTextScale.value.value = scale;
            return AppTextScale.apply(c!);
          },
          theme: buildAppTheme().copyWith(textTheme: buildAppTheme().textTheme.apply(fontFamily: 'Roboto')),
          home: child));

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

  /// «Навчання» показує уроки своєї частини: перейти в ту, де є плитка [title].
  Future<void> openSectionWith(WidgetTester tester, String title) async {
    AppParts.current.value = partOfLesson(title);
    await settle(tester, 2);
    if (find.text(title).evaluate().isEmpty) {
      await tester.scrollUntilVisible(find.text(title), 120, scrollable: find.byType(Scrollable).first);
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

  testWidgets('урок «Базові поняття»',
      (tester) async {
    await phone(tester);
    await LessonExitHint.load(repo);
    await tester.pumpWidget(wrap(TutorialScreen(
      realRepo: repo,
      openSandbox: () async {
        final r = Repository(await AppDatabase.openSandbox(databaseFactoryFfiNoIsolate));
        await r.prepareLikeFreshInstall();
        return r;
      },
    )));
    await settle(tester);
    await tester.tap(find.text('Базові поняття'));
    await settle(tester);
    await settle(tester);
    await tester.tap(find.byTooltip('Додати карту'));
    for (var i = 0; i < 4; i++) {
      await settle(tester);
    }
    await tester.tap(find.byTooltip('Редагування'));
    await settle(tester);
    await tester.tap(find.byTooltip('Вулик (1×1)'));
    await settle(tester);
    final spot = tester.getCenter(find.byType(InfiniteGrid)) - const Offset(150, 150);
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
    // картка вулика: одна хмарка, одразу «Оглянути»
    expect(find.textContaining('Це картка вулика'), findsOneWidget);
    await tester.tap(find.text('Оглянути'));
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    // огляд плитками: дата вже «Сьогодні», матка - плиткою, вулички - «+»
    expect(find.textContaining('Огляд - це 30 секунд'), findsOneWidget);
    expect(find.byKey(const ValueKey('tile-date')), findsOneWidget);
    // періодичності у формі немає (як і в справжньому огляді)
    expect(find.text('Періодичність обходу (днів)'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('queen-color-Білий')));
    await settle(tester);
    final frames = find.byKey(const ValueKey('tile-frames'));
    if (frames.evaluate().isNotEmpty) {
      // окремий короткий крок: вулички
      expect(find.textContaining('скільки вуличок'), findsOneWidget);
      for (var i = 0; i < 8; i++) {
        await tester.tap(find.descendant(of: frames, matching: find.byIcon(TablerIcons.plus)));
        await tester.pump();
      }
      await settle(tester);
    }
    expect(find.textContaining('Я нагадаю'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('fill-form')), matching: find.text('Без змін')),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fill-save-inspection')));
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    // крок про параметри: «Пізніше» - далі основа
    expect(find.textContaining('Не вистачає параметрів'), findsOneWidget);
    await tester.tap(find.text('Пізніше'));
    await settle(tester);
    // базові поняття пройдено - спершу «основа Vulyk», без вибору пігулок
    expect(find.textContaining('Синя пігулка'), findsNothing);
    expect(find.textContaining('основа Vulyk'), findsOneWidget);
    // основа - кінець уроку: лише «Завершити», без «Далі»
    expect(find.text('Далі'), findsNothing);
    await tester.tap(find.text('Завершити'));
    await settle(tester, 5);
  });

  testWidgets('навчання: уроки лише своєї частини й спільні', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    Finder inSection(String sec, String text) => find.descendant(
        of: find.byKey(ValueKey('lessons-section-$sec'), skipOffstage: false),
        matching: find.text(text, skipOffstage: false));
    Future<void> check(AppPart p, String sec, List<String> own, List<String> not) async {
      AppParts.current.value = p;
      await settle(tester, 2);
      for (final t in own) {
        expect(inSection(sec, t), findsWidgets, reason: '$p: $t');
      }
      for (final t in not) {
        expect(find.text(t, skipOffstage: false), findsNothing, reason: '$p: $t');
      }
      await tester.scrollUntilVisible(find.byKey(const ValueKey('lessons-section-common')), 120,
          scrollable: find.byType(Scrollable).first);
      for (final t in ['Налаштування', 'Зворотний зв\'язок']) {
        expect(inSection('common', t), findsOneWidget, reason: '$p: $t');
      }
    }

    await check(AppPart.rounds, 'rounds', ['Базові поняття', 'Мої пасіки', 'Групи показників', 'Шаблони', 'QR-код'],
        ['Склад', 'Фінанси', 'Статистика']);
    await check(AppPart.stock, 'stock', ['Склад'], ['Базові поняття', 'Фінанси', 'QR-код']);
    await check(AppPart.fin, 'fin', ['Фінанси', 'Статистика'], ['Базові поняття', 'Склад', 'Шаблони']);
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

  testWidgets('урок «Склад»: нова позиція, списання, переоблік', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    await startGuided(tester, 'Склад');
    expect(find.byType(StockScreen), findsOneWidget);
    expect(find.textContaining('Тут усе твоє добро'), findsOneWidget, reason: said(tester));
    expect(find.text('Апістан'), findsOneWidget); // приклад у пісочниці
    expect(find.text('Час докупити'), findsOneWidget);
    // поза підсвіченим - нічого (завіса): «Переоблік» не відкривається
    await tester.tap(find.text('Переоблік'), warnIfMissed: false);
    await settle(tester);
    expect(find.text('Списком'), findsNothing);
    await next(tester);
    expect(find.textContaining('дійшов до мінімуму'), findsOneWidget, reason: said(tester));
    await next(tester);
    expect(find.textContaining('Купив щось нове'), findsOneWidget, reason: said(tester));
    await tester.tap(find.byTooltip('Додати номенклатуру'));
    await settle(tester, 8);
    expect(find.textContaining('одиницю'), findsOneWidget, reason: said(tester));
    // «Скасувати» - не глухий кут: урок повертається на «+ Номенклатура»
    await tester.tap(find.text('Скасувати'));
    for (var i = 0; i < 4; i++) {
      await settle(tester, 8);
    }
    expect(find.textContaining('Купив щось нове'), findsOneWidget, reason: said(tester));
    await tester.tap(find.byTooltip('Додати номенклатуру'));
    await settle(tester, 8);
    expect(find.textContaining('одиницю'), findsOneWidget, reason: said(tester));
    await tester.enterText(find.byType(TextField).first, 'Вощина');
    await tester.tap(find.text('кг').last);
    await settle(tester);
    await tester.tap(find.text('Зберегти'));
    await settle(tester, 8);
    expect(find.text('Вощина'), findsOneWidget);
    expect(find.textContaining('Позиція на складі'), findsOneWidget, reason: said(tester));
    await next(tester);
    expect(find.textContaining('Пішли ліки'), findsOneWidget, reason: said(tester));
    await tester.tap(find.widgetWithText(PillButton, 'Списати').first);
    await settle(tester, 8);
    expect(step(tester), 6, reason: said(tester));
    await tester.enterText(find.byType(TextField).first, '2');
    await tester.tap(find.widgetWithText(PillButton, 'Списати').last);
    await settle(tester, 8);
    expect(find.textContaining('Списано!'), findsOneWidget, reason: said(tester));
    await next(tester);
    expect(find.textContaining('Докупив?'), findsOneWidget, reason: said(tester));
    await next(tester);
    await tester.tap(find.text('Переоблік'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('stock-view-list')));
    await settle(tester);
    expect(find.text('Зберегти переоблік'), findsOneWidget);
    expect(find.textContaining('Впиши, скільки є'), findsOneWidget, reason: said(tester));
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

  testWidgets('урок «Фінанси»: нова витрата - і назад до кільця', (tester) async {
    await phone(tester);
    await openTutorial(tester);
    await startGuided(tester, 'Фінанси');
    expect(find.byType(FinanceScreen), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await next(tester);
    }
    expect(step(tester), 5, reason: said(tester));
    await tester.tap(find.byTooltip('Нова операція'));
    await settle(tester, 8);
    // на екрані нової операції: камера вгорі праворуч
    expect(step(tester), 6, reason: said(tester));
    expect(find.textContaining('вгорі - суму'), findsOneWidget, reason: said(tester));
    expect(TourTarget.rectOf('fin-add-scan'), isNotNull, reason: 'ціль кроку - на екрані');
    await next(tester);
    // далі - заповнити форму: усе на одному екрані
    expect(step(tester), 7, reason: said(tester));
    expect(find.textContaining('обери категорію'), findsOneWidget, reason: said(tester));
    // повернулись без запису - урок іде далі, щойно знову видно кільце
    await tester.tap(backArrow());
    await settle(tester, 8);
    final leave = find.text('Вийти');
    if (leave.evaluate().isNotEmpty) {
      await tester.tap(leave);
      await settle(tester, 8);
    }
    expect(step(tester), 8, reason: said(tester));
    expect(find.textContaining('одразу зйомка чека'), findsOneWidget, reason: said(tester));
    await next(tester);
    await next(tester);
    await tester.tap(find.text('Завершити'));
    await settle(tester, 8);
    expect(find.byType(GuideHost), findsNothing);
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
    expect(find.textContaining('Спершу - назва'), findsOneWidget, reason: said(tester));
    await tester.tap(find.text('Далі'));
    await settle(tester);
    expect(find.textContaining('Спершу - назва'), findsOneWidget, reason: said(tester));
    expect(find.text(tr.paramNeedName), findsOneWidget, reason: said(tester));
    // «Скасувати» закриває форму - урок на крок назад («Створити параметр»)
    await tester.tap(find.text('Скасувати'));
    await settle(tester);
    expect(find.textContaining('Це редактор параметрів'), findsOneWidget, reason: said(tester));
    await tester.tap(create);
    await settle(tester);
    expect(find.textContaining('Спершу - назва'), findsOneWidget, reason: said(tester));
    await tester.enterText(find.byType(TextField).first, 'Сила сім\'ї');
    await settle(tester);
    // назву вписано, але крок той самий, доки не «Далі» (картка не стрибає після першої літери)
    expect(find.textContaining('Спершу - назва'), findsOneWidget, reason: said(tester));
    await tester.tap(find.text('Далі'));
    await settle(tester);
    // 5. етап «тип даних»
    expect(find.textContaining('Тепер обери'), findsOneWidget, reason: said(tester));
    await tester.ensureVisible(find.text('Текст'));
    await tester.tap(find.text('Текст'));
    await settle(tester);
    // 6. «Не забудь зберегти»
    expect(find.textContaining('Не забудь'), findsOneWidget, reason: said(tester));
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester, 8);

    // 7. параметр уже в картці - «Далі»
    expect(find.textContaining('вже в картці вулика'), findsOneWidget, reason: said(tester));
    expect(find.textContaining('«Сила сім\'ї»'), findsOneWidget, reason: said(tester));
    expect(find.text('Конструктор'), findsNothing); // вкладок більше немає
    await tester.tap(find.text('Далі'));
    await settle(tester);

    // 8. нова група
    expect(find.textContaining('який безлад'), findsOneWidget, reason: said(tester));
    await tester.pump(const Duration(milliseconds: 600)); // список доїхав до «+ Група»
    await settle(tester);
    await tester.tap(find.text('+ Група'));
    await settle(tester);
    // 9. назва - лише «Обходи»
    expect(find.textContaining('Назви її'), findsOneWidget, reason: said(tester));
    await tester.enterText(find.byType(TextField).first, 'Огляд');
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester);
    expect(find.textContaining('Назви групу «Обходи»'), findsOneWidget, reason: said(tester));
    await tester.enterText(find.byType(TextField).first, 'Обходи');
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester, 8);

    // 10. тап по «Періодичності обходу» - вікно дій
    expect(find.textContaining('Натисни на параметр «Дата останнього обходу»'), findsOneWidget, reason: said(tester));
    final visitRow = find.widgetWithText(ParamRow, 'Дата останнього обходу');
    expect(ringOn(tester, find.descendant(of: visitRow, matching: find.byType(InkWell)).first), isTrue);
    // інший рядок - нічого не відкриває (завіса)
    await tester.tap(find.widgetWithText(ParamRow, 'Сила сім\'ї'), warnIfMissed: false);
    await settle(tester);
    expect(find.text('Перенести в групу'), findsNothing);
    await tester.tap(visitRow);
    await settle(tester);
    // 11. «Перенести в групу»; вікно закрили - знову крок 10
    expect(find.textContaining('Обери «Перенести в групу»'), findsOneWidget, reason: said(tester));
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.textContaining('Натисни на параметр «Дата останнього обходу»'), findsOneWidget, reason: said(tester));
    await tester.tap(visitRow);
    await settle(tester);
    await tester.tap(find.text('Перенести в групу'));
    await settle(tester);
    // 12. обрати «Обходи»
    expect(find.textContaining('обери групу «Обходи»'), findsOneWidget, reason: said(tester));
    await tester.tap(find.byKey(const ValueKey('move-visits')));
    await settle(tester, 4);
    final groups = (await tester.runAsync(() => repo.paramGroups()))!;
    expect(groups, isEmpty); // справжні дані не чіпаємо - усе в пісочниці

    // 13. «Застосувати до» - з «Продовжити»
    expect(find.textContaining('За потреби можна застосувати'), findsOneWidget, reason: said(tester));
    expect(find.byType(ApplyScopeSwitch), findsOneWidget, reason: said(tester));
    await tester.tap(find.text('Далі'));
    await settle(tester);

    // 14. вимкнути зайве - свій параметр
    expect(find.textContaining('Вимкни все зайве'), findsOneWidget, reason: said(tester));
    await tester.pump(const Duration(milliseconds: 500)); // список доїхав до параметра
    final check = find.descendant(
        of: find.widgetWithText(ParamRow, 'Сила сім\'ї'), matching: find.byType(Switch));
    expect(ringOn(tester, check), isTrue);
    await tester.tap(check);
    await settle(tester);

    // 15. назад до вулика
    expect(find.textContaining('Повернімось до'), findsOneWidget, reason: said(tester));
    await tester.tap(backArrow().first);
    await settle(tester, 10);

    // 16. таблиця на панелі - з групою «Обходи»; «Завершити»
    expect(find.byType(ParametersScreen), findsNothing, reason: said(tester));
    expect(find.textContaining('вона ідеальна'), findsOneWidget, reason: said(tester));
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
    // одразу «Таблиця параметрів» вулика уроку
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
    await tester.tap(backArrow().first);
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
    // налаштування - у меню ☰ (в уроці меню немає): пасічник відкриває їх сам
    expect(find.textContaining('(меню ☰)'), findsOneWidget, reason: said(tester));
    expect(find.byTooltip('Налаштування'), findsNothing);
    await tester.tap(find.text('Далі'));
    await settle(tester, 8);

    expect(find.byType(SettingsScreen), findsOneWidget, reason: said(tester));
    expect(find.text('Характеристики'), findsNothing);
    expect(find.textContaining('загальні налаштування застосунку'), findsOneWidget, reason: said(tester));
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
    expect(find.textContaining('«Скеля»'), findsOneWidget, reason: said(tester));
    await tester.tap(find.text('Завершити'));
    await settle(tester, 8);
    await tester.tap(find.widgetWithText(PillButton, 'Так'));
    await settle(tester, 8);
    expect(find.byType(SettingsScreen), findsNothing, reason: said(tester));
    final real = (await tester.runAsync(() => repo.listTemplates()))!;
    final t = real.where((t) => t.name == 'Скеля').single;
    expect(t.cells.length, 4);
    expect(await tester.runAsync(() => repo.getMeta('lesson_templates')), isNull);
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
    await tester.tap(find.text('Далі'));
    await settle(tester);
    // «Зберегти» форми видно (не під пасічником)
    final save = find.widgetWithText(PillButton, 'Зберегти').last;
    expect(tester.getRect(save).bottom, lessThan(640 - 200));
    await tester.enterText(find.byType(TextField).first, 'Сила');
    await tester.tap(find.text('Текст'));
    await settle(tester);
    await tester.tap(save);
    await settle(tester, 8);
    await tester.tap(find.text('Конструктор'));
    await settle(tester);
    await tester.tap(find.text('+ Група'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'Обходи');
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester, 8);
    expect(find.textContaining('до нової групи'), findsOneWidget, reason: said(tester));
    // параметр унизу, група вгорі: тягнемо до верхнього краю - список сам гортається
    final scroll = find
        .descendant(of: find.byType(ParametersScreen), matching: find.byType(Scrollable))
        .first;
    final chip = find.descendant(
        of: find.byType(LongPressDraggable<String>), matching: find.textContaining('Мітка матки'));
    // список будується ліниво: на малому екрані параметр може бути ще не збудований
    await tester.dragUntilVisible(chip, scroll, const Offset(0, -80));
    await tester.ensureVisible(chip.first);
    await settle(tester, 2);
    final before = tester.state<ScrollableState>(scroll).position.pixels;
    if (before > 0) {
      final top = tester.getRect(scroll).top;
      final d = await tester.startGesture(tester.getCenter(chip.first));
      await tester.pump(const Duration(milliseconds: 400));
      await d.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 16));
      await d.moveTo(Offset(tester.getCenter(scroll).dx, top + 6));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final after = tester.state<ScrollableState>(scroll).position.pixels;
      await d.up();
      await settle(tester);
      expect(after, lessThan(before));
    }
    expect(tester.takeException(), isNull);
    await tester.binding.handlePopRoute();
    await settle(tester, 8);

    await startLesson(tester, 'Шаблони');
    await tester.tap(find.text('Далі'));
    await settle(tester);
    await tester.tap(find.text('Далі')); // пасічник відкриває «Налаштування»
    await settle(tester, 8);
    await tester.tap(find.text('Далі'));
    await settle(tester);
    await tester.tap(find.byTooltip('Створити шаблон'));
    await settle(tester, 8);
    await tester.tap(find.byTooltip('Додати'));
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

  testWidgets('таблиця параметрів: тап по назві - перейменувати, поки немає записів', (tester) async {
    await phone(tester);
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
    await tester.tap(find.text('Вага'));
    await settle(tester);
    expect(find.text('Не можна перейменувати'), findsOneWidget);
    await tester.tap(find.text('Гаразд'));
    await settle(tester);
    await tester.tap(find.text('Настрій'));
    await settle(tester);
    expect(find.text('Редагувати параметр'), findsOneWidget);
    expect(find.text('Видалити параметр'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Настрій бджіл');
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester);
    expect(find.text('Настрій бджіл'), findsOneWidget);
    expect((await tester.runAsync(() => repo.getParameter(free)))!.name, 'Настрій бджіл');
    expect((await tester.runAsync(() => repo.getParameter(used)))!.name, 'Вага');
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
    await tester.tap(find.descendant(
        of: find.widgetWithText(ListCard, 'Сила'), matching: find.byType(CheckToggle)));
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

  testWidgets('вкладки свайпом: «Список» ↔ «Конструктор»', (tester) async {
    await phone(tester);
    final hive = (await tester.runAsync(() async {
      final aid = await repo.addApiary('П');
      final g = await repo.addGroup(aid, {'0,0': 'hive'}, 0, 0, groupLabel: 'Вулик 1');
      return (await repo.getGroupElements(g)).first;
    }))!;
    await tester.pumpWidget(wrap(ParametersScreen.forElement(repo: repo, element: hive)));
    await settle(tester);
    expect(find.text('+ Група'), findsNothing);
    await tester.fling(find.byType(TabSwipe), const Offset(-300, 0), 1200);
    await settle(tester);
    expect(find.text('+ Група'), findsOneWidget);
    await tester.fling(find.byType(TabSwipe), const Offset(300, 0), 1200);
    await settle(tester);
    expect(find.text('+ Група'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
