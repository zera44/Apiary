import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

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
import 'fin_style.dart';
import 'common.dart';
import 'theme.dart';
import '../tutorial/guided.dart';

/// Статистика словами: скільки лишилось за період, чи це краще, ніж зазвичай, і на що пішло найбільше; нижче -
/// «Дохід» і «Витрати» (дотик показує їх по категоріях) і стовпчики по місяцях. Дотик до категорії - стовпчики лише
/// про неї, другий - її операції.
class FinStatsView extends StatefulWidget {
  final Repository repo;
  final FinPeriodSel sel;
  const FinStatsView({super.key, required this.repo, required this.sel});

  @override
  State<FinStatsView> createState() => _FinStatsViewState();
}

class _FinStatsViewState extends State<FinStatsView> {
  FinStatKind _kind = FinStatKind.result;

  /// Обрана категорія; id може бути null - «внесено на складі».
  ({String? id})? _picked;
  bool _restOpen = false;
  List<FinEntry> _entries = const [];
  Map<String, FinCategory> _cats = const {};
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
    final repo = widget.repo;
    // усі записи: з них видно, наскільки далеко назад є дані
    final list = await repo.listFinEntries(from: DateTime(1970), to: DateTime(DateTime.now().year + 2));
    final cats = await repo.finCategoryMap();
    if (!mounted || id != _seq) return;
    setState(() {
      _entries = list;
      DateTime? first;
      for (final e in list) {
        if (e.cancelled || e.noStats) continue;
        if (first == null || e.date.isBefore(first)) first = e.date;
      }
      _earliest = first;
      _cats = cats;
      _loaded = true;
    });
  }

  void _changed() {
    setState(() => _restOpen = false);
    _reload();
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

  void _setKind(FinStatKind k) => setState(() {
        _kind = k;
        _picked = null;
        _restOpen = false;
      });

  Color get _lineColor => switch (_kind) {
        FinStatKind.expense => finColor('honey'),
        _ => finColor('olive'),
      };

  String _name(String? id) => id == null ? kFinStockCategoryName : (_cats[id]?.name ?? tr.noCategory);

  @override
  Widget build(BuildContext context) {
    final (f, t) = _sel.range;
    final inPeriod = _entries.where((e) => !e.date.isBefore(f) && e.date.isBefore(t)).toList();
    final sum = FinSummary.of(inPeriod);
    final w = _window();
    final values = finSeries(_entries, w.buckets, _kind,
        where: _picked == null ? null : (e) => e.categoryId == _picked!.id);
    final stats = finControlStats(values, allowNegative: _kind == FinStatKind.result);
    final hasData = _entries.any((e) => !e.cancelled && !e.noStats);
    return LessonCalmScroll(child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
      FinPeriodLine(
          sel: _sel,
          canGoBack: _earliest == null || _sel.range.$1.isAfter(_earliest!),
          load: (a, b) => widget.repo.listFinEntries(from: a, to: b),
          onChanged: () {
            _start = null;
            _changed();
          }),
      const SizedBox(height: 4),
      if (!_loaded)
        const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
      else if (!hasData)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
              child: Text(tr.finNothingInPeriod, style: TextStyle(color: AppColors.textMuted))),
        )
      else if (_kind == FinStatKind.result) ...[
        TourTarget('stat-result', child: _resultCard(sum)),
        _verdictCard(finVerdict(w, values, stats, _kind)),
        _mostCard(sum),
        _kindRow(FinStatKind.income, sum.income),
        TourTarget('stat-expense', child: _kindRow(FinStatKind.expense, sum.expense)),
        _chartCard(w, values, stats),
        const LessonSlack(),
      ] else ...[
        ..._details(w, values, stats, sum),
        const LessonSlack(),
      ],
    ]));
  }

  /// Одне речення карткою.
  Widget _say(List<InlineSpan> text, {Key? key, bool big = false}) => Container(
        key: key,
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(18)),
        child: Text.rich(TextSpan(children: text),
            style: TextStyle(
                color: AppColors.text,
                fontSize: big ? 17 : 15,
                height: 1.3,
                fontWeight: big ? FontWeight.w700 : FontWeight.w600)),
      );

  TextSpan _num(String s, [Color? c]) => TextSpan(text: s, style: TextStyle(color: c, fontWeight: FontWeight.w800));

  /// «Заробив на 9 300 ₴ більше, ніж витратив.»
  Widget _resultCard(FinSummary sum) {
    final c = cents(sum.income - sum.expense);
    const key = ValueKey('stat-summary');
    if (c == 0) {
      return _say([TextSpan(text: cents(sum.income) == 0 ? tr.finSayNone : tr.finSayEven)], key: key, big: true);
    }
    final amount = (sum.income - sum.expense).abs();
    return _say(
        c > 0
            ? [TextSpan(text: tr.finSayPlusA), _num(uah(amount), finColor('olive')), TextSpan(text: tr.finSayPlusB)]
            : [TextSpan(text: tr.finSayMinusA), _num(uah(amount), finColor('terra')), TextSpan(text: tr.finSayMinusB)],
        key: key,
        big: true);
  }

  /// «Це краще, ніж зазвичай.» Мало даних - рядка немає.
  Widget _verdictCard(FinVerdict? v) => v == null
      ? const SizedBox.shrink()
      : TourTarget('stat-verdict',
          child: _say([TextSpan(text: v.text, style: TextStyle(color: v.color))], key: const ValueKey('stat-verdict')));

  /// «Найбільше пішло на «Ліки»: 1 600 ₴.»
  Widget _mostCard(FinSummary sum) {
    final top = (sum.expenseByCategory.entries.where((e) => e.value > 0).toList()
          ..sort((a, b) => b.value.compareTo(a.value)))
        .firstOrNull;
    if (top == null) return const SizedBox.shrink();
    return _say([TextSpan(text: tr.finSayMost(_name(top.key))), _num(uah(top.value))], key: const ValueKey('stat-most'));
  }

  Widget _chartCard(FinWindow w, List<double> values, FinControlStats stats) => Container(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(20)),
        child: TourTarget('stat-chart', child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
            child: _picked != null
                ? Text(_name(_picked!.id),
                    key: const ValueKey('stat-picked'),
                    style: TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w700))
                : _kind != FinStatKind.result
                    ? const SizedBox.shrink()
                    : Text.rich(
                        TextSpan(children: [
                          TextSpan(text: tr.finChartPlus, style: TextStyle(color: finColor('olive'))),
                          TextSpan(text: tr.finChartAnd),
                          TextSpan(text: tr.finChartMinus, style: TextStyle(color: finColor('terra'))),
                        ]),
                        style: TextStyle(color: AppColors.textMuted, fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          FinControlChart(
            values: values,
            labels: [for (final b in w.buckets) b.label],
            color: _lineColor,
            signed: _kind == FinStatKind.result,
            height: 150,
            selected: w.selected == null ? const {} : {w.selected!},
            onTap: (i) => _tapPoint(w, i),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            child: Text(tr.finUsual(netUah(stats.mean)),
                key: const ValueKey('stat-mean'),
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
          ),
        ])),
      );

  /// «Витрати» чи «Дохід» по категоріях.
  List<Widget> _details(FinWindow w, List<double> values, FinControlStats stats, FinSummary sum) {
    final expense = _kind == FinStatKind.expense;
    final by = expense ? sum.expenseByCategory : sum.incomeByCategory;
    final slices = finParetoSlices(by);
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
    final verdict = finVerdict(w, values, stats, _kind);
    return [
      back,
      if (slices.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: Text(tr.finNothingInPeriod, style: TextStyle(color: AppColors.textMuted))),
        )
      else ...[
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(expense ? tr.expenses : tr.incomes, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            const SizedBox(height: 2),
            Text(uah(total),
                key: const ValueKey('cats-total'),
                style: TextStyle(color: AppColors.text, fontSize: 26, height: 1.15, fontWeight: FontWeight.w800)),
            if (verdict != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(verdict.text,
                    key: const ValueKey('stat-verdict'),
                    style: TextStyle(color: verdict.color, fontSize: 14, height: 1.25, fontWeight: FontWeight.w700)),
              ),
          ]),
        ),
        _chartCard(w, values, stats),
        for (final s in slices)
          if (s.isRest) ...[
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
                decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
                child: Column(children: [
                  for (final m in finRestMembers(by, slices))
                    FinSliceRow(
                        slice: m, total: total, cats: _cats, expense: expense, dense: true, onTap: () => _tapCategory(m)),
                ]),
              ),
          ] else
            Opacity(
              opacity: _picked != null && _picked!.id != s.key ? 0.45 : 1,
              child: _topRow(
                  s == slices.first,
                  FinSliceRow(
                      key: ValueKey('cats-row-${s.key}'),
                      slice: s,
                      total: total,
                      cats: _cats,
                      expense: expense,
                      onTap: () => _tapCategory(s))),
            ),
      ],
    ];
  }

  /// Найбільша категорія - ціль уроку: перший дотик (стовпчики) і другий (операції) - різні кроки.
  Widget _topRow(bool top, Widget row) =>
      top ? TourTarget('stat-top', child: TourTarget('stat-top-again', child: row)) : row;

  bool _dimRest(Map<String?, double> by, List<FinSlice> slices) =>
      _picked != null && !finRestMembers(by, slices).any((m) => m.key == _picked!.id);

  /// Перший дотик до категорії - стовпчики лише про неї, другий - її операції за вибраний період (з кнопкою
  /// динаміки за рік).
  void _tapCategory(FinSlice s) {
    if (_picked == null || _picked!.id != s.key) return setState(() => _picked = (id: s.key));
    final (from, to) = _sel.range;
    final expense = _kind == FinStatKind.expense;
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => FinHistoryScreen(
              repo: widget.repo,
              from: from,
              to: to,
              title: _name(s.key),
              filter: expense ? 1 : 2,
              categoryId: s.key,
              onlyStock: s.key == null,
              onTrend: s.key == null
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => FinCategoryTrendScreen(
                          repo: widget.repo,
                          categoryId: s.key,
                          kind: expense ? kFinExpense : kFinIncome,
                          year: _sel.lastDay.year))),
            )));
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
}

/// Чи цей період кращий за звичайний - словами й кольором.
class FinVerdict {
  final String text;
  final Color color;
  const FinVerdict(this.text, this.color);
}

/// Порівняння обраного періоду зі звичайним (середнє ± 2σ). Для витрат кольори навпаки: більше - гірше. Мало
/// даних - null.
FinVerdict? finVerdict(FinWindow w, List<double> values, FinControlStats st, FinStatKind k) {
  final filled = values.where((v) => v != 0).length;
  if (values.isEmpty || filled < 3 || st.sd <= 0) return null;
  final i = (w.selected ?? values.length - 1).clamp(0, values.length - 1);
  final v = values[i];
  final good = finColor('olive'), bad = finColor('terra');
  return switch (k) {
    FinStatKind.expense when v > st.high + 1e-9 => FinVerdict(tr.finVerdictMoreExp, bad),
    FinStatKind.expense when v < st.low - 1e-9 => FinVerdict(tr.finVerdictLessExp, good),
    FinStatKind.expense => FinVerdict(tr.finVerdictNormal, AppColors.textMuted),
    _ when v > st.high + 1e-9 => FinVerdict(tr.finVerdictHigh, good),
    _ when v < st.low - 1e-9 => FinVerdict(tr.finVerdictLow, bad),
    _ => FinVerdict(tr.finVerdictNormal, AppColors.textMuted),
  };
}
