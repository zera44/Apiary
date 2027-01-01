import 'dart:convert';
import 'dart:io';

import 'package:apiary/assistant/assistant_chat_screen.dart';
import 'package:apiary/assistant/assistant_model.dart';
import 'package:apiary/assistant/assistant_queue.dart';
import 'package:apiary/assistant/assistant_store.dart';
import 'package:apiary/data/database.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/models.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/data/whats_new.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/screens/apiary_list_screen.dart';
import 'package:apiary/screens/backups_screen.dart';
import 'package:apiary/screens/fin_accounts_screen.dart';
import 'package:apiary/screens/fin_categories_screen.dart';
import 'package:apiary/screens/fin_category_screen.dart';
import 'package:apiary/screens/fin_import_screen.dart';
import 'package:apiary/screens/fin_stats_screen.dart';
import 'package:apiary/screens/fin_transfers_screen.dart';
import 'package:apiary/screens/new_apiary_screen.dart';
import 'package:apiary/screens/notify_settings_screen.dart';
import 'package:apiary/screens/template_editor_screen.dart';
import 'package:apiary/screens/feedback_screen.dart';
import 'package:apiary/screens/fin_add_screen.dart';
import 'package:apiary/screens/finance_screen.dart';
import 'package:apiary/screens/helpers_screen.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/parameters_screen.dart';
import 'package:apiary/screens/qr_generate_screen.dart';
import 'package:apiary/screens/settings_screen.dart';
import 'package:apiary/screens/stock_screen.dart';
import 'package:apiary/screens/templates_screen.dart';
import 'package:apiary/screens/tutorial_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/ui/first_hints.dart';
import 'package:apiary/ui/settings_part.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test/widget_test.dart' show FakeAuth;

/// АУДИТ підписів: на кожному з п'яти розмірів шрифту - чи не обрізано текст («…»,
/// зайві рядки) і чи не розірвано слово посеред («упаковк|а»). Шрифт - справжній Roboto
/// (як на телефоні), а не тестовий. Підсумок - у консолі (`FIT …`) і в LABEL_FIT_OUT.
/// Запуск: `flutter test test_bench/label_fit_audit_test.dart`.
void main() {
  late Repository repo;
  late Apiary apiary;
  final rows = <Map<String, Object?>>[];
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
    final apiaryId = await repo.addApiary('Біля хати');
    apiary = (await repo.getApiary(apiaryId))!;
    for (var i = 0; i < 6; i++) {
      await repo.addElement(apiaryId, i % 3, i ~/ 3, label: 'Вулик ${i + 1}');
    }
    final sugar = await repo.addStockItem('Цукор', 'кг');
    await repo.receiveStock(sugar, 50, total: 1500);
    for (final n in ['Апістан', 'Рамки', 'Вощина']) {
      final id = await repo.addStockItem(n, 'шт');
      await repo.receiveStock(id, 20, total: 400);
    }
    final exp = await repo.listFinCategories(kind: kFinExpense);
    for (var i = 0; i < 6; i++) {
      await repo.addFinOp(kind: kFinExpense, categoryId: exp[i % exp.length].id, amount: 100.0 + i * 37, date: DateTime.now());
    }
    await repo.addTemplate('Ряд 2×3', 2, 3, {});
  });

  tearDown(() async => repo.db.close());

  tearDownAll(() {
    final out = Platform.environment['LABEL_FIT_OUT'];
    if (out != null && out.isNotEmpty) File(out).writeAsStringSync(const JsonEncoder.withIndent(' ').convert(rows));
    for (final r in rows) {
      // ignore: avoid_print
      print('FIT ${jsonEncode(r)}');
    }
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  final letter = RegExp(r"[\p{L}'’]", unicode: true);

  /// Обрізані й розірвані тексти на екрані.
  void check(WidgetTester tester, String screen, double scale) {
    final screenRect = Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
    for (final e in find.byType(RichText).evaluate()) {
      final p = e.renderObject as RenderParagraph;
      if (!p.attached || !p.hasSize || p.size.isEmpty) continue;
      final box = MatrixUtils.transformRect(p.getTransformTo(null), Offset.zero & p.size);
      if (!screenRect.overlaps(box)) continue;
      final text = p.text.toPlainText(includeSemanticsLabels: false);
      if (text.trim().isEmpty) continue;
      // значки (шрифти значків) - не текст
      if (!text.contains(letter)) continue;
      String? issue;
      if (p.didExceedMaxLines) issue = 'обрізано';
      if (issue == null) {
        double y(int i) => p.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dy;
        for (var i = 1; i < text.length; i++) {
          if (!letter.hasMatch(text[i]) || !letter.hasMatch(text[i - 1])) continue;
          if (y(i) > y(i - 1) + 1) {
            issue = 'слово розірвано: «${text.substring(i - 1 < 8 ? 0 : i - 8, i)}|${text.substring(i, (i + 6).clamp(0, text.length))}»';
            break;
          }
        }
      }
      if (issue != null) {
        rows.add({'scale': scale, 'screen': screen, 'text': text.replaceAll('\n', ' '), 'issue': issue,
          'width': p.size.width.round(), 'maxWidth': p.constraints.maxWidth.round(), 'fontSize': p.text.style?.fontSize});
      }
    }
  }

  Future<void> open(WidgetTester tester, Widget screen, double scale) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // заголовок вікна - стиль теми без шрифту: на телефоні це Roboto, у тестах -
    // квадратний тестовий шрифт; для обміру - Roboto
    final theme = buildAppTheme();
    await tester.pumpWidget(MaterialApp(
      theme: theme.copyWith(
          dialogTheme: theme.dialogTheme
              .copyWith(titleTextStyle: theme.dialogTheme.titleTextStyle?.copyWith(fontFamily: 'Roboto'))),
      builder: (c, child) =>
          MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
      home: screen,
    ));
    await settle(tester);
  }

  Future<void> tapTarget(WidgetTester tester, String name) async {
    final f = find.byWidgetPredicate((w) => w.runtimeType.toString() == 'TourTarget' && (w as dynamic).name == name);
    await tester.ensureVisible(f.first);
    await tester.pump();
    await tester.tap(f.first, warnIfMissed: false);
    await settle(tester);
  }

  final screens = <String, Widget Function()>{
    'Мої пасіки': () => ApiaryListScreen(repo: repo),
    'Помічники': () => HelpersScreen(repo: repo),
    'Склад (прихід)': () => StockScreen(repo: repo),
    'Склад (списання)': () => StockScreen(repo: repo, initialTab: StockOp.writeOff),
    'Склад (ревізія)': () => StockScreen(repo: repo, initialTab: StockOp.inventory),
    'Фінанси': () => FinanceScreen(repo: repo),
    'Операції': () => FinHistoryScreen.thisMonth(repo: repo),
    'Нова витрата': () => FinAddScreen(repo: repo),
    'Новий дохід': () => FinAddScreen(repo: repo, kind: kFinIncome),
    'Рахунки': () => FinAccountsScreen(repo: repo),
    'Новий рахунок': () => FinAccountScreen(repo: repo),
    'Перекази': () => FinTransfersScreen(repo: repo),
    'Новий переказ': () => FinTransferScreen(repo: repo),
    'Статистика': () => FinStatsScreen(repo: repo),
    'Категорії': () => FinCategoriesScreen(repo: repo),
    'Нова категорія': () => FinCategoryScreen(repo: repo),
    'Імпорт з Excel': () => FinImportScreen(repo: repo),
    'Нова пасіка': () => NewApiaryScreen(repo: repo),
    'Акаунт і дані': () => SettingsScreen(repo: repo, part: SettingsPart.account),
    'Налаштування / Шаблони': () => SettingsScreen(repo: repo, part: SettingsPart.templates),
    'Сповіщення': () => NotifySettingsScreen(repo: repo),
    'Резервні копії': () => BackupsScreen(repo: repo),
    'Редактор шаблону': () => TemplateEditorScreen(repo: repo),
    'Налаштування': () => SettingsScreen(repo: repo),
    'Модулі': () => SettingsScreen(repo: repo, part: SettingsPart.modules),
    'Шаблони': () => TemplatesScreen(repo: repo),
    'Параметри (каталог)': () => ParametersScreen.catalog(repo: repo),
    'QR-наліпки': () => QrGenerateScreen(repo: repo, apiary: apiary),
    'Навчання': () => TutorialScreen(realRepo: repo, openSandbox: () async => repo),
    'Що нового': () => WhatsNewScreen(release: const Release('9.9', ['Перша новина'], ['Виправлення'])),
    'Зворотний зв\'язок': () => FeedbackScreen(repo: repo),
    'ШІ-помічник': () =>
        AssistantChatScreen(repo: repo, queue: AssistantQueue(repo, AssistantStore(repo.db), DemoAssistantModel())),
    'Головний': () => HomeScreen(repo: repo, auth: FakeAuth(signedIn: true)),
  };

  for (final scale in AppTextScale.levels) {
    for (final name in screens.keys) {
      testWidgets('$name - шрифт $scale', (tester) async {
        await open(tester, screens[name]!(), scale);
        check(tester, name, scale);
        tester.takeException();
      });
    }
    testWidgets('Склад: нова номенклатура - шрифт $scale', (tester) async {
      await open(tester, StockScreen(repo: repo), scale);
      await tapTarget(tester, 'stock-add');
      check(tester, 'Нова номенклатура', scale);
      tester.takeException();
    });
    testWidgets('Склад: вікно списання - шрифт $scale', (tester) async {
      await open(tester, StockScreen(repo: repo, initialTab: StockOp.writeOff), scale);
      await tapTarget(tester, 'stock-out-0');
      check(tester, 'Вікно списання', scale);
      tester.takeException();
    });
    testWidgets('Склад: ревізія списком - шрифт $scale', (tester) async {
      await open(tester, StockScreen(repo: repo, initialTab: StockOp.inventory), scale);
      await tapTarget(tester, 'stock-view-list');
      check(tester, 'Ревізія списком', scale);
      tester.takeException();
    });
  }
}
