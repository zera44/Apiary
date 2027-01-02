import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../logic/app_part.dart';
import '../ui/part_bar.dart';
import '../data/fin_accounts.dart';
import '../data/finance.dart';
import '../data/repository.dart';
import '../logic/fin_period.dart';
import '../tutorial/fin_lesson.dart';
import '../tutorial/guided.dart';
import '../ui/common.dart';
import '../ui/lesson_help_button.dart';
import '../ui/fin_drawer.dart';
import '../ui/nav_drawer.dart';
import '../ui/date_picker.dart';
import '../ui/fin_stack_row.dart';
import '../ui/fin_style.dart';
import '../ui/flex_tabs.dart';
import '../ui/theme.dart';
import '../ui/whole_words.dart';
import 'fin_accounts_screen.dart';
import 'fin_add_screen.dart';
import 'fin_categories_screen.dart';
import 'fin_category_screen.dart';
import 'fin_ops_screen.dart';
import 'qr_scan_screen.dart' show shootReceipt;
import '../l10n/l10n.dart';

export '../ui/fin_ops_parts.dart' show FinEntryTile;
export 'fin_ops_screen.dart';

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
              onLongPress: c == null || context.findAncestorStateOfType<GuideHostState>() != null ? null : () => _editCategory(c),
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
      bottomNavigationBar: PartBar(repo: repo, part: AppPart.fin),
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
