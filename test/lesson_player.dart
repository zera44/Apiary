import 'package:apiary/data/database.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/screens/map_screen.dart';
import 'package:apiary/screens/tutorial_screen.dart';
import 'package:apiary/tutorial/guided.dart';
import 'package:apiary/tutorial/lesson.dart';
import 'package:apiary/ui/common.dart';
import 'package:apiary/ui/grid_view.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Людина, яка робить рівно те, що каже картка уроку: «Далі», ціль в ободку, текст у лапках - у поле.
class LessonPlayer {
  final WidgetTester tester;
  final Repository real;
  LessonPlayer(this.tester, this.real);

  /// Пісочниця поточного уроку.
  late Repository box;

  /// Клавіатура телефона (логічні пікселі); 0 - не показувати.
  double keyboard = 0;

  /// Клітинка, куди торкнулись востаннє.
  (int, int)? _last;

  static const home = ValueKey('home-under-lesson');

  /// Застосунок, під яким лежить звичайний екран, і урок [id] поверх нього.
  Future<void> open(String id, {Size size = const Size(360, 800), EdgeInsets pad = const EdgeInsets.only(top: 37, bottom: 44), double? scale, ThemeData? theme, Key? shots}) async {
    const ratio = 2.0;
    tester.view.devicePixelRatio = ratio;
    tester.view.physicalSize = size * ratio;
    final p = FakeViewPadding(top: pad.top * ratio, bottom: pad.bottom * ratio);
    tester.view.padding = p;
    tester.view.viewPadding = p;
    addTearDown(tester.view.reset);
    AppTextScale.value.value = scale ?? AppTextScale.levels.last;
    addTearDown(() => AppTextScale.lessons.value = 0);
    final nav = GlobalKey<NavigatorState>();
    final app = MaterialApp(
        debugShowCheckedModeBanner: false,
        navigatorKey: nav,
        theme: theme ?? buildAppTheme(),
        builder: (_, child) => AppTextScale.apply(child!),
        home: const Scaffold(key: home, body: SizedBox.expand()));
    await tester.pumpWidget(RepaintBoundary(key: shots, child: app));
    nav.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => TutorialScreen(realRepo: real, startLessonId: id, autoStart: id == 'basics', openSandbox: () async {
              final r = Repository(await AppDatabase.openSandbox(databaseFactoryFfiNoIsolate));
              await r.prepareLikeFreshInstall();
              return box = r;
            })));
    await settle(14);
  }

  Future<void> settle([int n = 6]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 12)));
      await tester.pump(const Duration(milliseconds: 170));
      final kb = keyboard > 0 && tester.testTextInput.isVisible ? keyboard * tester.view.devicePixelRatio : 0.0;
      if (tester.view.viewInsets.bottom != kb) tester.view.viewInsets = FakeViewPadding(bottom: kb);
    }
  }

  Finder get _card => find.byKey(const ValueKey('lesson-bubble')).hitTestable();

  /// Урок закрито: видно екран, з якого почали.
  bool get closed => find.byKey(home).hitTestable().evaluate().isNotEmpty;

  /// Що каже картка; null - картки немає (крок саме міняється чи урок закрито).
  String? get text {
    final c = find.byKey(const ValueKey('lesson-bubble'));
    if (c.evaluate().isEmpty) return null;
    final out = StringBuffer();
    void walk(Element e) {
      final r = e.renderObject;
      if (e.widget is RichText && r is RenderParagraph) {
        final t = r.text.toPlainText(includePlaceholders: false).trim();
        if (t.isNotEmpty && !const ['Далі', 'Завершити', 'Next', 'Finish'].contains(t)) out.write('$t ');
      }
      e.visitChildren(walk);
    }

    walk(c.evaluate().last);
    final t = out.toString().trim();
    return t.isEmpty ? null : t;
  }

  Finder _button(String label) => find.descendant(of: find.byKey(const ValueKey('lesson-bubble')), matching: find.text(label));

  bool get atEnd => _button(tr.finish).evaluate().isNotEmpty;

  GuideHostState? get _guide {
    final f = find.byType(GuideHost);
    return f.evaluate().isEmpty ? null : tester.state<GuideHostState>(f.last);
  }

  LessonController? get _script {
    final f = find.byType(MapScreen, skipOffstage: false);
    return f.evaluate().isEmpty ? null : tester.widget<MapScreen>(f.last).lesson;
  }

  /// Ім'я цілі кроку (екскурсії й уроки зі сценарієм); null - ціль видно лише за ободком.
  String? get target {
    final g = _guide;
    if (g != null) return g.current.target;
    final hl = _script?.cue?.highlight;
    return hl == null || hl.isEmpty ? null : hl.first;
  }

  /// Де ціль кроку на екрані.
  Rect? get targetRect {
    final name = target;
    if (name != null) {
      final r = TourTarget.rectOf(name);
      if (r != null) return r;
      final f = find.byWidgetPredicate((w) => w is LessonTarget && w.name == name);
      if (f.evaluate().isNotEmpty) return tester.getRect(f.last);
    }
    final glow = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> && RegExp('^lesson-(hive|pick)-glow-').hasMatch((w.key! as ValueKey<String>).value));
    if (glow.evaluate().isNotEmpty) return tester.getRect(glow.first);
    final lit = find.byWidgetPredicate((w) => w is HoneyRing && w.on).hitTestable();
    if (lit.evaluate().isNotEmpty) return tester.getRect(lit.last);
    final any = find.byWidgetPredicate((w) => w is HoneyRing && w.on);
    return any.evaluate().isEmpty ? null : tester.getRect(any.last);
  }

  /// Вільне місце карти чи полотна над карткою уроку.
  Offset? get _emptyPlace {
    final grids = find.byType(InfiniteGrid);
    if (grids.evaluate().isEmpty) return null;
    final g = tester.getRect(grids.last);
    final card = _card.evaluate().isEmpty ? g.bottom : tester.getRect(_card.last).top;
    return Offset(g.center.dx, g.top + (card - g.top) / 2);
  }

  /// Зробити те, про що каже картка. Повертає, що саме зроблено.
  Future<String> act() async {
    for (final label in [tr.finish, tr.nextAction]) {
      final b = _button(label);
      if (b.evaluate().isEmpty) continue;
      await tester.tap(b.last);
      await settle(14);
      return label;
    }
    final said = text ?? '';
    final r = targetRect;
    // «Введи «Картка» у поле…» чи «Впиши 500 у поле…»: що писати - одразу після дієслова
    final ask = RegExp(r'(?:Введи|Впиши|Вкажи|Enter|Type)\s+(?:[«“]([^»”]+)[»”]|(\d+))').firstMatch(said);
    final typed = ask?.group(1) ?? ask?.group(2);
    if (r != null) {
      // поле в ободку й ще не те, що просять, - вписати
      final field = find.byType(EditableText).hitTestable().evaluate().where((e) {
        final b = e.renderObject! as RenderBox;
        return r.inflate(14).contains(b.localToGlobal(b.size.center(Offset.zero)));
      }).firstOrNull;
      if (field != null) {
        final want = switch (target) { 'form-unit' => 'шт', _ => typed ?? '7' };
        final now = (field.widget as EditableText).controller.text;
        if (now != want) {
          await tester.enterText(find.byWidget(field.widget), want);
          await settle(14);
          return '✎ $want';
        }
      }
      // «−/+» у ободку: кількість із репліки
      final plus = find.byIcon(TablerIcons.plus).hitTestable();
      if (plus.evaluate().isNotEmpty && r.overlaps(tester.getRect(plus.last)) && r.width > 120) {
        await tester.tap(plus.last);
        await settle(10);
        return '+';
      }
      // велика ціль із варіантами всередині - торкнутись одного з них
      final choice = find.byWidgetPredicate((w) => w.key is ValueKey<String> && RegExp('^queen-color-').hasMatch((w.key! as ValueKey<String>).value)).hitTestable();
      if (choice.evaluate().length > 1 && r.contains(tester.getCenter(choice.at(1)))) {
        await tester.tap(choice.at(1));
        await settle(14);
        return 'колір матки';
      }
      final pick = find.byTooltip(AppIcons.obstacleVariants.first.$2).hitTestable();
      if (target == 'picker-obstacle' && pick.evaluate().isNotEmpty) {
        await tester.tap(pick.last);
        await settle(14);
        return 'перешкода';
      }
      if (target == 'picker-tabs') {
        final tab = find.text(tr.obstacles).hitTestable();
        tab.evaluate().isEmpty ? await tester.tapAt(r.center) : await tester.tap(tab.last);
      } else {
        await tester.tapAt(r.center);
      }
      await settle(14);
      return 'ціль ${target ?? r.center}';
    }
    if (target == 'square' && _last != null) {
      // «заповни квадрат»: решта клітинок 2×2 від першої плитки (у той самий бік, що й екран)
      final g = find.byType(InfiniteGrid).last;
      final c = tester.widget<InfiniteGrid>(g).controller;
      final o = tester.getTopLeft(g), size = tester.getSize(g);
      final (x, y) = _last!;
      final at = c.cellRect(x, y).center;
      final dx = at.dx > size.width / 2 ? -1 : 1, dy = at.dy > size.height / 2 ? -1 : 1;
      for (final k in [(x + dx, y), (x, y + dy), (x + dx, y + dy)]) {
        await tester.tapAt(o + c.cellRect(k.$1, k.$2).center);
        await settle(5);
      }
      await settle(10);
      return 'квадрат';
    }
    final p = _emptyPlace;
    if (p != null) {
      final g = find.byType(InfiniteGrid).last;
      _last = tester.widget<InfiniteGrid>(g).controller.screenToCell(p - tester.getTopLeft(g));
      await tester.tapAt(p);
      await settle(14);
      return 'місце $p';
    }
    return 'нічого';
  }

  Finder get backArrow => find.byKey(const ValueKey('lesson-back')).hitTestable();

  Future<void> back() async {
    await tester.tap(backArrow.last);
    await settle(16);
  }

  /// Пройти до кінця; [onStep] - на кожній новій репліці. Повертає репліки по порядку.
  Future<List<String>> play({Future<void> Function(String said)? onStep, int limit = 60, bool finish = true}) async {
    final all = <String>[];
    for (var i = 0; i < limit; i++) {
      if (closed) return all;
      final said = text;
      if (said != null && (all.isEmpty || all.last != said)) {
        all.add(said);
        await onStep?.call(said);
      }
      if (atEnd && !finish) return all;
      final did = await act();
      if (did == tr.finish) return all;
      if (!closed && text == said && did != '+') {
        await settle(12); // крок іде далі сам за мить
        if (!closed && text == said) throw TestFailure('Урок стоїть на «$said» (зроблено: $did)');
      }
    }
    throw TestFailure('Урок не закінчується: ${all.join(' | ')}');
  }
}

