import 'package:flutter/material.dart';

import 'theme.dart';
import 'whole_words.dart';

/// Ряд вкладок-підписів із підкресленням вибраної (День, Тиждень, Місяць…).
/// Усі вкладки завжди видно, текст не стискається: за браку місця спершу
/// менші відступи між вкладками, далі - другий ряд.
class FlexTabs extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onTap;
  final double fontSize;
  const FlexTabs({super.key, required this.labels, required this.selected, required this.onTap, this.fontSize = 15});

  TextStyle _style(bool on) => TextStyle(
      color: on ? AppColors.create : AppColors.textMuted,
      fontSize: fontSize,
      fontWeight: on ? FontWeight.w700 : FontWeight.w500);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      // ширина кожної вкладки жирним (вибрана - жирна, ряд не стрибає)
      final widths = [for (final l in labels) textWidthOf(context, l, _style(true))];
      final text = widths.fold(0.0, (a, w) => a + w);
      final n = labels.length;
      var pad = 12.0;
      final wrap = box.maxWidth.isFinite && text + 2 * 4.0 * n > box.maxWidth;
      if (!wrap && box.maxWidth.isFinite && text + 2 * pad * n > box.maxWidth) {
        pad = ((box.maxWidth - text) / (2 * n)).floorToDouble().clamp(4.0, 12.0);
      }
      final tabs = [
        for (var i = 0; i < n; i++)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onTap(i),
            // без alignment: у Wrap вкладка завширшки з підпис, а не на весь ряд
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: EdgeInsets.symmetric(horizontal: pad, vertical: 10),
              decoration: BoxDecoration(
                border: Border(
                    bottom: BorderSide(color: i == selected ? AppColors.create : Colors.transparent, width: 3)),
              ),
              child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(labels[i], maxLines: 1, softWrap: false, style: _style(i == selected))),
            ),
          ),
      ];
      if (!wrap) {
        return Row(mainAxisAlignment: MainAxisAlignment.center, children: tabs);
      }
      return Wrap(alignment: WrapAlignment.center, children: tabs);
    });
  }
}
