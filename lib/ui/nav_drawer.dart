import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../assistant/assistant_chat_screen.dart';
import '../data/repository.dart';
import '../logic/app_part.dart';
import '../logic/modules.dart';
import '../logic/news.dart';
import '../services/server.dart';
import '../l10n/l10n.dart';
import '../screens/apiary_list_screen.dart';
import '../screens/feedback_chat_screen.dart';
import '../screens/history_hub_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/home_screen.dart';
import '../screens/stock_screen.dart' show StockOp, StockScreen;
import '../screens/tutorial_screen.dart';
import '../tutorial/guided.dart';
import '../tutorial/lesson.dart' show kLessonReserve;
import 'lesson_help_button.dart';
import 'common.dart';
import 'fin_drawer.dart';
import 'guide_bubble.dart' show lessonBubbleTop;
import 'qr_actions.dart';
import 'settings_part.dart';
import 'icons.dart';
import 'menu_pill.dart';
import 'theme.dart';
import 'whole_words.dart';

/// Розділи спільного меню навігації.
enum NavSection {
  apiaries,
  stock,
  finances,
  history,
  qr,
  assistant,
  tutorial,
  settings,
  feedback,
}

/// Спільне меню головних екранів (плашка «≡ назва ⌄» замість стрілки «назад»):
/// у кожної частини застосунку ([AppPart]) - свої розділи: «Обходи» - пасіки й QR-код, «Склад» - склад і
/// переоблік, «Фінанси» - одразу всі підрозділи; далі спільні (помічник, навчання, налаштування, зв'язок).
/// Поточний розділ підсвічено. «Назад» - системною кнопкою телефона.
class NavDrawer extends StatefulWidget {
  final Repository repo;
  final NavSection current;

  /// Меню відкрито на карті пасіки: «Мої пасіки» ведуть до списку, а «Навчання» лягає поверх карти.
  final bool onMap;

  /// Карта: повернулись з розділу - там могли змінити те, що вона показує.
  final Future<void> Function()? onReturn;

  /// Поточний підрозділ Фінансів (лише для екранів Фінансів).
  final FinSection? finSection;

  /// Поточний розділ «Складу»: сам склад чи «Переоблік».
  final StockOp? stockOp;

  /// Поточний розділ «Налаштувань» і вибір іншого (екран Налаштувань сам міняє вміст).
  final SettingsPart? settingsPart;
  final ValueChanged<SettingsPart>? onSettingsPart;

  /// Урок: меню показано поверх карти (не справжня шухляда) - «Налаштування» розкриті,
  /// дотик по підрозділу лише кличе [onSettingsPart] (нічого не закриває).
  final bool lessonOverlay;

  /// Урок: обгортка підрозділу «Налаштувань» (ободок цілі).
  final Widget Function(SettingsPart p, Widget tile)? decorateSettingsSub;

  const NavDrawer({
    super.key,
    required this.repo,
    required this.current,
    this.onMap = false,
    this.onReturn,
    this.finSection,
    this.stockOp,
    this.settingsPart,
    this.onSettingsPart,
    this.lessonOverlay = false,
    this.decorateSettingsSub,
  });

  @override
  State<NavDrawer> createState() => _NavDrawerState();
}

class _NavDrawerState extends State<NavDrawer> {
  Repository get repo => widget.repo;
  NavSection get current => widget.current;

  /// Частина застосунку, чиї розділи показує меню: екрани складу, фінансів і пасік знають свою, спільні
  /// («Навчання», «Налаштування») - ту, з якої відкриті. Урок - завжди в «Обходах».
  AppPart get _part => switch (current) {
        NavSection.stock => AppPart.stock,
        NavSection.finances => AppPart.fin,
        NavSection.apiaries || NavSection.qr || NavSection.history => AppPart.rounds,
        _ => widget.lessonOverlay || context.findAncestorStateOfType<GuideHostState>() != null
            ? AppPart.rounds
            : AppParts.current.value,
      };

  /// Розкритий розділ із підрозділами (Налаштування, QR-код) або null -
  /// тоді видно всі розділи. Коли щось розкрито, решта ховається за рядком
  /// «Інші функції».
  late NavSection? _open = widget.settingsPart != null || widget.lessonOverlay
      ? NavSection.settings
      : widget.current == NavSection.qr
      ? NavSection.qr
      : null;

  @override
  void initState() {
    super.initState();
    GuideHost.ringTarget.addListener(_lessonStep);
    // урок: меню щойно відкрилось знову («Назад») - розділ одразу розкритий, якщо крок про його пункт
    if (GuideHost.ringTarget.value == 'nav-set-look' &&
        context.findAncestorStateOfType<GuideHostState>() != null) {
      _open = NavSection.settings;
    }
    if (widget.lessonOverlay) _keepSettingsTop(20);
  }

  @override
  void dispose() {
    GuideHost.ringTarget.removeListener(_lessonStep);
    super.dispose();
  }

  /// Урок «Шаблони»: «Налаштування» - угорі списку, підрозділи під ним, над карткою
  /// пасічника (кілька кадрів, поки картка й запас доходять до розміру).
  void _keepSettingsTop(int frames) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      TourTarget.scrollToTop('nav-settings-row');
      if (frames > 0) {
        _keepSettingsTop(frames - 1);
        WidgetsBinding.instance.scheduleFrame();
      }
    });
  }

  /// Урок «Налаштування», «Назад»: меню - рівно як на тому кроці (розділ згорнутий чи
  /// розкритий).
  void _lessonStep() {
    if (!mounted || context.findAncestorStateOfType<GuideHostState>() == null) return;
    final t = GuideHost.ringTarget.value;
    if (t == 'nav-settings-row' && _open == NavSection.settings) {
      setState(() => _open = null);
    } else if (t == 'nav-set-look' && _open != NavSection.settings) {
      setState(() => _open = NavSection.settings);
    }
  }

  void _go(BuildContext context, NavSection target) {
    if (target == NavSection.qr ||
        target == NavSection.settings) {
      // розділ із підрозділами: розкрити (решта ховається) або згорнути
      setState(() => _open = _open == target ? null : target);
      return;
    }
    final nav = Navigator.of(context);
    nav.pop(); // закрити меню
    if (target == NavSection.assistant) {
      unawaited(AssistantChatScreen.open(nav, repo));
      return;
    }
    if (target == current && !widget.onMap) return;
    if (target == NavSection.apiaries) {
      // корінь - сам список (пасік кілька) чи карта єдиної пасіки: тоді список - поверх неї
      nav.popUntil((r) => r.isFirst);
      if (!HomeScreen.showsList) {
        nav.push(MaterialPageRoute<void>(builder: (_) => ApiaryListScreen(repo: repo)));
      }
      return;
    }
    if (target == NavSection.tutorial && widget.onMap) {
      unawaited(nav
          .push(MaterialPageRoute<void>(builder: (_) => TutorialScreen(realRepo: repo)))
          .then((_) => widget.onReturn?.call()));
      return;
    }
    // розділи лежать просто над головним екраном своєї частини і замінюють один одного
    nav.popUntil(AppParts.isBase);
    switch (target) {
      case NavSection.apiaries || NavSection.stock || NavSection.finances:
        break; // вище чи свої рядки меню ([_stockRow], [_finRow])
      case NavSection.history:
        // пасік може ще не бути - історія відкривається й без звіту по пасіці
        unawaited(
          repo.startApiary().then((a) async {
            final apiary = a ?? (await repo.listApiaries()).firstOrNull;
            if (!nav.mounted) return;
            nav.push(
              MaterialPageRoute<void>(
                builder: (_) => HistoryHubScreen(repo: repo, apiary: apiary),
              ),
            );
          }),
        );
      case NavSection.qr:
        break; // розкривається в меню (див. _go)
      case NavSection.tutorial:
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => TutorialScreen(realRepo: repo),
          ),
        );
      case NavSection.settings:
        nav.push(
          MaterialPageRoute<void>(builder: (_) => SettingsScreen(repo: repo)),
        );
      case NavSection.feedback:
        unawaited(openFeedback(nav, repo));
      case NavSection.assistant:
        break;
    }
  }

  /// Хто не ввійшов: дані лише на цьому телефоні - рядок унизу меню веде до входу.
  Widget _guestRow() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Material(
          color: AppColors.card,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16), side: BorderSide(color: AppColors.create, width: 1.5)),
          child: ListTile(
            key: const ValueKey('nav-sign-in'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            leading: Icon(TablerIcons.cloud_up, color: AppColors.create, size: 28),
            title: Text(tr.menuSignIn,
                style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
            subtitle: Text(tr.dataOnlyHere, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            onTap: () {
              final nav = Navigator.of(context);
              nav.pop(); // закрити меню
              if (widget.settingsPart == SettingsPart.account) return;
              if (widget.onSettingsPart != null) return widget.onSettingsPart!(SettingsPart.account);
              nav.popUntil(AppParts.isBase);
              nav.push(MaterialPageRoute<void>(
                  builder: (_) => SettingsScreen(repo: repo, part: SettingsPart.account)));
            },
          ),
        ),
      );

  bool get _guest {
    final auth = Server.auth;
    return auth != null && auth.configured && auth.user == null && !_inLesson;
  }

  bool get _inLesson => widget.lessonOverlay || context.findAncestorStateOfType<GuideHostState>() != null;

  @override
  Widget build(BuildContext context) {
    Widget actionSub(NavAction a) => Padding(
      padding: const EdgeInsets.fromLTRB(40, 2, 12, 2),
      child: ListTile(
        dense: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Icon(a.icon, color: AppColors.textMuted, size: 24),
        title: Text(
          a.label,
          style: TextStyle(color: AppColors.textMuted, fontSize: 16),
        ),
        onTap: () {
          Navigator.of(context).pop(); // закрити меню
          a.onTap();
        },
      ),
    );

    Widget setSub(SettingsPart p) {
      final on = p == widget.settingsPart;
      final color = on ? AppColors.text : AppColors.textMuted;
      // ціль уроку «Налаштування»: розділ меню (nav-set-look - «Загальне»)
      final deco = widget.decorateSettingsSub ?? (_, w) => w;
      return deco(p, TourTarget('nav-set-${p.name}', child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 2, 12, 2),
        child: Material(
          color: on ? AppColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: ListTile(
            dense: true,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            leading: Icon(p.icon, color: color, size: 24),
            title: Text(
              p.label,
              style: TextStyle(
                color: color,
                fontSize: 16,
                fontWeight: on ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
            onTap: () {
              if (widget.lessonOverlay) {
                widget.onSettingsPart?.call(p);
                return;
              }
              final nav = Navigator.of(context);
              nav.pop(); // закрити меню
              if (widget.onSettingsPart != null) {
                widget.onSettingsPart!(p);
                return;
              }
              // з іншого екрана: відкрити Налаштування одразу на цьому розділі
              nav.popUntil(AppParts.isBase);
              nav.push(MaterialPageRoute<void>(
                  builder: (_) => SettingsScreen(repo: repo, part: p)));
            },
          ),
        ),
      )));
    }

    Widget row(String label, {required bool on, required VoidCallback onTap, String? icon, IconData? data, Widget? trailing}) {
      final color = on ? AppColors.create : AppColors.text;
      return Container(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: on ? AppColors.create : Colors.transparent,
              width: 4,
            ),
          ),
        ),
        // фон - у Material, щоб ListTile бачив його (інакше підсвітка ховається)
        child: Material(
          color: on
              ? AppColors.create.withValues(alpha: 0.16)
              : Colors.transparent,
          child: ListTile(
            leading: data != null
                ? Icon(data, color: color, size: 28)
                : AppIcon(icon!, color: color, size: 30),
            title: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 17,
                fontWeight: on ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
            trailing: trailing,
            onTap: onTap,
          ),
        ),
      );
    }

    // новини розділу ([News]): число праворуч
    Widget item(NavSection s, String label, {String? icon, IconData? data, int news = 0}) => row(label,
        on: s == current,
        icon: icon,
        data: data,
        trailing: s == NavSection.settings || s == NavSection.qr
            ? Icon(_open == s ? TablerIcons.chevron_up : TablerIcons.chevron_down,
                color: s == current ? AppColors.create : AppColors.text)
            : news > 0
                ? NewsCount(news, key: ValueKey('nav-news-${s.name}'))
                : null,
        onTap: () => _go(context, s));

    // «Склад» і «Переоблік»: переоблік лежить поверх складу
    NavRow stockRow(StockOp op, String label, {String? icon, IconData? data}) => (
          key: 'stock-${op.name}',
          widget: TourTarget('nav-stock-${op.name}', child: row(label,
              on: current == NavSection.stock && widget.stockOp == op, icon: icon, data: data, onTap: () {
            final nav = Navigator.of(context);
            nav.pop(); // закрити меню
            if (current == NavSection.stock && widget.stockOp == op) return;
            if (context.findAncestorStateOfType<GuideHostState>() == null) {
              nav.popUntil(AppParts.isBase);
            } else if (op == StockOp.receive) {
              nav.pop();
            }
            if (op == StockOp.inventory) {
              nav.push(MaterialPageRoute<void>(builder: (_) => StockScreen(repo: repo, op: op)));
            }
          })),
        );

    // «Фінанси»: підрозділи одразу рядками меню (ціль уроку - nav-fin-…)
    NavRow finRow(FinSection s, IconData icon, String label) => (
          key: 'fin-${s.name}',
          widget: TourTarget('nav-fin-${s.name}', child: row(label,
              on: s == widget.finSection,
              data: icon,
              onTap: () => widget.finSection != null
                  ? FinDrawer.goSection(context, repo, widget.finSection!, s)
                  : FinDrawer.openFrom(context, repo, s))),
        );

    final open = _open;

    return Drawer(
      width: navDrawerWidth(context),
      backgroundColor: AppColors.card,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 14),
              child: Text(
                tr.navMenu,
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Divider(
              height: 1,
              color: AppColors.textMuted.withValues(alpha: 0.3),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 8),
                children: [
                  ...navWithOther(
                    open: switch (open) {
                      NavSection.qr => 'qr',
                      NavSection.settings => 'set',
                      _ => null,
                    },
                    items: [
                      ...switch (_part) {
                        AppPart.rounds => [
                            (key: 'apiaries', widget: item(NavSection.apiaries, tr.myApiaries, icon: 'apiaries', news: News.invites)),
                            if (Modules.has(AppModule.qr))
                              (key: 'qr', widget: item(NavSection.qr, tr.qrCode, icon: 'qr')),
                          ],
                        AppPart.stock => [
                            stockRow(StockOp.receive, tr.stock, icon: 'box'),
                            stockRow(StockOp.inventory, tr.stocktake, data: TablerIcons.clipboard_check),
                          ],
                        AppPart.fin => [
                            finRow(FinSection.home, TablerIcons.chart_donut, tr.finHome),
                            finRow(FinSection.accounts, TablerIcons.building_bank, tr.finAccounts),
                            finRow(FinSection.stats, TablerIcons.chart_bar, tr.finStats),
                            finRow(FinSection.categories, TablerIcons.category, tr.finCategories),
                            finRow(FinSection.ops, TablerIcons.receipt, tr.finOps),
                          ],
                      },
                      if (Modules.has(AppModule.ai))
                      (key: 'ai', widget: item(NavSection.assistant, tr.aiAssistant, data: TablerIcons.robot, news: News.assistant)),
                      (key: 'tutorial', widget: TourTarget('nav-tutorial', child: item(NavSection.tutorial, tr.tutorial, data: TablerIcons.school))),
                      (key: 'set', widget: TourTarget('nav-settings-row', child: item(NavSection.settings, tr.settingsTitle, data: TablerIcons.settings))),
                      (key: 'feedback', widget: item(NavSection.feedback, tr.feedbackTitle, icon: 'feedback', news: News.feedback)),
                    ],
                    subs: switch (open) {
                      NavSection.qr => [for (final a in qrActions(context, repo)) actionSub(a)],
                      NavSection.settings => [for (final p in SettingsPart.visible) setSub(p)],
                      _ => const <Widget>[],
                    },
                    onOther: () => setState(() => _open = null),
                  ),
                  // урок: запас на висоту картки - «Навчання» прокручується над нею
                  if (widget.lessonOverlay)
                    ValueListenableBuilder<double>(
                      valueListenable: lessonBubbleTop,
                      builder: (context, top, _) => SizedBox(
                          height: math.max(kLessonReserve, MediaQuery.sizeOf(context).height - top + 12)),
                    )
                  else
                    const LessonSlack(),
                ],
              ),
            ),
            if (_guest) _guestRow(),
          ],
        ),
      ),
    );
  }
}

/// Ширина меню навігації: звичайна (304), але на великому шрифті ширша - щоб
/// найдовше слово назви розділу («Налаштування») вмістилось цілим, а не
/// рвалось посеред. Не ширша за екран мінус 16.
double navDrawerWidth(BuildContext context) {
  const style = TextStyle(fontSize: 17, fontWeight: FontWeight.w700);
  var widest = 0.0;
  for (final l in [
    tr.myApiaries, tr.stock, tr.finances, tr.qrCode, tr.aiAssistant, tr.tutorial, tr.settingsTitle,
    tr.feedbackTitle,
  ]) {
    final w = widestWordOf(context, l, style);
    if (w > widest) widest = w;
  }
  // рамка, відступи, значок, проміжок і стрілка розкриття пункту
  const chrome = 150.0;
  final screen = MediaQuery.sizeOf(context).width;
  final want = widest + chrome;
  return want <= 304 ? 304 : (want > screen - 16 ? screen - 16 : want);
}

/// Пункт меню навігації для [navWithOther]: ключ і сам рядок.
typedef NavRow = ({String key, Widget widget});

/// Правило меню навігації: коли розділ розкрито ([open]), розділи ВИЩЕ нього
/// лишаються на своїх місцях, під ним - його підрозділи [subs], а розділи
/// НИЖЧЕ ховаються в «Інші функції» (лише цей рядок, без переліку схованого).
/// Тап по «Інших функціях» ([onOther]) згортає розділ - знову видно все меню.
List<Widget> navWithOther({
  required String? open,
  required List<NavRow> items,
  required List<Widget> subs,
  required VoidCallback onOther,
}) {
  final at = open == null ? -1 : items.indexWhere((r) => r.key == open);
  if (at < 0) return [for (final r in items) r.widget];
  final hidden = items.sublist(at + 1);
  return [
    for (final r in items.take(at + 1)) r.widget,
    ...subs,
    if (hidden.isNotEmpty) ...[
      Container(
        margin: const EdgeInsets.only(top: 6),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.textMuted.withValues(alpha: 0.25)),
          ),
        ),
        child: ListTile(
          leading: Icon(TablerIcons.dots, color: AppColors.textMuted, size: 28),
          title: Text(
            tr.navOtherFunctions,
            style: TextStyle(color: AppColors.textMuted, fontSize: 17),
          ),
          trailing: Icon(TablerIcons.chevron_down, color: AppColors.textMuted),
          onTap: onOther,
        ),
      ),
    ],
  ];
}

/// Шапка головного екрана: плашка «≡ назва ⌄» відкриває [NavDrawer] найближчого
/// [Scaffold] (екран має передати його як `drawer`).
class NavTopBar extends StatelessWidget {
  final String title;
  final Widget? trailing;

  /// Обгортка плашки меню (урок: ціль - сама плашка; дотик по порожній шапці меню не відкриває).
  final Widget Function(Widget pill)? decorateTitle;

  /// «?» - урок розділу (див. [TopBar.help]).
  final LessonHelpButton? help;

  /// Ширина [trailing] - щоб назва поруч із «?» не рвалась ([TopBar.trailingWidth]).
  final double? trailingWidth;
  const NavTopBar(
      {super.key, required this.title, this.trailing, this.decorateTitle, this.help, this.trailingWidth});

  @override
  Widget build(BuildContext context) => TopBar(
    title: title,
    trailing: trailing,
    onTitleTap: () => Scaffold.of(context).openDrawer(),
    decorateTitle: decorateTitle,
    help: help,
    trailingWidth: trailingWidth,
  );
}
