import 'dart:io';
import 'dart:ui' as ui;

import 'package:apiary/data/database.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/logic/app_part.dart';
import 'package:apiary/logic/modules.dart';
import 'package:apiary/main.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/ui/start_screen.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test/widget_test.dart' show FakeAuth;

/// Знімки частин застосунку (вибір, Обходи, Склад, Фінанси, їхні меню й «Навчання»): W/H/TOP/NAV, SHOTS_OUT.
void main() {
  int env(String k, int d) => int.tryParse(Platform.environment[k] ?? '') ?? d;
  final screen = Size(env('W', 360).toDouble(), env('H', 800).toDouble());
  final out = Platform.environment['SHOTS_OUT'] ?? 'shots_parts';
  final root = GlobalKey();

  late Repository repo;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppIcons.load();
    WhatsNewScreen.enabled = false;
    HomeScreen.autoIntro = false;
    ApiaryApp.listenLinks = false;
    final flutter = Platform.environment['FLUTTER_ROOT'] ??
        File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
    final sdk = '$flutter/bin/cache/artifacts/material_fonts';
    final roboto = FontLoader('Roboto');
    for (final w in ['Regular', 'Medium', 'Bold', 'Black']) {
      roboto.addFont(Future.value(ByteData.view(File('$sdk/Roboto-$w.ttf').readAsBytesSync().buffer)));
    }
    await roboto.load();
    for (final d in Directory('${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev')
        .listSync()
        .where((d) => d.path.contains('flutter_tabler_icons-'))) {
      final f = File('${d.path}/assets/fonts/tabler-icons.ttf');
      final l = FontLoader('packages/flutter_tabler_icons/tabler-icons')
        ..addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
      await l.load();
    }
  });

  // база - поза тестом: у його зупиненому часі запити до неї чекали б вічно
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.prepareLikeFreshInstall();
    final a = await repo.addApiary('Біля хати');
    for (var i = 0; i < 4; i++) {
      await repo.addElement(a, i % 2, i ~/ 2, label: 'Вулик ${i + 1}');
    }
    for (final n in ['Апістан', 'Цукор', 'Вощина', 'Рамки']) {
      await repo.receiveStock(await repo.addStockItem(n, n == 'Цукор' ? 'кг' : 'шт'), 20, total: 400);
    }
    final exp = await repo.listFinCategories(kind: kFinExpense);
    for (var i = 0; i < 3; i++) {
      await repo.addFinOp(kind: kFinExpense, categoryId: exp[i].id, amount: 250.0 * (i + 1), date: DateTime.now());
    }
    await repo.setMeta('intro_done', '1');
    await repo.setMeta('lesson_basics_done', '1');
    await Modules.setAll(repo, AppModule.values.toSet());
  });
  tearDown(() => repo.db.close());

  testWidgets('частини', timeout: const Timeout(Duration(minutes: 3)), (tester) async {
    AppParts.ask = true;
    AppParts.repo = repo;
    AppStartScreen.opened = false;
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = screen * 2;
    final pad = FakeViewPadding(top: env('TOP', 37) * 2, bottom: env('NAV', 44) * 2);
    tester.view.padding = pad;
    tester.view.viewPadding = pad;
    AppTextScale.value.value = AppTextScale.levels.last;

    Future<void> settle([int n = 10]) async {
      for (var i = 0; i < n; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    Future<void> snap(String name) async {
      await settle(4);
      final b = root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final img = await b.toImage(pixelRatio: 1.5);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png!.buffer.asUint8List());
      });
      expect(tester.takeException(), isNull, reason: name);
    }

    await tester.pumpWidget(RepaintBoundary(key: root, child: ApiaryApp(repo: repo, auth: FakeAuth(signedIn: true))));
    await settle();
    await snap('00_vybir');
    await tester.ensureVisible(find.byKey(const ValueKey('part-choice-rounds')));
    await tester.tap(find.byKey(const ValueKey('part-choice-rounds')));
    await settle();
    await snap('01_obkhody');

    Future<void> menu(String title, String shot) async {
      await tester.tap(find.text(title).first);
      await settle(6);
      await snap(shot);
    }

    Future<void> learn(String shot) async {
      final t = find.descendant(of: find.byType(Drawer), matching: find.text('Навчання'));
      // телефон боком: меню довше за екран, нижніх рядків ще немає
      if (t.evaluate().isEmpty) {
        await tester.scrollUntilVisible(t, 80,
            scrollable: find.descendant(of: find.byType(Drawer), matching: find.byType(Scrollable)).first);
      }
      await tester.ensureVisible(t);
      await settle(2);
      await tester.tap(t);
      await settle();
      await snap(shot);
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      await tester.binding.handlePopRoute();
      await settle();
    }

    await tester.tap(find.text('Мої пасіки'));
    await settle();
    await snap('02_pasiky');
    await menu('Мої пасіки', '03_menu_obkhody');
    await learn('04_navchannia_obkhody');
    for (final (p, title, n) in const [(AppPart.stock, 'Склад', 1), (AppPart.fin, 'Фінанси', 2)]) {
      await tester.tap(find.byKey(ValueKey('part-${p.name}')));
      await settle();
      await snap('${n}0_${p.name}');
      await menu(title, '${n}1_menu_${p.name}');
      await learn('${n}2_navchannia_${p.name}');
    }
    await tester.pumpWidget(const SizedBox());
    await settle(4);
    await tester.pump(const Duration(minutes: 3));
  });
}
