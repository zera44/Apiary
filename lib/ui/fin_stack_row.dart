import 'package:flutter/material.dart';

import 'theme.dart';

/// Великий шрифт (від 1.3): рядки у «Фінансах» перебудовуються стовпцем
/// ([FinStackRow]). На менших рівнях - як було (сума праворуч від назви).
bool finBigFont(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) / 10 >= 1.3;

/// Рядок «Фінансів» на великому шрифті, однаковий у всіх розділах: угорі значок і
/// назва на всю ширину (до двох рядків цілими словами, повна - утриманням), під ними
/// ліва й права частина (сума й відсоток; дата й сума…), ще нижче - смужка частки
/// в кольорі рядка, якщо частка є.
class FinStackRow extends StatelessWidget {
  final Widget badge;

  /// Назва (вже зі стилем; до двох рядків) і повний текст для підказки.
  final Widget name;
  final String nameText;

  /// Праворуч від назви (стрілка розкриття).
  final Widget? nameTrailing;

  /// Другий рядок: ліворуч і праворуч.
  final Widget left;
  final Widget? right;

  /// true - ліва частина може переноситись (дата, коментар), права (сума) - ні;
  /// false - обидві цілі (сума й відсоток), за браку місця права йде нижче.
  final bool leftFlexible;

  /// Під другим рядком (напр. сума у валюті рахунку).
  final Widget? below;

  /// Частка 0…1 для смужки; null - без смужки.
  final double? share;
  final Color? shareColor;

  const FinStackRow({
    super.key,
    required this.badge,
    required this.name,
    required this.nameText,
    required this.left,
    this.right,
    this.nameTrailing,
    this.leftFlexible = false,
    this.below,
    this.share,
    this.shareColor,
  });

  @override
  Widget build(BuildContext context) {
    final second = right == null
        ? Align(alignment: Alignment.centerLeft, child: left)
        : leftFlexible
            ? Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: left),
                const SizedBox(width: 10),
                right!,
              ])
            : Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 10,
                children: [left, right!],
              );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        badge,
        const SizedBox(width: 12),
        Expanded(child: Tooltip(message: nameText, excludeFromSemantics: true, child: name)),
        if (nameTrailing != null) ...[const SizedBox(width: 6), nameTrailing!],
      ]),
      const SizedBox(height: 8),
      second,
      if (below != null) Align(alignment: Alignment.centerRight, child: below!),
      if (share != null) ...[
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: share!.clamp(0.0, 1.0),
            minHeight: 6,
            backgroundColor: AppColors.darkBtn,
            valueColor: AlwaysStoppedAnimation(shareColor ?? AppColors.create),
          ),
        ),
      ],
    ]);
  }
}
