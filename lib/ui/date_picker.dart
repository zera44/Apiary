import 'package:flutter/material.dart';

import 'common.dart';
import 'theme.dart';
import '../l10n/l10n.dart';

/// Календар для типу даних "Дата": місяць/рік (дотик - вибір місяця), сітка днів
/// з понеділка, вікно знизу з «Скасувати» / «Сьогодні».
/// Значення — текст "ДД.ММ.РРРР".

List<String> get _monthNames => tr.monthNames;
List<String> get _weekdays => tr.weekdaysShort;

DateTime? parseDdMmYyyy(String? text) {
  if (text == null || text.trim().isEmpty) return null;
  final parts = text.trim().split('.');
  if (parts.length != 3) return null;
  final d = int.tryParse(parts[0]), m = int.tryParse(parts[1]);
  var y = int.tryParse(parts[2]);
  if (d == null || m == null || y == null) return null;
  // «05.03.25» - це 2025, а не 25-й рік нашої ери
  if (parts[2].trim().length <= 2 && y >= 0) y += 2000;
  if (y < 1900 || y > 2999) return null;
  final dt = DateTime(y, m, d);
  if (dt.day != d || dt.month != m) return null;
  return dt;
}

/// Перший (понеділок) день сітки календаря для місяця. Календарна
/// арифметика, а не 24-годинні Duration: на переході на літній час
/// subtract(Duration(days: n)) давав 23:00 попереднього дня й зсував усю
/// сітку на день.
DateTime calendarGridStart(int year, int month) {
  final lead = DateTime(year, month, 1).weekday - 1; // понеділок = 0
  return DateTime(year, month, 1 - lead);
}

/// Той самий час на [n] днів раніше - за календарем, а не мінус 24 години: одразу після переходу на
/// літній час (доба 23 години) «вчора» інакше ставало позавчора.
DateTime daysAgo(DateTime d, int n) => DateTime(d.year, d.month, d.day - n, d.hour, d.minute, d.second);

String formatDdMmYyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

String formatDateTime(double unixSeconds) {
  final d = DateTime.fromMicrosecondsSinceEpoch((unixSeconds * 1e6).round());
  return '${formatDdMmYyyy(d)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

/// Календар - вікно знизу: тап по дню одразу ставить дату й закриває вікно;
/// унизу «Скасувати» і «Сьогодні». Повертає "ДД.ММ.РРРР" або null (скасовано).
Future<String?> showAppDatePicker(BuildContext context, String? initial) {
  final sel = parseDdMmYyyy(initial);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: AppColors.darkBtn, borderRadius: BorderRadius.circular(2))),
          AppCalendar(
            key: const ValueKey('date-sheet-calendar'),
            selected: sel,
            onSelect: (d) => Navigator.pop(ctx, formatDdMmYyyy(d)),
          ),
          const SizedBox(height: 10),
          ButtonRow(buttons: [
            PillButton(
                text: tr.cancel,
                bg: AppColors.neutralBtn,
                fg: AppColors.text,
                onPressed: () => Navigator.pop(ctx)),
            PillButton(
                text: tr.today,
                bg: AppColors.accent,
                onPressed: () => Navigator.pop(ctx, formatDdMmYyyy(DateTime.now()))),
          ]),
        ]),
      ),
    ),
  );
}

/// Місячна сітка календаря (стрілки місяця, дні з понеділка) - у вікні вибору
/// дати й просто на екрані (редагування однієї дати).
class AppCalendar extends StatefulWidget {
  final DateTime? selected;
  final ValueChanged<DateTime> onSelect;
  const AppCalendar({super.key, required this.selected, required this.onSelect});

  @override
  State<AppCalendar> createState() => _AppCalendarState();
}

class _AppCalendarState extends State<AppCalendar> {
  late int year;
  late int month;

  /// Показано вибір місяця й року (дотик по назві місяця).
  bool _months = false;

  @override
  void initState() {
    super.initState();
    final start = widget.selected ?? DateTime.now();
    year = start.year;
    month = start.month;
  }

  void _shift(int delta) {
    setState(() {
      var m = month + delta, y = year;
      if (m == 0) {
        m = 12;
        y--;
      } else if (m == 13) {
        m = 1;
        y++;
      }
      month = m;
      year = y;
    });
  }

  bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final gridStart = calendarGridStart(year, month);
    final today = DateTime.now();
    // п'ять рядків, а шостий - лише коли місяць без нього не вміщується
    final lead = DateTime(year, month, 1).weekday - 1;
    final inMonthDays = DateTime(year, month + 1, 0).day;
    final rows = (lead + inMonthDays) > 35 ? 6 : 5;
    final days = [for (var i = 0; i < rows * 7; i++) DateTime(gridStart.year, gridStart.month, gridStart.day + i)];
    if (_months) return _monthPicker();
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        CircleIconButton(
            icon: 'arrow_left',
            bg: AppColors.roundBtn,
            iconColor: AppColors.text,
            size: 40,
            onPressed: () => _shift(-1)),
        Expanded(
          child: InkWell(
            key: const ValueKey('calendar-month'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _months = true),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Center(
                child: Text('${_monthNames[month]} $year \u25BE',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.text, fontWeight: FontWeight.bold, fontSize: 15)),
              ),
            ),
          ),
        ),
        CircleIconButton(
            icon: 'arrow_right',
            bg: AppColors.roundBtn,
            iconColor: AppColors.text,
            size: 40,
            onPressed: () => _shift(1)),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        for (var i = 0; i < _weekdays.length; i++)
          Expanded(
            child: Text(_weekdays[i],
                textAlign: TextAlign.center,
                style: TextStyle(color: i >= 5 ? AppColors.danger : AppColors.textMuted, fontSize: 11)),
          ),
      ]),
      const SizedBox(height: 4),
      GridView(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 7,
          mainAxisSpacing: 0,
          crossAxisSpacing: 3,
          mainAxisExtent: 48, // зона дотику дня: висота 48 (ширина - колонка з 7)
        ),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final d in days) _dayCell(d, today),
        ],
      ),
    ]);
  }

  Widget _dayCell(DateTime d, DateTime today) {
    final inMonth = d.month == month;
    final isSel = widget.selected != null && _same(widget.selected!, d);
    final isToday = _same(d, today);
    Color bg = Colors.transparent;
    final weekend = d.weekday >= 6;
    Color fg = !inMonth ? AppColors.textMuted : (weekend ? AppColors.danger : AppColors.text);
    if (isSel) {
      bg = AppColors.accent;
      fg = Colors.white;
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          setState(() {
            year = d.year;
            month = d.month;
          });
          widget.onSelect(d);
        },
        child: Center(
          child: Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border: isToday && !isSel ? Border.all(color: AppColors.create, width: 1.5) : null,
            ),
            child: Text('${d.day}',
                style: TextStyle(color: fg, fontSize: 14, fontWeight: isSel ? FontWeight.bold : FontWeight.normal)),
          ),
        ),
      ),
    );
  }

  /// Вибір місяця й року: стрілки року, 12 місяців по 3 в ряд.
  Widget _monthPicker() {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        CircleIconButton(
            icon: 'arrow_left',
            bg: AppColors.roundBtn,
            iconColor: AppColors.text,
            size: 40,
            onPressed: () => setState(() => year--)),
        Expanded(
          child: Text('$year',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.text, fontWeight: FontWeight.bold, fontSize: 15)),
        ),
        CircleIconButton(
            icon: 'arrow_right',
            bg: AppColors.roundBtn,
            iconColor: AppColors.text,
            size: 40,
            onPressed: () => setState(() => year++)),
      ]),
      const SizedBox(height: 8),
      GridView.count(
        crossAxisCount: 3,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: 2.2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (var m = 1; m <= 12; m++)
            Material(
              color: m == month ? AppColors.accent : AppColors.roundBtn,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() {
                  month = m;
                  _months = false;
                }),
                child: Center(
                  child: Text(_monthNames[m],
                      maxLines: 1,
                      style: TextStyle(
                          color: m == month ? Colors.white : AppColors.text, fontSize: 13)),
                ),
              ),
            ),
        ],
      ),
    ]);
  }
}
