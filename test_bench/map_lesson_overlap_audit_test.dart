import 'dart:io';
import 'dart:ui' as ui;

import 'package:apiary/data/database.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/parameters_screen.dart' show ParamRow;
import 'package:apiary/screens/tutorial_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/ui/common.dart';
import 'package:apiary/ui/first_hints.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Аудит уроків на карті («Групи показників», «Шаблони», «Базові поняття» з вибором
/// матки): на кожному кроці - знімок і чи не лежить картка уроку на підсвіченому
/// (медовий ободок, «вікно» в затемненні). SCALE - розмір шрифту, SHOTS_OUT - знімки.
/// Підсумок - рядки `OVERLAP` у консолі.
void main() {
  late Repository repo;
  final out = Platform.environment['SHOTS_OUT'] ?? '${Directory.systemTemp.path}/map_lesson_audit';
  Directory(out).createSync(recursive: true);
  final sdk = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final pubCache = Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache';
  final scale = double.tryParse(Platform.environment['SCALE'] ?? '') ?? 1.0;
  // розмір телефона (W×H, dp): типово 412×915
  final phoneW = double.tryParse(Platform.environment['W'] ?? '') ?? 412;
  final phoneH = double.tryParse(Platform.environment['H'] ?? '') ?? 915;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
    Hints.enabled = false;
    WhatsNewScreen.enabled = false;
    HomeScreen.mapBackdrop = false;
    HomeScreen.autoIntro = false;
    Future<ByteData> bytes(String p) async => ByteData.sublistView(File(p).readAsBytesSync());
    final roboto = FontLoader('Roboto');
    for (final w in ['Regular', 'Medium', 'Bold', 'Black']) {
      roboto.addFont(bytes('$sdk/Roboto-$w.ttf'));
    }
    await roboto.load();
    final tablerDir = Directory('$pubCache/hosted/pub.dev').listSync().whereType<Directory>()
        .firstWhere((d) => d.path.contains('flutter_tabler_icons-'));
    final tabler = FontLoader('packages/flutter_tabler_icons/tabler-icons')
      ..addFont(bytes('${tablerDir.path}/assets/fonts/tabler-icons.ttf'));
    await tabler.load();
  });

  setUp(() async {
    final db = await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
    repo = Repository(db);
    await repo.init();
  });
  tearDown(() async => repo.db.close());

  Future<void> settle(WidgetTester tester, [int n = 6]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<Repository> sandbox() async {
    final r = Repository(await AppDatabase.openSandbox(databaseFactoryFfiNoIsolate));
    await r.prepareLikeFreshInstall();
    return r;
  }

  final root = GlobalKey();
  var shot = 0;

  /// Знімок і перевірка: картка уроку на підсвіченому?
  Future<void> snap(WidgetTester tester, String lesson, String step) async {
    final n = (shot++).toString().padLeft(2, '0');
    await tester.runAsync(() async {
      final b = root.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 1);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/${scale}_${lesson}_$n.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
    final cards = find.byKey(const ValueKey('lesson-bubble'));
    final lit = <Rect>[
      for (final e in find.byType(HoneyRing).evaluate())
        if ((e.widget as HoneyRing).on && e.renderObject is RenderBox && (e.renderObject! as RenderBox).hasSize)
          MatrixUtils.transformRect((e.renderObject! as RenderBox).getTransformTo(null),
              Offset.zero & (e.renderObject! as RenderBox).size),
    ];
    final card = cards.evaluate().isEmpty ? null : tester.getRect(cards.last);
    final hits = [
      for (final r in lit)
        if (card != null && r.overlaps(card.deflate(2))) '${r.top.round()}-${r.bottom.round()}'
    ];
    // ignore: avoid_print
    print('OVERLAP\t$scale\t$lesson\t$n\t$step\tcard ${card?.top.round()}-${card?.bottom.round()}'
        '\tlit ${lit.map((r) => '${r.top.round()}-${r.bottom.round()}').join(',')}'
        '\t${hits.isEmpty ? 'ok' : 'HIT ${hits.join(',')}'}');
  }

  Future<void> openTutorial(WidgetTester tester) async {
    // розмір вікна - через view (його бачить і MediaQuery), а не setSurfaceSize
    tester.view.physicalSize = Size(phoneW * 3, phoneH * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    AppTextScale.value.value = scale;
    final theme = buildAppTheme();
    await tester.pumpWidget(RepaintBoundary(
        key: root,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            builder: (_, child) => AppTextScale.apply(child!),
            theme: theme.copyWith(
                textTheme: theme.textTheme.apply(fontFamily: 'Roboto'),
                dialogTheme: theme.dialogTheme
                    .copyWith(titleTextStyle: theme.dialogTheme.titleTextStyle?.copyWith(fontFamily: 'Roboto'))),
            home: TutorialScreen(realRepo: repo, openSandbox: sandbox))));
    await settle(tester);
  }

  Future<void> startLesson(WidgetTester tester, String title) async {
    for (final sec in ['rounds', 'settings', 'modules']) {
      if (find.text(title).evaluate().isNotEmpty) break;
      final header = find.descendant(of: find.byKey(ValueKey('lessons-section-$sec')), matching: find.byType(InkWell));
      await tester.ensureVisible(header.first);
      await settle(tester, 2);
      await tester.tap(header.first);
      await settle(tester, 2);
    }
    await tester.ensureVisible(find.text(title).last);
    await settle(tester, 2);
    await tester.tap(find.text(title).last);
    await settle(tester, 12);
  }

  Future<void> tap(WidgetTester tester, Finder f, [int n = 6]) async {
    if (f.evaluate().isEmpty) throw StateError('немає: $f');
    await tester.ensureVisible(f.last);
    await tester.pump();
    await tester.tap(f.last, warnIfMissed: false);
    await settle(tester, n);
  }


  testWidgets('Групи показників - шрифт $scale', (tester) async {
    const l = 'params';
    await openTutorial(tester);
    await startLesson(tester, 'Групи показників');
    await snap(tester, l, 'вулик');
    final glow = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('lesson-pick-glow-'));
    await tester.tapAt(tester.getCenter(glow.first));
    await settle(tester, 10);
    await snap(tester, l, 'картка вулика');
    await tap(tester, find.widgetWithText(PillButton, 'Додати параметри'), 10);
    await snap(tester, l, 'параметри вулика');
    await tap(tester, find.byTooltip('Створити параметр'));
    await snap(tester, l, 'форма: пояснення');
    await tap(tester, find.text('Далі'));
    await snap(tester, l, 'форма: заповнити');
    await tester.enterText(find.byType(TextField).first, 'Сила сім\'ї');
    await settle(tester);
    await tap(tester, find.text('Текст'));
    await snap(tester, l, 'форма: зберегти');
    await tap(tester, find.widgetWithText(PillButton, 'Зберегти'), 10);
    await snap(tester, l, 'вже в картці');
    await tap(tester, find.text('Далі'), 10);
    await snap(tester, l, '+ Група');
    await tap(tester, find.text('+ Група'));
    await snap(tester, l, 'назва групи');
    await tester.enterText(find.byType(TextField).first, 'Огляд');
    await tap(tester, find.widgetWithText(PillButton, 'Зберегти'), 10);
    await snap(tester, l, 'Періодичність обходу');
    // перетягування за ручку: папки, потримати над «Огляд», відпустити
    final drag = await tester.startGesture(tester.getCenter(find.descendant(
        of: find.widgetWithText(ParamRow, 'Періодичність обходу'), matching: find.byIcon(TablerIcons.grip_vertical))));
    await tester.pump();
    await drag.moveBy(const Offset(0, 12));
    await tester.pump(const Duration(milliseconds: 300));
    await snap(tester, l, 'папки');
    final ogl = find.ancestor(of: find.text('Огляд'), matching: find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('drop-'))).first;
    await drag.moveTo(tester.getCenter(ogl));
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump();
    await snap(tester, l, 'папка розкрита');
    await drag.up();
    await tester.pump(const Duration(milliseconds: 600));
    await snap(tester, l, 'Застосувати до');
    await tap(tester, find.text('Далі'), 8);
    await snap(tester, l, 'вимкнути зайве');
    await tap(tester, find.descendant(of: find.widgetWithText(ParamRow, 'Сила сім\'ї'), matching: find.byType(Switch)));
    await snap(tester, l, 'назад до вулика');
    await tap(tester, find.byWidgetPredicate((w) => w is CircleIconButton && w.icon == 'back_arrow'), 10);
    await snap(tester, l, 'фінал');
    tester.takeException();
  });

  testWidgets('Шаблони - шрифт $scale', (tester) async {
    const l = 'templates';
    await openTutorial(tester);
    await startLesson(tester, 'Шаблони');
    await snap(tester, l, 'старт');
    await tap(tester, find.text('Далі'));
    await snap(tester, l, 'меню');
    await tap(tester, find.text('Далі'), 10);
    await snap(tester, l, 'усі шаблони');
    await tap(tester, find.text('Далі'));
    await snap(tester, l, 'створити');
    await tap(tester, find.text('Створити шаблон'), 10);
    await snap(tester, l, 'редактор');
    await tap(tester, find.byTooltip('Додати'));
    await snap(tester, l, 'свайпни картку');
    await tester.drag(find.byType(PageView), const Offset(-250, 0));
    await settle(tester, 8);
    await snap(tester, l, 'обери перешкоду');
    await tap(tester, find.byTooltip(AppIcons.obstacleVariants.first.$2));
    await snap(tester, l, 'постав плитку');
    tester.takeException();
  });

  testWidgets('Базові поняття (матка) - шрифт $scale', (tester) async {
    const l = 'basics';
    await openTutorial(tester);
    await tap(tester, find.text('Базові поняття'), 10);
    await snap(tester, l, 'старт');
    await tap(tester, find.text('Додати карту'), 12);
    await snap(tester, l, 'карта');
    await tap(tester, find.byTooltip('Редагування'));
    await snap(tester, l, 'редагування');
    await tap(tester, find.byTooltip('Вулик (1×1)'));
    final grid = tester.getRect(find.byWidgetPredicate((w) => w.runtimeType.toString() == 'InfiniteGrid').first);
    final spot = grid.center - const Offset(100, 100);
    await tester.tapAt(spot);
    await settle(tester, 8);
    await snap(tester, l, 'вулик поставлено');
    final target = tester.getCenter(find.byKey(const ValueKey('lesson-target')));
    await tester.timedDragFrom(spot, target - spot, const Duration(milliseconds: 400));
    await settle(tester, 8);
    await snap(tester, l, 'перетягнуто');
    await tap(tester, find.byTooltip('Робочий режим'));
    await snap(tester, l, 'робочий режим');
    await tester.tapAt(target);
    await settle(tester, 10);
    await snap(tester, l, 'картка вулика');
    await tap(tester, find.text('Оглянути'), 8);
    await snap(tester, l, 'форма огляду');
    await tap(tester, find.byKey(const ValueKey('queen-color-Білий')));
    await snap(tester, l, 'матку обрано');
    final frames = find.byKey(const ValueKey('tile-frames'));
    if (frames.evaluate().isNotEmpty) {
      await tap(tester, find.descendant(of: frames, matching: find.byIcon(TablerIcons.plus)));
      await snap(tester, l, 'вулички');
    }
    tester.takeException();
  });
}
