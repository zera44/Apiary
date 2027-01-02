import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/finance.dart';
import '../l10n/l10n.dart';
import '../logic/fin_period.dart';
import 'action_sheet.dart';
import 'common.dart';
import 'date_picker.dart';
import 'fin_style.dart';
import 'theme.dart';

String _periodName(FinPeriod p) => switch (p) {
      FinPeriod.day => tr.periodDay,
      FinPeriod.week => tr.periodWeek,
      FinPeriod.month => tr.periodMonth,
      FinPeriod.year => tr.periodYear,
      FinPeriod.custom => tr.finCustomTitle,
    };

/// Рядок періоду «‹ Січень 2027 ⌄ ›» - один на «Фінанси», «Операції» й «Статистику». Дотик по назві - тиждень,
/// місяць, рік чи свій період.
class FinPeriodLine extends StatelessWidget {
  final FinPeriodSel sel;

  /// Період змінено (вже в [sel]) - перечитати.
  final VoidCallback onChanged;

  /// Операції за період - для підсумку під календарем «Свій період»; null - свого періоду немає.
  final Future<List<FinEntry>> Function(DateTime from, DateTime toExclusive)? load;
  final bool canGoBack;
  const FinPeriodLine({super.key, required this.sel, required this.onChanged, this.load, this.canGoBack = true});

  Future<void> _pick(BuildContext context) async {
    final r = await showActionSheet(context, title: tr.periodCustom, actions: [
      for (final p in const [FinPeriod.week, FinPeriod.month, FinPeriod.year, FinPeriod.custom])
        if (p != FinPeriod.custom || load != null)
        (
          id: p.name,
          icon: p == sel.period ? TablerIcons.check : TablerIcons.calendar,
          label: _periodName(p),
          danger: false
        ),
    ]);
    if (r == null || !context.mounted) return;
    final p = FinPeriod.values.byName(r);
    if (p == FinPeriod.custom) {
      final (f, t) = sel.range;
      final c = await showFinCustomPeriod(context,
          from: f, to: DateTime(t.year, t.month, t.day - 1), load: load!);
      if (c == null) return;
      sel.setCustom(c.$1, c.$2);
    } else {
      // той самий вид: місяць, до якого догортали, лишається
      if (p == sel.period) return;
      sel.select(p);
    }
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final custom = sel.period == FinPeriod.custom;
    Widget arrow(int d, IconData icon, String tip, bool on) => custom
        ? const SizedBox.shrink()
        : IconButton(
            onPressed: on
                ? () {
                    if (sel.shift(d)) onChanged();
                  }
                : null,
            tooltip: tip,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: Icon(icon, size: 28, color: on ? AppColors.create : AppColors.textMuted.withValues(alpha: 0.35)));
    return Row(children: [
      arrow(-1, TablerIcons.chevron_left, tr.earlier, canGoBack),
      Expanded(
        child: Semantics(
          button: true,
          child: InkWell(
            key: const ValueKey('ops-period'),
            borderRadius: BorderRadius.circular(16),
            onTap: () => _pick(context),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(
                  child: Text(sel.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 4),
                Icon(TablerIcons.chevron_down, size: 20, color: AppColors.create),
              ]),
            ),
          ),
        ),
      ),
      arrow(1, TablerIcons.chevron_right, tr.later, sel.canGoForward),
    ]);
  }
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Нижня панель «Свій період»: один календар на діапазон (дотик - початок, ще дотик -
/// кінець) і підсумок (скільки операцій і на яку суму потрапить у список). null - закрили.
Future<(DateTime, DateTime)?> showFinCustomPeriod(
  BuildContext context, {
  required DateTime from,
  required DateTime to,
  required Future<List<FinEntry>> Function(DateTime from, DateTime toExclusive) load,
}) =>
    showModalBottomSheet<(DateTime, DateTime)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CustomPeriodSheet(from: _day(from), to: _day(to), load: load),
    );

class _CustomPeriodSheet extends StatefulWidget {
  final DateTime from, to;
  final Future<List<FinEntry>> Function(DateTime, DateTime) load;
  const _CustomPeriodSheet({required this.from, required this.to, required this.load});

  @override
  State<_CustomPeriodSheet> createState() => _CustomPeriodSheetState();
}

class _CustomPeriodSheetState extends State<_CustomPeriodSheet> {
  late DateTime _from = widget.from;
  late DateTime _to = widget.to;

  /// Місяць, що показано в календарі (спершу - де закінчується діапазон).
  late DateTime _view = DateTime(widget.to.year, widget.to.month);

  /// Початок уже обрано, чекаємо другий дотик - кінець.
  bool _picking = false;
  List<FinEntry> _entries = const [];
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  (DateTime, DateTime) get _ordered => _to.isBefore(_from) ? (_to, _from) : (_from, _to);

  Future<void> _refresh() async {
    final id = ++_seq;
    final (a, b) = _ordered;
    final list = await widget.load(a, DateTime(b.year, b.month, b.day + 1));
    if (!mounted || id != _seq) return;
    setState(() => _entries = list);
  }

  /// Дотик до дня: перший ставить початок, другий - кінець (дати можна навпаки).
  void _tapDay(DateTime d) {
    if (!_picking) {
      setState(() {
        _from = _day(d);
        _to = _day(d);
        _picking = true;
      });
      return;
    }
    setState(() {
      _to = _day(d);
      _picking = false;
    });
    _refresh();
  }

  Widget _calendar() {
    final first = DateTime(_view.year, _view.month);
    final lead = (first.weekday + 6) % 7;
    final days = DateUtils.getDaysInMonth(_view.year, _view.month);
    final rows = ((lead + days) / 7).ceil();
    final (lo, hi) = _ordered;
    final today = FinPeriodSel.today();
    Widget cell(DateTime d) {
      final inRange = !_picking && !d.isBefore(lo) && !d.isAfter(hi);
      final edge = _picking ? d == _from : (d == lo || d == hi);
      final isToday = d == today;
      return GestureDetector(
        key: ValueKey('range-day-${d.year}-${d.month}-${d.day}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _tapDay(d),
        child: Container(
          height: 40,
          margin: const EdgeInsets.symmetric(vertical: 1),
          decoration: BoxDecoration(
            color: inRange ? AppColors.create.withValues(alpha: 0.22) : null,
            borderRadius: BorderRadius.horizontal(
              left: Radius.circular(inRange && (d == lo || d.weekday == 1) ? 20 : 0),
              right: Radius.circular(inRange && (d == hi || d.weekday == 7) ? 20 : 0),
            ),
          ),
          alignment: Alignment.center,
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: edge ? AppColors.accent : null,
              shape: BoxShape.circle,
              border: isToday && !edge ? Border.all(color: AppColors.create) : null,
            ),
            child: Text('${d.day}',
                style: TextStyle(
                    color: AppColors.text,
                    fontSize: 15,
                    fontWeight: edge ? FontWeight.w700 : FontWeight.w400)),
          ),
        ),
      );
    }

    return Column(children: [
      Row(children: [
        IconButton(
            onPressed: () => setState(() => _view = DateTime(_view.year, _view.month - 1)),
            tooltip: tr.earlier,
            icon: Icon(TablerIcons.chevron_left, color: AppColors.text)),
        Expanded(
            child: Text('${tr.monthNames[_view.month]} ${_view.year}',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700))),
        IconButton(
            onPressed: () => setState(() => _view = DateTime(_view.year, _view.month + 1)),
            tooltip: tr.later,
            icon: Icon(TablerIcons.chevron_right, color: AppColors.text)),
      ]),
      Row(children: [
        for (final w in tr.weekdaysShort)
          Expanded(
              child: Center(
                  child: Text(w, style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)))),
      ]),
      for (var r = 0; r < rows; r++)
        Row(children: [
          for (var c = 0; c < 7; c++)
            Expanded(
              child: () {
                final n = r * 7 + c - lead + 1;
                if (n < 1 || n > days) return const SizedBox(height: 48);
                return cell(DateTime(_view.year, _view.month, n));
              }(),
            ),
        ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = FinSummary.of(_entries);
    final count = _entries.where((e) => !e.cancelled).length;
    final (lo, hi) = _ordered;
    Widget line(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Expanded(child: Text(k, style: TextStyle(color: AppColors.textMuted, fontSize: 14))),
            Text(v,
                style: TextStyle(
                    color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
          ]),
        );
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(
              child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                      color: AppColors.darkBtn, borderRadius: BorderRadius.circular(3))),
            ),
            const SizedBox(height: 12),
            Text(tr.finCustomTitle,
                style: TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Container(
              key: const ValueKey('range-summary'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration:
                  BoxDecoration(color: AppColors.input, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                    _picking
                        ? '${formatDdMmYyyy(_from)} – …'
                        : '${formatDdMmYyyy(lo)} – ${formatDdMmYyyy(hi)}',
                    style: TextStyle(
                        color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(_picking ? tr.finPickRangeEnd : tr.finOpsCountLine(count),
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
              ]),
            ),
            const SizedBox(height: 8),
            _calendar(),
            if (!_picking) ...[
              const SizedBox(height: 8),
              line(tr.expenses, signedUah(s.expense, plus: false)),
              line(tr.incomes, signedUah(s.income, plus: true)),
            ],
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: PillButton(
                  text: tr.cancel,
                  bg: AppColors.darkBtn,
                  height: 48,
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PillButton(
                  text: tr.finShow,
                  bg: AppColors.accent,
                  height: 48,
                  onPressed: _picking ? null : () => Navigator.pop(context, _ordered),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }}
