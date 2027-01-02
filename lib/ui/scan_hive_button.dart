import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import 'common.dart';
import 'theme.dart';

/// «Сканувати» на карті - обхід голосом: значок і слово, щоб було видно, що тиснути. Є вулики, яким пора огляд, -
/// кнопка залита медом.
class ScanHiveButton extends StatelessWidget {
  final bool due;
  final VoidCallback onTap;
  const ScanHiveButton({super.key, required this.due, required this.onTap});

  static const double height = 52;

  /// Кнопки праворуч угорі («?», «Сканувати»): під помічником, якщо він є.
  static const double right = 14;
  static double topFor(bool assistantShown) =>
      assistantShown ? AssistantSlot.top + AssistantSlot.size + 10 : 8;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr.scan,
        excludeSemantics: true,
        child: GestureDetector(
          key: const ValueKey('map-scan-hive'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: height),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: due ? AppColors.create : AppColors.popupBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.create, width: 1.5),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(TablerIcons.scan, size: 26, color: due ? AppColors.bg : AppColors.create),
              const SizedBox(width: 8),
              Text(tr.scan,
                  style: TextStyle(
                      color: due ? AppColors.bg : AppColors.text, fontSize: 15, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}
