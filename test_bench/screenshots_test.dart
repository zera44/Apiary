import 'dart:convert';
import 'dart:io';
import 'package:apiary/data/database.dart';
import 'package:apiary/data/fin_accounts.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/models.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/screens/fin_accounts_screen.dart';
import 'package:apiary/screens/fin_category_screen.dart';
import 'package:apiary/screens/fin_stats_screen.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/notify_settings_screen.dart';
import 'package:apiary/screens/settings_screen.dart';
import 'package:apiary/screens/stock_screen.dart';
import 'package:apiary/screens/tutorial_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/ui/first_hints.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../test/widget_test.dart' show FakeAuth;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:apiary/screens/qr_scan_screen.dart' show qrCameraAvailable;

/// Знімки екранів, де треба гортати, - з реальними шрифтами: перший (що видно на телефоні)
/// й довгий (увесь екран). Запуск: `SHOTS_OUT=/tmp/shots flutter test test_bench/screenshots_test.dart`.
void main() {
  late Repository repo;
  late String apiaryId;
  late Apiary apiary;
  final rows = <Map<String, Object?>>[];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
    Hints.enabled = false;
    WhatsNewScreen.enabled = false;
    HomeScreen.mapBackdrop = false;
    HomeScreen.autoIntro = false;
  });

  setUp(() async {
    final db = await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
    repo = Repository(db);
    await repo.init();
    // типові дані
    apiaryId = await repo.addApiary('Біля хати');
    await repo.addApiary('Лісова');
    apiary = (await repo.getApiary(apiaryId))!;
    for (var i = 0; i < 6; i++) {
      await repo.addElement(apiaryId, i % 3, i ~/ 3, label: 'Вулик ${i + 1}');
    }
    final sugar = await repo.addStockItem('Цукор', 'кг');
    await repo.receiveStock(sugar, 50, total: 1500);
    for (final n in ['Апістан', 'Рамки', 'Вощина', 'Банки', 'Мед соняшниковий']) {
      final id = await repo.addStockItem(n, 'шт');
      await repo.receiveStock(id, 20, total: 400);
    }
    final exp = await repo.listFinCategories(kind: kFinExpense);
    final inc = await repo.listFinCategories(kind: kFinIncome);
    for (var i = 0; i < 12; i++) {
      await repo.addFinOp(
          kind: kFinExpense,
          categoryId: exp[i % exp.length].id,
          amount: 100.0 + i * 37,
          date: DateTime.now().subtract(Duration(days: i % 5)));
    }
    for (var i = 0; i < 3; i++) {
      await repo.addFinOp(
          kind: kFinIncome, categoryId: inc[i % inc.length].id, amount: 5000.0 + i * 700, date: DateTime.now());
    }
    final cash = (await repo.listFinAccounts()).first;
    final card = await repo.addFinAccount('Картка', icon: 'card', startBalance: 3000);
    await repo.addFinAccount('Заощадження', icon: 'savings', startBalance: 12000);
    await repo.addFinTransfer(fromId: cash.id, toId: card, amount: 500, date: DateTime.now());
    await repo.addTemplate('Ряд 2×3', 2, 3, {});
  });

  tearDown(() async => repo.db.close());

  tearDownAll(() {
    final out = Platform.environment['SCROLL_AUDIT_OUT'];
    if (out != null && out.isNotEmpty) File(out).writeAsStringSync(const JsonEncoder.withIndent(' ').convert(rows));
    // ignore: avoid_print
    for (final r in rows) print('AUDIT ${jsonEncode(r)}');
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Відкрити [screen] на екрані [size] і виміряти: найбільший вертикальний Scrollable.
  Future<void> measure(WidgetTester tester, String group, String name, Widget screen, Size size,
      {Future<void> Function(WidgetTester)? before}) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: screen));
    await settle(tester);
    if (before != null) {
      await before(tester);
      await settle(tester);
    }
    double extent = 0, viewport = 0;
    var scrollables = 0;
    for (final e in find.byType(Scrollable).evaluate()) {
      final st = (e as StatefulElement).state as ScrollableState;
      final dir = st.axisDirection;
      if (dir != AxisDirection.down && dir != AxisDirection.up) continue;
      scrollables++;
      final pos = st.position;
      if (pos.viewportDimension >= viewport) {
        viewport = pos.viewportDimension;
        extent = pos.maxScrollExtent;
      }
    }
    final err = tester.takeException();
    rows.add({
      'group': group,
      'screen': name,
      'size': '${size.width.toInt()}x${size.height.toInt()}',
      'scrollables': scrollables,
      'viewport': viewport.round(),
      'overflowDp': extent.round(),
      'error': err == null ? null : '$err'.split('\n').first,
    });
  }


  // куди класти знімки (SHOTS_OUT) і де шукати шрифти: Roboto - у SDK Flutter (FLUTTER_ROOT),
  // значки Tabler - у кеші пакетів (PUB_CACHE, інакше ~/.pub-cache)
  final out = Platform.environment['SHOTS_OUT'] ?? '${Directory.systemTemp.path}/apiary_shots';
  final sdk = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final pubCache = Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache';
  Directory(out).createSync(recursive: true);

  Future<void> loadFonts() async {
    Future<ByteData> bytes(String p) async => ByteData.sublistView(File(p).readAsBytesSync());
    final roboto = FontLoader('Roboto');
    for (final w in ['Regular', 'Medium', 'Bold', 'Light', 'Black']) {
      roboto.addFont(bytes('$sdk/Roboto-$w.ttf'));
    }
    await roboto.load();
    final tabler = FontLoader('packages/flutter_tabler_icons/tabler-icons')
      ..addFont(bytes('$pubCache/hosted/pub.dev/flutter_tabler_icons-1.43.0/assets/fonts/tabler-icons.ttf'));
    await tabler.load();
  }

  Future<void> shoot(WidgetTester tester, String file, Widget screen, Size size, {double? height}) async {
    final h = height ?? size.height;
    await tester.binding.setSurfaceSize(Size(size.width, h));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme().copyWith(textTheme: buildAppTheme().textTheme.apply(fontFamily: 'Roboto')),
        home: screen,
      ),
    ));
    await settle(tester);
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$file.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  // [файл, екран, розмір, скільки не вміщується (з аудиту)]
  final shots = <(String, String Function(), Widget Function(), Size, int)>[
    ('category', () => 'Нова категорія', () => FinCategoryScreen(repo: repo), const Size(412, 915), 1943),
    ('account', () => 'Новий рахунок', () => FinAccountScreen(repo: repo), const Size(412, 915), 1848),
    ('tutorial', () => 'Навчання', () => TutorialScreen(realRepo: repo, openSandbox: () async => repo), const Size(412, 915), 374),
    ('notify', () => 'Сповіщення', () => NotifySettingsScreen(repo: repo), const Size(412, 915), 261),
    ('settings', () => 'Налаштування: Загальне', () => SettingsScreen(repo: repo), const Size(412, 915), 92),
    ('stock', () => 'Склад', () => StockScreen(repo: repo), const Size(360, 780), 242),
    ('stats', () => 'Статистика', () => FinStatsScreen(repo: repo), const Size(360, 780), 184),
  ];

  for (final s in shots) {
    testWidgets('знімок: ${s.$2()}', (tester) async {
      await loadFonts();
      // 1) що видно на телефоні, 2) увесь екран одним довгим знімком
      await shoot(tester, '${s.$1}_view', s.$3(), s.$4);
      await shoot(tester, '${s.$1}_full', s.$3(), s.$4, height: s.$4.height + s.$5 + 8);
    });
  }
}
