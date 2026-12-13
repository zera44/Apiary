import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import 'common.dart';
import 'theme.dart';

/// «Сканувати» - як кнопка QR у картці вулика: квадрат 52 з пунктирною медовою
/// рамкою й підпис під ним; є вулики, яким пора огляд, - квадрат залитий медом.
/// Одна на карті й на головному: те саме місце до пікселя ([right], [topFor]) -
/// обидва екрани кладуть її в Stack усередині SafeArea.
class ScanHiveButton extends StatelessWidget {
  final bool due;
  final VoidCallback onTap;
  const ScanHiveButton({super.key, required this.due, required this.onTap});

  /// Відступ праворуч і згори (під помічником, якщо він є).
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
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            CustomPaint(
              painter: due ? null : _DashedRect(AppColors.create),
              child: Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: due ? AppColors.create : AppColors.popupBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(TablerIcons.scan, size: 30, color: due ? AppColors.bg : AppColors.create),
              ),
            ),
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(color: AppColors.popupBg, borderRadius: BorderRadius.circular(6)),
              child: Text(tr.scan,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(color: AppColors.create, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      );
}

/// Пунктирна рамка з заокругленням 14 (як «Прив'язати» в картці вулика).
class _DashedRect extends CustomPainter {
  final Color color;
  _DashedRect(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRect old) => old.color != color;
}
