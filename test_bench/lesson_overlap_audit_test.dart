import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:apiary/data/database.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/tutorial_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/tutorial/guided.dart';
import 'package:apiary/ui/common.dart';
import 'package:apiary/ui/first_hints.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Аудит: на кожному кроці уроків-екскурсій - знімок і чи не лежить картка уроку
/// чи «Завершити» на цілі кроку. SHOTS_OUT - куди класти знімки.
void main() {
  late Repository repo;
  final out = Platform.environment['SHOTS_OUT'] ?? '${Directory.systemTemp.path}/lesson_audit';
  Directory(out).createSync(recursive: true);
  final sdk = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final pubCache = Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache';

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

  Future<void> settle(WidgetTester tester, [int n = 8]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<Repository> sandbox() async {
    final r = Repository(await AppDatabase.openSandbox(databaseFactoryFfiNoIsolate));
    await r.prepareLikeFreshInstall();
    return r;
  }

  final root = GlobalKey();
  Future<void> shoot(WidgetTester tester, String file) async {
    await tester.runAsync(() async {
      final b = root.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 1);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$file.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Rect? rectOf(WidgetTester tester, Finder f) =>
      f.evaluate().isEmpty ? null : tester.getRect(f.last);

  /// Вільні кроки (форми): заповнити, як людина, щоб аудит дійшов до кінця уроку.
  Future<bool> fill(WidgetTester tester, String title, int step) async {
    Future<void> tapText(String t, {Type? type}) async {
      var f = type == null ? find.text(t) : find.widgetWithText(type, t);
      // є вікно - шукати в ньому (за вікном той самий напис може бути й на екрані)
      final inDialog = find.descendant(of: find.byType(AlertDialog), matching: f);
      if (inDialog.evaluate().isNotEmpty) f = inDialog;
      await tester.ensureVisible(f.last);
      await settle(tester, 2);
      await tester.tap(f.last, warnIfMissed: false);
      await settle(tester, 4);
    }

    switch ((title, step)) {
      case ('Склад', final int i) when const {3, 8, 12}.contains(i):
        await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)).first,
            switch (i) { 3 => 'Корпус 300-й', 8 => '5', _ => '10' });
        await settle(tester, 4);
        return true;
      case ('Склад', 4):
        await tapText('шт');
        return true;
      case ('Склад', 5 || 13):
        await tapText('Зберегти', type: PillButton);
        return true;
      case ('Склад', 9):
        await tapText('Списати', type: PillButton);
        return true;
      case ('Фінанси', final int i) when const {3, 4, 9, 14, 20}.contains(i):
        final (field, text) = switch (i) {
          3 => ('fin-account-name', 'Картка'),
          4 => ('fin-account-sum', '1000'),
          9 => ('fin-category-name', 'Вощина'),
          14 => ('fin-sum', '2000'),
          _ => ('fin-sum', '500'),
        };
        await tester.enterText(find.byKey(ValueKey(field)), text);
        await settle(tester, 4);
        return true;
      case ('Фінанси', 5 || 10):
        await tapText('Створити', type: PillButton);
        return true;
      case ('Фінанси', 18 || 24):
        await tapText('Додати', type: PillButton);
        return true;
    }
    return false;
  }

  /// Ціль уроку вилізла за верх своєї прокрутки: ободок лежав би на шапці.
  String cut(WidgetTester tester, String name, Rect target) {
    final els = find.byWidgetPredicate((w) => w is TourTarget && w.name == name).evaluate();
    if (els.isEmpty) return '';
    var sc = Scrollable.maybeOf(els.last);
    while (sc != null && sc.position.axis != Axis.vertical) {
      sc = Scrollable.maybeOf(sc.context);
    }
    final view = sc?.context.findRenderObject();
    if (view is! RenderBox || !view.attached || sc!.position.pixels <= 0) return '';
    final top = view.localToGlobal(Offset.zero).dy;
    final ring = TourTarget.shapeOf(name)!.$1;
    // CUT - ободок на шапці; PART - ціль не вміщується, видно лише частину
    return ring.top - 5 < top - 0.5 ? ' CUT' : (ring.top - target.top > 8 ? ' PART ${(ring.top - target.top).round()}' : '');
  }

  // W/H - розмір екрана, TOP/NAV - смуга стану й панель кнопок телефона
  double env(String k, double d) => double.tryParse(Platform.environment[k] ?? '') ?? d;
  final screen = Size(env('W', 412), env('H', 915));
  final scale = double.tryParse(Platform.environment['SCALE'] ?? '') ?? 1.0;
  for (final title in ['Мої пасіки', 'QR-код', 'Склад', 'Фінанси', 'Статистика', 'ШІ-помічник', 'Налаштування', 'Зворотний зв\'язок']) {
    testWidgets('аудит: $title', (tester) async {
      // розмір - через view: його бачить і MediaQuery (від нього залежить шрифт на низьких екранах)
      const ratio = 2.0;
      tester.view.devicePixelRatio = ratio;
      tester.view.physicalSize = screen * ratio;
      final pad = FakeViewPadding(top: env('TOP', 0) * ratio, bottom: env('NAV', 0) * ratio);
      tester.view.padding = pad;
      tester.view.viewPadding = pad;
      addTearDown(tester.view.reset);
      AppTextScale.value.value = scale;
      await tester.pumpWidget(RepaintBoundary(
          key: root,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              builder: (_, child) => AppTextScale.apply(child!),
              theme: buildAppTheme().copyWith(
                  textTheme: buildAppTheme().textTheme.apply(fontFamily: 'Roboto'),
                  dialogTheme: buildAppTheme().dialogTheme.copyWith(
                      titleTextStyle: (buildAppTheme().dialogTheme.titleTextStyle ?? const TextStyle())
                          .copyWith(fontFamily: 'Roboto'))),
              home: TutorialScreen(realRepo: repo, openSandbox: sandbox))));
      await settle(tester, 5);
      final secOf = {'Мої пасіки': 'rounds', 'Налаштування': 'settings', 'Зворотний зв\'язок': 'settings'};
      final sec = secOf[title] ?? 'modules';
      if (sec != 'rounds') {
        final header = find.descendant(of: find.byKey(ValueKey('lessons-section-$sec')), matching: find.byType(InkWell));
        await tester.scrollUntilVisible(find.byKey(ValueKey('lessons-section-$sec')), 120,
            scrollable: find.byType(Scrollable).first);
        await tester.ensureVisible(header.first);
        await settle(tester, 2);
        await tester.tap(header.first);
        await settle(tester, 2);
      }
      if (find.text(title).evaluate().isEmpty) {
        await tester.scrollUntilVisible(find.text(title), 120, scrollable: find.byType(Scrollable).first);
      }
      await tester.ensureVisible(find.text(title).last);
      await settle(tester, 2);
      await tester.tap(find.text(title).last);
      await settle(tester, 12);
      final slug = title.replaceAll(RegExp(r"[^A-Za-zА-Яа-яІіЇїЄєҐґ]"), '_');
      for (var k = 0; k < 40; k++) {
        if (find.byType(GuideHost).evaluate().isEmpty) break;
        final st = tester.state<GuideHostState>(find.byType(GuideHost));
        final steps = tester.widget<GuideHost>(find.byType(GuideHost)).steps;
        final i = st.step;
        final s = steps[i];
        final target = s.target == null ? null : TourTarget.rectOf(s.target!);
        final card = rectOf(tester, find.byKey(const ValueKey('lesson-bubble')));
        final fin = rectOf(tester, find.byKey(const ValueKey('lesson-finish')));
        final hitCard = target != null && card != null && target.overlaps(card);
        final hitFin = target != null && fin != null && target.overlaps(fin);
        await shoot(tester, '${scale}_${slug}_${i.toString().padLeft(2, '0')}');
        // ignore: avoid_print
        print('AUDIT\t$title\t$i\t${s.target}\t${s.tap ? 'tap' : s.free ? 'free' : 'look'}\t'
            '${hitCard ? 'CARD' : ''}${hitFin ? ' FINISH' : ''}${target != null ? cut(tester, s.target!, target) : ''}\t${target == null ? '-' : 'target ${target.top.round()}-${target.bottom.round()}'}\t'
            'card ${card?.top.round()}-${card?.bottom.round()}\t${s.text.replaceAll('\n', ' ').substring(0, s.text.length.clamp(0, 70))}');
        final next = find.descendant(of: find.byType(GuideHost), matching: find.text('Далі'));
        if (next.evaluate().isNotEmpty) {
          await tester.tap(next.last, warnIfMissed: false);
        } else if (s.tap && target != null) {
          await tester.tapAt(target.center);
        } else if (s.free && await fill(tester, title, i)) {
          // форму заповнено, як зробила б людина - урок іде далі сам
          await shoot(tester, '${scale}_${slug}_${i.toString().padLeft(2, '0')}b');
        } else if (s.free && target != null) {
          await tester.tapAt(target.center);
        } else {
          break;
        }
        await settle(tester, 14);
        if (find.byType(GuideHost).evaluate().isNotEmpty &&
            tester.state<GuideHostState>(find.byType(GuideHost)).step == i) {
          // ignore: avoid_print
          print('AUDIT\t$title\t$i\tSTUCK');
          break;
        }
      }
    });
  }
}
