import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/finance.dart';
import '../l10n/l10n.dart';
import '../logic/fin_period.dart';
import 'common.dart';
import 'date_picker.dart';
import 'fin_style.dart';
import 'theme.dart';

String _periodName(FinPeriod p) => switch (p) {
      FinPeriod.day => tr.periodDay,
      FinPeriod.week => tr.periodWeek,
      FinPeriod.month => tr.periodMonth,
      FinPeriod.year => tr.periodYear,
      FinPeriod.custom => tr.periodCustom,
    };

/// Блок вибору періоду, як на екрані «Фінанси»: вкладки День, Тиждень, Місяць,
/// Рік, Період, нижче стрілки ‹ › і підпис періоду.
class FinPeriodCard extends StatelessWidget {
  final FinPeriodSel sel;
  final ValueChanged<FinPeriod> onSelect;
  final ValueChanged<int> onShift;

  /// Дотик по підпису власного періоду (змінити межі).
  final VoidCallback onCustomTap;

  /// Які вкладки показати (за замовчуванням усі).
  final List<FinPeriod> periods;

  /// Чи є куди гортати назад (стрілка ‹ згасає, коли раніше даних немає).
  final bool canGoBack;
  const FinPeriodCard(
      {super.key,
      required this.sel,
      required this.onSelect,
      required this.onShift,
      required this.onCustomTap,
      this.periods = FinPeriod.values,
      this.canGoBack = true});

  @override
  Widget build(BuildContext context) {
    final custom = sel.period == FinPeriod.custom;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(20)),
      child: Column(children: [
        // усі вкладки завжди видно: на великому шрифті ряд зменшується
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(children: [
              for (final p in periods)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(p),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      border: Border(
                          bottom: BorderSide(
                              color: p == sel.period ? AppColors.create : Colors.transparent,
                              width: 3)),
                    ),
                    child: Text(_periodName(p),
                        style: TextStyle(
                            color: p == sel.period ? AppColors.create : AppColors.textMuted,
                            fontSize: 15,
                            fontWeight: p == sel.period ? FontWeight.w700 : FontWeight.w500)),
                  ),
                ),
            ]),
          ),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (!custom)
            IconButton(
                onPressed: canGoBack ? () => onShift(-1) : null,
                tooltip: tr.earlier,
                icon: Icon(TablerIcons.chevron_left,
                    color: canGoBack
                        ? AppColors.text
                        : AppColors.textMuted.withValues(alpha: 0.35))),
          Flexible(
            child: GestureDetector(
              onTap: custom ? onCustomTap : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                child: Text(sel.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
          if (!custom)
            IconButton(
                onPressed: sel.canGoForward ? () => onShift(1) : null,
                tooltip: tr.later,
                icon: Icon(TablerIcons.chevron_right,
                    color: sel.canGoForward
                        ? AppColors.text
                        : AppColors.textMuted.withValues(alpha: 0.35))),
        ]),
      ]),
    );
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
                if (n < 1 || n > days) return const SizedBox(height: 42);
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
