import 'package:flutter/material.dart';

import 'common.dart';
import 'theme.dart';
import '../l10n/l10n.dart';

/// Вибір часу - два барабани (години 00–23 і хвилини 00–59), як у таймері
/// телефона: вибране значення велике по центру, сусідні бліді вище й нижче,
/// крутяться по колу. Замість циферблата Flutter, у якого на великому шрифті
/// цифри налазили одна на одну: висота рядка барабана росте разом зі шрифтом.
/// Повертає хвилини від півночі або null (скасовано).
Future<int?> showAppTimePicker(BuildContext context, int minutes) {
  return showDialog<int>(
    context: context,
    builder: (_) => AppTimePickerDialog(initial: minutes),
  );
}

String _two(int v) => v.toString().padLeft(2, '0');

class AppTimePickerDialog extends StatefulWidget {
  final int initial;
  const AppTimePickerDialog({super.key, required this.initial});
  @override
  State<AppTimePickerDialog> createState() => _AppTimePickerDialogState();
}

class _AppTimePickerDialogState extends State<AppTimePickerDialog> {
  static const double _font = 40;
  late int hour = (widget.initial ~/ 60) % 24;
  late int minute = widget.initial % 60;
  late final FixedExtentScrollController _h = FixedExtentScrollController(initialItem: hour);
  late final FixedExtentScrollController _m = FixedExtentScrollController(initialItem: minute);

  @override
  void dispose() {
    _h.dispose();
    _m.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scaled = MediaQuery.textScalerOf(context).scale(_font);
    // рядок барабана = висота рядка тексту з запасом (сусіди не торкаються); видно три рядки
    final extent = scaled * 1.5;
    return AlertDialog(
      title: Text(tr.chooseTimeTitle),
      content: SizedBox(
        width: 320,
        height: extent * 3,
        child: Row(children: [
          Expanded(
              child: _wheel(const ValueKey('time-hour-wheel'), _h, 24, hour, extent, 'time-h-',
                  (v) => setState(() => hour = v))),
          Text(':',
              style: TextStyle(color: AppColors.text, fontSize: _font, fontWeight: FontWeight.bold)),
          Expanded(
              child: _wheel(const ValueKey('time-minute-wheel'), _m, 60, minute, extent, 'time-m-',
                  (v) => setState(() => minute = v))),
        ]),
      ),
      actions: [
        Row(children: [
          Expanded(
            child: PillButton(
                text: tr.cancel,
                bg: AppColors.neutralBtn,
                fg: AppColors.text,
                fontSize: 12,
                onPressed: () => Navigator.pop(context)),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: PillButton(
              key: const ValueKey('time-done'),
              text: tr.done,
              bg: AppColors.accent,
              fontSize: 12,
              onPressed: () => Navigator.pop(context, hour * 60 + minute),
            ),
          ),
        ]),
      ],
    );
  }

  Widget _wheel(Key key, FixedExtentScrollController c, int count, int selected, double extent,
      String keyPrefix, ValueChanged<int> onChanged) {
    return ListWheelScrollView.useDelegate(
      key: key,
      controller: c,
      itemExtent: extent,
      physics: const FixedExtentScrollPhysics(),
      perspective: 0.001,
      diameterRatio: 2.2,
      onSelectedItemChanged: (i) => onChanged(i % count),
      childDelegate: ListWheelChildLoopingListDelegate(children: [
        for (var v = 0; v < count; v++)
          GestureDetector(
            key: ValueKey('$keyPrefix$v'),
            behavior: HitTestBehavior.opaque,
            // дотик по блідому сусіду - докрутити до нього
            onTap: () {
              final cur = c.selectedItem;
              var d = v - cur % count;
              if (d > count / 2) d -= count;
              if (d < -count / 2) d += count;
              c.animateToItem(cur + d,
                  duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
            },
            child: Center(
              child: Text(_two(v),
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                      color: v == selected ? AppColors.text : AppColors.textMuted.withValues(alpha: 0.45),
                      fontSize: _font,
                      fontWeight: v == selected ? FontWeight.bold : FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
      ]),
    );
  }
}
