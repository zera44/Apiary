import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/fin_accounts.dart';
import '../data/finance.dart';
import '../data/repository.dart';
import '../logic/fin_analytics.dart';
import '../logic/fin_period.dart';
import '../logic/fin_series.dart';
import '../tutorial/fin_lesson.dart';
import '../tutorial/guided.dart';
import '../ui/common.dart';
import '../ui/lesson_help_button.dart';
import '../ui/fin_drawer.dart';
import '../ui/nav_drawer.dart';
import '../ui/date_picker.dart';
import '../services/fin_export.dart';
import '../ui/fin_export_sheet.dart';
import '../ui/fin_period_card.dart';
import '../ui/fin_stack_row.dart';
import '../ui/fin_style.dart';
import '../ui/flex_tabs.dart';
import '../ui/fin_summary_card.dart';
import '../ui/theme.dart';
import '../ui/whole_words.dart';
import 'fin_accounts_screen.dart';
import 'fin_add_screen.dart';
import 'fin_categories_screen.dart';
import 'fin_category_screen.dart';
import 'qr_scan_screen.dart' show shootReceipt;
import '../l10n/l10n.dart';

/// Рядок журналу: значок категорії, що й на скільки, дата, сума.
class FinEntryTile extends StatelessWidget {
  final FinEntry entry;
  final Map<String, FinCategory> cats;

  /// Рахунки (для значка й назви рахунку в підрядку); без них рядок як раніше.
  final Map<String, FinAccount> accounts;
  final VoidCallback onTap;

  /// Дата в підрядку; у журналі, згрупованому по днях, її видно в заголовку дня.
  final bool showDate;

  /// Журнал «за рахунками»: заголовок і значок - рахунок, у підрядку - категорія.
  final bool byAccount;
  const FinEntryTile(
      {super.key,
      required this.entry,
      required this.cats,
      required this.onTap,
      this.accounts = const {},
      this.showDate = true,
      this.byAccount = false});

  @override
  Widget build(BuildContext context) {
    final c = entry.categoryId == null ? null : cats[entry.categoryId];
    final name = entry.fromStock ? kFinStockCategoryName : (c?.name ?? tr.noCategory);
    final muted = entry.cancelled;
    final sign = entry.isExpense ? '−' : '+';
    final acc = entry.fromStock ? null : accounts[entry.accountId];
    final sub = TextStyle(color: AppColors.textMuted, fontSize: 12.5);
    final asAcc = byAccount && acc != null;
    final sep = TextSpan(text: ' · ', style: sub);
    final badge = Opacity(
      opacity: muted ? 0.4 : 1,
      child: asAcc
          ? FinBadge(icon: acc.icon, color: acc.color)
          : entry.fromStock
              ? const FinBadge(icon: 'home', color: 'olive')
              : FinBadge(icon: c?.icon ?? 'other', color: c?.color ?? 'nut'),
    );
    final title = Text(asAcc ? acc.name : name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            color: muted ? AppColors.textMuted : AppColors.text,
            fontSize: 15,
            decoration: muted ? TextDecoration.lineThrough : null));
    final subLine = Text.rich(
        TextSpan(style: sub, children: [
          if (showDate) TextSpan(text: finDay(entry.date)),
          if (asAcc) ...[
            if (showDate) sep,
            TextSpan(text: name, style: sub.copyWith(color: AppColors.text)),
          ] else if (acc != null) ...[
            if (showDate) sep,
            WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: FinBadge(icon: acc.icon, color: acc.color, size: 16)),
            TextSpan(text: ' ${acc.name}', style: sub.copyWith(color: AppColors.text)),
          ],
          if (entry.title.isNotEmpty) ...[sep, TextSpan(text: entry.title)],
          if (muted) ...[sep, TextSpan(text: tr.cancelledMark)],
        ]),
        maxLines: 2,
        overflow: TextOverflow.ellipsis);
    final amount = Text('$sign${uah(entry.amount)}',
        style: TextStyle(
            color: finAmountColor(entry),
            fontSize: 15,
            fontWeight: FontWeight.w600,
            decoration: muted ? TextDecoration.lineThrough : null));
    final foreign = acc != null && acc.foreign && entry.accountAmount != null
        ? Text(money(entry.accountAmount!, acc.currency),
            style: TextStyle(color: AppColors.textMuted, fontSize: 12))
        : null;
    // великий шрифт: категорія зверху, під нею дата… і сума ([FinStackRow])
    if (finBigFont(context)) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: FinStackRow(
            key: ValueKey('fin-entry-stack-${entry.id}'),
            badge: badge,
            name: title,
            nameText: asAcc ? acc.name : name,
            left: subLine,
            leftFlexible: true,
            right: amount,
            below: foreign,
          ),
        ),
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(children: [
          Opacity(
            opacity: muted ? 0.4 : 1,
            child: asAcc
                ? FinBadge(icon: acc.icon, color: acc.color)
                : entry.fromStock
                ? const FinBadge(icon: 'home', color: 'olive')
                : FinBadge(icon: c?.icon ?? 'other', color: c?.color ?? 'nut'),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(asAcc ? acc.name : name,
                  style: TextStyle(
                      color: muted ? AppColors.textMuted : AppColors.text,
                      fontSize: 15,
                      decoration: muted ? TextDecoration.lineThrough : null)),
              const SizedBox(height: 2),
              Text.rich(
                  TextSpan(style: sub, children: [
                    if (showDate) TextSpan(text: finDay(entry.date)),
                    if (asAcc) ...[
                      if (showDate) sep,
                      TextSpan(text: name, style: sub.copyWith(color: AppColors.text)),
                    ] else if (acc != null) ...[
                      if (showDate) sep,
                      WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: FinBadge(icon: acc.icon, color: acc.color, size: 16)),
                      TextSpan(text: ' ${acc.name}', style: sub.copyWith(color: AppColors.text)),
                    ],
                    if (entry.title.isNotEmpty) ...[sep, TextSpan(text: entry.title)],
                    if (muted) ...[sep, TextSpan(text: tr.cancelledMark)],
                  ]),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('$sign${uah(entry.amount)}',
                style: TextStyle(
                    color: finAmountColor(entry),
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    decoration: muted ? TextDecoration.lineThrough : null)),
            if (acc != null && acc.foreign && entry.accountAmount != null)
              Text(money(entry.accountAmount!, acc.currency),
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ]),
        ]),
      ),
    );
  }
}

/// Що зробити із записом журналу.
enum _EntryAction { close, edit, cancel }

/// Відкрити запис журналу: деталі, «Змінити» (власні операції) і
/// «Скасувати запис» (на складі теж). Повертає true, якщо щось змінилось.
Future<bool> openFinEntry(BuildContext context, Repository repo, FinEntry e,
    Map<String, FinCategory> cats,
    {Map<String, FinAccount> accounts = const {}}) async {
  final c = e.categoryId == null ? null : cats[e.categoryId];
  final name = e.fromStock ? kFinStockCategoryName : (c?.name ?? tr.noCategory);
  final what = e.title.isEmpty ? '' : '\n${e.title}';
  final note = (e.comment ?? '').isEmpty || e.fromStock ? '' : '\n«${e.comment}»';
  final text = tr.finEntryText(name, e.isExpense, uah(e.amount), '${finDay(e.date)}$what$note')
      + (e.fromStock ? tr.finFromStockNote : '')
      + (e.lines.isEmpty
          ? ''
          : '\n\n${tr.finBoughtTitle}\n${e.lines.map((l) => '• ${l.name} - ${_plain(l.qty)} ${l.unit} × ${uah(l.price)} = ${uah(l.total)}').join('\n')}')
      + (!e.fromStock && e.lineCount > 0 ? tr.finLinesNote : '');
  if (e.cancelled) {
    await showInfo(context, '$text${tr.finCancelledNote}', title: tr.record);
    return false;
  }
  final action = await showModalBottomSheet<_EntryAction>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _FinEntrySheet(entry: e, cats: cats, accounts: accounts),
  );
  if (!context.mounted || action == null || action == _EntryAction.close) return false;
  if (action == _EntryAction.edit) return _editFinEntry(context, repo, e);
  // як на складі: скасування - лише після підтвердження
  final ok = await showConfirm(context,
      title: tr.recordCancelTitle,
      text: tr.finCancelText(name, uah(e.amount), finDay(e.date)),
      confirmText: tr.recordCancel,
      cancelText: tr.close);
  if (!ok || !context.mounted) return false;
  try {
    await repo.cancelFinEntry(e);
    return true;
  } on StateError catch (err) {
    if (context.mounted) await showInfo(context, err.message, title: tr.notCancelled);
    return false;
  } catch (err) {
    if (context.mounted) await showInfo(context, '$err', title: tr.notCancelled);
    return false;
  }
}

/// Картка запису: що, скільки, з якого рахунку, далі що куплено й коментар;
/// знизу «Закрити» / «Змінити» і окремо «Скасувати запис» (щоб не влучити).
class _FinEntrySheet extends StatelessWidget {
  final FinEntry entry;
  final Map<String, FinCategory> cats;
  final Map<String, FinAccount> accounts;
  const _FinEntrySheet({required this.entry, required this.cats, required this.accounts});

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final c = e.categoryId == null ? null : cats[e.categoryId];
    final name = e.fromStock ? kFinStockCategoryName : (c?.name ?? tr.noCategory);
    final acc = e.fromStock ? null : accounts[e.accountId];
    final sign = e.isExpense ? '−' : '+';
    final sub = [
      finDay(e.date),
      if (e.title.isNotEmpty) e.title,
    ].join(' · ');
    final muted = TextStyle(color: AppColors.textMuted, fontSize: 13);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: Container(
                width: 44,
                height: 5,
                decoration:
                    BoxDecoration(color: AppColors.darkBtn, borderRadius: BorderRadius.circular(3))),
          ),
          const SizedBox(height: 14),
          Row(children: [
            e.fromStock
                ? const FinBadge(icon: 'home', color: 'olive', size: 52)
                : FinBadge(icon: c?.icon ?? 'other', color: c?.color ?? 'nut', size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: muted),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text('$sign${uah(e.amount)}',
                    key: const ValueKey('fin-entry-amount'),
                    style: TextStyle(
                        color: finAmountColor(e), fontSize: 32, fontWeight: FontWeight.w700)),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration:
                  BoxDecoration(color: AppColors.darkBtn, borderRadius: BorderRadius.circular(10)),
              child: Text(e.isExpense ? tr.expense : tr.income,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ),
          ]),
          if (acc != null && acc.foreign && e.accountAmount != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(tr.finEntryWrittenOff(money(e.accountAmount!, acc.currency)), style: muted),
            ),
          if (acc != null) ...[
            const SizedBox(height: 12),
            Container(
              key: const ValueKey('fin-entry-account'),
              padding: const EdgeInsets.all(12),
              decoration:
                  BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                FinBadge(icon: acc.icon, color: acc.color, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr.finAccount, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    Text(acc.foreign ? '${acc.name} · ${acc.currency}' : acc.name,
                        style: TextStyle(
                            color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w500)),
                  ]),
                ),
              ]),
            ),
          ],
          if (e.lines.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(tr.finBoughtTitle.replaceAll(':', '').toUpperCase(),
                style: TextStyle(color: AppColors.textMuted, fontSize: 12.5, letterSpacing: 0.6)),
            const SizedBox(height: 6),
            for (final l in e.lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                      child: Text(l.name, style: TextStyle(color: AppColors.text, fontSize: 14))),
                  const SizedBox(width: 10),
                  Text('${_plain(l.qty)} ${l.unit} × ${_plain(l.price)} = ${uah(l.total)}',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
                ]),
              ),
          ],
          if ((e.comment ?? '').isNotEmpty && !e.fromStock) ...[
            const SizedBox(height: 10),
            Text('«${e.comment}»',
                style: TextStyle(
                    color: AppColors.textMuted, fontSize: 14, fontStyle: FontStyle.italic)),
          ],
          if (e.fromStock) ...[
            const SizedBox(height: 10),
            Text(tr.finFromStockNote.trim(), style: muted),
          ],
          if (!e.fromStock && e.lineCount > 0) ...[
            const SizedBox(height: 6),
            Text(tr.finLinesNote.trim(), style: muted),
          ],
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: PillButton(
                  text: tr.close,
                  bg: AppColors.neutralBtn,
                  fg: AppColors.text,
                  height: 46,
                  onPressed: () => Navigator.pop(context, _EntryAction.close)),
            ),
            if (!e.fromStock) ...[
              const SizedBox(width: 8),
              Expanded(
                child: PillButton(
                    text: tr.edit,
                    bg: AppColors.accent,
                    height: 46,
                    onPressed: () => Navigator.pop(context, _EntryAction.edit)),
              ),
            ],
          ]),
          // небезпечна дія - окремо, щоб не влучити замість «Закрити»
          const SizedBox(height: 12),
          TextButton(
            key: const ValueKey('fin-entry-cancel'),
            onPressed: () => Navigator.pop(context, _EntryAction.cancel),
            child: Text(tr.recordCancel,
                style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
          ),
        ]),
      ),
    );
  }
}

/// «Змінити запис»: той самий екран, що й нова витрата чи дохід, але заповнений
/// тим, що було обрано (категорія, рахунок, дата, сума, рядки, коментар).
Future<bool> _editFinEntry(BuildContext context, Repository repo, FinEntry e) async {
  final r = await Navigator.of(context)
      .push<String>(MaterialPageRoute(builder: (_) => FinAddScreen(repo: repo, edit: e)));
  return r != null;
}

String _plain(double v) =>
    v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2).replaceAll('.', ',');

Map<FinPeriod, String> get _periodNames => {
  FinPeriod.day: tr.periodDay,
  FinPeriod.week: tr.periodWeek,
  FinPeriod.month: tr.periodMonth,
  FinPeriod.year: tr.periodYear,
  FinPeriod.custom: tr.periodCustom,
};

/// Кільцева діаграма: кожна категорія - сегмент її кольору.
class _DonutPainter extends CustomPainter {
  final List<(double, Color)> parts;
  final Color empty;
  _DonutPainter(this.parts, this.empty);

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 40.0;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final total = parts.fold(0.0, (a, p) => a + p.$1);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    if (total <= 0) {
      paint.color = empty;
      canvas.drawArc(rect, 0, 6.283185307, false, paint);
      return;
    }
    var start = -1.5707963;
    final gap = parts.length > 1 ? 0.03 : 0.0;
    for (final p in parts) {
      final sweep = p.$1 / total * 6.283185307;
      paint.color = p.$2;
      canvas.drawArc(rect, start + gap / 2, sweep - gap > 0.001 ? sweep - gap : sweep, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => true;
}

/// Фінанси: огляд за період (день / тиждень / місяць / рік / свій період).
/// Кільце за категоріями, під ним список; «+» - нова витрата чи дохід.
class FinanceScreen extends StatefulWidget {
  final Repository repo;
  const FinanceScreen({super.key, required this.repo});

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  // період спільний для фінансів, статистики й операцій на весь сеанс
  // (уперше - поточний день)
  FinPeriod get _period => finSessionSel.period;
  set _period(FinPeriod v) => finSessionSel.period = v;
  DateTime get _anchor => finSessionSel.anchor;
  set _anchor(DateTime v) => finSessionSel.anchor = v;
  DateTime? get _customFrom => finSessionSel.customFrom;
  set _customFrom(DateTime? v) => finSessionSel.customFrom = v;
  DateTime? get _customTo => finSessionSel.customTo;
  set _customTo(DateTime? v) => finSessionSel.customTo = v;
  String _kind = kFinExpense;
  List<FinEntry> _entries = [];
  Map<String, FinCategory> _cats = {};
  bool _loaded = false;

  Repository get repo => widget.repo;
  bool get _expense => _kind == kFinExpense;

  (DateTime, DateTime) get _range {
    final a = _anchor;
    switch (_period) {
      case FinPeriod.day:
        return (DateTime(a.year, a.month, a.day), DateTime(a.year, a.month, a.day + 1));
      case FinPeriod.week:
        final d = a.day - (a.weekday - 1);
        return (DateTime(a.year, a.month, d), DateTime(a.year, a.month, d + 7));
      case FinPeriod.month:
        return (DateTime(a.year, a.month), DateTime(a.year, a.month + 1));
      case FinPeriod.year:
        return (DateTime(a.year), DateTime(a.year + 1));
      case FinPeriod.custom:
        final f = _customFrom ?? DateTime(a.year, a.month);
        final t = _customTo ?? DateTime(a.year, a.month + 1, 0);
        return (f, DateTime(t.year, t.month, t.day + 1));
    }
  }

  String get _title {
    final (f, t) = _range;
    switch (_period) {
      case FinPeriod.day:
        return formatDdMmYyyy(f);
      case FinPeriod.week:
        final last = DateTime(t.year, t.month, t.day - 1);
        return '${finDay(f)} – ${formatDdMmYyyy(last)}';
      case FinPeriod.month:
        return finMonthTitle(f);
      case FinPeriod.year:
        return '${f.year}';
      case FinPeriod.custom:
        final last = DateTime(t.year, t.month, t.day - 1);
        return '${formatDdMmYyyy(f)} – ${formatDdMmYyyy(last)}';
    }
  }

  @override
  void initState() {
    super.initState();
    _inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
    if (_inLesson) {
      GuideHost.backHandlers.add(_lessonBack);
      GuideHost.ringTarget.addListener(_lessonStep);
    }
    repo.stockChanges.addListener(_reload);
    _reload();
  }

  bool _inLesson = false;

  /// Урок: дохід чи витрату щойно записано (позначка `fin-op-saved`).
  bool _opSaved = false;

  /// Урок, останній крок: що лишилось на рахунку - екран «Рахунки».
  void _lessonStep() {
    if (!mounted || GuideHost.ringTarget.value != 'fin-acc-card') return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FinAccountsScreen(repo: repo)));
  }

  /// Урок, «Назад»: запис скасовано й «Нова операція» знову відкрита заповненою; з головної -
  /// знову «Категорії» (поверх «Рахунків», як і було).
  Future<bool> _lessonBack(String key) async {
    if (!mounted) return false;
    final nav = Navigator.of(context);
    if (key == 'fin-cat-new') {
      for (final screen in [FinAccountsScreen(repo: repo), FinCategoriesScreen(repo: repo)]) {
        unawaited(nav.push(PageRouteBuilder<void>(
            transitionDuration: Duration.zero, pageBuilder: (_, __, ___) => screen)));
      }
      return true;
    }
    if (key == 'free:fin-op-save' && FinLesson.ops.isNotEmpty) {
      final op = FinLesson.ops.removeLast();
      await repo.restoreAll(await op.before);
      _kind = FinLesson.ops.isEmpty ? kFinExpense : kFinIncome;
      await _reload();
      if (!mounted) return false;
      unawaited(_add(reopen: op.draft));
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    GuideHost.backHandlers.remove(_lessonBack);
    GuideHost.ringTarget.removeListener(_lessonStep);
    repo.stockChanges.removeListener(_reload);
    super.dispose();
  }

  /// Який період зараз показано: якщо на статистиці чи в операціях обрали інший,
  /// після повернення сюди перечитуємо.
  String _shownKey = '';
  String get _periodKey => '$_period|$_anchor|$_customFrom|$_customTo';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    if (current && _shownKey.isNotEmpty && _shownKey != _periodKey) _reload();
  }

  Future<void> _reload() async {
    _shownKey = _periodKey;
    final cats = await repo.finCategoryMap();
    final (f, t) = _range;
    final list = await repo.listFinEntries(from: f, to: t);
    if (!mounted) return;
    setState(() {
      _cats = cats;
      _entries = list;
      _loaded = true;
    });
  }

  // поточна дата пристрою без часу; рахуємо щоразу, бо екран може
  // лишатися відкритим після півночі
  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  // у майбутнє (день, тиждень, місяць, рік) не гортаємо: наступний період
  // має починатися не пізніше сьогодні
  bool get _canGoForward => !_range.$2.isAfter(_today());

  void _shift(int d) {
    final a = _anchor;
    final DateTime next;
    switch (_period) {
      case FinPeriod.day:
        next = DateTime(a.year, a.month, a.day + d);
      case FinPeriod.week:
        next = DateTime(a.year, a.month, a.day + 7 * d);
      case FinPeriod.month:
        next = DateTime(a.year, a.month + d, 1);
      case FinPeriod.year:
        next = DateTime(a.year + d, 1, 1);
      case FinPeriod.custom:
        return;
    }
    if (d > 0 && !_canGoForward) return;
    _anchor = next;
    setState(() {});
    _reload();
  }

  Future<void> _setPeriod(FinPeriod p) async {
    if (p == FinPeriod.custom) {
      final f = parseDdMmYyyy(await showAppDatePicker(context, formatDdMmYyyy(_range.$1)));
      if (f == null || !mounted) return;
      final t = parseDdMmYyyy(await showAppDatePicker(context, formatDdMmYyyy(f)));
      if (t == null || !mounted) return;
      setState(() {
        _period = p;
        _customFrom = t.isBefore(f) ? t : f;
        _customTo = t.isBefore(f) ? f : t;
      });
    } else {
      setState(() {
        _period = p;
        // з вкладки на вкладку - завжди поточний день, тиждень, місяць, рік
        final t = _today();
        _anchor = p == FinPeriod.month ? DateTime(t.year, t.month, 1) : t;
      });
    }
    _reload();
  }

  Future<void> _add({FinDraft? reopen}) async {
    final draft = _inLesson ? reopen ?? FinDraft() : null;
    final before = _inLesson ? repo.dumpAll() : null;
    if (_opSaved) setState(() => _opSaved = false);
    final msg = await Navigator.of(context).push<String>(MaterialPageRoute(
        // урок починає з «Витрат»: «Дохід» людина обирає сама
        builder: (_) => FinAddScreen(repo: repo, kind: _inLesson ? kFinExpense : _kind, draft: draft)));
    if (!mounted) return;
    if (_inLesson) {
      if (msg != null) {
        FinLesson.ops.add((before: before!, draft: draft!));
        // показати щойно записане: перший в уроці - дохід, далі витрата
        _kind = FinLesson.ops.length == 1 ? kFinIncome : kFinExpense;
      }
      await _reload();
      if (msg != null && mounted) setState(() => _opSaved = true);
      return; // без повідомлення знизу: там картка пасічника
    }
    await _reload();
    if (msg != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: SnackText(msg)));
    }
  }

  /// Кнопка чека в шапці: кружечок 44, зона дотику 48.
  /// Кружечок 44, зона дотику 48.
  Widget _receiptButton() => Tooltip(
        message: tr.scanReceipt,
        child: TapZone(
          label: tr.scanReceipt,
          onTap: _scanReceipt,
          child: Material(
            color: AppColors.roundBtn,
            shape: const CircleBorder(),
            child: InkWell(
              key: const ValueKey('fin-receipt-camera'),
              customBorder: const CircleBorder(),
              onTap: _scanReceipt,
              child: SizedBox.square(
                  dimension: 44, child: Icon(TablerIcons.camera, size: 24, color: AppColors.create)),
            ),
          ),
        ),
      );

  /// Фото чека з шапки: камера, а далі - «Нова операція» з уже розпізнаним чеком.
  Future<void> _scanReceipt() async {
    final path = await shootReceipt(context, repo, camera: true);
    if (path == null || !mounted) return;
    final msg = await Navigator.of(context).push<String>(MaterialPageRoute(
        builder: (_) => FinAddScreen(repo: repo, kind: kFinExpense, imagePath: path)));
    if (!mounted) return;
    await _reload();
    if (msg != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: SnackText(msg)));
    }
  }

  Future<void> _history({String? categoryId, bool onlyStock = false, String? title}) async {
    final (f, t) = _range;
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => FinHistoryScreen(
              repo: repo,
              from: f,
              to: t,
              title: title ?? tr.finOperationsOf(_title),
              filter: _expense ? 1 : 2,
              categoryId: categoryId,
              onlyStock: onlyStock,
            )));
    if (mounted) _reload();
  }

  Future<void> _editCategory(FinCategory c) async {
    await Navigator.of(context).push(
        MaterialPageRoute<String>(builder: (_) => FinCategoryScreen(repo: repo, category: c)));
    await _reload();
  }

  // усі п'ять вкладок завжди видно; за браку місця - менші відступи чи другий ряд
  Widget _periodTabs() => TourTarget('fin-period', child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: FlexTabs(
          labels: [for (final p in FinPeriod.values) _periodNames[p]!],
          selected: FinPeriod.values.indexOf(_period),
          onTap: (i) => _setPeriod(FinPeriod.values[i]),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final s = FinSummary.of(_entries);
    final by = _expense ? s.expenseByCategory : s.incomeByCategory;
    // категорії з нульовою сумою (напр. прихід на склад без вартості) не показуємо
    final items = by.entries.where((e) => e.value > 0.0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = items.fold(0.0, (a, e) => a + e.value);
    Color colorOf(String? id) => id == null ? finColor('olive') : finColor(_cats[id]?.color ?? 'nut');
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height && size.height < 500;
    final donut = landscape ? 200.0 : 250.0;
    final Widget summary = Container(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
      decoration: BoxDecoration(
          color: AppColors.card, borderRadius: BorderRadius.circular(20)),
      child: Column(children: [
        _periodTabs(),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (_period != FinPeriod.custom)
            IconButton(
                onPressed: () => _shift(-1),
                tooltip: tr.earlier,
                icon: Icon(TablerIcons.chevron_left, color: AppColors.text)),
          Flexible(
            child: GestureDetector(
              onTap: _period == FinPeriod.custom
                  ? () => _setPeriod(FinPeriod.custom)
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                child: Text(_title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: AppColors.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w700)),
              ),
            ),
          ),
          if (_period != FinPeriod.custom)
            IconButton(
                onPressed: _canGoForward ? () => _shift(1) : null,
                tooltip: tr.later,
                icon: Icon(TablerIcons.chevron_right,
                    color: _canGoForward ? AppColors.text : AppColors.textMuted.withValues(alpha: 0.35))),
        ]),
        // сума в кільці; коли не вміщується (1.15) - над кільцем повного розміру, кільце
        // порожнє; від 1.3 - смуга розподілу замість кільця (сума не стискається)
        Builder(builder: (context) {
          const sumStyle = TextStyle(fontSize: 28, fontWeight: FontWeight.w600);
          // великі рівні шрифту (1.3 і вище): смуга замість кільця
          final big = MediaQuery.textScalerOf(context).scale(10) / 10 >= 1.3;
          final inside = !big && textWidthOf(context, uah(total), sumStyle) <= donut - 104;
          final info = Column(mainAxisSize: MainAxisSize.min, children: [
            Text(uah(total),
                key: const ValueKey('fin-total'),
                textAlign: TextAlign.center,
                style: sumStyle.copyWith(color: AppColors.text)),
            const SizedBox(height: 2),
            Text(tr.finBalance(uah(s.balance)),
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: s.balance < 0 ? AppColors.danger : AppColors.textMuted, fontSize: 12)),
          ]);
          final ring = TourTarget('fin-donut', child: SizedBox(
            width: donut,
            height: donut,
            child: Stack(alignment: Alignment.center, children: [
              CustomPaint(
                size: Size(donut, donut),
                painter: _DonutPainter(
                    [for (final e in items) (e.value, colorOf(e.key))],
                    AppColors.darkBtn),
              ),
              if (inside) Padding(padding: const EdgeInsets.symmetric(horizontal: 52), child: info),
            ]),
          ));
          if (inside) return ring;
          if (!big) {
            return Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 10), child: info),
              ring,
            ]);
          }
          final bar = TourTarget('fin-donut', child: ClipRRect(
            key: const ValueKey('fin-bar'),
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 30,
              child: Row(children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    flex: (items[i].value * 100).round().clamp(1, 1 << 30),
                    child: Container(color: colorOf(items[i].key)),
                  ),
                ],
              ]),
            ),
          ));
          return Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 14), child: info),
            if (items.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: bar),
          ]);
        }),
      ]),
    );
    final rows = <Widget>[
      if (items.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Center(
              child: Text(tr.finNothingInPeriod,
                  style: TextStyle(color: AppColors.textMuted))),
        ),
      for (final e in items)
        Builder(builder: (_) {
          final c = e.key == null ? null : _cats[e.key];
          final pct = total > 0 ? (e.value / total * 100).round() : 0;
          final name = e.key == null
              ? kFinStockCategoryName
              : (c?.name ?? tr.noCategory);
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
                color: AppColors.card, borderRadius: BorderRadius.circular(16)),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _history(
                  categoryId: e.key,
                  onlyStock: e.key == null,
                  title: '$name · $_title'),
              onLongPress: c == null ? null : () => _editCategory(c),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Builder(builder: (context) {
                  final badge = e.key == null
                      ? const FinBadge(icon: 'home', color: 'olive', size: 44)
                      : FinBadge(icon: c?.icon ?? 'other', color: c?.color ?? 'nut', size: 44);
                  final sumStyle = TextStyle(color: AppColors.text, fontSize: 16);
                  final pctStyle = TextStyle(color: AppColors.textMuted, fontSize: 13.5);
                  // великий шрифт: стовпцем, як у всіх розділах «Фінансів» ([FinStackRow])
                  if (finBigFont(context)) {
                    return FinStackRow(
                      key: ValueKey('fin-cat-stack-${e.key}'),
                      badge: badge,
                      name: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: sumStyle),
                      nameText: name,
                      left: Text(uah(e.value), style: sumStyle),
                      right: Text('$pct%', style: pctStyle),
                      share: total > 0 ? e.value / total : 0,
                      shareColor: colorOf(e.key),
                    );
                  }
                  return Row(children: [
                    badge,
                    const SizedBox(width: 14),
                    // сума над відсотком; коли поруч з назвою не вміщується - під назвою
                    Expanded(
                      child: NameValueRow(
                        name: Text(name, maxLines: 3, overflow: TextOverflow.ellipsis, style: sumStyle),
                        nameText: name,
                        nameStyle: const TextStyle(fontSize: 16),
                        gap: 10,
                        trailingTexts: [(uah(e.value), const TextStyle(fontSize: 16))],
                        trailing: [
                          Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                            Text(uah(e.value), style: sumStyle),
                            Text('$pct%', style: pctStyle),
                          ]),
                        ],
                      ),
                    ),
                  ]);
                }),
              ),
            ),
          );
        }),
    ];
    return Scaffold(
      key: _scaffoldKey,
      drawer: NavDrawer(repo: repo, current: NavSection.finances, finSection: FinSection.home),
      body: SafeArea(
        child: Stack(children: [
          ScreenColumn(children: [
            TopBar(
              title: tr.finances,
              // урок обводить саму плашку меню, а не всю шапку
              decorateTitle: (w) => TourTarget('fin-menu', child: w),
              onBack: () => Navigator.pop(context),
              onTitleTap: () => _scaffoldKey.currentState?.openDrawer(),
              help: LessonHelpButton(repo: repo, lessonId: 'finance'),
              trailingWidth: 48,
              // чек - камерою; готове фото - кнопкою «З галереї» вже на екрані камери
              trailing: TourTarget('fin-receipt', child: _receiptButton()),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TourTarget('fin-segment', child: FinSegment(
                labels: [tr.expenses, tr.income],
                selected: _expense ? 0 : 1,
                onChanged: (i) => setState(() => _kind = i == 0 ? kFinExpense : kFinIncome),
              )),
            ),
            Expanded(
              child: !_loaded
                  ? const Center(child: CircularProgressIndicator())
                  : landscape
                      // телефон боком: діаграма ліворуч, категорії праворуч - обидва
                      // видно без прокрутки
                      ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          SizedBox(
                            width: 300,
                            child: ListView(
                                padding: const EdgeInsets.fromLTRB(16, 0, 8, 16), children: [summary]),
                          ),
                          Expanded(
                            child: ListView(
                                padding: const EdgeInsets.fromLTRB(8, 0, 16, 100),
                                children: rows),
                          ),
                        ])
                      // знизу - місце під кнопку «+» (не закриває суму в останньому рядку)
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                          children: [summary, const SizedBox(height: 12), ...rows, const LessonSlack()]),
            ),
          ]),
          // позначка для уроку: операцію записано
          if (_opSaved) const TourTarget('fin-op-saved', child: SizedBox.shrink()),
          AddFab(label: tr.finNewOperation, onPressed: _add, wrap: (w) => TourTarget('fin-add', child: w)),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    );
  }
}

/// Операції за період: усі, лише витрати чи доходи, або однієї категорії.
class FinHistoryScreen extends StatefulWidget {
  final Repository repo;
  final DateTime from;
  final DateTime to;
  final String title;

  /// 0 - усі, 1 - витрати, 2 - доходи.
  final int filter;
  final String? categoryId;

  /// Лише операції цього рахунку (зі статистики по рахунках).
  final String? accountId;

  /// Лише прихід, внесений на складі.
  final bool onlyStock;

  /// Є - у шапці кнопка «Динаміка за рік» (зі статистики по категорії).
  final VoidCallback? onTrend;
  const FinHistoryScreen(
      {super.key,
      required this.repo,
      required this.from,
      required this.to,
      required this.title,
      this.filter = 0,
      this.categoryId,
      this.accountId,
      this.onlyStock = false,
      this.onTrend});

  /// Усі операції поточного місяця (пункт меню «Операції»).
  factory FinHistoryScreen.thisMonth({Key? key, required Repository repo}) {
    final n = DateTime.now();
    return FinHistoryScreen(
        key: key,
        repo: repo,
        from: DateTime(n.year, n.month, 1),
        to: DateTime(n.year, n.month + 1, 1),
        title: finMonthTitle(n));
  }

  @override
  State<FinHistoryScreen> createState() => _FinHistoryScreenState();
}

class _FinHistoryScreenState extends State<FinHistoryScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  List<FinEntry> _entries = [];
  Map<String, FinCategory> _cats = {};
  Map<String, FinAccount> _accounts = {};
  late int _filter = widget.filter;
  bool _loaded = false;

  /// Дні, у яких розкрито згорнуті «Коригування рахунків».
  final Set<String> _adjOpen = {};

  /// Вибраний період (лише для списку всіх операцій; зі скритих екранів
  /// категорії період заданий ззовні).
  late final FinPeriodSel _sel = _scoped
      ? FinPeriodSel(period: FinPeriod.month, anchor: DateTime(widget.from.year, widget.from.month, 1))
      : finSessionSelNoDay();

  Repository get repo => widget.repo;
  late final bool _inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
  bool get _scoped => widget.categoryId != null || widget.accountId != null || widget.onlyStock;

  /// Чип у шапці: рахунок (для категорії) чи категорія (для рахунку); null - усі.
  String? _chip;

  /// Картка результату в журналі розкрита (Дохід / Витрати), як у статистиці.
  bool _summaryOpen = true;

  /// Усі записи: з них рахується вердикт місяця («У межах звичайного»).
  List<FinEntry> _all = [];

  /// Журнал: рядок підписано категорією (за замовчуванням) чи рахунком.
  bool _byAccount = false;
  (DateTime, DateTime) get _range => _scoped ? (widget.from, widget.to) : _sel.range;

  @override
  void initState() {
    super.initState();
    repo.stockChanges.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    repo.stockChanges.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final cats = await repo.finCategoryMap();
    final accounts = await repo.finAccountMap();
    final (f, t) = _range;
    final list = await repo.listFinEntries(from: f, to: t);
    final all = _scoped
        ? const <FinEntry>[]
        : await repo.listFinEntries(from: DateTime(1970), to: DateTime(DateTime.now().year + 2));
    if (!mounted) return;
    setState(() {
      _cats = cats;
      _accounts = accounts;
      _entries = list;
      _all = all;
      _loaded = true;
    });
  }

  void _select(FinPeriod p) {
    if (p == FinPeriod.custom) {
      _customPeriod();
      return;
    }
    setState(() => _sel.select(p));
    _reload();
  }

  void _shift(int d) {
    if (!_sel.shift(d)) return;
    setState(() {});
    _reload();
  }

  Future<void> _customPeriod() async {
    final (f, t) = _sel.range;
    final r = await showFinCustomPeriod(context,
        from: f,
        to: DateTime(t.year, t.month, t.day - 1),
        load: (a, b) => repo.listFinEntries(from: a, to: b));
    if (r == null || !mounted) return;
    setState(() => _sel.setCustom(r.$1, r.$2));
    _reload();
  }

  Future<void> _export() async {
    final (f, _) = _sel.range;
    final choice = await showFinExportSheet(context,
        entries: _entries,
        periodTitle: _sel.title,
        from: f,
        lastDay: _sel.lastDay,
        initial: switch (_filter) {
          1 => FinExportKind.expenses,
          2 => FinExportKind.income,
          _ => FinExportKind.all,
        });
    if (choice == null || !mounted) return;
    String? err;
    try {
      final bytes = buildFinWorkbook(
          entries: _entries,
          cats: _cats,
          kind: choice.kind,
          accounts: _accounts,
          includeSummary: choice.summary,
          includeComment: choice.comment,
          includeAccount: choice.account);
      err = await shareFinExport(
          bytes: bytes, fileName: finExportFileName(f, _sel.lastDay, choice.kind));
    } catch (e) {
      err = tr.fileBuildFailed('$e');
    }
    if (err != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: SnackText(err, kind: SnackKind.error)));
    }
  }

  Widget _exportButton() => Tooltip(
        message: tr.finExportTitle,
        child: Material(
          color: AppColors.roundBtn,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _loaded ? _export : null,
            child: SizedBox.square(
                dimension: 44,
                child: Icon(TablerIcons.file_spreadsheet, size: 24, color: AppColors.text)),
          ),
        ),
      );

  Widget _tile(FinEntry e, {bool showDate = true}) => FinEntryTile(
        entry: e,
        cats: _cats,
        accounts: _accounts,
        showDate: showDate,
        byAccount: _byAccount && !_scoped,
        onTap: () async {
          if (await openFinEntry(context, repo, e, _cats, accounts: _accounts)) _reload();
        },
      );

  bool _isAdjust(FinEntry e) =>
      !e.fromStock &&
      e.categoryId != null &&
      _cats[e.categoryId]?.name == kFinAdjustName;

  String _signed(double v) => netUah(v);

  /// Підсумок періоду, заголовки днів із сумою дня, коригування рахунків за день
  /// згорнуті в один рядок (їх бувають десятки по кілька копійок).
  List<Widget> _grouped(List<FinEntry> shown, {bool summary = true}) {
    final sum = FinSummary.of(shown);
    final out = <Widget>[
      if (summary)
      Container(
        key: const ValueKey('ops-summary'),
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text.rich(TextSpan(children: [
            TextSpan(text: '${tr.income} ', style: TextStyle(color: AppColors.textMuted)),
            TextSpan(
                text: signedUah(sum.income, plus: true),
                style: TextStyle(color: finColor('olive'), fontWeight: FontWeight.w600)),
          ]), style: const TextStyle(fontSize: 14)),
          Text.rich(TextSpan(children: [
            TextSpan(text: '${tr.expenses} ', style: TextStyle(color: AppColors.textMuted)),
            TextSpan(
                text: signedUah(sum.expense, plus: false),
                style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w600)),
          ]), style: const TextStyle(fontSize: 14)),
        ]),
      ),
    ];
    var i = 0;
    while (i < shown.length) {
      final d = shown[i].date;
      final day = <FinEntry>[];
      while (i < shown.length &&
          shown[i].date.year == d.year &&
          shown[i].date.month == d.month &&
          shown[i].date.day == d.day) {
        day.add(shown[i++]);
      }
      var net = 0.0;
      for (final e in day) {
        if (e.cancelled || e.noStats) continue;
        net += e.isExpense ? -e.amount : e.amount;
      }
      final key = '${d.year}-${d.month}-${d.day}';
      out.add(Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
        // на великому шрифті підсумок дня переходить під дату, а не вилазить за край
        child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 10, children: [
          Text(tr.finDayHeader(d.day, d.month),
              style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
          Text(_signed(net), style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
        ]),
      ));
      final adj = [for (final e in day) if (_isAdjust(e)) e];
      final group = adj.length >= 2;
      var groupDone = false;
      for (final e in day) {
        if (!group || !_isAdjust(e)) {
          out.add(_tile(e, showDate: false));
          continue;
        }
        if (groupDone) continue;
        groupDone = true;
        out.add(_adjustRow(key, adj));
        if (_adjOpen.contains(key)) {
          for (final a in adj) {
            out.add(_tile(a, showDate: false));
          }
        }
      }
    }
    return out;
  }

  /// Шапка журналу, як у статистиці: «Категорії / Рахунки», період, картка
  /// результату; з неї розкриваються «Дохід» і «Витрати» - тап фільтрує список.
  FinVerdict? _opsVerdict() {
    if (_all.isEmpty || _sel.period == FinPeriod.custom) return null;
    DateTime? first;
    for (final e in _all) {
      if (e.cancelled || e.noStats) continue;
      if (first == null || e.date.isBefore(first)) first = e.date;
    }
    final w = finWindow(_sel, earliest: first);
    final values = finSeries(_all, w.buckets, FinStatKind.result);
    final stats = finControlStats(values, allowNegative: true);
    return finVerdict(w, values, stats, FinStatKind.result);
  }

  List<Widget> _opsHeader() {
    final sum = FinSummary.of(_entries);
    Widget kindRow(int f, bool expense, double amount) {
      final on = _filter == f;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          key: ValueKey('ops-kind-${expense ? 'expense' : 'income'}'),
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _filter = on ? 0 : f),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: on
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.create, width: 1.5))
                  : null,
              child: Row(children: [
                Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                        color: expense ? finColor('honey') : finColor('olive'),
                        shape: BoxShape.circle)),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(expense ? tr.expenses : tr.incomes,
                        style: TextStyle(color: AppColors.text, fontSize: 16))),
                Text(signedUah(amount, plus: !expense),
                    style: TextStyle(
                        color: expense ? finColor('terra') : finColor('olive'),
                        fontSize: 16,
                        fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
      );
    }

    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: FinSegment(
          key: const ValueKey('ops-tabs'),
          labels: [tr.finCategories, tr.finAccounts],
          selected: _byAccount ? 1 : 0,
          onChanged: (i) => setState(() => _byAccount = i == 1),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: FinPeriodCard(
            sel: _sel,
            periods: const [FinPeriod.week, FinPeriod.month, FinPeriod.year, FinPeriod.custom],
            onSelect: _select,
            onShift: _shift,
            onCustomTap: _customPeriod),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FinSummaryCard(
              income: sum.income,
              expense: sum.expense,
              showTotals: false,
              verdict: _opsVerdict(),
              expanded: _summaryOpen,
              onTap: () => setState(() => _summaryOpen = !_summaryOpen)),
          if (_summaryOpen) ...[
            const SizedBox(height: 8),
            kindRow(2, false, sum.income),
            kindRow(1, true, sum.expense),
          ],
        ]),
      ),
    ];
  }

  /// Шапка екрана категорії чи рахунку: назва й динаміка, сума з кількістю операцій
  /// і чипи (рахунки для категорії, категорії для рахунку).
  List<Widget> _scopedHeader(List<FinEntry> inScope, List<FinEntry> shown) {
    final sum = FinSummary.of(shown);
    final net = _filter == 1 ? -sum.expense : (_filter == 2 ? sum.income : sum.income - sum.expense);
    final count = shown.where((e) => !e.cancelled).length;
    final byAccount = widget.accountId != null;
    final keys = <String>[];
    for (final e in inScope) {
      final k = byAccount ? e.categoryId : e.accountId;
      if (k != null && !keys.contains(k)) keys.add(k);
    }
    String name(String k) =>
        (byAccount ? _cats[k]?.name : _accounts[k]?.name) ?? k;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(children: [
          Expanded(
            child: Text(widget.title,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          if (widget.onTrend != null)
            IconButton(
              key: const ValueKey('ops-trend'),
              tooltip: tr.finTrendYear,
              onPressed: widget.onTrend,
              icon: Icon(TablerIcons.chart_line, color: AppColors.create, size: 24),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Container(
          key: const ValueKey('ops-scope-summary'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr.finOpsCountLine(count),
                style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            Text(_signed(net),
                style: TextStyle(
                    color: net < 0 ? finColor('terra') : AppColors.text,
                    fontSize: 24,
                    fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
      if (keys.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceButton(text: tr.all, selected: _chip == null, onTap: () => setState(() => _chip = null)),
              for (final k in keys)
                ChoiceButton(
                    key: ValueKey('ops-chip-$k'),
                    text: name(k),
                    selected: _chip == k,
                    onTap: () => setState(() => _chip = k)),
            ]),
          ),
        ),
    ];
  }

  Widget _adjustRow(String key, List<FinEntry> adj) {
    final open = _adjOpen.contains(key);
    final hidden = adj.every((e) => e.noStats);
    final counted = adj.every((e) => !e.noStats);
    return InkWell(
      key: ValueKey('ops-adjust-$key'),
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => open ? _adjOpen.remove(key) : _adjOpen.add(key)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(children: [
          const FinBadge(icon: 'scale', color: 'nut'),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr.finAdjustGroup(adj.length),
                  style: TextStyle(color: AppColors.text, fontSize: 15)),
              if (hidden || counted)
                Text(hidden ? tr.finAdjustNotInStats : tr.finAdjustInStatsNote,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
            ]),
          ),
          Icon(open ? TablerIcons.chevron_up : TablerIcons.chevron_down,
              color: AppColors.create, size: 22),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inScope = [
      for (final e in _entries)
        if (widget.onlyStock
            ? e.fromStock
            : widget.categoryId != null
                ? (!e.fromStock && e.categoryId == widget.categoryId)
                : widget.accountId != null
                    ? e.accountId == widget.accountId
                    : true)
          if (_filter == 0 || (_filter == 1 && e.isExpense) || (_filter == 2 && !e.isExpense)) e
    ];
    final shown = [
      for (final e in inScope)
        if (_chip == null ||
            (widget.accountId != null ? e.categoryId == _chip : e.accountId == _chip))
          e
    ];
    return Scaffold(
      key: _scaffoldKey,
      drawer: NavDrawer(repo: repo, current: NavSection.finances, finSection: FinSection.ops),
      body: SafeArea(
        child: Stack(children: [
          ScreenColumn(children: [
            TopBar(
              title: tr.finOps,
              onBack: () => Navigator.pop(context),
              onTitleTap: () => _scaffoldKey.currentState?.openDrawer(),
              trailing: _scoped ? null : _exportButton(),
            ),
            // в уроці шапка їде разом зі списком (нижче): на невисокому екрані покупки інакше
            // не вміщуються між нею й карткою пасічника
            if (_scoped && _inLesson && _loaded && shown.isNotEmpty)
              const SizedBox.shrink()
            else if (_scoped)
              Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _scopedHeader(inScope, shown))
            else
              ..._opsHeader(),
            Expanded(
              child: !_loaded
                  ? const Center(child: CircularProgressIndicator())
                  : shown.isEmpty
                      ? Center(
                          child: Text(tr.finNoOperations, style: TextStyle(color: AppColors.textMuted)))
                      : LessonCalmScroll(child: ListView(
                          padding: EdgeInsets.fromLTRB(_scoped && _inLesson ? 0 : 16, 0, _scoped && _inLesson ? 0 : 16, 16),
                          children: _scoped && _inLesson
                              ? [
                                  ..._scopedHeader(inScope, shown),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16),
                                    child: TourTarget('stat-ops',
                                        child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.stretch,
                                            children: _grouped(shown, summary: false))),
                                  ),
                                  const LessonSlack(),
                                ]
                              : _grouped(shown, summary: false))),
            ),
          ]),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    );
  }
}
