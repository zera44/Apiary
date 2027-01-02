import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:apiary/data/database.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/tutorial/guided.dart';
import 'package:apiary/tutorial/lesson_list.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test/lesson_player.dart';

/// Аудит усіх уроків: знімок на кожній репліці й чи видно те, про що вона каже - ціль не під карткою уроку, не
/// під клавіатурою, не під шапкою, не за краєм екрана. W/H/TOP/NAV - екран телефона, KB - висота клавіатури
/// (0 - без неї), ONLY - один урок, SHOTS_OUT - куди знімки. Рядки HIT, HALF, CUT, OUT - помилки.
void main() {
  double env(String k, double d) => double.tryParse(Platform.environment[k] ?? '') ?? d;
  final out = Platform.environment['SHOTS_OUT'] ?? '${Directory.systemTemp.path}/lesson_audit';
  final size = Size(env('W', 360), env('H', 800));
  final pad = EdgeInsets.only(top: env('TOP', 37), bottom: env('NAV', 44));
  final kb = env('KB', 300);
  final only = Platform.environment['ONLY'] ?? '';
  late Repository repo;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
    WhatsNewScreen.enabled = false;
    HomeScreen.autoIntro = false;
    final flutter = Platform.environment['FLUTTER_ROOT'] ??
        File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
    Future<ByteData> bytes(String p) async => ByteData.sublistView(File(p).readAsBytesSync());
    final roboto = FontLoader('Roboto');
    for (final w in ['Regular', 'Medium', 'Bold', 'Black']) {
      roboto.addFont(bytes('$flutter/bin/cache/artifacts/material_fonts/Roboto-$w.ttf'));
    }
    await roboto.load();
    final cache = Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache';
    final dir = Directory('$cache/hosted/pub.dev').listSync().firstWhere((d) => d.path.contains('flutter_tabler_icons-'));
    await (FontLoader('packages/flutter_tabler_icons/tabler-icons')
          ..addFont(bytes('${dir.path}/assets/fonts/tabler-icons.ttf')))
        .load();
  });
  setUp(() async {
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.init();
  });
  tearDown(() async => repo.db.close());

  for (final id in {for (final p in LessonPlace.values) ...p.lessons}) {
    if (only.isNotEmpty && only != id) continue;
    testWidgets('аудит: $id', (tester) async {
      final root = GlobalKey();
      final p = LessonPlayer(tester, repo)..keyboard = kb;
      await p.open(id, size: size, pad: pad, shots: root, theme: _theme());
      var n = 0;

      Future<void> look(String said) async {
        final file = '${id}_${(n++).toString().padLeft(2, '0')}';
        await tester.runAsync(() async {
          final b = root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final png = await (await b.toImage(pixelRatio: 1.5)).toByteData(format: ui.ImageByteFormat.png);
          File('$out/$file.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(png!.buffer.asUint8List());
        });
        final cards = find.byKey(const ValueKey('lesson-bubble'));
        final card = cards.evaluate().isEmpty ? null : tester.getRect(cards.last);
        final t = p.targetRect;
        final bad = <String>[];
        final keys = tester.view.viewInsets.bottom / tester.view.devicePixelRatio;
        final floor = keys > 0 ? size.height - keys : size.height - pad.bottom;
        if (card == null) {
          bad.add('NOCARD');
        } else {
          if (card.bottom > floor + 1 || card.top < pad.top - 1 || card.left < -1 || card.right > size.width + 1) bad.add('OUT картка');
          if (t != null) {
            final over = t.intersect(card.deflate(2));
            if (over.width > 0 && over.height > 0) {
              // під карткою цілком - елемента просто не видно; наполовину - помилка
              bad.add(over.height >= t.height - 2 ? 'HIT' : 'HALF ${over.height.round()} з ${t.height.round()}');
            }
            final shape = p.target == null ? null : TourTarget.shapeOf(p.target!)?.$1;
            if ((shape ?? t).top < pad.top - 1) bad.add('CUT вгорі');
            if (t.left < -1 || t.right > size.width + 1) bad.add('OUT збоку');
          }
        }
        final e = tester.takeException();
        if (e != null) bad.add('ERROR ${'$e'.split('\n').first}');
        // ignore: avoid_print
        print('AUDIT\t$file\t${p.target ?? '-'}\t${t == null ? '-' : '${t.top.round()}-${t.bottom.round()}'}'
            '\tcard ${card?.top.round()}-${card?.bottom.round()}\t${bad.isEmpty ? 'ok' : bad.join(', ')}\t$said');
      }

      try {
        await p.play(onStep: look, finish: false);
      } on TestFailure catch (e) {
        // ignore: avoid_print
        print('AUDIT\t$id\tSTUCK\t${e.message}');
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 3));
      tester.takeException();
      AppTextScale.lessons.value = 0;
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}

ThemeData _theme() {
  final t = buildAppTheme();
  return t.copyWith(
      textTheme: t.textTheme.apply(fontFamily: 'Roboto'),
      dialogTheme: t.dialogTheme.copyWith(
          titleTextStyle: (t.dialogTheme.titleTextStyle ?? const TextStyle()).copyWith(fontFamily: 'Roboto')));
}
