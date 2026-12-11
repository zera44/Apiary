import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import 'date_picker.dart';
import 'fin_style.dart';
import 'theme.dart';
import 'whole_words.dart';

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// Швидкий вибір дати: сьогодні, вчора, позавчора і календар.
class FinDateRow extends StatelessWidget {
  final DateTime date;
  final ValueChanged<DateTime> onChanged;
  final VoidCallback onPickCalendar;
  const FinDateRow({super.key, required this.date, required this.onChanged, required this.onPickCalendar});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = [for (var i = 0; i < 3; i++) now.subtract(Duration(days: i))];
    final words = [tr.today, tr.yesterday, tr.dayBeforeYesterday];
    final custom = !days.any((d) => _sameDay(date, d));
    final dayStyle = TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w700);
    final wordStyle = TextStyle(color: AppColors.textMuted, fontSize: 12.5);
    Widget chip(Widget child, bool on, VoidCallback tap) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: tap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 54),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            decoration: BoxDecoration(
              color: on ? AppColors.card : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: on ? AppColors.create : AppColors.darkBtn, width: on ? 1.5 : 1),
            ),
            child: child,
          ),
        );
    final chips = <Widget>[
      for (var i = 0; i < 3; i++)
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
          Icon(TablerIcons.calendar, size: 24, color: AppColors.create),
          if (custom)
            Text(formatDdMmYyyy(date), maxLines: 1, softWrap: false,
                style: TextStyle(color: AppColors.text, fontSize: 11.5)),
        ]),
        custom,
        onPickCalendar,
      ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      // чотири в ряд; на великому шрифті, коли «Позавчора» не вміщується, -
      // два ряди по два (текст не стискається)
      child: LayoutBuilder(builder: (context, box) {
        var need = textWidthOf(context, formatDdMmYyyy(date), const TextStyle(fontSize: 11.5));
        for (var i = 0; i < 3; i++) {
          final a = textWidthOf(context, finDay(days[i]), dayStyle);
          final b = textWidthOf(context, words[i], wordStyle);
          if (a > need) need = a;
          if (b > need) need = b;
        }
        need += 11; // відступи 4+4 і рамка 1.5+1.5
        int per = 4;
        while (per > 1 && (box.maxWidth - 8 * (per - 1)) / per < need) {
          per = per == 4 ? 2 : 1;
        }
        final rows = <Widget>[];
        for (var r = 0; r < chips.length; r += per) {
          if (r > 0) rows.add(const SizedBox(height: 8));
          rows.add(IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var c = r; c < r + per; c++) ...[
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
