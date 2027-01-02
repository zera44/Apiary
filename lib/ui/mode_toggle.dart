import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import 'theme.dart';
import 'whole_words.dart';
import '../l10n/l10n.dart';

/// Розміри й місце кнопки «Змінити» (унизу ліворуч).
const double kToggleSegW = 64, kToggleSegH = 46, kTogglePad = 4;
const double kToggleW = kToggleSegW * 2 + kTogglePad * 2 + 2;
const double kToggleH = kToggleSegH + kTogglePad * 2 + 2;
const double kToggleLeft = 14;

/// Те саме в уроці: над кнопкою стоїть картка пасічника.
const double kToggleLessonBottom = 22;

/// «Змінити» на карті: пересувати, додавати, видаляти вулики.
class ModeToggle extends StatelessWidget {
  final VoidCallback? onEdit;
  const ModeToggle({super.key, this.onEdit});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: AppColors.text, fontSize: 13, height: 1.1, fontWeight: FontWeight.w700);
    // значок - лише коли слово поруч із ним вміщується цілим
    final icon = textWidthOf(context, tr.edit, style) + 24 + 6 <= kToggleW - 16;
    return ConstrainedBox(
      // довше слово - кнопка ширша, а не обрізане слово
      constraints: const BoxConstraints(minWidth: kToggleW, minHeight: kToggleH, maxHeight: kToggleH),
      child: Material(
        color: AppColors.popupBg,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.create, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onEdit,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon) ...[
              Icon(TablerIcons.pencil, size: 22, color: AppColors.create),
              const SizedBox(width: 6),
            ],
            Text(tr.edit, maxLines: 1, softWrap: false, style: style),
          ]),
          ),
        ),
      ),
    );
  }
}
