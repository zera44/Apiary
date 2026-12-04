import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../logic/fin_analytics.dart';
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
    return LayoutBuilder(builder: (context, box) {
      final painter = _ChartPainter(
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
      return GestureDetector(
        key: const ValueKey('fin-control-chart'),
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          if (n == 0) return;
          final i = painter.indexAt(d.localPosition.dx, box.maxWidth);
          if (i >= 0 && i < values.length) onTap(i);
        },
        child: CustomPaint(size: Size(box.maxWidth, height), painter: painter),
      );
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
  _ChartPainter({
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

  static const _left = 40.0, _right = 8.0, _top = 44.0, _bottom = 26.0;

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
    final tp = TextPainter(text: TextSpan(text: s, style: st), textDirection: TextDirection.ltr)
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
    final maxData = [
      ...values,
      stats.high,
    ].fold(0.0, (a, b) => a > b ? a : b);
    final minData = signed
        ? [...values, stats.low].fold(0.0, (a, b) => a < b ? a : b)
        : 0.0;
    double maxY, minY = 0;
    List<double> ticks;
    if (minData < 0) {
      // шкала в обидва боки від нуля: крок - половина круглого розміру
      final u = FinControlChart.niceMax(
              [maxData * 1.05, -minData * 1.05].reduce((a, b) => a > b ? a : b)) /
          2;
      maxY = maxData > 0 ? (maxData * 1.05 / u).ceil() * u : 0.0;
      minY = -((-minData * 1.05 / u).ceil() * u);
      ticks = [for (var v = minY; v <= maxY + u / 2; v += u) v];
    } else {
      maxY = FinControlChart.niceMax(maxData * 1.05);
      ticks = [for (var t = 0; t <= 4; t++) maxY * t / 4];
    }
    final span = maxY - minY;
    double y(double v) => _top + plotH * (1 - ((v - minY) / span).clamp(0.0, 1.0));
    final axis = TextStyle(color: muted, fontSize: 11);

    // шкала й осі; у ряді зі знаком нульова лінія - суцільна червона
    final grid = Paint()
      ..color = muted.withValues(alpha: 0.18)
      ..strokeWidth = 1;
    final zero = Paint()
      ..color = alert
      ..strokeWidth = 1.8;
    for (final v in ticks) {
      final isZero = signed && v.abs() < 1e-9;
      canvas.drawLine(Offset(_left, y(v)), Offset(w - _right, y(v)), isZero ? zero : grid);
      _text(canvas, _short(v), Offset(_left - 6, y(v)), axis, centered: false, right: true);
    }

    // смуга нормальності
    canvas.drawRect(
        Rect.fromLTRB(_left, y(stats.high), w - _right, y(stats.low)),
        Paint()..color = color.withValues(alpha: 0.14));
    final lim = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    _dashed(canvas, _left, w - _right, y(stats.high), lim, 6, 4);
    _dashed(canvas, _left, w - _right, y(stats.low), lim, 6, 4);

    // середнє й медіана
    canvas.drawLine(Offset(_left, y(stats.mean)), Offset(w - _right, y(stats.mean)),
        Paint()
          ..color = textColor
          ..strokeWidth = 2);
    _dashed(canvas, _left, w - _right, y(stats.median),
        Paint()
          ..color = textColor
          ..strokeWidth = 1.5, 2, 3);

    // підписи місяців, тижнів чи років: не налазять один на одного - рідшають
    // за кроком, що залежить від найширшого підпису; вибраний видно завжди
    final slotW = (w - _left - _right) / labels.length;
    double widthOf(String t, bool bold) => (TextPainter(
            text: TextSpan(
                text: t,
                style: TextStyle(fontSize: 12, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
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
              fontSize: 12,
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
              style: TextStyle(color: bg, fontSize: 12, fontWeight: FontWeight.w700)),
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

  /// Підпис осі: 1500 -> «1,5т», 800 -> «800».
  static String _short(double v) {
    if (v < 0) return '−${_short(-v)}';
    if (v >= 1000) {
      final k = v / 1000;
      final s = k == k.roundToDouble() ? k.toInt().toString() : k.toStringAsFixed(1).replaceAll('.', ',');
      return '$s${tr.languageCode == 'uk' ? 'т' : 'k'}';
    }
    return v.round().toString();
  }

  @override
  bool shouldRepaint(covariant _ChartPainter o) =>
      o.values != values ||
      o.selected != selected ||
      o.color != color ||
      o.stats != stats ||
      o.signed != signed ||
      o.textColor != textColor;
}
