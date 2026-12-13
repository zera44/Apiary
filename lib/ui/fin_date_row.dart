import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import 'date_picker.dart';
import 'fin_style.dart';
import 'theme.dart';
import 'whole_words.dart';

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// Четверта плитка в ряду дат (нова операція: «Товари» - таблиця позицій).
class FinDateExtra {
  final Key key;
  final IconData icon;
  final String label;
  final String tooltip;
  final bool on;
  final VoidCallback onTap;
  const FinDateExtra(
      {required this.key,
      required this.icon,
      required this.label,
      required this.tooltip,
      required this.on,
      required this.onTap});
}

/// Швидкий вибір дати (нова операція, переказ, нотатка): сьогодні, вчора і «Обрати дату»
/// (календар); за потреби -
/// четверта плитка [extra]. Три (чи чотири) в ряд, на великому шрифті - по два.
class FinDateRow extends StatelessWidget {
  final DateTime date;
  final ValueChanged<DateTime> onChanged;
  final VoidCallback onPickCalendar;
  final FinDateExtra? extra;

  /// Відступи навколо ряду (у вікні - без бічних).
  final EdgeInsets padding;

  /// Ключ плитки «Обрати дату» (для тестів).
  final Key? calendarKey;
  const FinDateRow(
      {super.key,
      required this.date,
      required this.onChanged,
      required this.onPickCalendar,
      this.extra,
      this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 0),
      this.calendarKey});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = [for (var i = 0; i < 2; i++) now.subtract(Duration(days: i))];
    final words = [tr.today, tr.yesterday];
    final custom = !days.any((d) => _sameDay(date, d));
    final dayStyle = TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w700);
    final wordStyle = TextStyle(color: AppColors.textMuted, fontSize: 12.5);
    Widget chip(Widget child, bool on, VoidCallback tap, {Key? key}) => GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: tap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 54),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            decoration: BoxDecoration(
              color: on ? AppColors.card : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: on ? AppColors.create : AppColors.darkBtn, width: on ? 1.5 : 1),
            ),
            child: child,
          ),
        );
    final chips = <Widget>[
      for (var i = 0; i < 2; i++)
        chip(
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text(finDay(days[i]), maxLines: 1, softWrap: false, style: dayStyle),
            Text(words[i], maxLines: 1, softWrap: false, style: wordStyle),
          ]),
          _sameDay(date, days[i]),
          () => onChanged(i == 0 ? DateTime.now() : days[i]),
        ),
      chip(
        Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(TablerIcons.calendar, size: 22, color: AppColors.create),
          // обрана інша дата - вона, інакше підпис кнопки
          Text(custom ? formatDdMmYyyy(date) : tr.pickDate,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(color: custom ? AppColors.text : AppColors.create, fontSize: 11.5)),
        ]),
        custom,
        onPickCalendar,
        key: calendarKey,
      ),
      if (extra != null)
        Tooltip(
          message: extra!.tooltip,
          child: chip(
            Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(extra!.icon, size: 22, color: AppColors.create),
              Text(extra!.label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(color: AppColors.create, fontSize: 11.5)),
            ]),
            extra!.on,
            extra!.onTap,
            key: extra!.key,
          ),
        ),
    ];
    return Padding(
      padding: padding,
      // три в ряд; на великому шрифті, коли підписи не вміщуються, - два,
      // а далі по одному (текст не стискається)
      child: LayoutBuilder(builder: (context, box) {
        var need = math.max(textWidthOf(context, formatDdMmYyyy(date), const TextStyle(fontSize: 11.5)),
            textWidthOf(context, tr.pickDate, const TextStyle(fontSize: 11.5)));
        if (extra != null) {
          need = math.max(need, textWidthOf(context, extra!.label, const TextStyle(fontSize: 11.5)));
        }
        for (var i = 0; i < 2; i++) {
          final a = textWidthOf(context, finDay(days[i]), dayStyle);
          final b = textWidthOf(context, words[i], wordStyle);
          if (a > need) need = a;
          if (b > need) need = b;
        }
        need += 7; // відступи 2+2 і рамка 1.5+1.5
        // три плитки: 3 → 2 → 1; чотири: 4 → 2 (два ряди по два) → 1
        final steps = chips.length == 4 ? [4, 2, 1] : [3, 2, 1];
        var per = steps.last;
        for (final p in steps) {
          if ((box.maxWidth - 8 * (p - 1)) / p >= need) {
            per = p;
            break;
          }
        }
        final rows = <Widget>[];
        for (var r = 0; r < chips.length; r += per) {
          if (r > 0) rows.add(const SizedBox(height: 8));
          rows.add(IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // останній неповний ряд («Обрати дату» сама) - на всю ширину
              for (var c = r; c < r + per && c < chips.length; c++) ...[
                if (c > r) const SizedBox(width: 8),
                Expanded(child: chips[c]),
              ],
            ]),
          ));
        }
        return Column(mainAxisSize: MainAxisSize.min, children: rows);
      }),
    );
  }
}
