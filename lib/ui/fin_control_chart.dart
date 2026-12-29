import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../logic/fin_analytics.dart';
import 'fin_stack_row.dart' show finBigFont;
import 'fin_style.dart';
import 'theme.dart';

/// Карта контролю: один стовпчик - один місяць (тиждень, рік).
/// Суцільна лінія - середнє, пунктир крапками - медіана, заливка між двома
/// пунктирними лініями - звичайний діапазон. Стовпчик поза діапазоном має обводку.
/// Торкнутися стовпчика (чи його місяця) - вибрати; обраний має плашку із сумою.
class FinControlChart extends StatelessWidget {
  final List<double> values;
  final List<String> labels;
  final FinControlStats stats;
  final Color color;
  final Set<int> selected;
  final ValueChanged<int> onTap;
  final double height;

  /// Ряд зі знаком (результат): шкала сягає нижче нуля, нульова лінія червона,
  /// стовпчики нижче нуля теж червоні.
  final bool signed;
  const FinControlChart({
    super.key,
    required this.values,
    required this.labels,
    required this.stats,
    required this.color,
    required this.selected,
    required this.onTap,
    this.height = 260,
    this.signed = false,
  });

  /// Круглий верх шкали: 1, 2, 5 × 10ⁿ.
  static double niceMax(double v) {
    if (v <= 0) return 1;
    var p = 1.0;
    while (v > 10 * p) {
      p *= 10;
    }
    while (v < p) {
      p /= 10;
    }
    final r = v / p;
    final f = r <= 1 ? 1 : (r <= 2 ? 2 : (r <= 5 ? 5 : 10));
    return f * p;
  }

  @override
  Widget build(BuildContext context) {
    final n = labels.length;
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    return LayoutBuilder(builder: (context, box) {
      // великий шрифт: кожен підпис видно - стовпчики ширші, графік гортається
      // вбік (спершу видно останні); на звичайному - усе в ширину екрана
      var width = box.maxWidth;
      if (finBigFont(context) && n > 0) {
        var maxW = 0.0;
        for (final l in labels) {
          final tp = TextPainter(
              text: TextSpan(text: l, style: TextStyle(fontSize: 12 * scale, fontWeight: FontWeight.w700)),
              textDirection: TextDirection.ltr)
            ..layout();
          if (tp.width > maxW) maxW = tp.width;
        }
        final slot = math.max(44.0, maxW + 14);
        final need = slot * n + _ChartPainter._left + _ChartPainter._right;
        if (need > width) width = need;
      }
      final scroll = width > box.maxWidth;
      final painter = _ChartPainter(
          font: DefaultTextStyle.of(context).style.fontFamily,
          labelScale: scroll ? scale : 1,
          values: values,
          labels: labels,
          stats: stats,
          color: color,
          selected: selected,
          textColor: AppColors.text,
          muted: AppColors.textMuted,
          bg: AppColors.bg,
          alert: finColor('terra'),
          signed: signed);
      final chart = GestureDetector(
        key: const ValueKey('fin-control-chart'),
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          if (n == 0) return;
          final i = painter.indexAt(d.localPosition.dx, width);
          if (i >= 0 && i < values.length) onTap(i);
        },
        child: CustomPaint(size: Size(width, height), painter: painter),
      );
      if (!scroll) return chart;
      return Stack(children: [
        SingleChildScrollView(
          key: const ValueKey('fin-control-scroll'),
          scrollDirection: Axis.horizontal,
          reverse: true, // спершу - останні місяці
          child: chart,
        ),
        // затінення ліворуч: там ще є стовпчики
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: 26,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [AppColors.card, AppColors.card.withValues(alpha: 0)]),
              ),
            ),
          ),
        ),
      ]);
    });
  }
}

class _ChartPainter extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final FinControlStats stats;
  final Color color, textColor, muted, bg, alert;
  final Set<int> selected;
  final bool signed;

  /// Множник розміру підписів (великий шрифт - як текст застосунку).
  final double labelScale;

  /// Шрифт підписів - як у решти тексту.
  final String? font;
  _ChartPainter({
    this.font,
    this.labelScale = 1,
    required this.values,
    required this.labels,
    required this.stats,
    required this.color,
    required this.selected,
    required this.textColor,
    required this.muted,
    required this.bg,
    required this.alert,
    this.signed = false,
  });

  static const _left = 8.0, _right = 8.0, _top = 44.0;
  // місце під підписи росте разом із ними (на звичайному - 26)
  double get _bottom => 14 + 12 * labelScale;

  double _x(int i, double w) {
    final n = labels.length;
    final inner = w - _left - _right;
    return _left + inner * (i + 0.5) / n;
  }

  int indexAt(double dx, double w) {
    final n = labels.length;
    final inner = w - _left - _right;
    return ((dx - _left) / (inner / n)).floor().clamp(0, n - 1);
  }

  void _text(Canvas c, String s, Offset at, TextStyle st, {bool centered = true, bool right = false}) {
    final tp = TextPainter(
        text: TextSpan(text: s, style: st.copyWith(fontFamily: font)), textDirection: TextDirection.ltr)
      ..layout();
    final double dx = centered ? -tp.width / 2 : (right ? -tp.width : 0.0);
    tp.paint(c, at + Offset(dx, -tp.height / 2));
  }

  void _dashed(Canvas c, double x1, double x2, double y, Paint p, double dash, double gap) {
    for (var x = x1; x < x2; x += dash + gap) {
      c.drawLine(Offset(x, y), Offset(x + dash > x2 ? x2 : x + dash, y), p);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final plotH = h - _top - _bottom;
    // масштаб - по самих стовпчиках, а не по межах нормальності: так і дрібний
    // рахунок, і великий займають усю висоту; смуга норми за межі обрізається
    final dMax = values.fold(0.0, (a, b) => a > b ? a : b);
    final dMin = signed ? values.fold(0.0, (a, b) => a < b ? a : b) : 0.0;
    var maxY = dMax > 0 ? dMax * 1.12 : 0.0;
    var minY = dMin < 0 ? dMin * 1.12 : 0.0;
    if (maxY - minY < 1e-9) maxY = 1;
    final span = maxY - minY;
    double y(double v) => _top + plotH * (1 - ((v - minY) / span).clamp(0.0, 1.0));

    final zero = Paint()
      ..color = alert
      ..strokeWidth = 1.8;
    if (signed && minY < 0) {
      canvas.drawLine(Offset(_left, y(0)), Offset(w - _right, y(0)), zero);
    }

    // смуга звичайного діапазону й тонка пунктирна лінія середнього
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(_left, y(stats.high), w - _right, y(stats.low)),
            const Radius.circular(6)),
        Paint()..color = color.withValues(alpha: 0.14));
    _dashed(canvas, _left, w - _right, y(stats.mean),
        Paint()
          ..color = textColor.withValues(alpha: 0.75)
          ..strokeWidth = 1.2, 4, 3);

    // підписи місяців, тижнів чи років: не налазять один на одного - рідшають
    // за кроком, що залежить від найширшого підпису; вибраний видно завжди
    final slotW = (w - _left - _right) / labels.length;
    double widthOf(String t, bool bold) => (TextPainter(
            text: TextSpan(
                text: t,
                style: TextStyle(fontSize: 12 * labelScale, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
            textDirection: TextDirection.ltr)
          ..layout())
        .width;
    var maxW = 0.0;
    for (var i = 0; i < labels.length; i++) {
      final wi = widthOf(labels[i], selected.contains(i));
      if (wi > maxW) maxW = wi;
    }
    const gap = 6.0;
    final step = math.max(1, ((maxW + gap) / slotW).ceil());
    final sel = selected.isEmpty ? -1 : selected.first;
    for (var i = 0; i < labels.length; i++) {
      final on = selected.contains(i);
      if (!on) {
        if (step > 1 && i % step != 0) continue;
        // поруч із вибраним підписом свій не показуємо, якщо вони зіткнуться
        if (sel >= 0) {
          final need = (widthOf(labels[sel], true) + widthOf(labels[i], false)) / 2 + gap;
          if ((i - sel).abs() * slotW < need) continue;
        }
      }
      _text(
          canvas,
          labels[i],
          Offset(_x(i, w), h - _bottom / 2),
          TextStyle(
              color: on || selected.isEmpty ? muted : muted.withValues(alpha: 0.55),
              fontSize: 12 * labelScale,
              fontWeight: on ? FontWeight.w700 : FontWeight.w400));
    }

    // стовпчики: один на місяць (тиждень, рік); нижче нуля - червоні, поза межами
    // нормальності - зі світлою обводкою, невибрані тьмяніють
    final slot = (w - _left - _right) / labels.length;
    final bw = (slot * 0.62).clamp(4.0, 30.0);
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      final on = selected.contains(i);
      final dim = selected.isNotEmpty && !on;
      final c = (signed && v < 0 ? alert : color).withValues(alpha: dim ? 0.5 : 1);
      final y0 = y(0), y1 = y(v);
      final rect = Rect.fromLTRB(
          _x(i, w) - bw / 2, y0 < y1 ? y0 : y1, _x(i, w) + bw / 2, (y0 < y1 ? y1 : y0).clamp(0.0, h));
      final r = RRect.fromRectAndRadius(
          Rect.fromLTRB(rect.left, rect.top, rect.right, rect.bottom < rect.top + 2 ? rect.top + 2 : rect.bottom),
          const Radius.circular(3));
      canvas.drawRRect(r, Paint()..color = c);
      if (on || stats.outside.contains(i)) {
        canvas.drawRRect(
            r,
            Paint()
              ..color = textColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = on ? 1.8 : 1.2);
      }
    }

    // плашки із сумою над обраними точками
    for (final i in selected) {
      if (i >= values.length) continue;
      final o = Offset(_x(i, w), y(values[i] > 0 ? values[i] : 0));
      final tp = TextPainter(
          text: TextSpan(
              text: uah(values[i]),
              style: TextStyle(color: bg, fontFamily: font, fontSize: 12, fontWeight: FontWeight.w700)),
          textDirection: TextDirection.ltr)
        ..layout();
      final bw = tp.width + 16, bh = tp.height + 8;
      var left = o.dx - bw / 2;
      left = left.clamp(2.0, w - bw - 2);
      final top = (o.dy - bh - 14).clamp(0.0, h);
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(left, top, bw, bh), const Radius.circular(8)),
          Paint()..color = textColor);
      tp.paint(canvas, Offset(left + 8, top + 4));
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter o) =>
      o.values != values ||
      o.selected != selected ||
      o.color != color ||
      o.stats != stats ||
      o.signed != signed ||
      o.labelScale != labelScale ||
      o.textColor != textColor;
}
