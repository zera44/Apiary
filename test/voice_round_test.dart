import 'dart:async';

import 'package:apiary/data/database.dart';
import 'package:apiary/data/models.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/screens/voice_round_screen.dart';
import 'package:apiary/services/round_voice.dart';
import 'package:apiary/services/round_widget.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_voice.dart';

/// Обхід голосом: наліпка → вулик слухає → «зберегти» → повторив уголос → знову камера. Без жодного дотику.
void main() {
  late Repository repo;
  late String apiary;
  late List<MapElement> hives;
  late StreamController<String> codes;
  late FakeEars ears;
  late FakeMouth mouth;
  final exits = <RoundExit?>[];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
  });
  setUp(() async {
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.init();
    apiary = await repo.addApiary('Пасіка');
    for (final (i, n) in const [(0, 'Вулик 1'), (1, 'Вулик 2'), (2, 'Вулик 12')]) {
      await repo.addElement(apiary, i * 2, 0, label: n);
    }
    hives = await repo.listElements(apiary);
    for (final (i, h) in hives.indexed) {
      await repo.linkQr('код-${h.label!.split(' ').last}', h.entity);
      expect(i, lessThan(3));
    }
    codes = StreamController<String>.broadcast();
    VoiceRoundScreen.debugCodes = codes.stream;
    ears = FakeEars();
    mouth = FakeMouth();
    exits.clear();
  });
  tearDown(() async {
    VoiceRoundScreen.debugCodes = null;
    await codes.close();
    AppTextScale.value.value = AppTextScale.levels.first;
    await repo.db.close();
  });

  Future<void> settle(WidgetTester tester, [int n = 6]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> open(WidgetTester tester, {Size size = const Size(360, 800)}) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size * 2;
    addTearDown(tester.view.reset);
    AppTextScale.value.value = AppTextScale.levels.last;
    final a = (await tester.runAsync(() => repo.getApiary(apiary)))!;
    await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        builder: (_, c) => AppTextScale.apply(c!),
        home: Builder(
            builder: (ctx) => TextButton(
                onPressed: () async => exits.add(await Navigator.push<RoundExit>(
                    ctx, MaterialPageRoute(builder: (_) => VoiceRoundScreen(repo: repo, apiary: a, ears: ears, mouth: mouth)))),
                child: const Text('обхід')))));
    await tester.tap(find.text('обхід'));
    await settle(tester);
  }

  Finder stage(String s) => find.byKey(ValueKey('round-$s'));
  MapElement hive(String n) => hives.firstWhere((h) => h.label == n);

  Future<Map<String, String?>> latest(WidgetTester tester, String n) async {
    return (await tester.runAsync(() async {
      final v = await repo.latestParameterValues(hive(n).entity);
      return {for (final p in await repo.listParameters()) if ((v[p.id] ?? '').isNotEmpty) p.baseKey ?? p.name: v[p.id]};
    }))!;
  }

  final today = Repository.formatVisitDate(DateTime.now());

  testWidgets('наліпка → «матка є, сім вуличок, зберегти» → вголос → знову камера → наступний', (tester) async {
    await open(tester);
    expect(stage('scan'), findsOneWidget);
    expect(ears.listening, isTrue, reason: 'на камері чекає й номер уголос');
    codes.add('код-1');
    await settle(tester);
    expect(stage('listen'), findsOneWidget);
    expect(find.text('Вулик 1'), findsOneWidget);
    ears.phrase('матка є');
    ears.phrase('сім вуличок');
    await settle(tester, 2);
    expect(find.text('7 вуличок'), findsOneWidget);
    mouth.wait = true;
    ears.phrase('зберегти');
    await settle(tester);
    expect(stage('saved'), findsOneWidget);
    expect(mouth.said.single, allOf(contains('Вулик 1'), contains('7 вуличок')));
    expect(ears.listening, isFalse, reason: 'поки говорить сам - не слухає себе');
    final v = await latest(tester, 'Вулик 1');
    expect(v['bee_frames'], '7');
    expect(v['queen_mark'], 'Без кольору');
    expect(v['visit_start'], today);
    mouth.done();
    await settle(tester, 20);
    expect(stage('scan'), findsOneWidget);
    expect(ears.listening, isTrue);
    expect(find.text(tr.roundProgress(1, 3)), findsOneWidget);
    // та сама наліпка ще в кадрі - вулик удруге не відкривається
    codes.add('код-1');
    await settle(tester);
    expect(stage('scan'), findsOneWidget);
    codes.add('код-2');
    await settle(tester);
    expect(find.text('Вулик 2'), findsOneWidget);
    ears.phrase('без змін');
    await settle(tester, 24);
    expect((await latest(tester, 'Вулик 2'))['visit_start'], today);
    expect((await latest(tester, 'Вулик 2'))['bee_frames'], isNull);
    ears.phrase('закінчити обхід');
    await settle(tester);
    expect(exits.single!.done, 2);
    expect(ears.disposed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('наліпки немає - номер уголос; такого вулика немає - каже', (tester) async {
    await open(tester);
    ears.phrase('вулик сорок');
    await settle(tester);
    expect(mouth.said.last, tr.roundNoHive(40));
    expect(stage('scan'), findsOneWidget);
    expect(ears.listening, isTrue);
    ears.phrase('дванадцять');
    await settle(tester);
    expect(stage('listen'), findsOneWidget);
    expect(find.text('Вулик 12'), findsOneWidget);
  });

  testWidgets('«зберегти» й нічого не почуто - перепитує, нічого не записано', (tester) async {
    await open(tester);
    codes.add('код-1');
    await settle(tester);
    ears.phrase('гудуть гарно');
    ears.phrase('зберегти');
    await settle(tester, 10);
    expect(stage('listen'), findsOneWidget);
    expect(mouth.said.last, tr.roundNotHeard);
    expect((await latest(tester, 'Вулик 1'))['visit_start'], isNull);
  });

  testWidgets('«виправити»: записане скасовано, той самий вулик слухає знову', (tester) async {
    await open(tester);
    codes.add('код-1');
    await settle(tester);
    mouth.wait = true;
    ears.phrase('шість вуличок зберегти');
    await settle(tester);
    expect((await latest(tester, 'Вулик 1'))['bee_frames'], '6');
    await tester.tap(find.byKey(const ValueKey('round-fix')));
    await settle(tester);
    expect(stage('listen'), findsOneWidget);
    expect((await latest(tester, 'Вулик 1'))['bee_frames'], isNull);
    expect((await latest(tester, 'Вулик 1'))['visit_start'], isNull);
    ears.phrase('п\'ять вуличок зберегти');
    await settle(tester, 24);
    expect((await latest(tester, 'Вулик 1'))['bee_frames'], '5');
    // з камери теж можна: «виправити»
    ears.phrase('виправити');
    await settle(tester);
    expect(stage('listen'), findsOneWidget);
    expect((await latest(tester, 'Вулик 1'))['bee_frames'], isNull);
  });

  testWidgets('кнопки - те саме без голосу: «Зберегти», «Без змін», олівець - рукою', (tester) async {
    await open(tester);
    codes.add('код-1');
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('round-no-change')));
    await settle(tester, 20);
    expect((await latest(tester, 'Вулик 1'))['visit_start'], today);
    codes.add('код-2');
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('round-by-hand')));
    await settle(tester);
    expect(exits.single!.hive!.elementId, hive('Вулик 2').id);
  });

  testWidgets('системне «назад»: з вулика - на камеру, з камери - кінець', (tester) async {
    await open(tester);
    codes.add('код-1');
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(stage('scan'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(exits.single!.done, 0);
  });

  for (final s in [EarsState.noModel, EarsState.noMic, EarsState.unavailable]) {
    testWidgets('голосу немає (${s.name}): наліпка відкриває звичайну форму', (tester) async {
      ears.state = s;
      await open(tester);
      expect(stage('scan'), findsOneWidget);
      codes.add('код-2');
      await settle(tester);
      expect(exits.single!.hive!.elementId, hive('Вулик 2').id);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('невідома наліпка - повертає її код (прив\'язати)', (tester) async {
    await open(tester);
    codes.add('чужий код');
    await settle(tester);
    expect(exits.single!.code, 'чужий код');
  });

  testWidgets('тиша 10 хвилин - обхід закінчується сам, мікрофон вимкнено', (tester) async {
    await open(tester);
    await tester.pump(VoiceRoundScreen.idle + const Duration(seconds: 1));
    await settle(tester);
    expect(exits.single!.done, 0);
    expect(ears.listening, isFalse);
  });

  testWidgets('застосунок сховали - не слухає; повернулись - слухає далі', (tester) async {
    await open(tester);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(tester, 2);
    expect(ears.listening, isFalse);
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(tester, 2);
    expect(ears.listening, isTrue);
  });

  for (final size in const [Size(320, 568), Size(360, 640), Size(412, 915), Size(800, 360), Size(1280, 800)]) {
    testWidgets('усе вміщується: ${size.width.round()}×${size.height.round()}', (tester) async {
      await tester.runAsync(() async {
        for (final n in ['Медові рамки', 'Вага корпуса з медом', 'Кількість відкритого розплоду']) {
          final p = await repo.addParameter(n, dataType: DataTypes.int_);
          final now = await repo.attachedParameterIds(hive('Вулик 1').entity, elType: 'hive');
          await repo.setAttachedParameters([...now, p], hive('Вулик 1').entity);
        }
      });
      await open(tester, size: size);
      expect(tester.takeException(), isNull);
      codes.add('код-1');
      await settle(tester);
      expect(tester.takeException(), isNull);
      ears.phrase('матка жовта сім вуличок медові рамки чотири кількість відкритого розплоду п\'ять нотатка підклав дві рамки вощини й дав сироп');
      await settle(tester, 2);
      expect(tester.takeException(), isNull);
      final save = tester.getRect(find.byKey(const ValueKey('round-save')));
      expect(save.bottom, lessThanOrEqualTo(size.height));
      expect(save.height, greaterThanOrEqualTo(48));
      mouth.wait = true;
      ears.phrase('зберегти');
      await settle(tester);
      expect(stage('saved'), findsOneWidget);
      expect(tester.takeException(), isNull);
      mouth.done();
      await settle(tester, 20);
    });
  }

  test('віджет на екрані телефона: посилання обходу', () {
    expect(RoundWidgetText.isRound(Uri.parse('vulyk://round')), isTrue);
    expect(RoundWidgetText.isRound(Uri.parse('vulyk://join?t=1')), isFalse);
    expect(RoundWidgetText.isRound(Uri.parse('https://round')), isFalse);
  });
}
