import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../logic/modules.dart';
import '../assistant/assistant_chat_screen.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../screens/apiary_list_screen.dart';
import '../screens/feedback_chat_screen.dart';
import '../screens/map_screen.dart';
import '../screens/qr_scan_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/stock_screen.dart';
import '../screens/tutorial_screen.dart';
import 'common.dart';
import 'nav_drawer.dart';
import 'qr_actions.dart';
import 'fin_drawer.dart';
import 'icons.dart';
import 'settings_part.dart';
import 'theme.dart';
import '../l10n/l10n.dart';

/// Меню навігації (три смужки на карті пасіки): Мої пасіки / Склад / Історія
/// (і звіт Excel) / QR-код ▾ (сканувати, генерувати, прив'язати підряд) /
/// Навчання / Налаштування / Зворотний зв'язок. «Що нового» —
/// лише на головному екрані, туди — кнопкою «назад». Є лише на карті.
class AppDrawer extends StatefulWidget {
  final Repository repo;

  /// Пасіка, з карти якої відкрито меню (меню є лише на карті пасіки):
  /// генератор кодів відкривається одразу для неї.
  final Apiary currentApiary;

  /// Викликається після повернення з екранів меню (шаблони, характеристики,
  /// генератор QR): там могли змінити дані, які показує карта.
  final Future<void> Function()? onReturn;

  /// «Прив'язати наліпки підряд» (робить сама карта).
  final VoidCallback? onBindQrRow;

  const AppDrawer(
      {super.key,
      required this.repo,
      required this.currentApiary,
      this.onReturn,
      this.onBindQrRow});

  @override
  State<AppDrawer> createState() => _AppDrawerState();

  /// Відсканувати код і відкрити карту пасіки з панеллю цього вулика й
  /// одразу формою «Оглянути».
  /// Працює через [NavigatorState] — контекст меню після закриття вже
  /// недійсний.
  static Future<void> openHiveByQr(NavigatorState nav, Repository repo) async {
    final code = await scanQrCode(nav.context, receiptRepo: repo);
    if (code == null || !nav.mounted) return;
    await openHiveByCode(nav, repo, code);
  }

  /// Те саме, коли код уже прочитано (зі сканера, відкритого у «Фінансах»).
  static Future<void> openHiveByCode(NavigatorState nav, Repository repo, String code) async {
    final found = await repo.findByQr(code);
    if (!nav.mounted) return;
    if (found == null) {
      final why = await repo.qrProblem(code);
      if (!nav.mounted) return;
      final bind = await showConfirm(
        nav.context,
        title: tr.qrHiveNotFound,
        text: tr.qrBindAsk(why ?? tr.qrNotBound, code),
        confirmText: tr.qrBindToHive,
        cancelText: tr.close,
        danger: false,
      );
      if (!bind || !nav.mounted) return;
      final a = await repo.startApiary();
      if (!nav.mounted) return;
      if (a == null) {
        await showInfo(nav.context, tr.qrCreateApiaryFirst);
        return;
      }
      // карта: торкнутися вулика - код прив'язується й одразу відкривається огляд
      nav.push(MaterialPageRoute(
          builder: (_) => MapScreen(repo: repo, apiary: a, bindCode: code)));
      return;
    }
    openHive(nav, repo, found.apiary, found.element.id, fill: true, next: NextHive.qr);
  }

  /// Обхід: карта пасіки поверх поточного екрана («назад» повертає на нього), без форми - вулики, які
  /// пора оглянути, обведені червоним, а «Сканувати» відкриває огляд.
  static void openRound(NavigatorState nav, Repository repo, Apiary apiary) {
    nav.push(MaterialPageRoute(builder: (_) => MapScreen(repo: repo, apiary: apiary)));
  }

  /// Відкрити карту пасіки з панеллю вулика поверх поточного екрана;
  /// [fill] — одразу форма «Оглянути».
  static void openHive(NavigatorState nav, Repository repo, Apiary apiary, String elementId,
      {bool fill = false, NextHive next = NextHive.order}) {
    nav.push(MaterialPageRoute(
      builder: (_) => MapScreen(
          repo: repo, apiary: apiary, focusElementId: elementId, openFill: fill, next: next),
    ));
  }
}

class _AppDrawerState extends State<AppDrawer> {
  /// Розкритий розділ меню: 'fin', 'qr' або 'set' (його підрозділи під назвою).
  String? _openRow;

  void _toggle(String row) => setState(() => _openRow = _openRow == row ? null : row);

  Widget _chev(String row) => Icon(_openRow == row ? TablerIcons.chevron_up : TablerIcons.chevron_down,
          color: AppColors.text);

  /// Підрозділ: закриває меню й виконує дію.
  Widget _sub(IconData icon, String label, VoidCallback onTap, {bool close = true}) => Padding(
        padding: const EdgeInsets.fromLTRB(40, 2, 12, 2),
        child: ListTile(
          dense: true,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          leading: Icon(icon, color: AppColors.textMuted, size: 24),
          title: Text(label, style: TextStyle(color: AppColors.textMuted, fontSize: 16)),
          onTap: () {
            if (close) Navigator.of(context).pop(); // закрити меню
            onTap();
          },
        ),
      );

  Repository get repo => widget.repo;
  Apiary get currentApiary => widget.currentApiary;
  Future<void> Function()? get onReturn => widget.onReturn;
  VoidCallback? get onBindQrRow => widget.onBindQrRow;

  Future<void> _open(NavigatorState nav, Widget screen) async {
    nav.pop(); // закрити меню
    await nav.push(MaterialPageRoute(builder: (_) => screen));
    await onReturn?.call();
  }

  @override
  Widget build(BuildContext context) {
    final nav = Navigator.of(context);
    return Drawer(
      width: navDrawerWidth(context),
      backgroundColor: AppColors.card,
      child: SafeArea(
        // пункти прокручуються (на невисокому екрані всі вміщуються)
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: ListView(padding: EdgeInsets.zero, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Text(tr.navMenu,
                style: TextStyle(color: AppColors.text, fontSize: 20, fontWeight: FontWeight.w800)),
          ),
          // розділи по порядку; розкритий - зі своїми підрозділами одразу під ним
          ...navWithOther(
            open: _openRow,
            items: [
              (key: 'apiaries', widget: _item(context, 'apiaries', tr.myApiaries, () {
                nav.pop(); // закрити меню
                nav.popUntil((r) => r.isFirst);
                nav.push(MaterialPageRoute(builder: (_) => ApiaryListScreen(repo: repo)));
              })),
              if (Modules.has(AppModule.stock))
              (key: 'stock', widget: _item(context, 'box', tr.stock,
                  () => _open(nav, StockScreen(repo: repo)))),
              if (Modules.has(AppModule.fin))
              (key: 'fin', widget: _item(context, '', tr.finances,
                  () => _toggle('fin'),
                  iconData: TablerIcons.wallet, trailing: _chev('fin'))),
              // QR-код: тап розкриває Сканувати, Генерувати, Прив'язати
              if (Modules.has(AppModule.qr))
              (key: 'qr', widget: _item(context, 'qr', tr.qrCode,
                  () => _toggle('qr'),
                  trailing: _chev('qr'))),
              // ШІ-помічник: відкрити розмову (в огляді меню - лише показати)
              if (Modules.has(AppModule.ai))
              (key: 'ai', widget: _item(context, '', tr.aiAssistant, () {
                nav.pop(); // закрити меню
                unawaited(AssistantChatScreen.open(nav, repo));
              }, iconData: TablerIcons.robot)),
              (key: 'tutorial', widget: _item(context, '', tr.tutorial,
                  () => _open(nav, TutorialScreen(realRepo: repo)),
                  iconData: TablerIcons.school)),
              (key: 'set', widget: _item(context, '', tr.settingsTitle,
                  () => _toggle('set'),
                  iconData: TablerIcons.settings, trailing: _chev('set'))),
              (key: 'feedback', widget: _item(context, 'feedback', tr.feedbackTitle, () {
                nav.pop(); // закрити меню
                openFeedback(nav, repo);
              })),
            ],
            subs: switch (_openRow) {
              'fin' => [
                  _sub(TablerIcons.chart_donut, tr.finHome, () => FinDrawer.openFrom(context, repo, FinSection.home), close: false),
                  _sub(TablerIcons.building_bank, tr.finAccounts, () => FinDrawer.openFrom(context, repo, FinSection.accounts), close: false),
                  _sub(TablerIcons.chart_bar, tr.finStats, () => FinDrawer.openFrom(context, repo, FinSection.stats), close: false),
                  _sub(TablerIcons.list, tr.finCategories, () => FinDrawer.openFrom(context, repo, FinSection.categories), close: false),
                  _sub(TablerIcons.receipt, tr.finOps, () => FinDrawer.openFrom(context, repo, FinSection.ops), close: false),
                ],
              'qr' => [for (final a in qrActions(context, repo)) _sub(a.icon, a.label, a.onTap)],
              'set' => [
                  for (final p in SettingsPart.visible)
                    _sub(p.icon, p.label, () {
                      nav.popUntil((r) => r.isFirst);
                      nav.push(MaterialPageRoute<void>(
                          builder: (_) => SettingsScreen(repo: repo, part: p)));
                    }),
                ],
              _ => const [],
            },
            onOther: () => setState(() => _openRow = null),
          ),
          ])),
        ]),
      ),
    );
  }

  Widget _item(BuildContext context, String icon, String text, VoidCallback onTap,
      {IconData? iconData, Widget? trailing}) {
    return ListTile(
      trailing: trailing,
      leading: iconData != null
          ? Icon(iconData, color: AppColors.text, size: 28)
          : AppIcon(icon, color: AppColors.text, size: 30),
      title: Text(text, style: TextStyle(color: AppColors.text, fontSize: 16)),
      onTap: onTap,
    );
  }
}
