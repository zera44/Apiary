import 'package:apiary/data/database.dart';
import 'package:apiary/data/fin_accounts.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/tutorial/auto_lessons.dart';
import 'package:apiary/tutorial/fin_lesson.dart';
import 'package:apiary/tutorial/guided.dart';
import 'package:apiary/tutorial/guided_lessons.dart';
import 'package:apiary/tutorial/lesson_list.dart';
import 'package:apiary/tutorial/lessons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'lesson_player.dart';

/// Усі уроки: кожен проходить людина, що робить лише те, про що каже картка ([LessonPlayer]).
void main() {
  late Repository repo;
  final all = {for (final p in LessonPlace.values) ...p.lessons}.toList();

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
    HomeScreen.autoIntro = false;
    for (final ch in ['plugins.flutter.io/share', 'dev.fluttercommunity.plus/share']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
    }
  });
  setUp(() async {
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.init();
  });
  tearDown(() async => repo.db.close());

  Future<int> percent(WidgetTester tester, String id) async => (await tester.runAsync(() => lessonProgress(repo, id)))!;

  /// «Зберегти цей шаблон?», «Зберегти цю пасіку?», «Що далі?» - після останнього кроку.
  Future<void> closeAsk(WidgetTester tester, LessonPlayer p, {bool keep = true}) async {
    final b = find.text(keep ? tr.save : tr.answerNo).hitTestable();
    if (b.evaluate().isNotEmpty) {
      await tester.tap(b.last);
      await p.settle(14);
    }
    if (find.byKey(const ValueKey('lesson-sheet')).evaluate().isNotEmpty) {
      await tester.binding.handlePopRoute();
      await p.settle();
    }
  }

  test('кожен урок є хоч на одному екрані', () {
    expect(all, containsAll(['basics', 'inspect', for (final l in kLessons) l.id, for (final l in kGuidedLessons) l.id]));
  });

  for (final id in all) {
    testWidgets('урок «$id»: пройти до кінця - 100%, далі людина там, звідки почала', (tester) async {
      final p = LessonPlayer(tester, repo);
      await p.open(id);
      final said = await p.play(finish: false);
      expect(said.length, lessThanOrEqualTo(12), reason: 'урок короткий');
      expect(await percent(tester, id), lessThan(100), reason: '100% - лише після «Завершити»');
      await p.act();
      await closeAsk(tester, p);
      await p.settle(10);
      expect(await percent(tester, id), 100);
      if (id != 'basics' && id != 'feedback') expect(p.closed, isTrue, reason: 'урок закрився');
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(minutes: 3));
    });

    testWidgets('урок «$id»: «Назад» - рівно на одну репліку на кожному кроці', (tester) async {
      final p = LessonPlayer(tester, repo);
      await p.open(id);
      final said = <String>[];
      for (var i = 0; i < 40; i++) {
        final now = p.text;
        expect(now, isNotNull, reason: 'картка уроку завжди на екрані (після: ${said.lastOrNull})');
        if (said.isEmpty) {
          expect(p.backArrow, findsNothing, reason: 'на першому кроці «Назад» немає');
        } else if (now != said.last && said.length == 1 && (id == 'basics' || id == 'inspect') && p.backArrow.evaluate().isEmpty) {
          // перша репліка на карті (пасіку щойно створено) - назад нікуди
        } else if (now != said.last) {
          expect(p.backArrow, findsOneWidget, reason: '«Назад» на «$now»');
          await p.back();
          expect(p.text, said.last, reason: '«Назад» з «$now»');
          await p.act();
          for (var k = 0; k < 4 && p.text == said.last; k++) {
            await p.act(); // кілька дотиків одного кроку («+», вписати)
          }
          expect(p.text, now, reason: 'після «Назад» урок іде далі так само');
        }
        if (said.isEmpty || now != said.last) said.add(now!);
        if (p.atEnd) break;
        await p.act();
      }
      expect(p.atEnd, isTrue, reason: 'дійшли до «Завершити»');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 3));
    });
  }

  testWidgets('вийти з уроку (значок) - питає; «Лишитися» лишає, «Вийти» - не 100%', (tester) async {
    final p = LessonPlayer(tester, repo);
    await p.open('stock');
    await p.act();
    final now = p.text;
    await tester.tap(find.byKey(const ValueKey('lesson-finish')).hitTestable().last);
    await p.settle();
    expect(find.text(tr.lessonExitAsk), findsOneWidget);
    await tester.tap(find.text(tr.lessonStay));
    await p.settle();
    expect(p.text, now);
    await tester.tap(find.byKey(const ValueKey('lesson-finish')).hitTestable().last);
    await p.settle();
    await tester.tap(find.text(tr.lessonLeave));
    await p.settle(12);
    expect(p.closed, isTrue);
    expect(await percent(tester, 'stock'), inExclusiveRange(0, 100));
  });

  testWidgets('урок «Записати витрату»: чужа сума не приймається, своя лишається в пісочниці', (tester) async {
    final p = LessonPlayer(tester, repo);
    await p.open('finance');
    await p.act(); // «Витрата»
    final ask = p.text;
    await tester.enterText(find.byKey(const ValueKey('fin-sum')), '77');
    await p.settle(10);
    expect(p.text, ask, reason: 'крок чекає саме ту суму, про яку каже');
    await p.play();
    final ops = (await tester.runAsync(() => repo.db.query('fin_ops')))!;
    expect(ops, isEmpty, reason: 'у справжні фінанси урок нічого не пише');
    FinLesson.reset();
  });

  testWidgets('урок «Рахунки»: рахунок із залишком 1000 - у пісочниці, у справжніх його немає', (tester) async {
    final p = LessonPlayer(tester, repo);
    await p.open('accounts');
    await p.play(finish: false);
    final sand = (await tester.runAsync(() => p.box.listFinAccounts()))!;
    expect(sand.map((a) => a.name), contains(tr.lessonFinAccount));
    final real = (await tester.runAsync(() => repo.listFinAccounts()))!;
    expect(real.map((a) => a.name), isNot(contains(tr.lessonFinAccount)));
  });

  testWidgets('урок «Шаблони»: «Ні» - шаблону в справжніх немає; «Зберегти» - є', (tester) async {
    for (final keep in [false, true]) {
      final before = (await tester.runAsync(() => repo.listTemplates()))!.length;
      final p = LessonPlayer(tester, repo);
      await p.open('templates');
      await p.play(finish: false);
      await p.act();
      await closeAsk(tester, p, keep: keep);
      await p.settle(10);
      expect((await tester.runAsync(() => repo.listTemplates()))!.length, before + (keep ? 1 : 0), reason: 'keep $keep');
      await tester.pumpWidget(const SizedBox());
      await p.settle(4);
    }
  });

  testWidgets('урок «Перший вулик»: пасіка з уроку стає справжньою; повтор питає, «Ні» - нічого', (tester) async {
    var p = LessonPlayer(tester, repo);
    await p.open('basics');
    await p.play();
    await p.settle(10);
    var mine = (await tester.runAsync(() => repo.listApiaries()))!;
    expect(mine, hasLength(1));
    expect((await tester.runAsync(() => repo.listElements(mine.single.id)))!.where((e) => e.isHive), isNotEmpty);
    await tester.pumpWidget(const SizedBox());
    await p.settle(4);

    p = LessonPlayer(tester, repo);
    await p.open('basics');
    await p.play(finish: false);
    await p.act();
    expect(find.text(tr.lessonKeepApiaryAsk), findsOneWidget);
    await tester.tap(find.text(tr.answerNo).hitTestable().last);
    await p.settle(12);
    mine = (await tester.runAsync(() => repo.listApiaries()))!;
    expect(mine, hasLength(1));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 3));
  });

  testWidgets('дотик повз ціль кроку не зараховується й нічого не відкриває', (tester) async {
    final p = LessonPlayer(tester, repo);
    await p.open('stock');
    await p.act();
    await p.act(); // крок «Натисни «Прихід»»
    final now = p.text;
    await tester.tapAt(tester.getTopLeft(find.byKey(const ValueKey('lesson-bubble'))) + const Offset(60, 60)); // пасічник, а не кнопка
    await p.settle();
    expect(p.text, now);
    expect(tester.state<GuideHostState>(find.byType(GuideHost)).step, 2);
    // довгий дотик - теж дотик
    await tester.longPressAt(p.targetRect!.center);
    await p.settle(10);
    expect(p.text, isNot(now));
  });

  // на всіх телефонах з клавіатурою - жодного вильоту, кожен крок досяжний (боком уроків немає: екран стає вертикально)
  for (final (size, pad, kb) in const [
    (Size(320, 640), EdgeInsets.only(top: 24, bottom: 48), 250.0),
    (Size(360, 800), EdgeInsets.only(top: 37, bottom: 44), 340.0),
    (Size(430, 932), EdgeInsets.only(top: 37, bottom: 24), 340.0),
  ]) {
    for (final id in all) {
      testWidgets('урок «$id» на ${size.width.round()}×${size.height.round()} з клавіатурою', (tester) async {
        final p = LessonPlayer(tester, repo)..keyboard = kb;
        await p.open(id, size: size, pad: pad);
        await p.play(finish: false);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 3));
      });
    }
  }
}
