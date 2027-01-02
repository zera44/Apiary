import 'dart:io';
import 'dart:math';

import 'package:apiary/data/database.dart';
import 'package:apiary/data/fin_accounts.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/main.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/tutorial_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/tutorial/guided.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test/widget_test.dart' show FakeAuth;

/// «МАВПА»: тисне навмання по всьому застосунку й уроках, як людина, що не читає підказок, - дотики, довгі
/// дотики, гортання, системне «назад», випадковий текст у полях із відкритою клавіатурою. Ловить збої
/// (BUG), виліт тексту за край (overflow) і глухі кути уроків (DEAD: крок чекає того, чого на екрані немає).
/// SEEDS, STEPS, SEED0, ONLY=app|lessons|map, W/H/TOP/NAV.
void main() {
  late Repository repo;
  int env(String k, int d) => int.tryParse(Platform.environment[k] ?? '') ?? d;
  final seeds = env('SEEDS', 6), steps = env('STEPS', 150), seed0 = env('SEED0', 1);
  final only = Platform.environment['ONLY'] ?? '';
  final screen = Size(env('W', 360).toDouble(), env('H', 800).toDouble());
  final seen = <String>{};
  final trace = Platform.environment['TRACE'] == '1';

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
    WhatsNewScreen.enabled = false;
    for (final ch in ['plugins.flutter.io/image_picker', 'plugins.flutter.io/share', 'dev.fluttercommunity.plus/share']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
    }
    HomeScreen.autoIntro = false;
    ApiaryApp.listenLinks = false;
    final flutter = Platform.environment['FLUTTER_ROOT'] ??
        File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
    final sdk = '$flutter/bin/cache/artifacts/material_fonts';
    Future<ByteData> bytes(String p) async => ByteData.view(File(p).readAsBytesSync().buffer);
    final roboto = FontLoader('Roboto');
    for (final w in ['Regular', 'Medium', 'Bold', 'Black']) {
      roboto.addFont(bytes('$sdk/Roboto-$w.ttf'));
    }
    await roboto.load();
  });

  setUp(() async {
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.prepareLikeFreshInstall();
  });
  // запис, що завис у закритому тесті, тримав би базу й усі наступні тести
  tearDown(() => repo.db.close().timeout(const Duration(seconds: 5), onTimeout: () {}));

  Future<void> seedData() async {
    final a = await repo.addApiary('Біля хати');
    await repo.addApiary('Лісова');
    for (var i = 0; i < 5; i++) {
      await repo.addElement(a, i % 3, i ~/ 3, label: 'Вулик ${i + 1}');
    }
    for (final n in ['Цукор', 'Апістан', 'Рамки', 'Вощина', 'Банки скляні з кришками', 'Мед соняшниковий']) {
      await repo.receiveStock(await repo.addStockItem(n, n == 'Цукор' ? 'кг' : 'шт'), 20, total: 400);
    }
    final exp = await repo.listFinCategories(kind: kFinExpense);
    final inc = await repo.listFinCategories(kind: kFinIncome);
    final card = await repo.addFinAccount('Картка', icon: 'card', startBalance: 3000);
    final eur = await repo.addFinAccount('Заощадження', currency: 'EUR', startBalance: 500);
    for (var i = 0; i < 14; i++) {
      await repo.addFinOp(
          kind: i % 4 == 0 ? kFinIncome : kFinExpense,
          categoryId: (i % 4 == 0 ? inc : exp)[i % (i % 4 == 0 ? inc : exp).length].id,
          accountId: card,
          amount: 100.0 + i * 1370.5,
          comment: i.isEven ? 'коментар до запису номер $i' : null,
          date: DateTime.now().subtract(Duration(days: i * 3)));
    }
    await repo.addFinTransfer(fromId: card, toId: eur, amount: 500, toAmount: 10, date: DateTime.now());
    await repo.addTemplate('Ряд 2×3', 2, 3, {});
  }

  /// Ті самі збої в різних прогонах - один рядок.
  void report(String kind, String what, String where, List<String> history) {
    final key = '$kind|$what|$where';
    if (!seen.add(key)) return;
    // ignore: avoid_print
    print('$kind\t$what\t$where\t<- ${history.reversed.take(14).toList().reversed.join(' → ')}');
  }

  /// Місце збою: перші рядки стеку з нашого коду чи віджет, що вилазить.
  String place(FlutterErrorDetails d) {
    final st = '${d.stack}'.split('\n').where((l) => l.contains('package:apiary/')).take(3).map((l) {
      final m = RegExp(r'package:apiary/(\S+?:\d+)').firstMatch(l);
      return m?.group(1) ?? '';
    }).join(' < ');
    var w = '';
    try {
      final deep = d.toDiagnosticsNode(style: DiagnosticsTreeStyle.error).toStringDeep();
      w = [
        for (final m in RegExp(r'(\w+):file:///\S*?/((?:lib|test)/\S+?:\d+)').allMatches(deep).take(2)) '${m[1]} ${m[2]}'
      ].join(' / ');
      if (w.isEmpty) w = RegExp(r'creator: [^\n]*(?:\n[^\n]*){3}').firstMatch(deep)?.group(0)?.replaceAll('\n', ' ') ?? '';
    } catch (_) {}
    return '$w $st'.trim();
  }

  Future<void> run(WidgetTester tester, List<String> history, Future<void> Function() body) async {
    final old = FlutterError.onError;
    FlutterError.onError = (d) {
      final e = '${d.exception}'.split('\n').first;
      old?.call(d); // сам тест теж має знати про збій (інакше він обривається); [drain] прибирає
      // боком із клавіатурою місця під повідомлення немає - Flutter лише попереджає (у збірці цього немає)
      if (e.contains('SnackBar presented off screen') && tester.view.viewInsets.bottom > 0) return;
      // повідомлення (SnackBar) летить між екранами як Hero - перевірка самого Flutter, у збірці її немає
      if (e.contains('heroes.dart')) return;
      // екран закрито разом із базою тесту - не збій застосунку
      if (e.contains('MissingPluginException') || e.contains('already been closed') || e.contains('database_closed')) return;
      // ignore: avoid_print
      if (trace && !e.contains('overflowed')) print('STACK $e\n${d.context}\n${d.stack}');
      report(e.contains('overflowed') ? 'OVERFLOW' : 'BUG',
          e.replaceAll(RegExp(r'#[0-9a-f]{5}'), '').replaceAll(RegExp(r'by [\d.]+ pixels'), 'by N pixels'), place(d), history);
    };
    try {
      await body();
    } catch (e, st) {
      // ignore: avoid_print
      if (trace) print('STACK $e\n$st');
      report('BUG', '$e'.split('\n').first, '$st'.split('\n').where((l) => l.contains('apiary')).take(4).join(' < '), history);
    } finally {
      FlutterError.onError = old;
    }
    tester.takeException();
  }

  void phone(WidgetTester tester) {
    const r = 2.0;
    tester.view.devicePixelRatio = r;
    tester.view.physicalSize = screen * r;
    final pad = FakeViewPadding(top: env('TOP', 37) * r, bottom: env('NAV', 44) * r);
    tester.view.padding = pad;
    tester.view.viewPadding = pad;
    addTearDown(tester.view.reset);
    AppTextScale.value.value = AppTextScale.levels.last;
  }

  /// Клавіатура є, поки пишуть у полі.
  void keyboard(WidgetTester tester) {
    final on = tester.testTextInput.isVisible;
    tester.view.viewInsets = on ? const FakeViewPadding(bottom: 300 * 2.0) : FakeViewPadding.zero;
  }

  Future<void> settle(WidgetTester tester, [int n = 3]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 8)));
      await tester.pump(const Duration(milliseconds: 180));
      keyboard(tester);
    }
  }

  /// Що можна натиснути просто зараз (видно на екрані).
  List<(Offset, String)> targets(WidgetTester tester) {
    final out = <(Offset, String)>[];
    final f = find.byWidgetPredicate((w) =>
        (w is InkWell && w.onTap != null) ||
        (w is GestureDetector && (w.onTap != null || w.onTapUp != null)) ||
        w is EditableText ||
        w is Switch);
    for (final e in f.hitTestable().evaluate()) {
      final b = e.renderObject;
      if (b is! RenderBox || !b.hasSize || b.size.isEmpty) continue;
      final c = b.localToGlobal(b.size.center(Offset.zero));
      if (!(Offset.zero & screen).contains(c)) continue;
      String name = '';
      void visit(Element x) {
        if (name.length > 24) return;
        final w = x.widget;
        if (w is Text && (w.data ?? '').isNotEmpty) name += ' ${w.data}';
        if (w is Tooltip && name.isEmpty) name += ' ${w.message}';
        x.visitChildren(visit);
      }

      visit(e);
      out.add((c, name.trim().isEmpty ? '${e.widget.runtimeType}@${c.dx.round()},${c.dy.round()}' : name.trim()));
    }
    return out;
  }

  final words = ['Картка', '5', '1000', '-3', '0', '999999999', 'дуже довга назва без кінця й краю для поля', ' ', '12,5', '😀', "п'ять"];

  Future<void> randomAct(WidgetTester tester, Random rnd, List<String> history, {bool calm = false}) async {
    final k = rnd.nextInt(100);
    final focused = tester.testTextInput.isVisible;
    void say() {
      // ignore: avoid_print
      if (trace) print('>\t${history.last}');
    }

    if (focused && k < 30) {
      final w = words[rnd.nextInt(words.length)];
      history.add('друк «$w»');
      tester.testTextInput.enterText(w);
      await settle(tester, 2);
      if (rnd.nextBool()) {
        history.add('Готово');
        await tester.testTextInput.receiveAction(TextInputAction.done);
      }
    } else if (k < 40) {
      final p = Offset(screen.width * (.15 + .7 * rnd.nextDouble()), screen.height * (.2 + .6 * rnd.nextDouble()));
      final d = rnd.nextInt(4) == 0 ? Offset((rnd.nextBool() ? 1 : -1) * 180, 0) : Offset(0, (rnd.nextBool() ? 1 : -1) * 260);
      history.add('гортання ${d.dx.round()},${d.dy.round()}');
      await tester.timedDragFrom(p, d, const Duration(milliseconds: 120));
    } else if (k < 47) {
      history.add('НАЗАД');
      say();
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      await tester.binding.handlePopRoute();
    } else {
      final t = targets(tester);
      if (t.isEmpty || (calm && k < 60)) {
        final p = Offset(screen.width * rnd.nextDouble(), screen.height * (.06 + .85 * rnd.nextDouble()));
        history.add('повз ${p.dx.round()},${p.dy.round()}');
        await tester.tapAt(p);
      } else {
        final (p, name) = t[rnd.nextInt(t.length)];
        if (rnd.nextInt(8) == 0) {
          history.add('довго «$name»');
          say();
          await tester.longPressAt(p);
        } else {
          history.add('«$name»');
          say();
          await tester.tapAt(p);
        }
        if (rnd.nextInt(12) == 0) await tester.tapAt(p); // подвійний дотик
      }
    }
    await settle(tester);
    tester.takeException();
  }

  // ------------------------------------------------------------------ застосунок
  if (only.isEmpty || only == 'app') {
    for (var s = seed0; s < seed0 + seeds; s++) {
      testWidgets('мавпа: застосунок, $s', (tester) async {
        phone(tester);
        final rnd = Random(s);
        final history = <String>[];
        final fresh = Platform.environment['FRESH'] == '1'; // щойно встановлено: знайомство, даних немає
        HomeScreen.autoIntro = fresh;
        if (!fresh) {
          await seedData();
          await repo.setMeta('intro_done', '1');
        }
        await run(tester, history, () async {
          await tester.pumpWidget(ApiaryApp(repo: repo, auth: FakeAuth(signedIn: !fresh)));
          await settle(tester, 6);
          for (var i = 0; i < steps; i++) {
            await randomAct(tester, rnd, history);
            // ignore: avoid_print
            if (trace) print('T\t$i\t${history.last}');
          }
          await settle(tester, 25); // дочитати з бази
          await tester.pumpWidget(const SizedBox());
          await settle(tester, 15);
        });
        await tester.pump(const Duration(minutes: 3)); // відкладені таймери
        tester.takeException();
      }, timeout: const Timeout(Duration(minutes: 10)));
    }
  }

  // ------------------------------------------------------------------ уроки
  Future<Repository> sandbox() async {
    final r = Repository(await AppDatabase.openSandbox(databaseFactoryFfiNoIsolate));
    await r.prepareLikeFreshInstall();
    return r;
  }

  Future<void> openLesson(WidgetTester tester, String title) async {
    await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        builder: (_, child) => AppTextScale.apply(child!),
        home: TutorialScreen(realRepo: repo, openSandbox: sandbox)));
    await settle(tester, 6);
    const secOf = {
      'Мої пасіки': 'rounds', 'Базові поняття': 'rounds', 'Групи показників': 'rounds',
      'Налаштування': 'settings', 'Шаблони': 'settings', 'Зворотний зв\'язок': 'settings',
    };
    final sec = secOf[title] ?? 'modules';
    final list = find.byType(Scrollable).first;
    if (sec != 'rounds') {
      final box = find.byKey(ValueKey('lessons-section-$sec'));
      await tester.scrollUntilVisible(box, 120, scrollable: list);
      final h = find.descendant(of: box, matching: find.byType(InkWell));
      await tester.ensureVisible(h.first);
      await settle(tester, 2);
      await tester.tap(h.first);
      await settle(tester, 3);
    }
    if (find.text(title).evaluate().isEmpty) await tester.scrollUntilVisible(find.text(title), 120, scrollable: list);
    await tester.ensureVisible(find.text(title).last);
    await settle(tester, 2);
    await tester.tap(find.text(title).last);
    await settle(tester, 12);
    tester.takeException();
  }

  /// Що просить крок: вписати сюди оце.
  const typed = {
    'stock-name': 'Корпус 300-й',
    'fin-acc-name': 'Картка',
    'fin-acc-sum': '1000',
    'fin-cat-name': 'Вощина',
  };

  Future<void> rightAct(WidgetTester tester, GuideStep s, int i, List<String> history) async {
    final next = find.descendant(of: find.byType(GuideHost), matching: find.text('Далі')).hitTestable();
    if (next.evaluate().isNotEmpty) {
      history.add('[Далі]');
      await tester.tap(next.last, warnIfMissed: false);
      return settle(tester, 6);
    }
    final name = s.target;
    final r = name == null ? null : TourTarget.rectOf(name);
    if (r == null) return settle(tester, 2);
    final text = typed[name] ??
        switch (name) { 'stock-move-qty' => i < 11 ? '5' : '10', 'fin-sum' => i < 18 ? '2000' : '500', _ => null };
    history.add('[$name]');
    if (text != null) {
      final f = find.descendant(
          of: find.byWidgetPredicate((w) => w is TourTarget && w.name == name), matching: find.byType(EditableText));
      if (f.evaluate().isNotEmpty) await tester.enterText(f.last, text);
    } else {
      await tester.tapAt(r.center);
    }
    await settle(tester, 6);
    tester.takeException();
  }

  if (only.isEmpty || only == 'lessons') {
    for (final title in [
      'Мої пасіки', 'QR-код', 'Склад', 'Фінанси', 'Статистика', 'ШІ-помічник', 'Налаштування', 'Зворотний зв\'язок'
    ]) {
      for (var s = seed0; s < seed0 + seeds; s++) {
        testWidgets('мавпа: урок $title, $s', (tester) async {
          phone(tester);
          final rnd = Random(s * 31 + title.length);
          final history = <String>[];
          var far = 0;
          await run(tester, history, () async {
            await openLesson(tester, title);
            for (var i = 0; i < steps; i++) {
              if (find.byType(GuideHost).evaluate().isEmpty) break;
              var st = tester.state<GuideHostState>(find.byType(GuideHost));
              history.add('#${st.step}');
              final def = tester.widget<GuideHost>(find.byType(GuideHost)).steps;
              if (rnd.nextInt(100) < 55) {
                await rightAct(tester, def[st.step], st.step, history);
              } else {
                await randomAct(tester, rnd, history, calm: true);
                // «Вийти з уроку?» - лишитися
                final stay = find.text('Лишитися').hitTestable();
                if (stay.evaluate().isNotEmpty) {
                  await tester.tap(stay.last);
                  await settle(tester, 3);
                }
              }
              if (find.byType(GuideHost).evaluate().isEmpty) break;
              st = tester.state<GuideHostState>(find.byType(GuideHost));
              far = max(far, st.step);
              bool dead() {
                if (find.byType(GuideHost).evaluate().isEmpty) return false;
                final x = tester.state<GuideHostState>(find.byType(GuideHost));
                final c = x.current;
                if (find.byKey(const ValueKey('lesson-bubble')).evaluate().isEmpty) return true;
                if (c.free && c.form != null && TourTarget.rectOf(c.form!) == null) return true;
                return (c.tap || c.free || c.tryIt) && c.target != null && TourTarget.rectOf(c.target!) == null;
              }

              if (dead()) {
                await settle(tester, 24); // урок сам виправляється за ~2 с
                if (dead()) {
                  final x = tester.state<GuideHostState>(find.byType(GuideHost));
                  final seenText = [for (final t in find.byType(Text).hitTestable().evaluate()) (t.widget as Text).data ?? ''].take(12).join('/');
                  report('DEAD', '$title крок ${x.step} ${x.current.target}', '${x.current.text} | екран: $seenText', history);
                  break;
                }
              }
            }
            await tester.pumpWidget(const SizedBox());
            await settle(tester, 4);
          });
          // ignore: avoid_print
          print('FAR\t$title\t$s\t$far');
          await tester.pump(const Duration(minutes: 3));
          tester.takeException();
          AppTextScale.lessons.value = 0;
        }, timeout: const Timeout(Duration(minutes: 10)));
      }
    }
  }

  if (only.isEmpty || only == 'map') {
    for (final title in ['Базові поняття', 'Групи показників', 'Шаблони']) {
      for (var s = seed0; s < seed0 + seeds; s++) {
        testWidgets('мавпа: урок $title, $s', (tester) async {
          phone(tester);
          final rnd = Random(s * 17 + title.length);
          final history = <String>[];
          await run(tester, history, () async {
            await openLesson(tester, title);
            for (var i = 0; i < steps; i++) {
              final next = find.text('Далі').hitTestable();
              if (rnd.nextInt(3) == 0 && next.evaluate().isNotEmpty) {
                history.add('[Далі]');
                await tester.tap(next.last, warnIfMissed: false);
                await settle(tester, 5);
              } else {
                await randomAct(tester, rnd, history, calm: true);
              }
              final stay = find.text('Лишитися').hitTestable();
              if (stay.evaluate().isNotEmpty) {
                await tester.tap(stay.last);
                await settle(tester, 3);
              }
              if (find.byType(TutorialScreen).hitTestable().evaluate().isNotEmpty) break;
              if (find.byKey(const ValueKey('lesson-bubble')).evaluate().isEmpty &&
                  find.byKey(const ValueKey('lesson-hint')).evaluate().isEmpty) {
                await settle(tester, 20);
                if (find.byKey(const ValueKey('lesson-bubble')).evaluate().isEmpty &&
                    find.byKey(const ValueKey('lesson-hint')).evaluate().isEmpty &&
                    find.byType(TutorialScreen).hitTestable().evaluate().isEmpty) {
                  report('DEAD', '$title: картки уроку немає', '', history);
                  break;
                }
              }
            }
            await tester.pumpWidget(const SizedBox());
            await settle(tester, 4);
          });
          // ignore: avoid_print
          print('FAR\t$title\t$s\tдій ${history.length}');
          await tester.pump(const Duration(minutes: 3));
          tester.takeException();
          AppTextScale.lessons.value = 0;
        }, timeout: const Timeout(Duration(minutes: 10)));
      }
    }
  }
}
