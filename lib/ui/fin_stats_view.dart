import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/fin_accounts.dart';
import '../data/finance.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/fin_analytics.dart';
import '../logic/fin_period.dart';
import '../logic/fin_series.dart';
import '../screens/fin_category_trend_screen.dart';
import '../screens/finance_screen.dart' show FinHistoryScreen;
import 'fin_control_chart.dart';
import 'fin_period_card.dart';
import 'fin_slices.dart';
import 'fin_stack_row.dart';
import 'fin_style.dart';
import 'fin_summary_card.dart';
import 'common.dart';
import 'theme.dart';
import '../tutorial/guided.dart';

/// Скільки гривень становлять усі перекази за період (кожен у валюті рахунку-джерела).
double finTransfersTotal(
    Iterable<FinTransfer> transfers, Map<String, FinAccount> accounts, Map<String, double> rates) {
  var sum = 0.0;
  for (final t in transfers) {
    final cur = accounts[t.fromId]?.currency ?? kFinUah;
    // курсу ще немає - не рахуємо (як у «Загалом»), а не вважаємо гривнями
    sum += t.amount * (rates[cur] ?? 0);
  }
  return sum;
}

/// Статистика за однією логікою для вкладок «Категорії» ([byAccount] = false) і
/// «Рахунки»: період, лінія за точками (результат, витрати чи дохід) із середнім
/// і межами ±2σ, під нею картка й рядки розподілу. Торкнутися рядка - лінія
/// показує лише його, повторно (для категорії) - її динаміка за рік.
class FinStatsView extends StatefulWidget {
  final Repository repo;
  final FinPeriodSel sel;
  final bool byAccount;
  const FinStatsView({super.key, required this.repo, required this.sel, required this.byAccount});

  @override
  State<FinStatsView> createState() => _FinStatsViewState();
}

class _FinStatsViewState extends State<FinStatsView> {
  FinStatKind _kind = FinStatKind.result;

  /// Обраний рядок (категорія чи рахунок); id може бути null - «внесено на складі».
  ({String? id})? _picked;

  /// Розкриті рядки результату: ключ - id рахунку чи категорії ('stock' - зі складу).
  final Set<String> _openRows = {};
  bool _restOpen = false;

  /// Картка «Прибуток» розкрита: під нею рядки «Дохід» і «Витрати».
  bool _summaryOpen = true;
  List<FinEntry> _entries = const [];
  List<FinAccount> _accounts = const [];

  /// Разом із видаленими: переказ із видаленого валютного рахунку - у його валюті.
  Map<String, FinAccount> _allAccounts = const {};
  List<FinTransfer> _transfers = const [];
  Map<String, FinCategory> _cats = const {};
  Map<String, double> _rates = const {kFinUah: 1};
  bool _loaded = false;
  int _seq = 0;

  /// Де стоїть вікно точок (місяці, тижні, роки); null - біля найновішого.
  int? _start;

  /// Найраніша дата з даними (межа гортання назад).
  DateTime? _earliest;

  FinPeriodSel get _sel => widget.sel;

  /// Вікно точок; його місце запам'ятовуємо, щоб воно зсувалося лише біля краю.
  FinWindow _window() {
    final w = finWindow(_sel, earliest: _earliest, start: _start);
    _start = w.start;
    return w;
  }

  /// Урок «Статистика»: «Назад» скасовує рівно те, що зробив дотик цього кроку.
  late final bool _inLesson = context.findAncestorStateOfType<GuideHostState>() != null;

  Future<bool> _lessonBack(String key) async {
    if (!mounted) return false;
    if (key == 'stat-expense') _setKind(FinStatKind.result);
    if (key == 'stat-top') setState(() => _picked = null);
    return false;
  }

  @override
  void initState() {
    super.initState();
    if (_inLesson) GuideHost.backHandlers.add(_lessonBack);
    _reload();
  }

  @override
  void dispose() {
    GuideHost.backHandlers.remove(_lessonBack);
    super.dispose();
  }

  Future<void> _reload() async {
    final id = ++_seq;
    final (f, t) = _sel.range;
    final repo = widget.repo;
    // усі записи: з них видно, наскільки далеко назад є дані
    final list = await repo.listFinEntries(
        from: DateTime(1970), to: DateTime(DateTime.now().year + 2));
    final accounts = await repo.listFinAccounts();
    final allAccounts = await repo.finAccountMap();
    final transfers = await repo.listFinTransfers(from: f, to: t);
    final cats = await repo.finCategoryMap();
    final rates = await repo.finRates();
    if (!mounted || id != _seq) return;
    setState(() {
      _entries = list;
      DateTime? first;
      for (final e in list) {
        if (e.cancelled || e.noStats) continue;
        if (first == null || e.date.isBefore(first)) first = e.date;
      }
      _earliest = first;
      _accounts = accounts;
      _allAccounts = allAccounts;
      _transfers = transfers;
      _cats = cats;
      _rates = rates;
      _loaded = true;
    });
  }

  void _changed() {
    setState(() => _restOpen = false);
    _reload();
  }

  void _select(FinPeriod p) {
    if (p == FinPeriod.custom) {
      _custom();
      return;
    }
    _sel.select(p);
    _start = null;
    _changed();
  }

  void _shift(int d) {
    if (_sel.shift(d)) _changed();
  }

  Future<void> _custom() async {
    final (f, t) = _sel.range;
    final r = await showFinCustomPeriod(context,
        from: f,
        to: DateTime(t.year, t.month, t.day - 1),
        load: (a, b) => widget.repo.listFinEntries(from: a, to: b));
    if (r == null || !mounted) return;
    _sel.setCustom(r.$1, r.$2);
    _start = null;
    _changed();
  }

  /// Дотик до точки лінії - перейти до її місяця, тижня чи року.
  void _tapPoint(FinWindow w, int i) {
    if (i < 0 || i >= w.buckets.length) return;
    final from = w.buckets[i].from;
    switch (_sel.period) {
      case FinPeriod.month:
        _sel.anchor = DateTime(from.year, from.month, 1);
      case FinPeriod.week:
      case FinPeriod.day:
        _sel.anchor = from;
      case FinPeriod.year:
        _sel.anchor = DateTime(from.year, 1, 1);
      case FinPeriod.custom:
        return;
    }
    _changed();
  }

  String? _key(FinEntry e) => widget.byAccount ? e.accountId : e.categoryId;

  void _setKind(FinStatKind k) => setState(() {
        _kind = k;
        _picked = null;
        _restOpen = false;
        if (k == FinStatKind.result) _summaryOpen = true;
      });

  FinVerdict? _verdict(FinWindow w, List<double> values, FinControlStats st, FinStatKind k) =>
      finVerdict(w, values, st, k);

  void _pick(String? id) => setState(() => _picked = _picked != null && _picked!.id == id ? null : (id: id));

  Color get _lineColor => switch (_kind) {
        FinStatKind.result => finColor('sky'),
        FinStatKind.expense => finColor('honey'),
        FinStatKind.income => finColor('olive'),
      };

  String _pickedName() {
    final id = _picked!.id;
    if (widget.byAccount) {
      for (final a in _accounts) {
        if (a.id == id) return a.name;
      }
      return '';
    }
    return id == null ? kFinStockCategoryName : (_cats[id]?.name ?? tr.noCategory);
  }

  @override
  Widget build(BuildContext context) {
    final (f, t) = _sel.range;
    final inPeriod = _entries.where((e) => !e.date.isBefore(f) && e.date.isBefore(t)).toList();
    final sum = FinSummary.of(inPeriod);
    final w = _window();
    final values = finSeries(
        _entries, w.buckets, _kind,
        where: _picked == null ? null : (e) => _key(e) == _picked!.id);
    final stats = finControlStats(values, allowNegative: _kind == FinStatKind.result);
    final hasData = _entries.any((e) => !e.cancelled && !e.noStats);
    final blk = _loaded ? _block(inPeriod, sum, _verdict(w, values, stats, _kind)) : (head: <Widget>[], tail: <Widget>[]);
    return LessonCalmScroll(child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
      FinPeriodCard(
          sel: _sel,
          periods: const [FinPeriod.week, FinPeriod.month, FinPeriod.year, FinPeriod.custom],
          onSelect: _select,
          onShift: _shift,
          canGoBack: _earliest == null || _sel.range.$1.isAfter(_earliest!),
          onCustomTap: _custom),
      const SizedBox(height: 8),
      const SizedBox(height: 8),
      if (!_loaded)
        const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
      else if (!hasData && _transfers.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
              child: Text(tr.finNothingInPeriod, style: TextStyle(color: AppColors.textMuted))),
        )
      else ...[
        ...blk.head,
        const SizedBox(height: 8),
        _chartCard(w, values, stats),
        const SizedBox(height: 8),
        ...blk.tail,
        if (widget.byAccount && _transfers.isNotEmpty) _transfersRow(),
        const LessonSlack(),
      ],
    ]));
  }

  /// Шкала «звичайного діапазону»: від найменшого до найбільшого звичайного
  /// значення, риска середнього й кружок вибраного періоду.
  Widget _typicalGauge(FinWindow w, List<double> values, FinControlStats stats) {
    final span = stats.high - stats.low;
    double pos(double v) => span <= 0 ? 0.5 : ((v - stats.low) / span).clamp(0.0, 1.0);
    final i = values.isEmpty ? null : (w.selected ?? values.length - 1).clamp(0, values.length - 1);
    final cur = i == null ? null : values[i];
    // де на шкалі нуль: 1 - увесь діапазон у мінусі, 0 - увесь у плюсі
    final zero = stats.high <= 0 ? 1.0 : (stats.low >= 0 ? 0.0 : pos(0));
    final muted = TextStyle(color: AppColors.textMuted, fontSize: 12.5);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text(tr.finNormalLimits,
                style: TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w600))),
        IconButton(
          key: const ValueKey('stat-limits-info'),
          tooltip: tr.finNormalLimits,
          onPressed: () => showInfo(context, tr.finTypicalHelp, title: tr.finNormalLimits),
          icon: Icon(TablerIcons.info_circle, color: AppColors.create, size: 22),
        ),
      ]),
      LayoutBuilder(builder: (context, c) {
        final wd = c.maxWidth;
        Widget at(double p, double width, Widget child) =>
            Positioned(left: (wd * p - width / 2).clamp(0.0, wd - width), top: 0, child: child);
        return SizedBox(
          height: 26,
          child: Stack(children: [
            // смуга: від мінімуму до нуля - червона (мінус), від нуля - синя
            Positioned(
                left: 0,
                right: 0,
                top: 10,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    height: 6,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (zero > 0)
                        Expanded(
                            flex: (zero * 1000).round(),
                            child: ColoredBox(color: finColor('terra').withValues(alpha: 0.55))),
                      if (zero < 1)
                        Expanded(
                            flex: ((1 - zero) * 1000).round(),
                            child: ColoredBox(color: finColor('sky').withValues(alpha: 0.45))),
                    ]),
                  ),
                )),
            if (zero > 0 && zero < 1)
              at(zero, 1, Container(width: 1, height: 22, margin: const EdgeInsets.only(top: 2), color: AppColors.textMuted)),
            at(pos(stats.mean), 2,
                Container(width: 2, height: 26, color: AppColors.text.withValues(alpha: 0.8))),
            if (cur != null)
              at(
                  pos(cur),
                  18,
                  Container(
                    key: const ValueKey('stat-gauge-mark'),
                    margin: const EdgeInsets.only(top: 4),
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                        color: cur < 0 ? finColor('terra') : finColor('sky'),
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.text, width: 2)),
                  )),
          ]),
        );
      }),
      const SizedBox(height: 4),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(uah(stats.low), key: const ValueKey('stat-limits'), style: muted),
        Text(uah(stats.high), style: muted),
      ]),
      const SizedBox(height: 2),
      Center(child: Text('${tr.finMean} ${uah(stats.mean)}', key: const ValueKey('stat-mean'), style: muted)),
    ]);
  }

  Widget _chartCard(FinWindow w, List<double> values, FinControlStats stats) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TourTarget('stat-chart', child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_picked != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
              child: Text(_pickedName(),
                  key: const ValueKey('stat-picked'),
                  style: TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
            ),
          FinControlChart(
            values: values,
            labels: [for (final b in w.buckets) b.label],
            stats: stats,
            color: _lineColor,
            signed: _kind == FinStatKind.result,
            height: 150,
            selected: w.selected == null ? const {} : {w.selected!},
            onTap: (i) => _tapPoint(w, i),
          ),
        ])),
        const SizedBox(height: 8),
        TourTarget('stat-gauge', child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: _typicalGauge(w, values, stats),
        )),
      ]),
    );
  }

  /// Картка й рядки під лінією - для самого вибраного періоду.
  ({List<Widget> head, List<Widget> tail}) _block(
      List<FinEntry> inPeriod, FinSummary sum, FinVerdict? verdict) {
    if (_kind == FinStatKind.result) {
      // і «Категорії», і «Рахунки»: картка розкривається в «Дохід» і «Витрати»,
      // а під графіком - рядки категорій чи рахунків періоду
      return (
        head: [
          TourTarget('stat-result', child: FinSummaryCard(
              income: sum.income,
              expense: sum.expense,
              showTotals: false,
              verdict: verdict,
              expanded: _summaryOpen,
              onTap: () => setState(() => _summaryOpen = !_summaryOpen))),
          if (_summaryOpen) ...[
            const SizedBox(height: 8),
            _kindRow(FinStatKind.income, sum.income),
            TourTarget('stat-expense', child: _kindRow(FinStatKind.expense, sum.expense)),
          ],
        ],
        tail: widget.byAccount ? _accountResultRows(inPeriod) : _categoryResultRows(inPeriod),
      );
    }
    final expense = _kind == FinStatKind.expense;
    final by = widget.byAccount
        ? _byAccount(inPeriod, expense)
        : (expense ? sum.expenseByCategory : sum.incomeByCategory);
    final slices = widget.byAccount
        ? (by.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value)))
            .map((e) => FinSlice(e.key, e.value))
            .toList()
        : finParetoSlices(by);
    final total = slices.fold(0.0, (a, s) => a + s.amount);
    final back = Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const ValueKey('stat-back'),
        onPressed: () => _setKind(FinStatKind.result),
        icon: Icon(TablerIcons.arrow_left, size: 18, color: AppColors.create),
        label: Text(tr.finBackToResult, style: TextStyle(color: AppColors.create, fontSize: 14)),
      ),
    );
    if (slices.isEmpty) {
      return (
        head: [back],
        tail: [
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
                child: Text(tr.finNothingInPeriod, style: TextStyle(color: AppColors.textMuted))),
          )
        ],
      );
    }
    final all = <Widget>[
      Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text(expense ? tr.expenses : tr.incomes,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13))),
            if (verdict != null)
              Container(
                key: const ValueKey('stat-verdict'),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: verdict.color.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12)),
                child: Text(verdict.text,
                    style: TextStyle(
                        color: verdict.color, fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
          ]),
          const SizedBox(height: 2),
          Text(signedUah(total, plus: !expense),
              key: const ValueKey('cats-total'),
              style: TextStyle(
                  color: expense ? AppColors.text : finColor('olive'),
                  fontSize: 30,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          if (widget.byAccount)
            _accountBar(slices)
          else
            FinSliceBar(slices: slices, cats: _cats),
        ]),
      ),
      const SizedBox(height: 12),
      for (final s in slices)
        if (widget.byAccount)
          _accountSliceRow(s, total, expense)
        else if (s.isRest) ...[
          Opacity(
            opacity: _dimRest(by, slices) ? 0.45 : 1,
            child: FinSliceRow(
                key: const ValueKey('cats-rest'),
                slice: s,
                total: total,
                cats: _cats,
                expense: expense,
                onTap: () => setState(() => _restOpen = !_restOpen)),
          ),
          if (_restOpen)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration:
                  BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
              child: Column(children: [
                for (final m in finRestMembers(by, slices))
                  FinSliceRow(
                      slice: m,
                      total: total,
                      cats: _cats,
                      expense: expense,
                      dense: true,
                      onTap: () => _tapCategory(m)),
              ]),
            ),
        ] else
          Opacity(
            opacity: _picked != null && _picked!.id != s.key ? 0.45 : 1,
            child: _topRow(s == slices.first, FinSliceRow(
                key: ValueKey('cats-row-${s.key}'),
                slice: s,
                total: total,
                cats: _cats,
                expense: expense,
                onTap: () => _tapCategory(s))),
          ),
    ];
    return (head: [back, all.first], tail: all.sublist(1));
  }

  /// Найбільша категорія - ціль уроку: перший дотик (стовпчики) і другий (операції) - різні кроки.
  Widget _topRow(bool top, Widget row) =>
      top ? TourTarget('stat-top', child: TourTarget('stat-top-again', child: row)) : row;

  bool _dimRest(Map<String?, double> by, List<FinSlice> slices) =>
      _picked != null && !finRestMembers(by, slices).any((m) => m.key == _picked!.id);

  /// Перший дотик до рядка (категорії чи рахунку) - стовпчики лише про нього,
  /// другий - його операції за вибраний період (з кнопкою динаміки за рік).
  void _tapCategory(FinSlice s) {
    if (_picked != null && _picked!.id == s.key) {
      final byAcc = widget.byAccount;
      if (byAcc && s.key == null) return;
      final (from, to) = _sel.range;
      final kind = _kind == FinStatKind.expense ? kFinExpense : kFinIncome;
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => FinHistoryScreen(
                repo: widget.repo,
                from: from,
                to: to,
                title: _pickedName(),
                filter: switch (_kind) {
                  FinStatKind.expense => 1,
                  FinStatKind.income => 2,
                  _ => 0,
                },
                accountId: byAcc ? s.key : null,
                categoryId: byAcc ? null : s.key,
                onlyStock: !byAcc && s.key == null,
                onTrend: byAcc || s.key == null || _kind == FinStatKind.result
                    ? null
                    : () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => FinCategoryTrendScreen(
                            repo: widget.repo,
                            categoryId: s.key,
                            kind: kind,
                            year: _sel.lastDay.year))),
              )));
      return;
    }
    _pick(s.key);
  }

  Map<String?, double> _byAccount(List<FinEntry> inPeriod, bool expense) {
    final out = <String?, double>{};
    for (final e in inPeriod) {
      if (e.cancelled || e.noStats || e.accountId == null || e.isExpense != expense) continue;
      out[e.accountId] = (out[e.accountId] ?? 0) + e.amount;
    }
    return out;
  }

  /// Рядок «Дохід» / «Витрати» під карткою результату: торкнутися - показати їх.
  Widget _kindRow(FinStatKind k, double amount) {
    final expense = k == FinStatKind.expense;
    final color = expense ? finColor('honey') : finColor('olive');
    return Container(
      key: ValueKey('stat-kind-${k.name}'),
      constraints: const BoxConstraints(minHeight: 56),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _setKind(k),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            child: Row(children: [
              Container(width: 14, height: 14, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 12),
              Expanded(
                child: NameValueRow(
                  name: Text(expense ? tr.expenses : tr.income, style: TextStyle(color: AppColors.text, fontSize: 16)),
                  nameText: expense ? tr.expenses : tr.income,
                  nameStyle: const TextStyle(fontSize: 16),
                  trailingTexts: [
                    (amount > 0 ? '${expense ? '−' : '+'}${uah(amount)}' : uah(0),
                        const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ],
                  trailing: [
                    Text(amount > 0 ? '${expense ? '−' : '+'}${uah(amount)}' : uah(0),
                        style: TextStyle(
                            color: expense ? AppColors.text : finColor('olive'),
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  FinAccount? _account(String? id) {
    for (final a in _accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  Widget _accountBar(List<FinSlice> slices) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 22,
          child: Row(children: [
            for (var i = 0; i < slices.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(
                flex: (slices[i].amount * 100).round().clamp(1, 1 << 30),
                child: Container(color: finColor(_account(slices[i].key)?.color ?? 'nut')),
              ),
            ],
          ]),
        ),
      );

  /// [stacked] - [content] уже зі значком ([FinStackRow], великий шрифт).
  Widget _accountRowShell(FinAccount a, Widget content, {VoidCallback? onTap, bool stacked = false}) {
    final dim = _picked != null && _picked!.id != a.id;
    return Opacity(
      opacity: dim ? 0.45 : 1,
      child: Container(
        key: ValueKey('acc-${a.id}'),
        constraints: const BoxConstraints(minHeight: 56),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap ?? () => _pick(a.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: stacked
                  ? content
                  : Row(children: [
                      FinBadge(icon: a.icon, color: a.color, size: 40),
                      const SizedBox(width: 12),
                      Expanded(child: content),
                    ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _accountSliceRow(FinSlice s, double total, bool expense) {
    final a = _account(s.key);
    if (a == null) return const SizedBox.shrink();
    final pct = total > 0 ? (s.amount / total * 100).round() : 0;
    if (finBigFont(context)) {
      final st = TextStyle(color: AppColors.text, fontSize: 16);
      return _accountRowShell(
          a,
          FinStackRow(
            key: ValueKey('fin-accslice-stack-${a.id}'),
            badge: FinBadge(icon: a.icon, color: a.color, size: 40),
            name: Text(a.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: st),
            nameText: a.name,
            left: Text(signedUah(s.amount, plus: !expense), style: st),
            right: Text('$pct%', style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
            share: total > 0 ? s.amount / total : 0,
            shareColor: finColor(a.color),
          ),
          stacked: true);
    }
    return _accountRowShell(
        a,
        () {
          final nameStyle = TextStyle(color: AppColors.text, fontSize: 16);
          final pctStyle = TextStyle(color: AppColors.textMuted, fontSize: 14);
          final sum = signedUah(s.amount, plus: !expense);
          return NameValueRow(
            name: Text(a.name, maxLines: 3, overflow: TextOverflow.ellipsis, style: nameStyle),
            nameText: a.name,
            nameStyle: nameStyle,
            trailingTexts: [('$pct%', pctStyle), (sum, nameStyle)],
            trailingExtra: 12,
            trailing: [Text('$pct%', style: pctStyle), const SizedBox(width: 12), Text(sum, style: nameStyle)],
          );
        }());
  }

  /// Рахунки в режимі «Результат»: підсумок кожного, а під ним «+дохід · −витрати».
  /// Тап по рядку лише розкриває чи згортає його список - графік і інші рядки
  /// не змінюються, щоб екран не смикався.
  void _toggleRow(String key, String? pickId) =>
      setState(() => _openRows.remove(key) || _openRows.add(key));

  /// Під розкритим рядком: розріз за іншою віссю - для рахунку це категорії, для
  /// категорії - рахунки; з сумою, а внизу «Усі операції».
  Widget _breakdown(List<FinEntry> list, {required bool byAccountAxis, required VoidCallback onOps}) {
    final groups = <String?, List<FinEntry>>{};
    for (final e in list) {
      (groups[byAccountAxis ? e.accountId : (e.fromStock ? null : e.categoryId)] ??= []).add(e);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) => FinSummary.of(groups[b]!).balance.abs().compareTo(FinSummary.of(groups[a]!).balance.abs()));
    Widget row(String? k) {
      final net = FinSummary.of(groups[k]!).balance;
      late final Widget badge;
      late final String name;
      if (byAccountAxis) {
        final a = _accounts.where((x) => x.id == k).firstOrNull;
        badge = FinBadge(icon: a?.icon ?? 'other', color: a?.color ?? 'nut', size: 32);
        name = a?.name ?? '—';
      } else {
        final c = k == null ? null : _cats[k];
        badge = k == null
            ? const FinBadge(icon: 'home', color: 'olive', size: 32)
            : FinBadge(icon: c?.icon ?? 'other', color: c?.color ?? 'nut', size: 32);
        name = k == null ? kFinStockCategoryName : (c?.name ?? tr.noCategory);
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          badge,
          const SizedBox(width: 10),
          Expanded(
            child: NameValueRow(
              name: Text(name,
                  maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.text, fontSize: 14.5)),
              nameText: name,
              nameStyle: const TextStyle(fontSize: 14.5),
              trailingTexts: [(netUah(net), const TextStyle(fontSize: 14.5))],
              trailing: [
                Text(netUah(net),
                    style: TextStyle(color: finSignColor(net, finColor('sky'), finColor('terra')), fontSize: 14.5)),
              ],
            ),
          ),
        ]),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10, left: 12),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      decoration: BoxDecoration(color: AppColors.card.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(14)),
      child: Column(children: [
        for (final k in keys) row(k),
        InkWell(
          onTap: onOps,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(children: [
              Icon(TablerIcons.list_details, size: 18, color: AppColors.create),
              const SizedBox(width: 8),
              Text(tr.finAllOperations, style: TextStyle(color: AppColors.create, fontSize: 14)),
            ]),
          ),
        ),
      ]),
    );
  }

  void _openOps({String? categoryId, String? accountId, required bool stock, required String title}) {
    final (from, to) = _sel.range;
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => FinHistoryScreen(
            repo: widget.repo,
            from: from,
            to: to,
            title: title,
            categoryId: categoryId,
            accountId: accountId,
            onlyStock: stock)));
  }

  /// «Категорії» + «Результат»: рядок на кожну категорію періоду - дохід, витрати
  /// й що лишилось; перший тап лишає стовпчики про неї, другий відкриває операції.
  List<Widget> _categoryResultRows(List<FinEntry> inPeriod) {
    final by = <String?, List<FinEntry>>{};
    for (final e in inPeriod) {
      if (e.cancelled || e.noStats) continue;
      (by[e.fromStock ? null : e.categoryId] ??= []).add(e);
    }
    final keys = by.keys.toList()
      ..sort((a, b) => FinSummary.of(by[b]!).balance.abs().compareTo(FinSummary.of(by[a]!).balance.abs()));
    return [
      for (final k in keys)
        () {
          final sm = FinSummary.of(by[k]!);
          final net = sm.balance;
          final c = k == null ? null : _cats[k];
          final name = k == null ? kFinStockCategoryName : (c?.name ?? tr.noCategory);
          final dim = _picked != null && _picked!.id != k;
          final open = _openRows.contains(k ?? 'stock');
          final row = Opacity(
            opacity: dim ? 0.45 : 1,
            child: Container(
              key: ValueKey('cat-${k ?? 'stock'}'),
              constraints: const BoxConstraints(minHeight: 56),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _toggleRow(k ?? 'stock', k),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: finBigFont(context)
                        ? _resultStack(
                            key: ValueKey('fin-result-stack-${k ?? 'stock'}'),
                            badge: k == null
                                ? const FinBadge(icon: 'home', color: 'olive', size: 40)
                                : FinBadge(icon: c?.icon ?? 'other', color: c?.color ?? 'nut', size: 40),
                            name: name,
                            income: sm.income,
                            expense: sm.expense,
                            net: net,
                            open: open)
                        : Row(children: [
                      k == null
                          ? const FinBadge(icon: 'home', color: 'olive', size: 40)
                          : FinBadge(icon: c?.icon ?? 'other', color: c?.color ?? 'nut', size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: NameValueRow(
                          name: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(name,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(
                                '${sm.income > 0 ? '+${uah(sm.income)}' : ''}${sm.income > 0 && sm.expense > 0 ? ' · ' : ''}${sm.expense > 0 ? '−${uah(sm.expense)}' : ''}',
                                style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
                          ]),
                          nameText: name,
                          nameStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                          nameKeep: [
                            if (sm.income > 0) ('+${uah(sm.income)}', const TextStyle(fontSize: 12.5)),
                            if (sm.expense > 0) ('−${uah(sm.expense)}', const TextStyle(fontSize: 12.5)),
                          ],
                          trailingTexts: [(netUah(net), const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))],
                          trailingExtra: 22,
                          gap: 10,
                          trailing: [
                            Text(netUah(net),
                                style: TextStyle(
                                    color: finSignColor(net, finColor('sky'), finColor('terra')),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600)),
                            Icon(open ? TablerIcons.chevron_up : TablerIcons.chevron_down,
                                color: AppColors.create, size: 22),
                          ],
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          );
          if (!open) return row;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            row,
            _breakdown(by[k]!,
                byAccountAxis: true,
                onOps: () => _openOps(categoryId: k, stock: k == null, title: name)),
          ]);
        }(),
    ];
  }

  List<Widget> _accountResultRows(List<FinEntry> inPeriod) {
    final byAcc = <String, List<FinEntry>>{};
    for (final e in inPeriod) {
      final a = e.accountId;
      if (a != null) byAcc.putIfAbsent(a, () => []).add(e);
    }
    return [
      for (final a in _accounts)
        if (byAcc.containsKey(a.id))
          () {
            final s = FinSummary.of(byAcc[a.id]!);
            final net = s.balance;
            final c = finSignColor(net, finColor('sky'), finColor('terra'));
            final open = _openRows.contains(a.id);
            final big = finBigFont(context);
            final row = _accountRowShell(
                a,
                big
                    ? _resultStack(
                        key: ValueKey('fin-result-stack-${a.id}'),
                        badge: FinBadge(icon: a.icon, color: a.color, size: 40),
                        name: a.name,
                        income: s.income,
                        expense: s.expense,
                        net: net,
                        open: open)
                    : NameValueRow(
                  name: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.name,
                        style: TextStyle(
                            color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text('${signedUah(s.income, plus: true)} · ${signedUah(s.expense, plus: false)}',
                        style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
                  ]),
                  nameText: a.name,
                  nameStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  nameKeep: [
                    (signedUah(s.income, plus: true), const TextStyle(fontSize: 12.5)),
                    (signedUah(s.expense, plus: false), const TextStyle(fontSize: 12.5)),
                  ],
                  trailingTexts: [(netUah(net), const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))],
                  trailingExtra: 26,
                  gap: 10,
                  trailing: [
                    Text(netUah(net),
                        style: TextStyle(color: c, fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(width: 4),
                    Icon(open ? TablerIcons.chevron_up : TablerIcons.chevron_down,
                        color: AppColors.create, size: 22),
                  ],
                ),
                onTap: () => _toggleRow(a.id, a.id),
                stacked: big);
            if (!open) return row;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              row,
              _breakdown(byAcc[a.id]!,
                  byAccountAxis: false,
                  onOps: () => _openOps(accountId: a.id, stock: false, title: a.name)),
            ]);
          }(),
    ];
  }

  /// «Результат» на великому шрифті: назва й стрілка зверху, під ними підсумок
  /// (мінус - червоним, плюс - зі знаком). «+дохід · −витрати» - лише коли є і те,
  /// і те (інакше він повторює підсумок).
  Widget _resultStack({
    required Key key,
    required Widget badge,
    required String name,
    required double income,
    required double expense,
    required double net,
    required bool open,
  }) {
    final both = cents(income) != 0 && cents(expense) != 0;
    return FinStackRow(
      key: key,
      badge: badge,
      name: Text(name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
      nameText: name,
      nameTrailing:
          Icon(open ? TablerIcons.chevron_up : TablerIcons.chevron_down, color: AppColors.create, size: 22),
      left: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(netUah(net),
            style: TextStyle(
                color: finSignColor(net, finColor('sky'), finColor('terra')),
                fontSize: 17,
                fontWeight: FontWeight.w700)),
        if (both)
          Text('${signedUah(income, plus: true)} · ${signedUah(expense, plus: false)}',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
      ]),
    );
  }

  Widget _transfersRow() {
    final trans = finTransfersTotal(_transfers, _allAccounts, _rates);
    return Container(
      key: const ValueKey('acc-transfers'),
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.textMuted.withValues(alpha: 0.4))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${tr.finTransfersBetween}: ${uah(trans)}',
            style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(tr.finTransfersNote, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
      ]),
    );
  }
}
