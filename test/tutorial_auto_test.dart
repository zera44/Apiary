import 'dart:io';

import 'package:apiary/data/database.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/screens/apiary_list_screen.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/stock_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/services/backups.dart';
import 'package:apiary/tutorial/auto_lessons.dart';
import 'package:apiary/tutorial/guided.dart';
import 'package:apiary/tutorial/guided_lessons.dart';
import 'package:apiary/ui/app_intro.dart';
import 'package:apiary/ui/guide_bubble.dart';
import 'package:apiary/ui/first_hints.dart';
import 'package:apiary/ui/nav_drawer.dart';
import 'package:apiary/ui/pill_choice.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'widget_test.dart' show FakeAuth;

/// Навчання: перший вхід, вибір пігулки, скидання
/// кнопкою в акаунті, покриття розділів уроками й максимальний шрифт.
void main() {
  late Repository repo;
  final originalSandboxOpener = defaultSandboxOpener;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
    Hints.enabled = false;
    WhatsNewScreen.enabled = false;
    HomeScreen.mapBackdrop = false;
    HomeScreen.autoIntro = false;
  });

  Future<Repository> sandbox() async {
    final r = Repository(await AppDatabase.openSandbox(databaseFactoryFfiNoIsolate));
    await r.prepareLikeFreshInstall();
    return r;
  }

  setUp(() async {
    final db = await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
    repo = Repository(db);
    await repo.init();
    defaultSandboxOpener = sandbox; // уроки-екскурсії відкривають пісочницю з тестовою фабрикою
    IntroState.offered = false;
  });

  tearDown(() async {
    defaultSandboxOpener = originalSandboxOpener;
    AppTextScale.endIntro();
    AppTextScale.lessons.value = 0;
    AppTextScale.value.value = AppTextScale.levels.first;
    L10n.use('uk');
    await repo.db.close();
  });

  Future<void> settle(WidgetTester tester, [int n = 5]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(Duration(milliseconds: n >= 8 ? 200 : 50));
    }
  }

  Widget wrap(Widget child, {bool scaled = false}) => MaterialApp(
        theme: buildAppTheme(),
        builder: scaled ? (_, c) => AppTextScale.apply(c!) : null,
        home: child,
      );

  // ---------------------------------------------------------------------
  group('покриття розділів уроками', () {
    test('кожен розділ меню має урок (крім «Навчання» і схованої «Історії»)', () {
      const exempt = {NavSection.tutorial, NavSection.history};
      for (final s in NavSection.values) {
        if (exempt.contains(s)) continue;
        final id = kSectionLessons[s.name];
        expect(id, isNotNull, reason: 'у розділу «${s.name}» немає уроку');
        final lesson = guidedLessonById(id!);
        expect(lesson, isNotNull, reason: 'урок «$id» не оголошено в kGuidedLessons');
        expect(lesson!.steps(), isNotEmpty);
      }
    });

    test('уроки модулів у «Навчанні» - у порядку меню', () {
      expect([for (final l in kGuidedLessons) if (lessonModule(l.id) != null) l.id],
          ['stock', 'finance', 'stats', 'qr', 'assistant']);
    });

    test('тексти кожного уроку є українською й англійською, останній крок - «Завершити»', () {
      for (final code in ['uk', 'en']) {
        L10n.use(code);
        for (final l in kGuidedLessons) {
          expect(l.title(), isNotEmpty, reason: '${l.id}/$code: назва');
          final steps = l.steps();
          for (var i = 0; i < steps.length; i++) {
            expect(steps[i].text.trim(), isNotEmpty, reason: '${l.id}/$code: крок $i без тексту');
          }
          expect(steps.last.done, isTrue, reason: '${l.id}: останній крок не «done»');
        }
      }
    });

    test('кожна ціль кроку (target / waitFor) існує на екранах: урок не зависає на зниклій кнопці', () {
      // цілі, що ставляться в коді: TourTarget('назва', ...) (чи TourRing - він
      // ставить TourTarget) або шаблон 'префікс-$i'
      final src = StringBuffer();
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
        if (f.path.endsWith('.dart')) src.writeln(f.readAsStringSync());
      }
      final text = src.toString();
      final literal = {for (final m in RegExp(r"(?:(?:TourTarget|TourRing)\(|LessonField\(\s*name:)\s*'([^'$]+)'").allMatches(text)) m[1]!};
      final templates = [for (final m in RegExp(r"TourTarget\(\s*'([^'$]*)\$").allMatches(text)) m[1]!];
      // цілі, що ставляться умовно ('a' чи 'b' залежно від стану) - теж літерали рядків поруч з TourTarget
      final cond = {for (final m in RegExp(r"TourTarget\([^)]*?\?\s*'([^']+)'\s*:\s*'([^']+)'").allMatches(text)) ...[m[1]!, m[2]!]};
      bool known(String t) => literal.contains(t) || cond.contains(t) || templates.any((p) => t.startsWith(p) && p.isNotEmpty);
      final missing = <String>[];
      for (final l in kGuidedLessons) {
        for (final st in l.steps()) {
          for (final t in [st.target, st.waitFor]) {
            if (t != null && !known(t)) missing.add('${l.id}: $t');
          }
        }
      }
      expect(missing, isEmpty, reason: 'у кроках уроків є цілі, яких немає в TourTarget: $missing');
    });

    for (final id in ['apiaries', 'assistant', 'settings', 'feedback']) {
      testWidgets('урок «$id»: усі цілі кроків є на першому екрані уроку', (tester) async {
        await tester.binding.setSurfaceSize(const Size(412, 915));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final def = guidedLessonById(id)!;
        final sb = await sandbox();
        addTearDown(() async => sb.db.close());
        final first = await def.start(sb);
        await tester.pumpWidget(wrap(first));
        await settle(tester);
        final steps = def.steps();
        // кроки після «вільного» кроку, що чекає нового екрана (сповіщення), - на тому екрані:
        // їх перевіряє тест самого уроку
        var later = false;
        for (var i = 0; i < steps.length; i++) {
          final st = steps[i];
          final p = i > 0 ? steps[i - 1] : null;
          if (p != null && p.free && p.waitFor == st.target) later = true;
          if (st.target == null || later) continue;
          // ціль з'являється від дотику попереднього кроку (меню «Налаштувань») - торкнутися
          final prev = p != null && p.tap ? TourTarget.rectOf(p.target!) : null;
          if (TourTarget.rectOf(st.target!) == null && prev != null) {
            await tester.tapAt(prev.center);
            await settle(tester);
          }
          expect(TourTarget.rectOf(st.target!), isNotNull, reason: '$id: немає цілі ${st.target}');
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('урок «Фінанси»: камера чека - ціль кроку', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final def = guidedLessonById('finance')!;
      final sb = await sandbox();
      addTearDown(() async => sb.db.close());
      await tester.pumpWidget(wrap(await def.start(sb)));
      await settle(tester);
      expect(def.steps().any((s) => s.target == 'fin-receipt'), isTrue);
      expect(TourTarget.rectOf('fin-receipt'), isNotNull);
    });
  });

  // ---------------------------------------------------------------------
  group('вибір пігулки', () {
    test('зберігається: синя (навчання) - on, червона - off', () async {
      await setTutorialMode(repo, true);
      expect(await repo.getMeta(kTutorialModeKey), 'on');
      await setTutorialMode(repo, false);
      expect(await repo.getMeta(kTutorialModeKey), 'off');
    });
  });

  // ---------------------------------------------------------------------
  group('скидання навчання', () {
    test('знайомство належить: щойно встановлений застосунок; з даними - лише після скидання', () async {
      expect(await introPending(repo), isTrue, reason: 'немає пасік - перший запуск');
      await repo.addApiary('Біля хати');
      expect(await introPending(repo), isFalse, reason: 'давній користувач без позначки - не чіпати');
      await repo.setMeta('intro_done', '1');
      await resetTutorial(repo);
      expect(await introPending(repo), isTrue, reason: 'після скидання - знову');
    });

    test('скидання чистить позначки навчання, а дані лишає', () async {
      final a = await repo.addApiary('Біля хати');
      await repo.addElement(a, 0, 0, label: 'Вулик 1');
      final item = await repo.addStockItem('Цукор', 'кг');
      await repo.receiveStock(item, 12, total: 480);
      for (final e in {
        'intro_done': '1',
        kTutorialModeKey: 'on',
        'hints_off': '1',
        'hint:menu': '1',
        'lesson_stock_done': '1',
        'lesson_stock_seen': '1',
        'lesson_params': '{"step":3}',
        'last_apiary': a, // не навчання - має лишитись
      }.entries) {
        await repo.setMeta(e.key, e.value);
      }
      await resetTutorial(repo);
      for (final k in ['intro_done', kTutorialModeKey, 'hints_off', 'hint:menu', 'lesson_stock_done', 'lesson_stock_seen', 'lesson_params']) {
        expect(await repo.getMeta(k), isNull, reason: k);
      }
      expect(await repo.getMeta(kIntroReplayKey), '1');
      expect(await repo.getMeta('last_apiary'), a);
      expect((await repo.listApiaries()).map((x) => x.name), ['Біля хати']);
      expect((await repo.listStockItems()).map((x) => x.name), ['Цукор']);
    });

    test('позначки навчання - лише на телефоні (відновлення копії їх не чіпає)', () {
      for (final k in ['intro_done', 'intro_replay', 'tutorial_mode', 'lesson_stock_done', 'lesson_stock_seen', 'hint:menu']) {
        expect(BackupService.isDeviceLocalMeta(k), isTrue, reason: k);
      }
    });

    testWidgets('після скидання з даними знайомство починається саме, без «Почати»', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      HomeScreen.autoIntro = true;
      addTearDown(() => HomeScreen.autoIntro = false);
      await repo.addApiary('Біля хати');
      await repo.setMeta('intro_done', '1');
      await resetTutorial(repo);
      await tester.pumpWidget(wrap(HomeScreen(repo: repo, auth: FakeAuth(signedIn: true))));
      await settle(tester, 8);
      // спершу короткий вступ про застосунок, лише потім вибір пігулок
      expect(find.byKey(const ValueKey('intro-app-name')), findsOneWidget);
      // шрифт після скидання - найбільший насовсім (менший людина обирає сама)
      expect(AppTextScale.value.value, AppTextScale.levels.last);
      expect(await repo.getMeta(AppTextScale.key), '${AppTextScale.levels.last}');
      expect(find.byKey(const ValueKey('pill-word-blue')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('intro-app-next')));
      await settle(tester, 8);
      expect(find.byKey(const ValueKey('intro-app-name')), findsNothing);
      expect(find.byKey(const ValueKey('pill-word-blue')), findsOneWidget);
      expect(find.byKey(const ValueKey('pill-word-red')), findsOneWidget);
      // «назад» на виборі - знову екран про застосунок, знайомство не обривається
      await tester.binding.handlePopRoute();
      await settle(tester, 8);
      expect(find.byKey(const ValueKey('intro-app-name')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('intro-app-next')));
      await settle(tester, 8);
      expect(find.byKey(const ValueKey('pill-word-red')), findsOneWidget);
      // знайомство - один раз: позначка вже стоїть, наступний запуск його не покаже
      expect(await tester.runAsync(() => introPending(repo)), isFalse);
    });

    testWidgets('давній користувач без скидання: знайомство саме не починається', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      HomeScreen.autoIntro = true;
      addTearDown(() => HomeScreen.autoIntro = false);
      await repo.addApiary('Біля хати');
      await tester.pumpWidget(wrap(HomeScreen(repo: repo, auth: FakeAuth(signedIn: true))));
      await settle(tester, 8);
      expect(find.byKey(const ValueKey('pill-word-blue')), findsNothing);
    });
  });

  // ---------------------------------------------------------------------
  group('допомога тим, хто пропустив навчання', () {
    final card = find.byKey(const ValueKey('learn-offer'));

    Future<void> home(WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(wrap(HomeScreen(repo: repo, auth: FakeAuth(signedIn: true))));
      await settle(tester);
    }

    testWidgets('головний: пропозиція, доки урок не пройдено чи не закрито хрестиком', (tester) async {
      await home(tester);
      expect(card, findsNothing, reason: 'знайомства ще не було');

      await tester.runAsync(() => repo.setMeta('intro_done', '1'));
      await home(tester);
      expect(card, findsOneWidget);
      expect(find.byKey(const ValueKey('learn-offer-show')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('learn-offer-close')));
      await settle(tester);
      expect(card, findsNothing);
      await home(tester);
      expect(card, findsNothing, reason: 'закрито назавжди');

      // «Скинути навчання» повертає; пройдений урок - прибирає
      await tester.runAsync(() => resetTutorial(repo));
      await tester.runAsync(() => repo.setMeta('intro_done', '1'));
      await home(tester);
      expect(card, findsOneWidget);
      await tester.runAsync(() => repo.setMeta(lessonDoneKey('basics'), '1'));
      await home(tester);
      expect(card, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('«?» у шапці відкриває урок розділу; в уроці її немає', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(wrap(StockScreen(repo: repo)));
      await settle(tester);
      final help = find.byKey(const ValueKey('lesson-help'));
      expect(help, findsOneWidget);
      await tester.tap(help);
      await settle(tester, 10);
      final host = tester.widget<GuideHost>(find.byType(GuideHost));
      expect(host.steps.length, guidedLessonById('stock')!.steps().length);
      expect(find.descendant(of: find.byType(GuideHost), matching: help), findsNothing);
      host.onExit();
      await settle(tester, 10);
      expect(find.byType(GuideHost), findsNothing);
      expect(help, findsOneWidget); // знову свій екран
    });
  });

  // ---------------------------------------------------------------------
  group('вибір пігулок', () {
    testWidgets('написи «Синя пігулка» і «червона» натискні, як кнопки під ними', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final key in ['pill-word-blue', 'pill-word-red']) {
        bool? result;
        await tester.pumpWidget(wrap(Builder(
          builder: (c) => TextButton(
            onPressed: () async => result = await showPillChoice(Navigator.of(c)),
            child: const Text('go'),
          ),
        )));
        await tester.tap(find.text('go'));
        await settle(tester);
        await tester.tap(find.byKey(ValueKey(key)));
        await settle(tester);
        // синя - пройти навчання, червона - без нього
        expect(result, key == 'pill-word-blue', reason: key);
        expect(find.byKey(ValueKey(key)), findsNothing);
      }
    });
  });

  // ---------------------------------------------------------------------
  group('максимальний шрифт у знайомстві й уроках', () {
    testWidgets('вступ про застосунок вміщується на найбільшому шрифті, «Далі» видно', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      AppTextScale.startIntro();
      addTearDown(AppTextScale.endIntro);
      var next = 0;
      await tester.pumpWidget(wrap(AppIntroScreen(onNext: () => next++), scaled: true));
      await settle(tester, 4);
      expect(tester.takeException(), isNull);
      expect(find.text('Додаток для пасічників'), findsOneWidget);
      // усе видно одразу: карта, обходи й модулі з плашками
      for (final i in [0, 1]) {
        expect(find.byKey(ValueKey('intro-tile-$i')), findsOneWidget);
      }
      expect(find.text('Карта'), findsOneWidget);
      expect(find.text('Обходи'), findsOneWidget);
      // описи сховані; дотик по картці розкриває
      expect(find.byKey(const ValueKey('intro-tile-text-0')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('intro-tile-0')));
      await settle(tester, 4);
      expect(find.byKey(const ValueKey('intro-tile-text-0')), findsOneWidget);
      // тісний екран: екран прокручується, тож картку спершу прокручуємо в поле зору
      await tester.ensureVisible(find.byKey(const ValueKey('intro-tile-2')));
      await tester.tap(find.byKey(const ValueKey('intro-tile-2')));
      await settle(tester, 4);
      expect(find.byKey(const ValueKey('intro-tile-text-0')), findsNothing);
      // «Модулі» - лише текст із відсиланням до «Навчання», без списку модулів
      expect(find.byKey(const ValueKey('intro-tile-text-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('intro-module-0')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('intro-app-next')));
      expect(next, 1);
    });

    test('знайомство - найбільший шрифт, а обраний рівень не зачеплено', () {
      AppTextScale.value.value = 1.15;
      expect(AppTextScale.effective, 1.15);
      AppTextScale.startIntro();
      expect(AppTextScale.effective, AppTextScale.levels.last);
      expect(AppTextScale.value.value, 1.15, reason: 'вибір людини не міняється');
      AppTextScale.endIntro();
      expect(AppTextScale.effective, 1.15);
    });

    const phones = {
      '360 dp': Size(360, 640),
      'вузький 320 dp': Size(320, 568),
      'горизонтально': Size(740, 360),
    };
    for (final e in phones.entries) {
      for (final code in ['uk', 'en']) {
        testWidgets('вибір пігулок: ${e.key}, найбільший шрифт, $code - без переповнення', (tester) async {
          await tester.binding.setSurfaceSize(e.value);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          L10n.use(code);
          AppTextScale.startIntro();
          await tester.pumpWidget(wrap(
              Builder(builder: (c) => TextButton(onPressed: () => showPillChoice(Navigator.of(c)), child: const Text('go'))),
              scaled: true));
          await tester.tap(find.text('go'));
          await settle(tester);
          expect(find.byKey(const ValueKey('pill-word-red')), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('перший екран знайомства «Мої пасіки»: ${e.key}, найбільший шрифт, $code', (tester) async {
          await tester.binding.setSurfaceSize(e.value);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          L10n.use(code);
          AppTextScale.startIntro();
          await tester.pumpWidget(wrap(ApiaryListScreen(repo: repo, tutorial: true), scaled: true));
          await settle(tester);
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final def in ['apiaries', 'stock', 'finance', 'stats', 'assistant', 'settings', 'feedback', 'qr']) {
      for (final code in ['uk', 'en']) {
        testWidgets('урок «$def»: найбільший шрифт, 360 dp, $code - кроки-пояснення без переповнення', (tester) async {
          await tester.binding.setSurfaceSize(const Size(360, 640));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          L10n.use(code);
          AppTextScale.startIntro();
          final lesson = guidedLessonById(def)!;
          final sb = await sandbox();
          addTearDown(() async => sb.db.close());
          final first = await lesson.start(sb);
          await tester.pumpWidget(wrap(
              GuideHost(steps: lesson.steps(), first: first, onExit: () {}, onDone: () {}),
              scaled: true));
          await settle(tester, 8);
          expect(tester.takeException(), isNull);
          // гортаємо кроки-пояснення (де є «Продовжити»), поки не дійдемо до дії
          for (var i = 0; i < lesson.steps().length; i++) {
            final next = find.byType(LessonContinue);
            if (next.evaluate().isEmpty) break;
            await tester.tap(next.first);
            await settle(tester, 4);
            expect(tester.takeException(), isNull, reason: 'крок ${i + 1}');
          }
        });
      }
    }
  });
}
