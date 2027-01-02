import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import 'theme.dart';
import 'whole_words.dart';
import '../l10n/l10n.dart';

/// Розміри й місце перемикача режимів (унизу ліворуч).
const double kToggleSegW = 64, kToggleSegH = 46, kTogglePad = 4;
const double kToggleW = kToggleSegW * 2 + kTogglePad * 2 + 2;
const double kToggleH = kToggleSegH + kTogglePad * 2 + 2;
const double kToggleLeft = 14;

/// Урок: перемикач стоїть на одному місці в обох режимах — на ньому
/// спирається пасічник.
const double kToggleLessonBottom = 22;

/// Кнопка режиму карти словами: «Змінити» (пересувати, додавати, видаляти) і «Готово» (назад до роботи).
/// Раніше - перемикач із двох значків: що означає око й олівець, здогадувались не всі.
/// Без [onWork]/[onEdit] - лише малюнок (у вікнах уроку під пасічником).
class ModeToggle extends StatelessWidget {
  final bool editing;
  final VoidCallback? onWork;
  final VoidCallback? onEdit;

  /// Лише малюнок (без натискань).
  final bool decorative;
  const ModeToggle(
      {super.key, required this.editing, this.onWork, this.onEdit, this.decorative = false});

  @override
  Widget build(BuildContext context) {
    final label = editing ? tr.done : tr.edit;
    final fg = editing ? Colors.white : AppColors.text;
    const style = TextStyle(fontSize: 13, height: 1.1, fontWeight: FontWeight.w700);
    // значок - лише коли слово поруч із ним вміщується цілим
    final icon = textWidthOf(context, label, style) + 24 + 6 <= kToggleW - 16;
    return SizedBox(
      width: kToggleW,
      height: kToggleH,
      child: Material(
        color: editing ? AppColors.accent : AppColors.popupBg,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: editing ? AppColors.accent : AppColors.create, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: decorative ? null : (editing ? onWork : onEdit),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon) ...[
              Icon(editing ? TablerIcons.check : TablerIcons.pencil, size: 22, color: editing ? fg : AppColors.create),
              const SizedBox(width: 6),
            ],
            Text(label, maxLines: 1, softWrap: false, style: style.copyWith(color: fg)),
          ]),
        ),
      ),
    );
  }
}
