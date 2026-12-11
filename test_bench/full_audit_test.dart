// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:apiary/assistant/assistant_chat_screen.dart';
import 'package:apiary/assistant/assistant_model.dart';
import 'package:apiary/assistant/assistant_queue.dart';
import 'package:apiary/assistant/assistant_store.dart';
import 'package:apiary/data/database.dart';
import 'package:apiary/data/fin_accounts.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/data/models.dart';
import 'package:apiary/data/notes.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/data/whats_new.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/screens/apiary_list_screen.dart';
import 'package:apiary/screens/backups_screen.dart';
import 'package:apiary/screens/feedback_screen.dart';
import 'package:apiary/screens/fin_accounts_screen.dart';
import 'package:apiary/screens/fin_add_screen.dart';
import 'package:apiary/screens/fin_categories_screen.dart';
import 'package:apiary/screens/fin_category_screen.dart';
import 'package:apiary/screens/fin_category_trend_screen.dart';
import 'package:apiary/screens/fin_import_screen.dart';
import 'package:apiary/screens/fin_pick_category_screen.dart';
import 'package:apiary/screens/fin_stats_screen.dart';
import 'package:apiary/screens/fin_transfers_screen.dart';
import 'package:apiary/screens/finance_screen.dart';
import 'package:apiary/screens/helpers_screen.dart';
import 'package:apiary/screens/history_hub_screen.dart';
import 'package:apiary/screens/history_screen.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/screens/map_screen.dart';
import 'package:apiary/screens/new_apiary_screen.dart';
import 'package:apiary/screens/notify_settings_screen.dart';
import 'package:apiary/screens/parameters_screen.dart';
import 'package:apiary/screens/qr_generate_screen.dart';
import 'package:apiary/screens/settings_screen.dart';
import 'package:apiary/screens/splash_screen.dart';
import 'package:apiary/screens/stock_screen.dart';
import 'package:apiary/screens/template_editor_screen.dart';
import 'package:apiary/screens/templates_screen.dart';
import 'package:apiary/screens/tutorial_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/services/server.dart';
import 'package:apiary/ui/app_drawer.dart';
import 'package:apiary/ui/app_intro.dart';
import 'package:apiary/ui/date_picker.dart';
import 'package:apiary/ui/fin_drawer.dart';
import 'package:apiary/ui/first_hints.dart';
import 'package:apiary/ui/hive_notes.dart';
import 'package:apiary/ui/modules_intro.dart';
import 'package:apiary/ui/nav_drawer.dart';
import 'package:apiary/ui/pill_choice.dart';
import 'package:apiary/ui/settings_part.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test/widget_test.dart' show FakeAuth;

/// ПОВНИЙ АУДИТ ЕКРАНІВ. Кожен екран (і стан: відкрита картка, діалог, вікно
/// знизу, урок) знімається на 5 рівнях шрифту × розмірах телефона й
/// автоматично перевіряється: переповнення, обрізаний текст, текст за краєм,
/// текст поверх тексту, дрібний шрифт, стиснутий текст, неперекладені рядки,
/// малі кнопки й підписи (лише на звичайному шрифті).
///
/// Запуск: AUDIT_OUT=/tmp/audit AUDIT_LANG=uk flutter test test_bench/full_audit_test.dart
void main() {
  final lang = Platform.environment['AUDIT_LANG'] ?? 'uk';
  final out = Platform.environment['AUDIT_OUT'] ?? '${Directory.systemTemp.path}/apiary_audit';
  final only = Platform.environment['AUDIT_ONLY']; // кома: id екранів
  Directory('$out/$lang').createSync(recursive: true);
  final report = File('$out/report_$lang.jsonl');
  if (report.existsSync()) report.deleteSync();

  late _Ctx c;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
    await _loadFonts();
    Hints.enabled = false;
    WhatsNewScreen.enabled = false;
    HomeScreen.mapBackdrop = false;
    HomeScreen.autoIntro = false;
    L10n.use(lang);
  });

  setUp(() async {
    c = await _Ctx.seed(lang);
    Server.debugAuth = FakeAuth(signedIn: true);
  });

  tearDown(() async {
    AppTextScale.value.value = AppTextScale.levels.first;
    AppTextScale.endIntro();
    Server.debugAuth = null;
    await c.repo.db.close();
    await c.sandbox.db.close();
  });

  final shots = _shots();
  for (final s in shots) {
    if (only != null && only.isNotEmpty && !only.split(',').contains(s.id)) continue;
    testWidgets('аудит: ${s.id}', timeout: const Timeout(Duration(minutes: 20)), (tester) async {
      final sizes = <Size>[const Size(360, 780), const Size(412, 915)];
      for (final size in sizes) {
        for (var li = 0; li < AppTextScale.levels.length; li++) {
          await _audit(tester, c, s, lang, size, li, out, report, a11y: li == 0);
        }
      }
      // телефон боком: звичайний і найбільший шрифт
      if (s.landscape) {
        for (final li in [0, AppTextScale.levels.length - 1]) {
          await _audit(tester, c, s, lang, const Size(915, 412), li, out, report, a11y: false);
        }
      }
    });
  }
}

// ───────────────────────── дані ─────────────────────────

class _Ctx {
  late Repository repo;
  late Repository sandbox;
  late Apiary apiary;
  late MapElement hive;
  late String sandboxApiary;
  late String sandboxHiveName;
  late Parameter weight;
  late StockItem sugar;
  late List<FinCategory> expenseCats;
  late List<FinAccount> accounts;

  static Future<_Ctx> seed(String lang) async {
    final en = lang == 'en';
    String t(String uk, String eng) => en ? eng : uk;
    final c = _Ctx();
    final repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.prepareLikeFreshInstall();
    c.repo = repo;
    // довга назва пасіки й кілька вуликів зі шаблону «Вулик»
    final aid = await repo.addApiary(t('Пасіка біля старого лісу за річкою', 'Apiary by the old forest across the river'));
    await repo.addApiary(t('Лісова', 'Forest'));
    final ts = await repo.listTemplates();
    final hiveT = ts.firstOrNull;
    if (hiveT != null) {
      for (var i = 0; i < 5; i++) {
        await repo.placeTemplate(aid, hiveT.cells, i * 2, (i % 2) * 2, name: hiveT.name);
      }
    } else {
      for (var i = 0; i < 5; i++) {
        await repo.addElement(aid, i, 0, label: '${t('Вулик', 'Hive')} ${i + 1}');
      }
    }
    final group = await repo.addGroup(aid, {for (var i = 0; i < 4; i++) '$i,0': 'hive'}, 0, 6,
        groupLabel: t('Лежак у саду', 'Long hive in the garden'));
    c.apiary = (await repo.getApiary(aid))!;
    c.hive = (await repo.listElements(aid)).firstWhere((e) => e.isHive);
    c.weight = (await repo.getParameter(await repo.addParameter(t('Вага вулика', 'Hive weight'),
        unit: t('кг', 'kg'), dataType: DataTypes.float_)))!;
    await repo.addParameterRecord(c.weight.id, '44.3', EntityRef.element(c.hive.id));
    await repo.addParameterRecord(c.weight.id, '41.8', EntityRef.group(group));
    await repo.addHiveNote(EntityRef.element(c.hive.id),
        t('Матка сіє добре, розплід суцільний, корму вистачає до весни', 'The queen lays well, solid brood, enough stores until spring'));
    // склад
    final sugarId = await repo.addStockItem(t('Цукор', 'Sugar'), t('кг', 'kg'));
    await repo.receiveStock(sugarId, 50, total: 1500);
    for (final n in [t('Апістан', 'Apistan'), t('Рамки', 'Frames'), t('Мед соняшниковий травневий', 'Sunflower May honey')]) {
      final id = await repo.addStockItem(n, t('шт', 'pcs'));
      await repo.receiveStock(id, 20, total: 400);
    }
    c.sugar = (await repo.getStockItem(sugarId))!;
    // фінанси: довгі назви, великі суми, залишок −0,00…0 (похибка дробів)
    await repo.addFinCategory(t('Інвестиції в обладнання для пасіки', 'Investments in apiary equipment'), kFinExpense);
    final exp = await repo.listFinCategories(kind: kFinExpense);
    final inc = await repo.listFinCategories(kind: kFinIncome);
    c.expenseCats = exp;
    final card = await repo.addFinAccount(t('Картка ПриватБанк Універсальна', 'PrivatBank Universal card'), icon: 'card', startBalance: 3000);
    await repo.addFinAccount(t('Заощадження', 'Savings'), icon: 'savings', startBalance: 12000, inTotal: false);
    final charity = await repo.addFinAccount(t('Благодійність', 'Charity'), startBalance: 0.3);
    await repo.addFinOp(kind: kFinExpense, categoryId: exp.first.id, amount: 0.1, date: DateTime.now(), accountId: charity);
    await repo.addFinOp(kind: kFinExpense, categoryId: exp.first.id, amount: 0.2, date: DateTime.now(), accountId: charity);
    for (var i = 0; i < 14; i++) {
      await repo.addFinOp(
          kind: kFinExpense,
          categoryId: exp[i % exp.length].id,
          amount: 100.0 + i * 37.45,
          date: DateTime.now().subtract(Duration(days: i % 6)),
          accountId: card,
          comment: i == 2 ? t('КОТЛЕТА РИБНА В СИРІ І КУНЖУТІ 110, ПЕРЛОВКА З ГРИБАМИ', 'FISH CUTLET IN CHEESE AND SESAME 110, BARLEY WITH MUSHROOMS') : null);
    }
    await repo.addFinOp(kind: kFinIncome, categoryId: inc.first.id, amount: 1234567.89, date: DateTime.now(), accountId: card);
    for (var i = 1; i < 3; i++) {
      await repo.addFinOp(kind: kFinIncome, categoryId: inc[i % inc.length].id, amount: 5000.0 + i * 700, date: DateTime.now());
    }
    final cash = (await repo.listFinAccounts()).firstWhere((a) => a.id != card && a.id != charity);
    await repo.addFinTransfer(fromId: cash.id, toId: card, amount: 500, date: DateTime.now());
    await repo.addFinTransfer(fromId: card, toId: charity, amount: 12027.95, date: DateTime.now());
    c.accounts = await repo.listFinAccounts();
    await repo.addTemplate(t('Ряд 2×3 біля паркану', 'Row 2×3 by the fence'), 2, 3, {});

    // пісочниця уроків (як у застосунку: порожня база + вулик)
    final sb = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await sb.prepareLikeFreshInstall();
    c.sandbox = sb;
    c.sandboxApiary = await sb.addApiary(t('Пасіка 1', 'Apiary 1'));
    final sts = await sb.listTemplates();
    final st = sts.firstOrNull;
    if (st != null) await sb.placeTemplate(c.sandboxApiary, st.cells, 0, 0, name: st.name);
    c.sandboxHiveName = '${st?.name ?? tr.hive} 1';
    return c;
  }
}

// ───────────────────────── екрани ─────────────────────────

typedef _Build = Future<Widget> Function(_Ctx c);
typedef _Act = Future<void> Function(WidgetTester t, _Ctx c);

class _Shot {
  final String id;
  final _Build build;
  final _Act? act;
  final bool landscape;
  _Shot(this.id, this.build, {this.act, this.landscape = true});
}

/// Відкрити [run] одразу після першого кадру (діалоги, вікна знизу).
class _Launch extends StatefulWidget {
  final Widget base;
  final void Function(BuildContext) run;
  const _Launch(this.base, this.run);
  @override
  State<_Launch> createState() => _LaunchState();
}

class _LaunchState extends State<_Launch> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.run(context);
    });
  }

  @override
  Widget build(BuildContext context) => widget.base;
}

Finder _keyPrefix(String p) =>
    find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(p));

Future<void> _tap(WidgetTester t, Finder f) async {
  final e = f.evaluate();
  if (e.isEmpty) throw StateError('не знайдено: $f');
  await t.ensureVisible(f.first);
  await t.pump(const Duration(milliseconds: 100));
  await t.tap(f.first, warnIfMissed: false);
}

Future<void> _openDrawer(WidgetTester t, _Ctx c) async {
  for (final e in find.byType(Scaffold).evaluate()) {
    final st = (e as StatefulElement).state as ScaffoldState;
    if (st.hasDrawer) {
      st.openDrawer();
      return;
    }
  }
  throw StateError('немає меню');
}

List<_Shot> _shots() {
  Widget scaffold(Widget body) => Scaffold(body: body);
  return [
    // знайомство й вхід
    _Shot('splash', (c) async => SplashScreen(repo: c.repo, auth: FakeAuth())),
    _Shot('intro', (c) async => AppIntroScreen(onNext: () {})),
    _Shot('intro_map', (c) async => AppIntroScreen(onNext: () {}),
        act: (t, c) => _tap(t, find.byKey(const ValueKey('intro-tile-0')))),
    _Shot('intro_rounds', (c) async => AppIntroScreen(onNext: () {}),
        act: (t, c) => _tap(t, find.byKey(const ValueKey('intro-tile-1')))),
    _Shot('intro_modules', (c) async => AppIntroScreen(onNext: () {}),
        act: (t, c) => _tap(t, find.byKey(const ValueKey('intro-tile-2')))),
    _Shot('pills', (c) async => _Launch(const Scaffold(), (ctx) => showPillChoice(Navigator.of(ctx)))),
    _Shot('modules_intro', (c) async => ModulesIntroScreen(repo: c.repo)),
    _Shot('whats_new', (c) async => WhatsNewScreen(
        release: Release('0.3.15', [tr.panelAddParams, tr.finances, tr.finAccounts], [tr.finAccounts]))),
    _Shot('home', (c) async => HomeScreen(repo: c.repo, auth: FakeAuth(signedIn: true))),
    // пасіки й карта
    _Shot('apiaries', (c) async => ApiaryListScreen(repo: c.repo)),
    _Shot('apiaries_delete', (c) async => ApiaryListScreen(repo: c.repo),
        act: (t, c) => _tap(t, find.byTooltip(tr.delete))),
    _Shot('new_apiary', (c) async => NewApiaryScreen(repo: c.repo)),
    _Shot('helpers', (c) async => HelpersScreen(repo: c.repo)),
    _Shot('map', (c) async => MapScreen(repo: c.repo, apiary: c.apiary)),
    _Shot('map_menu', (c) async => MapScreen(repo: c.repo, apiary: c.apiary), act: _openDrawer),
    _Shot('hive_card', (c) async => MapScreen(repo: c.repo, apiary: c.apiary, focusElementId: c.hive.id)),
    _Shot('hive_card_notes', (c) async => MapScreen(repo: c.repo, apiary: c.apiary, focusElementId: c.hive.id),
        act: (t, c) => _tap(t, find.byKey(const ValueKey('panel-tab-1')))),
    _Shot('hive_card_group', (c) async => MapScreen(repo: c.repo, apiary: c.apiary, focusElementId: c.hive.id),
        act: (t, c) => _tap(t, _keyPrefix('panel-group-'))),
    _Shot('hive_appearance', (c) async => MapScreen(repo: c.repo, apiary: c.apiary, focusElementId: c.hive.id),
        act: (t, c) => _tap(t, find.byKey(const ValueKey('panel-appearance')))),
    _Shot('fill', (c) async => MapScreen(repo: c.repo, apiary: c.apiary, focusElementId: c.hive.id, openFill: true)),
    _Shot('fill_queen', (c) async => MapScreen(repo: c.repo, apiary: c.apiary, focusElementId: c.hive.id, openFill: true),
        act: (t, c) => _tap(t, find.byKey(const ValueKey('tile-queen')))),
    _Shot('fill_date', (c) async => MapScreen(repo: c.repo, apiary: c.apiary, focusElementId: c.hive.id, openFill: true),
        act: (t, c) => _tap(t, find.byKey(const ValueKey('tile-date')))),
    _Shot('date_picker', (c) async => _Launch(const Scaffold(), (ctx) => showAppDatePicker(ctx, '11.12.2026'))),
    _Shot('note_editor', (c) async =>
        _Launch(const Scaffold(), (ctx) => showNoteEditor(ctx, c.repo, EntityRef.element(c.hive.id)))),
    _Shot('history_hub', (c) async => HistoryHubScreen(repo: c.repo)),
    _Shot('history_param', (c) async => HistoryScreen(repo: c.repo, parameter: c.weight, entity: EntityRef.element(c.hive.id))),
    _Shot('parameters', (c) async => ParametersScreen.catalog(repo: c.repo)),
    _Shot('templates', (c) async => TemplatesScreen(repo: c.repo)),
    _Shot('template_editor', (c) async => TemplateEditorScreen(repo: c.repo)),
    _Shot('qr_generate', (c) async => QrGenerateScreen(repo: c.repo, apiary: c.apiary)),
    // склад
    _Shot('stock', (c) async => StockScreen(repo: c.repo)),
    _Shot('stock_writeoff', (c) async => StockScreen(repo: c.repo, initialTab: StockOp.writeOff)),
    _Shot('stock_inventory', (c) async => StockScreen(repo: c.repo, initialTab: StockOp.inventory)),
    _Shot('stock_history', (c) async => HistoryHubScreen(repo: c.repo, stock: true)),
    _Shot('stock_item_history', (c) async => StockHistoryScreen(repo: c.repo, item: c.sugar)),
    // фінанси
    _Shot('finance', (c) async => FinanceScreen(repo: c.repo)),
    _Shot('finance_menu', (c) async => FinanceScreen(repo: c.repo), act: _openDrawer),
    _Shot('fin_add_expense', (c) async => FinAddScreen(repo: c.repo)),
    _Shot('fin_add_income', (c) async => FinAddScreen(repo: c.repo, kind: kFinIncome)),
    _Shot('fin_accounts', (c) async => FinAccountsScreen(repo: c.repo)),
    _Shot('fin_account_new', (c) async => FinAccountScreen(repo: c.repo)),
    _Shot('fin_account_edit', (c) async => FinAccountScreen(repo: c.repo, account: c.accounts.first)),
    _Shot('fin_transfers', (c) async => FinTransfersScreen(repo: c.repo)),
    _Shot('fin_transfer_new', (c) async => FinTransferScreen(repo: c.repo)),
    _Shot('fin_stats', (c) async => FinStatsScreen(repo: c.repo)),
    _Shot('fin_categories', (c) async => FinCategoriesScreen(repo: c.repo)),
    _Shot('fin_category_new', (c) async => FinCategoryScreen(repo: c.repo)),
    _Shot('fin_category_trend', (c) async =>
        FinCategoryTrendScreen(repo: c.repo, categoryId: c.expenseCats.first.id, kind: kFinExpense)),
    _Shot('fin_pick_category', (c) async => FinPickCategoryScreen(categories: c.expenseCats)),
    _Shot('fin_import', (c) async => FinImportScreen(repo: c.repo)),
    // налаштування
    _Shot('settings', (c) async => SettingsScreen(repo: c.repo)),
    _Shot('settings_modules', (c) async => SettingsScreen(repo: c.repo, part: SettingsPart.modules)),
    _Shot('settings_templates', (c) async => SettingsScreen(repo: c.repo, part: SettingsPart.templates)),
    _Shot('settings_account', (c) async => SettingsScreen(repo: c.repo, part: SettingsPart.account)),
    _Shot('notify', (c) async => NotifySettingsScreen(repo: c.repo)),
    _Shot('time_picker', (c) async => _Launch(
        const Scaffold(),
        (ctx) => showTimePicker(
            context: ctx,
            initialTime: const TimeOfDay(hour: 8, minute: 0),
            builder: (ctx, child) =>
                MediaQuery(data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true), child: child!)))),
    _Shot('backups', (c) async => BackupsScreen(repo: c.repo)),
    // інше
    _Shot('tutorial', (c) async => TutorialScreen(realRepo: c.repo, openSandbox: () async => c.sandbox)),
    _Shot('feedback', (c) async => FeedbackScreen(repo: c.repo)),
    _Shot('assistant', (c) async =>
        AssistantChatScreen(repo: c.repo, queue: AssistantQueue(c.repo, AssistantStore(c.repo.db), DemoAssistantModel()))),
    // меню
    _Shot('menu_apiaries', (c) async => scaffold(NavDrawer(repo: c.repo, current: NavSection.apiaries))),
    _Shot('menu_finances', (c) async =>
        scaffold(NavDrawer(repo: c.repo, current: NavSection.finances, finSection: FinSection.home))),
    _Shot('menu_settings', (c) async =>
        scaffold(NavDrawer(repo: c.repo, current: NavSection.settings, settingsPart: SettingsPart.look))),
    _Shot('menu_map', (c) async => scaffold(AppDrawer(repo: c.repo, currentApiary: c.apiary))),
    // уроки (пісочниця)
    _Shot('lesson_hello', (c) async => ApiaryListScreen(repo: c.sandbox, tutorial: true), landscape: false),
    for (final st in ['openHive', 'params', 'core'])
      _Shot('lesson_$st', (c) async {
        final a = (await c.sandbox.getApiary(c.sandboxApiary))!;
        return MapScreen(
            repo: c.sandbox,
            apiary: a,
            tutorial: true,
            resumeLesson: st,
            resumeHive: c.sandboxHiveName,
            onLessonDone: (bool magic, String id) async {},
            onLessonProgress: (int p) {});
      }, landscape: false),
  ];
}

// ───────────────────────── перевірка одного стану ─────────────────────────

Future<void> _settle(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await t.pump(const Duration(milliseconds: 80));
  }
}

final _cyr = RegExp(r'[А-Яа-яЇїІіЄєҐґ]');
final _latWord = RegExp(r'\b[A-Za-z]{3,}\b');
const _latOk = {
  'Vulyk', 'Excel', 'PDF', 'Telegram', 'Google', 'PIN', 'Claude', 'Android', 'WebP', 'JPEG', 'Wi', 'Fi', 'Arduino',
  'xlsx', 'com', 'gmail', 'example', 'pasichnyk', 'Vosk', 'iPhone', 'OCR', 'USB', 'GPS', 'NBU', 'USD', 'EUR', 'UAH',
};

Future<void> _audit(WidgetTester tester, _Ctx c, _Shot s, String lang, Size size, int li, String out, File report,
    {required bool a11y}) async {
  final scale = AppTextScale.levels[li];
  final tag = '${size.width.toInt()}x${size.height.toInt()}_f$li';
  final errors = <String>[];
  final old = FlutterError.onError;
  FlutterError.onError = (d) {
    final s = d.toString();
    if (s.contains('MissingPluginException')) return;
    final first = s.split('\n').map((l) => l.trim()).firstWhere(
        (l) => l.isNotEmpty && !l.startsWith('═') && !l.startsWith('EXCEPTION'),
        orElse: () => s);
    final loc = RegExp(r'lib/[\w/]+\.dart:\d+:\d+').allMatches(s).map((m) => m.group(0)!).toSet().take(3).join(', ');
    errors.add(loc.isEmpty ? first : '$first [$loc]');
  };
  final rec = <String, Object?>{'screen': s.id, 'lang': lang, 'size': '${size.width.toInt()}x${size.height.toInt()}', 'font': li, 'scale': scale};
  final key = GlobalKey();
  try {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    AppTextScale.value.value = scale;
    await tester.pumpWidget(const SizedBox());
    final screen = await tester.runAsync(() => s.build(c));
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        locale: Locale(lang),
        supportedLocales: const [Locale('uk'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (_, child) => AppTextScale.apply(child!),
        home: screen,
      ),
    ));
    await _settle(tester);
    if (s.act != null) {
      try {
        await s.act!(tester, c);
      } catch (e) {
        errors.add('ДІЯ НЕ ВДАЛАСЯ: $e');
      }
      await _settle(tester);
    }
    final findings = <String, Set<String>>{};
    final shots = <String>[];
    // сторінки прокрутки (до 4)
    final scroll = _mainScroll();
    final pages = <double>[0];
    if (scroll != null) {
      final p = scroll.position;
      var o = p.viewportDimension * 0.85;
      while (o < p.maxScrollExtent && pages.length < 4) {
        pages.add(o);
        o += p.viewportDimension * 0.85;
      }
      if (p.maxScrollExtent > 0 && pages.last < p.maxScrollExtent) pages.add(p.maxScrollExtent);
      rec['scrollDp'] = p.maxScrollExtent.round();
    }
    for (var pi = 0; pi < pages.length; pi++) {
      if (scroll != null) {
        scroll.position.jumpTo(pages[pi]);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
      }
      _scanText(size, lang, findings);
      final f = '$lang/${s.id}/${tag}_p$pi.png';
      Directory('$out/$lang/${s.id}').createSync(recursive: true);
      await _snap(tester, key, '$out/$f');
      shots.add(f);
    }
    if (scroll != null) scroll.position.jumpTo(0);
    if (a11y) {
      final h = tester.ensureSemantics();
      await tester.pump();
      try {
        final tap = await androidTapTargetGuideline.evaluate(tester);
        if (!tap.passed) findings['tap48'] = _guideLines(tap.reason);
        final lab = await labeledTapTargetGuideline.evaluate(tester);
        if (!lab.passed) findings['noLabel'] = _guideLines(lab.reason);
      } catch (e) {
        errors.add('a11y: $e');
      }
      _scanSemantics(tester, lang, findings);
      h.dispose();
    }
    rec['shots'] = shots;
    rec['findings'] = {for (final e in findings.entries) e.key: e.value.toList()};
  } catch (e, st) {
    errors.add('ПОМИЛКА ЕКРАНА: $e ${st.toString().split('\n').take(3).join(' | ')}');
  } finally {
    FlutterError.onError = old;
    rec['errors'] = errors.toSet().toList();
    report.writeAsStringSync('${jsonEncode(rec)}\n', mode: FileMode.append);
    tester.view.reset();
  }
  // прибрати все, що відкрито (діалоги, таймери)
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

Set<String> _guideLines(String? r) => (r ?? '').split('\n').where((l) => l.trim().isNotEmpty).take(12).toSet();

ScrollableState? _mainScroll() {
  ScrollableState? best;
  double vp = 0;
  for (final e in find.byType(Scrollable).evaluate()) {
    final st = (e as StatefulElement).state as ScrollableState;
    final d = st.axisDirection;
    if (d != AxisDirection.down && d != AxisDirection.up) continue;
    if (!st.position.hasContentDimensions || !st.position.hasViewportDimension) continue;
    if (st.position.viewportDimension > vp) {
      vp = st.position.viewportDimension;
      best = st;
    }
  }
  return best;
}

class _P {
  final String text;
  final Rect r;
  _P(this.text, this.r);
}

void _scanText(Size size, String lang, Map<String, Set<String>> f) {
  void add(String k, String v) => (f[k] ??= <String>{}).add(v);
  final screen = Offset.zero & size;
  final visible = <_P>[];
  for (final e in find.byType(RichText).evaluate()) {
    final ro = e.renderObject;
    if (ro is! RenderParagraph || !ro.attached || !ro.hasSize || ro.size.isEmpty) continue;
    final text = ro.text.toPlainText(includeSemanticsLabels: false).replaceAll('\n', ' ').trim();
    if (text.isEmpty) continue;
    Matrix4 m;
    try {
      m = ro.getTransformTo(null);
    } catch (_) {
      continue;
    }
    final r = MatrixUtils.transformRect(m, Offset.zero & ro.size);
    if (!r.overlaps(screen)) continue;
    final k = math.sqrt(m.storage[0] * m.storage[0] + m.storage[1] * m.storage[1]);
    final short = text.length > 60 ? '${text.substring(0, 57)}…' : text;
    var hScroll = false;
    e.visitAncestorElements((a) {
      final w = a.widget;
      if (w is Scrollable && (w.axisDirection == AxisDirection.left || w.axisDirection == AxisDirection.right)) {
        hScroll = true;
        return false;
      }
      return true;
    });
    // обрізано
    var cut = ro.didExceedMaxLines;
    if (!cut && (ro.maxLines == 1 || !ro.softWrap)) {
      try {
        cut = ro.getMaxIntrinsicWidth(double.infinity) > ro.size.width + 1;
      } catch (_) {}
    }
    if (cut) add('cut', short);
    // слово розірване посеред (рядок закінчується на літеру, а наступний починається з літери)
    try {
      final tp = TextPainter(text: ro.text, textDirection: TextDirection.ltr, textScaler: ro.textScaler, maxLines: ro.maxLines)
        ..layout(maxWidth: ro.size.width);
      final lines = tp.computeLineMetrics();
      if (lines.length > 1) {
        final plain = ro.text.toPlainText(includeSemanticsLabels: false);
        for (var i = 0; i < lines.length - 1; i++) {
          final pos = tp.getPositionForOffset(Offset(0, lines[i + 1].baseline - lines[i + 1].ascent + 1)).offset;
          if (pos > 0 && pos < plain.length) {
            final a = plain[pos - 1], b = plain[pos];
            if (RegExp(r'[\p{L}]', unicode: true).hasMatch(a) && RegExp(r'[\p{L}]', unicode: true).hasMatch(b)) {
              add('wordBroken', '$short  ⟶  «…${plain.substring(math.max(0, pos - 6), pos)}|${plain.substring(pos, math.min(plain.length, pos + 6))}…»');
              break;
            }
          }
        }
      }
      tp.dispose();
    } catch (_) {}
    if (k < 0.9) add('shrunk', '$short (${(k * 100).round()}%)');
    final fs = (ro.text.style?.fontSize ?? 14);
    final px = ro.textScaler.scale(fs) * k;
    if (px < 10.5) add('tiny', '$short (${px.toStringAsFixed(1)} px)');
    if (!hScroll && r.top >= 0 && r.bottom <= size.height && (r.left < -1 || r.right > size.width + 1)) {
      add('offscreen', '$short (${r.left.round()}..${r.right.round()})');
    }
    if (lang == 'en' && _cyr.hasMatch(text)) add('cyrInEn', short);
    if (lang == 'uk') {
      final words = _latWord.allMatches(text).map((m) => m.group(0)!).where((w) => !_latOk.contains(w)).toList();
      if (words.isNotEmpty && !text.contains('@')) add('latinInUk', '$short [${words.take(3).join(',')}]');
    }
    if (r.top >= 0 && r.bottom <= size.height) visible.add(_P(short, r));
  }
  for (var i = 0; i < visible.length; i++) {
    for (var j = i + 1; j < visible.length; j++) {
      final a = visible[i], b = visible[j];
      final x = a.r.intersect(b.r);
      if (x.width > 2 && x.height > 3 && !(a.text == b.text && (a.r.center - b.r.center).distance < 2)) {
        add('overlap', '«${a.text}» ⨯ «${b.text}»');
      }
    }
  }
}

void _scanSemantics(WidgetTester tester, String lang, Map<String, Set<String>> f) {
  final root = tester.binding.renderViews.first.owner?.semanticsOwner?.rootSemanticsNode;
  if (root == null) return;
  void visit(SemanticsNode n) {
    final d = n.getSemanticsData();
    for (final s in [d.tooltip, d.hint]) {
      if (s.isEmpty) continue;
      if (lang == 'uk' && _latWord.allMatches(s).any((m) => !_latOk.contains(m.group(0)))) {
        (f['latinInUk'] ??= <String>{}).add('[підказка] $s');
      }
      if (lang == 'en' && _cyr.hasMatch(s)) (f['cyrInEn'] ??= <String>{}).add('[підказка] $s');
    }
    n.visitChildren((ch) {
      visit(ch);
      return true;
    });
  }

  visit(root);
}

Future<void> _snap(WidgetTester tester, GlobalKey key, String path) async {
  await tester.runAsync(() async {
    final b = key.currentContext?.findRenderObject();
    if (b is! RenderRepaintBoundary) return;
    final img = await b.toImage(pixelRatio: 1);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data != null) File(path).writeAsBytesSync(data.buffer.asUint8List());
    img.dispose();
  });
}

/// Справжні шрифти: Roboto (як на Android), значки Material і Tabler.
Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  ByteData bytes(File f) => ByteData.sublistView(f.readAsBytesSync());
  if (root != null) {
    final dir = Directory('$root/bin/cache/artifacts/material_fonts');
    if (dir.existsSync()) {
      final roboto = FontLoader('Roboto');
      for (final f in dir.listSync().whereType<File>()) {
        final n = f.uri.pathSegments.last;
        if (n.startsWith('Roboto-') && n.endsWith('.ttf') && !n.contains('Italic') && !n.contains('Condensed')) {
          roboto.addFont(Future.value(bytes(f)));
        }
      }
      await roboto.load();
      final mi = File('${dir.path}/MaterialIcons-Regular.otf');
      if (mi.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(bytes(mi)))).load();
    }
  }
  final home = Platform.environment['HOME'] ?? '';
  final caches = [Platform.environment['PUB_CACHE'], '$home/.pub-cache'].whereType<String>();
  for (final pc in caches) {
    final f = File('$pc/hosted/pub.dev/flutter_tabler_icons-1.43.0/assets/fonts/tabler-icons.ttf');
    if (f.existsSync()) {
      await (FontLoader('packages/flutter_tabler_icons/tabler-icons')..addFont(Future.value(bytes(f)))).load();
      break;
    }
  }
}
