import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../tutorial/lesson_list.dart';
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
import '../ui/fin_stack_row.dart';
import '../ui/fin_style.dart';
import '../ui/fin_period_card.dart';
import '../ui/theme.dart';
import 'fin_add_screen.dart';
import 'fin_category_screen.dart';
import 'fin_ops_screen.dart';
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

/// Головна «Фінансів»: витрати чи дохід за період - підсумок і категорії.
class FinanceScreen extends StatefulWidget {
  final Repository repo;
  const FinanceScreen({super.key, required this.repo});

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  // період спільний для фінансів, статистики й операцій на весь сеанс (уперше - цей місяць)
  final _sel = finSessionSel;
  List<FinEntry> _entries = [];
  Map<String, FinCategory> _cats = {};
  bool _loaded = false;

  Repository get repo => widget.repo;

  (DateTime, DateTime) get _range => _sel.range;

  @override
  void initState() {
    super.initState();
    _inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
    if (_inLesson) GuideHost.backHandlers.add(_lessonBack);
    repo.stockChanges.addListener(_reload);
    _reload();
  }

  bool _inLesson = false;

  /// Урок: дохід чи витрату щойно записано (позначка `fin-op-saved`).
  bool _opSaved = false;

  /// Урок, «Назад»: запис скасовано й «Нова операція» знову відкрита заповненою.
  Future<bool> _lessonBack(String key) async {
    if (!mounted) return false;
    if (key == 'free:fin-op-save' && FinLesson.ops.isNotEmpty) {
      final op = FinLesson.ops.removeLast();
      await repo.restoreAll(await op.before);
      await _reload();
      if (!mounted) return false;
      unawaited(_add(kFinExpense, reopen: op.draft));
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    GuideHost.backHandlers.remove(_lessonBack);
    repo.stockChanges.removeListener(_reload);
    super.dispose();
  }

  /// Який період зараз показано: якщо на статистиці чи в операціях обрали інший,
  /// після повернення сюди перечитуємо.
  String _shownKey = '';
  String get _periodKey => '${_sel.period}|${_sel.anchor}|${_sel.customFrom}|${_sel.customTo}';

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

  /// Нова витрата чи новий дохід: голосом, з чека або вручну - уже на екрані операції.
  Future<void> _add(String kind, {FinDraft? reopen}) async {
    final draft = _inLesson ? reopen ?? FinDraft() : null;
    final before = _inLesson ? repo.dumpAll() : null;
    if (_opSaved) setState(() => _opSaved = false);
    final msg = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => FinAddScreen(repo: repo, kind: kind, draft: draft)));
    if (!mounted) return;
    if (_inLesson) {
      if (msg != null) {
        FinLesson.ops.add((before: before!, draft: draft!));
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

  Future<void> _history({required bool expense, String? categoryId, bool onlyStock = false, String? title}) async {
    final (f, t) = _range;
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => FinHistoryScreen(
              repo: repo,
              from: f,
              to: t,
              title: title ?? tr.finOperationsOf(_sel.title),
              filter: expense ? 1 : 2,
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

  /// Рядок підсумку: «Заробив 12 400 ₴».
  Widget _sumRow(String name, double v, {Color? color, bool big = false, Key? key}) {
    final style = TextStyle(
        color: color ?? AppColors.text, fontSize: big ? 21 : 17, height: 1.2, fontWeight: FontWeight.w800);
    final label = TextStyle(color: AppColors.textMuted, fontSize: 15, height: 1.2);
    final text = uah(v);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: NameValueRow(
        name: Text(name, style: label),
        nameText: name,
        nameStyle: label,
        trailingTexts: [(text, style)],
        trailing: [Text(text, key: key, style: style)],
      ),
    );
  }

  /// «На що пішли гроші» / «На чому заробив»: категорії періоду, більші - вище.
  List<Widget> _categories(Map<String?, double> by, {required bool expense}) {
    // категорії з нульовою сумою (напр. прихід на склад без вартості) не показуємо
    final items = by.entries.where((e) => e.value > 0.0).toList()..sort((a, b) => b.value.compareTo(a.value));
    if (items.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child: Text(expense ? tr.finWhere : tr.finFrom, style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
      ),
      for (final e in items)
        () {
          final c = e.key == null ? null : _cats[e.key];
          final name = e.key == null ? kFinStockCategoryName : (c?.name ?? tr.noCategory);
          return FinRowCard(
            key: ValueKey('fin-cat-${e.key ?? 'stock'}'),
            onTap: () => _history(
                expense: expense, categoryId: e.key, onlyStock: e.key == null, title: '$name · ${_sel.title}'),
            onLongPress: c == null || _inLesson ? null : () => _editCategory(c),
            child: FinRow(
              badge: e.key == null
                  ? const FinBadge(icon: 'home', color: 'olive', size: 42)
                  : FinBadge(icon: c?.icon ?? 'other', color: c?.color ?? 'nut', size: 42),
              name: name,
              value: uah(e.value),
            ),
          );
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = FinSummary.of(_entries);
    final left = s.income - s.expense;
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
              help: LessonHelpButton(repo: repo, place: LessonPlace.finance),
            ),
            Expanded(
              child: !_loaded
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
                      TourTarget('fin-period',
                          child: FinPeriodLine(
                              sel: _sel,
                              load: (a, b) => repo.listFinEntries(from: a, to: b),
                              onChanged: () {
                                setState(() {});
                                _reload();
                              })),
                      const SizedBox(height: 4),
                      TourTarget('fin-total',
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                            decoration:
                                BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(18)),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              _sumRow(tr.finEarned, s.income, color: finColor('olive'), key: const ValueKey('fin-earned')),
                              _sumRow(tr.finSpent, s.expense, color: finColor('terra'), key: const ValueKey('fin-spent')),
                              Divider(height: 12, color: AppColors.darkBtn),
                              _sumRow(cents(left) < 0 ? tr.finShort : tr.finLeft, left.abs(),
                                  big: true, color: cents(left) < 0 ? finColor('terra') : null, key: const ValueKey('fin-left')),
                            ]),
                          )),
                      const SizedBox(height: 12),
                      TourTarget('fin-add',
                          child: BigButton(
                              key: const ValueKey('fin-add-expense'),
                              icon: TablerIcons.minus,
                              text: tr.finAddExpense,
                              bg: AppColors.accent,
                              onPressed: () => _add(kFinExpense))),
                      const SizedBox(height: 8),
                      TourTarget('fin-add-income',
                          child: BigButton(
                              key: const ValueKey('fin-add-income'),
                              icon: TablerIcons.plus,
                              text: tr.finAddIncome,
                              bg: AppColors.addObject,
                              onPressed: () => _add(kFinIncome))),
                      ..._categories(s.expenseByCategory, expense: true),
                      ..._categories(s.incomeByCategory, expense: false),
                      const LessonSlack(),
                    ]),
            ),
          ]),
          // позначка для уроку: операцію записано
          if (_opSaved) const TourTarget('fin-op-saved', child: SizedBox.shrink()),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    );
  }
}
