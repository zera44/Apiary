import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:apiary/data/database.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/data/visit_save.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/logic/app_part.dart';
import 'package:apiary/logic/modules.dart';
import 'package:apiary/main.dart';
import 'package:apiary/screens/helpers_screen.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/voice_round_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/services/round_voice.dart';
import 'package:apiary/services/sharing.dart';
import 'package:apiary/tutorial/guided.dart';
import 'package:apiary/ui/characteristics_panel.dart';
import 'package:apiary/ui/grid_view.dart';
import 'package:apiary/ui/menu_pill.dart';
import 'package:apiary/ui/mode_toggle.dart';
import 'package:apiary/ui/scan_hive_button.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test/fake_auth.dart';
import '../test/fake_voice.dart';

/// Знімки всього застосунку (вибір частини, пасіки, карта, обхід голосом, склад, фінанси, меню, вікна «?»): W/H/TOP/NAV, SHOTS_OUT.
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

  testWidgets('частини', timeout: const Timeout(Duration(minutes: 4)), (tester) async {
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
      // телефон боком: рядок нижче за екран ще не намальовано - прокрутити до нього
      for (var i = 0; i < 12 && f.evaluate().isEmpty; i++) {
        final lists = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable();
        if (lists.evaluate().isEmpty) break;
        await tester.drag(lists.last, const Offset(0, -80), warnIfMissed: false);
        await settle(3);
      }
      await tester.ensureVisible(f.first);
      await settle(2);
      await tester.tap(f.first);
      await settle(6);
    }

    Future<void> target(String name) async {
      final t = find.byWidgetPredicate((w) => w is TourTarget && w.name == name);
      if (t.evaluate().isNotEmpty) await tester.ensureVisible(t.last);
      await settle(2);
      final r = TourTarget.rectOf(name);
      expect(r, isNotNull, reason: name);
      // плитка, вища за екран (телефон боком), - по видимій частині
      final h = tester.view.physicalSize.height / tester.view.devicePixelRatio;
      await tester.tapAt(Offset(r!.center.dx, r.height > h * .6 ? math.min(r.center.dy, h * .55) : r.center.dy));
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
    final codes = StreamController<String>.broadcast();
    VoiceRoundScreen.debugCodes = codes.stream;
    await tester.runAsync(() async {
      final a = (await repo.listApiaries()).first;
      final first = (await repo.listElements(a.id)).first;
      await repo.linkQr('11111111-1111-4111-8111-111111111111', first.entity);
      await saveVisit(repo, first.entity, {for (final p in await repo.attachedParameters(first.entity, elType: 'hive')) if (p.baseKey == 'bee_frames') p.id: '6'},
          elType: 'hive');
    });
    await tester.pumpWidget(RepaintBoundary(key: root, child: ApiaryApp(repo: repo, auth: auth)));
    await settle();
    await snap('00_vybir');
    await tap(find.byKey(const ValueKey('part-choice-rounds')));
    await snap('01_vhid');
    await menu();
    await snap('02_menu');
    await back();
    if (!one) {
      await tap(find.byKey(const ValueKey('lesson-help')));
      await snap('03_uroky_pasiky');
      await back();
      await tap(find.text('Змінити'));
      await snap('04_zminyty');
      await back();
      await target('apiaries-card-0');
      await snap('05_mapa');
    }
    await tap(find.byKey(const ValueKey('lesson-help')));
    await snap('05_uroky_mapa');
    await back();
    await tap(find.byType(ModeToggle));
    await snap('06_shcho_stavymo');
    await tap(find.byKey(const ValueKey('tray-row')));
    final grid = tester.widget<InfiniteGrid>(find.byType(InfiniteGrid).first).controller;
    final box = tester.renderObject<RenderBox>(find.byType(InfiniteGrid).first);
    await tester.tapAt(box.localToGlobal(grid.cellRect(1, 3).center));
    await settle(6);
    await snap('06_riad_iz_10');
    await tap(find.byKey(const ValueKey('tray-done')));
    await snap('06_pislia_riadu');
    // обхід голосом
    await tap(find.byType(ScanHiveButton));
    await snap('40_obkhid_kamera');
    await back();
    final ears = FakeEars(), mouth = FakeMouth();
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    unawaited(nav.push(MaterialPageRoute<void>(builder: (_) => VoiceRoundScreen(repo: repo, ears: ears, mouth: mouth))));
    await settle(8);
    await snap('41_obkhid_nalipka');
    codes.add('11111111-1111-4111-8111-111111111111');
    await settle(8);
    await snap('42_obkhid_slukhaie');
    ears.phrase('матка є сім вуличок');
    await settle(4);
    await snap('43_obkhid_pochuto');
    mouth.wait = true;
    ears.phrase('зберегти');
    await settle(6);
    await snap('44_obkhid_zapysano');
    mouth.done();
    await settle(20);
    await snap('45_obkhid_dali');
    await tap(find.byKey(const ValueKey('round-finish')));
    // картка вулика: по першому вулику карти
    await tester.tapAt(box.localToGlobal(grid.cellRect(0, 0).center));
    await settle(8);
    await snap('07_vulyk');
    await tester.scrollUntilVisible(find.text('Що записувати'), 120,
        scrollable: find.descendant(of: find.byType(CharacteristicsPanel), matching: find.byType(Scrollable)).last);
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
    await tap(find.byKey(const ValueKey('settings-more')));
    await snap('12_dodatkovo');
    await back();
    await back();
    if (!one) {
      SharingService.current = SharingService(null, null);
      unawaited(nav.push(MaterialPageRoute<void>(builder: (_) => HelpersScreen(repo: repo))));
      await settle(6);
      await snap('13_pomichnyky');
      await back();
    }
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
    await tap(find.byKey(const ValueKey('lesson-help')));
    await snap('25_uroky_sklad');
    await back();
    await tap(find.byKey(const ValueKey('part-fin')));
    await snap('30_finansy');
    await tap(find.byKey(const ValueKey('lesson-help')));
    await snap('31_uroky_fin');
    await back();
    await menu();
    await snap('31_menu_fin');
    for (final (n, name) in const [(32, 'Рахунки'), (33, 'Статистика'), (34, 'Операції'), (35, 'Категорії')]) {
      await item(name);
      await snap('${n}_$name');
      await menu();
    }
    await back();
    await tap(find.byKey(const ValueKey('part-rounds')));
    await tap(find.byKey(const ValueKey('part-fin')));
    await tap(find.byKey(const ValueKey('fin-add-expense')));
    await snap('37_vytrata');
    final money = FakeEars();
    debugEars = () => money;
    await tap(find.byKey(const ValueKey('fin-say')));
    await snap('38_skazaty');
    money.phrase('цукор вісімсот гривень');
    await settle(10);
    await snap('39_skazano');
    debugEars = null;
    await tester.pumpWidget(const SizedBox());
    await settle(4);
    await tester.pump(const Duration(minutes: 12));
    await codes.close();
  });
}
