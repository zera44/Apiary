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
import 'package:apiary/tutorial/guided.dart';
import 'package:apiary/ui/grid_view.dart';
import 'package:apiary/ui/menu_pill.dart';
import 'package:apiary/ui/mode_toggle.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test/fake_auth.dart';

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
    await repo.addApiary('Лісова');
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
    HomeScreen.partOpened = false;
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

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f.first);
      await settle(2);
      await tester.tap(f.first);
      await settle(6);
    }

    Future<void> target(String name) async {
      final r = TourTarget.rectOf(name);
      expect(r, isNotNull, reason: name);
      await tester.tapAt(r!.center);
      await settle(6);
    }

    Future<void> back() async {
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      await tester.binding.handlePopRoute();
      await settle(6);
    }

    /// Пункт відкритого меню (телефон боком: меню довше за екран).
    Future<void> item(String text) async {
      final t = find.descendant(of: find.byType(Drawer), matching: find.text(text));
      if (t.evaluate().isEmpty) {
        await tester.scrollUntilVisible(t, 80,
            scrollable: find.descendant(of: find.byType(Drawer), matching: find.byType(Scrollable)).first);
      }
      await tap(t);
      await settle(4);
    }

    Future<void> menu() => tap(find.byType(MenuPill));

    final one = Platform.environment['ONE'] == '1'; // одна пасіка - одразу її карта
    if (one) await tester.runAsync(() async => repo.deleteApiary((await repo.listApiaries()).last.id));
    final auth = FakeAuth(signedIn: !one);
    if (one) await auth.continueAsGuest();
    await tester.pumpWidget(RepaintBoundary(key: root, child: ApiaryApp(repo: repo, auth: auth)));
    await settle();
    await snap('00_vybir');
    await tap(find.byKey(const ValueKey('part-choice-rounds')));
    await snap('01_vhid');
    await menu();
    await snap('02_menu');
    await item('Навчання');
    await snap('03_navchannia');
    await tester.drag(find.byKey(const ValueKey('lessons-list')), const Offset(0, -900));
    if (find.byKey(const ValueKey('lessons-more')).evaluate().isNotEmpty) await tap(find.byKey(const ValueKey('lessons-more')));
    await tester.drag(find.byKey(const ValueKey('lessons-list')), const Offset(0, -900));
    await snap('03_navchannia_shche');
    await back();
    if (!one) {
      await tap(find.text('Змінити'));
      await snap('04_zminyty');
      await back();
      await target('apiaries-card-0');
      await snap('05_mapa');
      await tap(find.byType(ModeToggle));
      await snap('06_mapa_zminyty');
      await tap(find.byType(ModeToggle));
    }
    // картка вулика: по першому вулику карти
    final grid = tester.widget<InfiniteGrid>(find.byType(InfiniteGrid).first).controller;
    final box = tester.renderObject<RenderBox>(find.byType(InfiniteGrid).first);
    await tester.tapAt(box.localToGlobal(grid.cellRect(0, 0).center));
    await settle(8);
    await snap('07_vulyk');
    await tap(find.text('Що записувати'));
    await snap('08_shcho_zapysuvaty');
    await back();
    await tap(find.text('Оглянути'));
    await snap('09_ohliad');
    await back();
    await back();
    await menu();
    await item('Налаштування');
    await snap('10_menu_nalasht');
    await item('Загальне');
    await snap('11_zahalne');
    await back();
    await tap(find.byKey(const ValueKey('part-stock')));
    await snap('20_sklad');
    await menu();
    await snap('21_menu_sklad');
    await item('Переоблік');
    await snap('22_pereoblik');
    await back();
    await tap(find.text('Прихід'));
    await snap('23_prykhid');
    await back();
    await target('stock-add');
    await snap('24_novyi_tovar');
    await back();
    await menu();
    await item('Навчання');
    await snap('25_navchannia_sklad');
    await back();
    await tap(find.byKey(const ValueKey('part-fin')));
    await snap('30_finansy');
    await menu();
    await snap('31_menu_fin');
    for (final (n, name) in const [(32, 'Рахунки'), (33, 'Статистика'), (34, 'Операції'), (35, 'Категорії')]) {
      await item(name);
      await snap('${n}_$name');
      await menu();
    }
    await item('Навчання');
    await snap('36_navchannia_fin');
    await back();
    await target('fin-add');
    await snap('37_vytrata');
    await back();
    await tester.pumpWidget(const SizedBox());
    await settle(4);
    await tester.pump(const Duration(minutes: 3));
  });
}
