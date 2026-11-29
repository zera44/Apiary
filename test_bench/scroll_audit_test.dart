import 'dart:convert';
import 'dart:io';

import 'package:apiary/assistant/assistant_chat_screen.dart';
import 'package:apiary/assistant/assistant_model.dart';
import 'package:apiary/assistant/assistant_queue.dart';
import 'package:apiary/assistant/assistant_store.dart';
import 'package:apiary/data/database.dart';
import 'package:apiary/data/fin_accounts.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/models.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/data/whats_new.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/screens/apiary_list_screen.dart';
import 'package:apiary/screens/backups_screen.dart';
import 'package:apiary/screens/feedback_screen.dart';
import 'package:apiary/screens/fin_accounts_screen.dart';
import 'package:apiary/screens/fin_add_screen.dart';
import 'package:apiary/screens/fin_categories_screen.dart';
import 'package:apiary/screens/fin_category_screen.dart';
import 'package:apiary/screens/fin_import_screen.dart';
import 'package:apiary/screens/fin_stats_screen.dart';
import 'package:apiary/screens/fin_transfers_screen.dart';
import 'package:apiary/screens/finance_screen.dart';
import 'package:apiary/screens/helpers_screen.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/new_apiary_screen.dart';
import 'package:apiary/screens/notify_settings_screen.dart';
import 'package:apiary/screens/parameters_screen.dart';
import 'package:apiary/screens/qr_generate_screen.dart';
import 'package:apiary/screens/template_editor_screen.dart';
import 'package:apiary/screens/settings_screen.dart';
import 'package:apiary/screens/stock_screen.dart';
import 'package:apiary/screens/templates_screen.dart';
import 'package:apiary/screens/tutorial_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/ui/app_drawer.dart';
import 'package:apiary/ui/fin_drawer.dart';
import 'package:apiary/ui/first_hints.dart';
import 'package:apiary/ui/nav_drawer.dart';
import 'package:apiary/ui/settings_part.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test/widget_test.dart' show FakeAuth;

/// АУДИТ: на яких екранах треба гортати. Кожен екран відкривається на типових даних
/// (одна пасіка з вуликами, кілька позицій складу, десяток операцій, три рахунки) і
/// міряється: скільки пікселів (dp) не вміщується у вікно. Підсумок - у
/// `scroll_audit.json` (шлях - змінна оточення SCROLL_AUDIT_OUT) і в консолі.
/// Запуск: `SCROLL_AUDIT_OUT=/tmp/audit.json flutter test test_bench/scroll_audit_test.dart`.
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

  const phones = [Size(412, 915), Size(360, 780)];

  Map<String, Widget Function()> screens() => {
        'Мої пасіки / Мої пасіки': () => ApiaryListScreen(repo: repo),
        'Мої пасіки / Нова пасіка': () => NewApiaryScreen(repo: repo),
        'Мої пасіки / Помічники': () => HelpersScreen(repo: repo),
        'Склад / Склад (прихід)': () => StockScreen(repo: repo),
        'Фінанси / Фінанси': () => FinanceScreen(repo: repo),
        'Фінанси / Нова витрата': () => FinAddScreen(repo: repo),
        'Фінанси / Новий дохід': () => FinAddScreen(repo: repo, kind: kFinIncome),
        'Фінанси / Рахунки': () => FinAccountsScreen(repo: repo),
        'Фінанси / Новий рахунок': () => FinAccountScreen(repo: repo),
        'Фінанси / Перекази': () => FinTransfersScreen(repo: repo),
        'Фінанси / Новий переказ': () => FinTransferScreen(repo: repo),
        'Фінанси / Статистика': () => FinStatsScreen(repo: repo),
        'Фінанси / Категорії': () => FinCategoriesScreen(repo: repo),
        'Фінанси / Нова категорія': () => FinCategoryScreen(repo: repo),
        'Фінанси / Імпорт з Excel': () => FinImportScreen(repo: repo),
        'Налаштування / Загальне': () => SettingsScreen(repo: repo),
        'Налаштування / Помічник': () => SettingsScreen(repo: repo, part: SettingsPart.assistant),
        'Налаштування / Шаблони': () => SettingsScreen(repo: repo, part: SettingsPart.templates),
        'Налаштування / Акаунт': () => SettingsScreen(repo: repo, part: SettingsPart.account),
        'Налаштування / Дані': () => SettingsScreen(repo: repo, part: SettingsPart.data),
        'Налаштування / Про застосунок': () => SettingsScreen(repo: repo, part: SettingsPart.about),
        'Налаштування / Сповіщення': () => NotifySettingsScreen(repo: repo),
        'Налаштування / Резервні копії': () => BackupsScreen(repo: repo),
        'Налаштування / Параметри (каталог)': () => ParametersScreen.catalog(repo: repo),
        'QR / Генерація наліпок (6 вуликів)': () => QrGenerateScreen(repo: repo, apiary: apiary),
        'Шаблони / Редактор шаблону': () => TemplateEditorScreen(repo: repo),
        'Інше / Навчання': () => TutorialScreen(realRepo: repo, openSandbox: () async => repo),
        'Інше / Що нового': () =>
            WhatsNewScreen(release: const Release('9.9', ['Перша новина', 'Друга новина', 'Третя новина'], ['Виправлення'])),
        'Інше / Зворотний зв\'язок': () => FeedbackScreen(repo: repo),
        'Інше / Чат ШІ-помічника': () =>
            AssistantChatScreen(repo: repo, queue: AssistantQueue(repo, AssistantStore(repo.db), DemoAssistantModel())),
        'Інше / Головний екран': () => HomeScreen(repo: repo, auth: FakeAuth(signedIn: true)),
      };

  for (final size in phones) {
    for (final name in [
      'Мої пасіки / Мої пасіки',
      'Мої пасіки / Нова пасіка',
      'Мої пасіки / Помічники',
      'Склад / Склад (прихід)',
      'Фінанси / Фінанси',
      'Фінанси / Нова витрата',
      'Фінанси / Новий дохід',
      'Фінанси / Рахунки',
      'Фінанси / Новий рахунок',
      'Фінанси / Перекази',
      'Фінанси / Новий переказ',
      'Фінанси / Статистика',
      'Фінанси / Категорії',
      'Фінанси / Нова категорія',
      'Фінанси / Імпорт з Excel',
      'Налаштування / Загальне',
      'Налаштування / Помічник',
      'Налаштування / Шаблони',
      'Налаштування / Акаунт',
      'Налаштування / Дані',
      'Налаштування / Про застосунок',
      'Налаштування / Сповіщення',
      'Налаштування / Резервні копії',
      'Налаштування / Параметри (каталог)',
      'QR / Генерація наліпок (6 вуликів)',
      'Шаблони / Редактор шаблону',
      'Інше / Навчання',
      'Інше / Що нового',
      'Інше / Зворотний зв\'язок',
      'Інше / Чат ШІ-помічника',
      'Інше / Головний екран',
    ]) {
      testWidgets('$name - ${size.width.toInt()}×${size.height.toInt()}', (tester) async {
        final parts = name.split(' / ');
        await measure(tester, parts[0], parts[1], screens()[name]!(), size);
      });
    }

    // меню навігації (бічна шухляда): скільки пунктів не вміщується
    testWidgets('Меню навігації - ${size.width.toInt()}×${size.height.toInt()}', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final a = (await repo.getApiary(apiaryId))!;
      await measure(tester, 'Меню', 'Меню карти', Scaffold(body: AppDrawer(repo: repo, currentApiary: a)), size);
      await measure(
          tester, 'Меню', 'Меню (розділи)', Scaffold(body: NavDrawer(repo: repo, current: NavSection.stock)), size);
      await measure(tester, 'Меню', 'Меню (Фінанси розкрито)',
          Scaffold(body: NavDrawer(repo: repo, current: NavSection.finances, finSection: FinSection.home)), size);
    });

    // шаблони як окремий екран-сітка
    testWidgets('Шаблони (екран) - ${size.width.toInt()}×${size.height.toInt()}', (tester) async {
      await measure(tester, 'Налаштування', 'Шаблони (екран)', TemplatesScreen(repo: repo), size);
    });
  }
}
