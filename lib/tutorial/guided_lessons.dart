import 'package:flutter/widgets.dart';

import '../assistant/assistant_chat_screen.dart';
import '../assistant/assistant_model.dart';
import '../assistant/assistant_queue.dart';
import '../assistant/assistant_store.dart';
import '../data/fin_accounts.dart';
import '../data/finance.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../screens/voice_round_screen.dart';
import '../screens/apiary_list_screen.dart';
import '../screens/feedback_chat_screen.dart';
import '../screens/finance_screen.dart';
import '../screens/qr_generate_screen.dart';
import '../screens/stock_screen.dart';
import '../services/feedback_chat.dart';
import 'fin_lesson.dart';
import 'guided.dart';
import 'lesson.dart';

/// Тексти кроку [i] уроку (з l10n; розмітка - див. [guideSpans]).
String _t(List<String> texts, int i) => i < texts.length ? texts[i] : '';

// ---------------------------------------------------------------------------
// Склад
// ---------------------------------------------------------------------------

/// «Прихід і списання»: що де видно, докупив - «Прихід», використав - «Списати».
List<GuideStep> _stockSteps() {
  final t = tr.guideStock;
  return [
    GuideStep.look(_t(t, 0), target: 'stock-qty-0', pic: LessonPic.laptop),
    GuideStep.look(_t(t, 1), target: 'stock-low-0', pic: LessonPic.laptop),
    // прихід: кількість, потім «Зберегти» (далі - лише коли запис справді зроблено)
    GuideStep.tap('stock-in-0', _t(t, 2), pic: LessonPic.thinking),
    GuideStep.free(_t(t, 3), target: 'stock-move-qty', waitFor: 'stock-qty-done', form: 'stock-move-form'),
    GuideStep.free(_t(t, 4), target: 'stock-move-save', waitFor: 'stock-received', form: 'stock-move-form'),
    GuideStep.look(_t(t, 5), target: 'stock-qty-0', pic: LessonPic.smile),
    GuideStep.tap('stock-out-0', _t(t, 6), pic: LessonPic.thinking),
    GuideStep.free(_t(t, 7), target: 'stock-move-qty', waitFor: 'stock-qty-done', form: 'stock-move-form'),
    GuideStep.free(_t(t, 8), target: 'stock-move-save', waitFor: 'stock-written-off', form: 'stock-move-form'),
    GuideStep.done(_t(t, 9), target: 'stock-qty-0', pic: LessonPic.smile),
  ];
}

/// «Новий товар»: «+» → назва → одиниця → «Зберегти».
List<GuideStep> _stockItemSteps() {
  final t = tr.guideStockItem;
  return [
    GuideStep.tap('stock-add', _t(t, 0), pic: LessonPic.laptop),
    GuideStep.free(_t(t, 1), target: 'stock-name', waitFor: 'stock-name-done', form: 'stock-item-form',
        pic: LessonPic.scheming),
    GuideStep.free(_t(t, 2), target: 'stock-unit-pcs', waitFor: 'stock-unit-done', form: 'stock-item-form',
        pic: LessonPic.scheming),
    GuideStep.free(_t(t, 3), target: 'stock-item-save', waitFor: 'stock-tile-1', form: 'stock-item-form',
        pic: LessonPic.scheming),
    GuideStep.done(_t(t, 4), target: 'stock-name-1', pic: LessonPic.smile),
  ];
}

/// «Переоблік»: меню → «Переоблік» → «Перерахувати» → скільки є насправді → «Зберегти».
List<GuideStep> _inventorySteps() {
  final t = tr.guideInventory;
  return [
    GuideStep.tap('stock-menu', _t(t, 0), pic: LessonPic.thinking),
    GuideStep.tap('nav-stock-inventory', _t(t, 1), pic: LessonPic.thinking),
    GuideStep.tap('stock-recount-0', _t(t, 2), pic: LessonPic.laptop),
    GuideStep.free(_t(t, 3), target: 'stock-move-qty', waitFor: 'stock-qty-done', form: 'stock-move-form'),
    GuideStep.free(_t(t, 4), target: 'stock-move-save', waitFor: 'stock-counted', form: 'stock-move-form'),
    GuideStep.done(_t(t, 5), target: 'stock-qty-0', pic: LessonPic.smile),
  ];
}

/// Одна позиція; ліків менше за мінімум: 8 шт при мінімумі 10 - «Час докупити».
Future<void> _seedStock(Repository repo) async {
  if ((await repo.listStockItems()).isNotEmpty) return;
  final meds = await repo.addStockItem('Апістан', 'шт');
  await repo.receiveStock(meds, 10, total: 900);
  await repo.writeOffStock(meds, 2, comment: 'Осіння обробка');
  await repo.updateStockItem(meds, minQuantity: (10,));
}

// ---------------------------------------------------------------------------
// QR-код
// ---------------------------------------------------------------------------

List<GuideStep> _qrSteps() {
  final t = tr.guideQr;
  return [
    GuideStep.look(_t(t, 0), pic: LessonPic.professor),
    GuideStep.look(_t(t, 1), target: 'qr-legend', pic: LessonPic.professor),
    GuideStep.tap('qr-generate', _t(t, 2), pic: LessonPic.professor),
    GuideStep.look(_t(t, 3), target: 'qr-print', pic: LessonPic.blueprint),
    GuideStep.look(_t(t, 4), pic: LessonPic.scheming),
    GuideStep.look(_t(t, 5), pic: LessonPic.scheming),
    GuideStep.done(_t(t, 6), pic: LessonPic.surprised),
  ];
}

// ---------------------------------------------------------------------------
// Фінанси
// ---------------------------------------------------------------------------

/// «Записати витрату»: «+» → сума → категорія → «Додати». Рахунок один («Готівка») і стоїть сам. Форма приймає
/// лише суму з репліки ([FinLesson]).
List<GuideStep> _financeSteps() {
  final t = tr.guideFinance;
  return [
    GuideStep.tap('fin-add', _t(t, 0), pic: LessonPic.scheming),
    GuideStep.free(_t(t, 1), target: 'fin-sum', waitFor: 'fin-sum-done', form: 'fin-op-form',
        pic: LessonPic.scheming),
    GuideStep.tap('fin-op-cat', _t(t, 2), pic: LessonPic.smile),
    GuideStep.free(_t(t, 3), target: 'fin-op-save', waitFor: 'fin-op-saved', form: 'fin-op-form',
        pic: LessonPic.scheming),
    GuideStep.look(_t(t, 4), target: 'fin-total', pic: LessonPic.professor),
    GuideStep.look(_t(t, 5), target: 'fin-add', pic: LessonPic.laptop),
    GuideStep.done(_t(t, 6), target: 'fin-add-income', pic: LessonPic.smile),
  ];
}

/// «Рахунки»: меню → «Рахунки» → «+» → «Картка» → 1000 → «Створити».
List<GuideStep> _accountsSteps() {
  final t = tr.guideAccounts;
  return [
    GuideStep.tap('fin-menu', _t(t, 0), pic: LessonPic.scheming),
    GuideStep.tap('nav-fin-accounts', _t(t, 1), pic: LessonPic.scheming),
    GuideStep.tap('fin-acc-add', _t(t, 2), pic: LessonPic.professor),
    GuideStep.free(_t(t, 3), target: 'fin-acc-name', waitFor: 'fin-acc-name-done', form: 'fin-acc-form',
        pic: LessonPic.laptop),
    GuideStep.free(_t(t, 4), target: 'fin-acc-sum', waitFor: 'fin-acc-sum-done', form: 'fin-acc-form',
        pic: LessonPic.scheming),
    GuideStep.free(_t(t, 5), target: 'fin-acc-save', waitFor: 'fin-acc-card', form: 'fin-acc-form',
        pic: LessonPic.scheming),
    GuideStep.done(_t(t, 6), target: 'fin-acc-card', pic: LessonPic.smile),
  ];
}

/// «Категорії»: меню → «Категорії» → «+» → «Вощина» → «Створити».
List<GuideStep> _categoriesSteps() {
  final t = tr.guideCategories;
  return [
    GuideStep.tap('fin-menu', _t(t, 0), pic: LessonPic.scheming),
    GuideStep.tap('nav-fin-categories', _t(t, 1), pic: LessonPic.scheming),
    GuideStep.tap('fin-cat-add', _t(t, 2), pic: LessonPic.blueprint),
    GuideStep.free(_t(t, 3), target: 'fin-cat-name', waitFor: 'fin-cat-name-done', form: 'fin-cat-form',
        pic: LessonPic.smile),
    GuideStep.free(_t(t, 4), target: 'fin-cat-save', waitFor: 'fin-cat-new', form: 'fin-cat-form',
        pic: LessonPic.scheming),
    GuideStep.done(_t(t, 5), target: 'fin-cat-new', pic: LessonPic.smile),
  ];
}

// ---------------------------------------------------------------------------
// Мої пасіки
// ---------------------------------------------------------------------------

List<GuideStep> _apiariesSteps() {
  final t = tr.guideApiaries;
  return [
    GuideStep.look(_t(t, 0), target: 'apiaries-card-0', pic: LessonPic.smile),
    GuideStep.look(_t(t, 1), target: 'apiaries-card-0', pic: LessonPic.blueprint),
    GuideStep.look(_t(t, 2), target: 'apiaries-helper', pic: LessonPic.thinking),
    GuideStep.look(_t(t, 3), target: 'apiaries-new', pic: LessonPic.smile),
    GuideStep.done(_t(t, 4), target: 'apiaries-menu', pic: LessonPic.professor),
  ];
}

// ---------------------------------------------------------------------------
// ШІ-помічник
// ---------------------------------------------------------------------------

List<GuideStep> _assistantSteps() {
  final t = tr.guideAssistant;
  return [
    GuideStep.look(_t(t, 0), target: 'assistant-input', pic: LessonPic.robot),
    GuideStep.look(_t(t, 1), target: 'assistant-mic', pic: LessonPic.robot),
    GuideStep.look(_t(t, 2), target: 'assistant-chooser', pic: LessonPic.robot),
    GuideStep.look(_t(t, 3), target: 'assistant-convs', pic: LessonPic.robot),
    GuideStep.look(_t(t, 4), target: 'assistant-new-chat', pic: LessonPic.robot),
    GuideStep.done(_t(t, 5), pic: LessonPic.robot),
  ];
}

// ---------------------------------------------------------------------------
// Налаштування
// ---------------------------------------------------------------------------

List<GuideStep> _settingsSteps() {
  final t = tr.guideSettings;
  return [
    // «Сповіщення»: з «Моїх пасік» через справжнє меню - «Налаштування», «Загальне»
    GuideStep.tap('apiaries-menu', _t(t, 0), pic: LessonPic.templates),
    GuideStep.tap('nav-settings-row', _t(t, 1), pic: LessonPic.templates),
    GuideStep.tap('nav-set-look', _t(t, 2), pic: LessonPic.templates),
    // крок іде далі, лише коли екран «Сповіщення» справді відкрито (дотик повз плитку нічого не пропускає)
    GuideStep.free(_t(t, 3), waitFor: 'notif-enabled', target: 'settings-notifications', pic: LessonPic.templates),
    GuideStep.tap('notif-enabled', _t(t, 4), pic: LessonPic.templates),
    GuideStep.look(_t(t, 5), target: 'notif-morning-row', pic: LessonPic.templates),
    GuideStep.look(_t(t, 6), target: 'notif-days', pic: LessonPic.templates),
    GuideStep.free(_t(t, 7),
        waitFor: 'settings-notifications', form: 'notif-save', target: 'notif-save', pic: LessonPic.templates),
    GuideStep.done(_t(t, 8), pic: LessonPic.templates),
  ];
}

// ---------------------------------------------------------------------------
// Зворотний зв'язок
// ---------------------------------------------------------------------------

List<GuideStep> _feedbackSteps() {
  final t = tr.guideFeedback;
  return [
    GuideStep.look(_t(t, 0), target: 'feedback-input', pic: LessonPic.mailbox),
    GuideStep.look(_t(t, 1), target: 'feedback-send', pic: LessonPic.mailbox),
    GuideStep.done(_t(t, 2), pic: LessonPic.mailbox),
  ];
}

/// «Куди поділися гроші?»: місяць у мінусі - людина сама доходить до причини (дві великі закупівлі
/// ліків), а екран статистики вивчає по дорозі. Лише дотики, вписувати нічого.
List<GuideStep> _statsSteps() {
  final t = tr.guideStats;
  return [
    GuideStep.tap('fin-menu', _t(t, 0), pic: LessonPic.thinking),
    GuideStep.tap('nav-fin-stats', _t(t, 1), pic: LessonPic.thinking),
    GuideStep.look(_t(t, 2), target: 'stat-result', pic: LessonPic.surprised),
    GuideStep.look(_t(t, 3), target: 'stat-verdict', pic: LessonPic.surprised),
    GuideStep.look(_t(t, 4), target: 'stat-chart', pic: LessonPic.professor),
    GuideStep.tap('stat-expense', _t(t, 5), pic: LessonPic.scheming),
    GuideStep.tap('stat-top', _t(t, 6), pic: LessonPic.scheming),
    GuideStep.tap('stat-top-again', _t(t, 7), pic: LessonPic.surprised),
    GuideStep.look(_t(t, 8), target: 'stat-ops', pic: LessonPic.professor),
    GuideStep.done(_t(t, 9), pic: LessonPic.smile),
  ];
}

/// Рік роботи: щомісяця прибуток, а цього місяця - дві великі закупівлі ліків, тож збиток.
Future<void> _seedStats(Repository repo) async {
  final now = DateTime.now();
  final account = await repo.defaultFinAccountId();
  final exp = await repo.listFinCategories(kind: kFinExpense);
  final inc = await repo.listFinCategories(kind: kFinIncome);
  String cat(String name, int i) => exp.where((c) => c.name == name).firstOrNull?.id ?? exp[i].id;
  final feed = cat('Корми', 0), meds = cat('Ліки', 1), road = cat('Дорога', 3);
  // готові категорії названі українською: в англійському уроці - так, як у репліці
  await repo.updateFinCategory(meds, name: tr.lessonStatsCategory);
  if (inc.isNotEmpty) await repo.updateFinCategory(inc.first.id, name: tr.lessonFinIncome);
  // [ago] місяців тому; цього місяця - не пізніше за сьогодні
  DateTime day(int ago, int d) => DateTime(now.year, now.month - ago, ago == 0 && d > now.day ? now.day : d);
  Future<void> op(String kind, String? c, double sum, DateTime at) =>
      repo.addFinOp(kind: kind, categoryId: c, amount: sum, date: at, accountId: account);
  for (var i = 11; i >= 0; i--) {
    await op(kFinIncome, inc.firstOrNull?.id, i == 0 ? 3200 : 2600 + (i * 7 % 5) * 150, day(i, 3));
    await op(kFinExpense, feed, 500 + (i * 3 % 4) * 60, day(i, 5));
    await op(kFinExpense, road, 250 + (i * 5 % 3) * 40, day(i, 8));
    if (i > 0) await op(kFinExpense, meds, 200 + (i * 2 % 3) * 50, day(i, 10));
  }
  await op(kFinExpense, meds, 1600, day(0, 10));
  await op(kFinExpense, meds, 2100, day(0, 10));
}

/// Чисті фінанси: «Готівка» й готові категорії. Витрат - чотири, щоб категорію уроку було видно на екрані
/// операції одразу, а не за «Більше». [category] - «Вощина» вже є (урок «Записати витрату»).
Future<void> _seedFinance(Repository repo, {bool category = false}) async {
  FinLesson.reset();
  await repo.defaultFinAccountId();
  final exp = await repo.listFinCategories(kind: kFinExpense);
  for (final c in exp.skip(4)) {
    await repo.deleteFinCategory(c.id);
  }
  // готові категорії названі українською: в англійському уроці - так, як у репліці
  if (category) await repo.updateFinCategory(exp[2].id, name: tr.lessonFinCategory);
}

// ---------------------------------------------------------------------------

/// «Обхід голосом»: екрани обходу по черзі - камера, слухає, записано. Мікрофон і камера не вмикаються.
List<GuideStep> _roundSteps() {
  final t = tr.guideRound;
  return [
    GuideStep.look(_t(t, 0), target: 'round-frame', pic: LessonPic.laptop),
    GuideStep.look(_t(t, 1), target: 'round-words', pic: LessonPic.scheming),
    GuideStep.look(_t(t, 2), target: 'round-reply', pic: LessonPic.smile),
    GuideStep.done(_t(t, 3), target: 'round-frame', pic: LessonPic.professor),
  ];
}

/// Екран обходу показує етап поточного кроку ([GuideHost.ringTarget]).
class _RoundDemo extends StatefulWidget {
  final Repository repo;
  const _RoundDemo({required this.repo});

  @override
  State<_RoundDemo> createState() => _RoundDemoState();
}

class _RoundDemoState extends State<_RoundDemo> {
  final _stage = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    GuideHost.ringTarget.addListener(_step);
    WidgetsBinding.instance.addPostFrameCallback((_) => _step());
  }

  void _step() {
    final n = const {'round-frame': 0, 'round-words': 1, 'round-reply': 2}[GuideHost.ringTarget.value];
    if (n == null || n == _stage.value) return;
    // крок міняється під час побудови - етап після кадру
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _stage.value = n;
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    GuideHost.ringTarget.removeListener(_step);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => VoiceRoundScreen(repo: widget.repo, demo: _stage);
}

/// Уроки-екскурсії в плитках «Навчання» (після уроків з [kLessons]). Уроки модулів -
/// у порядку меню: Склад, Фінанси, QR-код, ШІ-помічник.
List<GuidedLesson> get kGuidedLessons => [
      GuidedLesson(
        id: 'apiaries',
        title: () => tr.myApiaries,
        image: 'assets/guide/beekeeper.webp',
        steps: _apiariesSteps,
        start: (repo) async {
          await seedGuideApiary(repo);
          return ApiaryListScreen(repo: repo);
        },
      ),
      GuidedLesson(
        id: 'round',
        title: () => tr.lessonRound,
        image: 'assets/guide/beekeeper_laptop.webp',
        steps: _roundSteps,
        start: (repo) async {
          await seedGuideApiary(repo);
          return _RoundDemo(repo: repo);
        },
      ),
      GuidedLesson(
        id: 'stock',
        title: () => tr.lessonStock,
        image: 'assets/guide/beekeeper_laptop.webp',
        steps: _stockSteps,
        start: (repo) async {
          await _seedStock(repo);
          return StockScreen(repo: repo);
        },
      ),
      GuidedLesson(
        id: 'stock_item',
        title: () => tr.lessonStockNew,
        image: 'assets/guide/beekeeper_blueprint.webp',
        steps: _stockItemSteps,
        start: (repo) async {
          await _seedStock(repo);
          return StockScreen(repo: repo);
        },
      ),
      GuidedLesson(
        id: 'inventory',
        title: () => tr.stocktake,
        image: 'assets/guide/beekeeper_thinking.webp',
        steps: _inventorySteps,
        start: (repo) async {
          await _seedStock(repo);
          return StockScreen(repo: repo);
        },
      ),
      GuidedLesson(
        id: 'finance',
        title: () => tr.lessonExpense,
        image: 'assets/guide/beekeeper_scheming.webp',
        steps: _financeSteps,
        start: (repo) async {
          await _seedFinance(repo, category: true);
          return FinanceScreen(repo: repo);
        },
      ),
      GuidedLesson(
        id: 'accounts',
        title: () => tr.finAccounts,
        image: 'assets/guide/beekeeper_professor.webp',
        steps: _accountsSteps,
        start: (repo) async {
          await _seedFinance(repo);
          return FinanceScreen(repo: repo);
        },
      ),
      GuidedLesson(
        id: 'categories',
        title: () => tr.finCategories,
        image: 'assets/guide/beekeeper_blueprint.webp',
        steps: _categoriesSteps,
        start: (repo) async {
          await _seedFinance(repo);
          return FinanceScreen(repo: repo);
        },
      ),
      GuidedLesson(
        id: 'stats',
        title: () => tr.finStats,
        image: 'assets/guide/beekeeper_thinking.webp',
        steps: _statsSteps,
        start: (repo) async {
          await _seedStats(repo);
          return FinanceScreen(repo: repo);
        },
      ),
      GuidedLesson(
        id: 'qr',
        title: () => tr.lessonQr,
        image: 'assets/guide/beekeeper_professor.webp',
        steps: _qrSteps,
        start: (repo) async {
          final a = await seedGuideApiary(repo);
          return QrGenerateScreen(repo: repo, apiary: a);
        },
      ),
      GuidedLesson(
        id: 'assistant',
        title: () => tr.aiAssistant,
        image: 'assets/guide/robot.webp',
        steps: _assistantSteps,
        // демо-модель на пісочниці: нічого не йде на сервер й не списується з ліміту
        start: (repo) async => AssistantChatScreen(
          repo: repo,
          queue: AssistantQueue(repo, AssistantStore(repo.db), DemoAssistantModel()),
        ),
      ),
      GuidedLesson(
        id: 'settings',
        title: () => tr.notifTitle,
        image: 'assets/guide/beekeeper_templates.webp',
        steps: _settingsSteps,
        // з «Моїх пасік»: до налаштувань - через меню, як поза уроком
        start: (repo) async {
          await seedGuideApiary(repo);
          return ApiaryListScreen(repo: repo);
        },
      ),
      GuidedLesson(
        id: 'feedback',
        title: () => tr.feedbackTitle,
        image: 'assets/guide/beekeeper_mailbox_bee.webp',
        steps: _feedbackSteps,
        // справжній екран розмови; в уроці нічого не надсилається
        start: (repo) async => FeedbackChatScreen(chat: FeedbackChat.lesson(repo), repo: repo),
      ),
    ];

/// Для тестів: перший екран уроку без пісочниці.
@visibleForTesting
Future<Widget> startGuided(GuidedLesson l, Repository repo) => l.start(repo);
