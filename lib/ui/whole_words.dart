import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Текст, у якому слово не розривається навпіл («Редаг ування»): якщо найдовше
/// слово не вміщується в ширину (великий шрифт, вузька хмарка чи колонка),
/// увесь текст трохи зменшується, щоб воно стало в рядок.
class WholeWordsText extends StatelessWidget {
  final InlineSpan span;
  final TextStyle? style;
  final TextAlign? textAlign;
  const WholeWordsText(this.span, {super.key, this.style, this.textAlign});

  static final _ws = RegExp(r'\s+');

  /// Ширина найдовшого слова в [span] за [scaler].
  static double widestWord(InlineSpan span, TextStyle base, TextScaler scaler) {
    var widest = 0.0;
    void visit(InlineSpan s, TextStyle inh) {
      if (s is! TextSpan) return;
      final st = inh.merge(s.style);
      final t = s.text;
      if (t != null) {
        for (final w in t.split(_ws)) {
          if (w.isEmpty) continue;
          final tp = TextPainter(
              text: TextSpan(text: w, style: st), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)
            ..layout();
          widest = math.max(widest, tp.width);
          tp.dispose();
        }
      }
      for (final c in s.children ?? const <InlineSpan>[]) {
        visit(c, st);
      }
    }

    visit(span, base);
    return widest;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final scaler = MediaQuery.textScalerOf(context);
      final w = box.maxWidth;
      if (!w.isFinite || w <= 0) return Text.rich(span, style: style, textAlign: textAlign);
      final base = DefaultTextStyle.of(context).style.merge(style);
      final widest = widestWord(span, base, scaler);
      if (widest <= w) return Text.rich(span, style: style, textAlign: textAlign);
      final fs = base.fontSize ?? 14;
      final k = (scaler.scale(fs) / fs) * (w / widest) * 0.98;
      return Text.rich(span, style: style, textAlign: textAlign, textScaler: TextScaler.linear(k));
    });
  }
}
