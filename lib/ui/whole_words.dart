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

/// Текст, що обтікає картинку ліворуч угорі (як у газеті): перші рядки - праворуч
/// від [leading], решта - на всю ширину під нею. Слова не рвуться навпіл (див. [WholeWordsText]).
class WrapAroundText extends StatelessWidget {
  final Widget leading;
  final double leadingSize;
  final double gap;
  final InlineSpan span;
  final TextStyle? style;
  const WrapAroundText(
      {super.key, required this.leading, required this.leadingSize, this.gap = 8, required this.span, this.style});

  /// Плоскі шматки тексту зі стилем і обробником (для розрізання на дві частини).
  static List<TextSpan> _flat(InlineSpan s, TextStyle? inh) {
    final out = <TextSpan>[];
    void visit(InlineSpan x, TextStyle? st) {
      if (x is! TextSpan) return;
      final cur = st == null ? x.style : st.merge(x.style);
      if (x.text != null && x.text!.isNotEmpty) {
        out.add(TextSpan(text: x.text, style: cur, recognizer: x.recognizer));
      }
      for (final c in x.children ?? const <InlineSpan>[]) {
        visit(c, cur);
      }
    }

    visit(s, inh);
    return out;
  }

  /// Розрізати [parts] після [at] символів.
  static (List<TextSpan>, List<TextSpan>) _split(List<TextSpan> parts, int at) {
    final a = <TextSpan>[], b = <TextSpan>[];
    var pos = 0;
    for (final p in parts) {
      final t = p.text!;
      if (pos + t.length <= at) {
        a.add(p);
      } else if (pos >= at) {
        b.add(p);
      } else {
        final k = at - pos;
        a.add(TextSpan(text: t.substring(0, k), style: p.style, recognizer: p.recognizer));
        b.add(TextSpan(text: t.substring(k), style: p.style, recognizer: p.recognizer));
      }
      pos += t.length;
    }
    // друга частина не починається з пробілу
    while (b.isNotEmpty && b.first.text!.trimLeft().isEmpty) {
      b.removeAt(0);
    }
    if (b.isNotEmpty) {
      final f = b.first;
      b[0] = TextSpan(text: f.text!.trimLeft(), style: f.style, recognizer: f.recognizer);
    }
    return (a, b);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final side = w - leadingSize - gap;
      Widget row(Widget text) =>
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [leading, SizedBox(width: gap), Expanded(child: text)]);
      if (!w.isFinite || side <= 40) {
        return row(WholeWordsText(span, style: style));
      }
      final base = DefaultTextStyle.of(context).style.merge(style);
      var scaler = MediaQuery.textScalerOf(context);
      // слово не рветься навпіл і поруч із картинкою
      final widest = WholeWordsText.widestWord(span, base, scaler);
      if (widest > side) {
        final fs = base.fontSize ?? 14;
        scaler = TextScaler.linear((scaler.scale(fs) / fs) * (side / widest) * 0.98);
      }
      final parts = _flat(span, base);
      final all = TextSpan(children: parts);
      final tp = TextPainter(text: all, textDirection: TextDirection.ltr, textScaler: scaler)..layout(maxWidth: side);
      final lines = tp.computeLineMetrics();
      var h = 0.0, n = 0;
      for (final l in lines) {
        if (h >= leadingSize) break;
        h += l.height;
        n++;
      }
      if (n >= lines.length) {
        tp.dispose();
        return row(Text.rich(all, textScaler: scaler));
      }
      final l = lines[n - 1];
      final pos = tp.getPositionForOffset(Offset(side - 1, l.baseline - l.ascent / 2));
      final end = tp.getLineBoundary(pos).end;
      tp.dispose();
      final (a, b) = _split(parts, end);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        row(Text.rich(TextSpan(children: a), textScaler: scaler)),
        Text.rich(TextSpan(children: b), textScaler: scaler),
      ]);
    });
  }
}

/// Ширина [text] в один рядок з урахуванням шрифту людини (масштаб тексту
/// з MediaQuery). Для розкладок, що за браку місця перебудовуються
/// (два ряди, кнопки одна під одною), а не стискають текст.
/// Базовий стиль для обміру: стиль тексту цього місця; вище за Material
/// (контекст екрана) там аварійний стиль WidgetsApp (моноширинний, w900) -
/// тоді стиль тексту теми, яким текст насправді й намалюється.
TextStyle _measureBase(BuildContext context) {
  final d = DefaultTextStyle.of(context).style;
  if (d.fontFamily == 'monospace' || d.decoration == TextDecoration.underline) {
    return Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
  }
  return d;
}

double textWidthOf(BuildContext context, String text, TextStyle style) {
  final base = _measureBase(context).merge(style);
  final tp = TextPainter(
      text: TextSpan(text: text, style: base),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1)
    ..layout();
  final w = tp.width;
  tp.dispose();
  return w;
}

/// Ширина найдовшого слова [text] (див. [WholeWordsText.widestWord]).
double widestWordOf(BuildContext context, String text, TextStyle style) => WholeWordsText.widestWord(
    TextSpan(text: text), _measureBase(context).merge(style), MediaQuery.textScalerOf(context));

/// Адреса пошти, яку можна переносити після «@» і крапок (а не посеред слова
/// «exam|ple»): невидимий пробіл нульової ширини після них.
String breakableEmail(String email) => email.replaceAllMapped(RegExp(r'[@.]'), (m) => '${m[0]}\u200B');

/// Поле вводу з підписом, що не обрізається. Підпис вміщується в поле одним рядком
/// (разом із [suffix] і відступами) - він у полі, як звичайно (`labelText`); ні
/// (великий шрифт, вузька колонка) - окремим текстом над полем, а поле без підпису.
/// [field] отримує підпис для `labelText` або null.
class LabeledField extends StatelessWidget {
  final String label;
  final String? suffix;
  final Widget Function(String? labelText) field;

  /// Підпис завжди над полем (напр. поле в медовому ободку уроку: підпис усередині ободок закрив би).
  final bool above;
  const LabeledField({super.key, required this.label, this.suffix, required this.field, this.above = false});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final theme = Theme.of(context);
        final base = theme.textTheme.bodyLarge ?? const TextStyle(fontSize: 16);
        var need = textWidthOf(context, label, base.merge(theme.inputDecorationTheme.labelStyle)) + 28;
        if (suffix != null && suffix!.isNotEmpty) need += textWidthOf(context, suffix!, base) + 8;
        if (!above && (!box.maxWidth.isFinite || need <= box.maxWidth)) return field(label);
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(label, style: TextStyle(color: theme.inputDecorationTheme.labelStyle?.color, fontSize: 13)),
          const SizedBox(height: 4),
          field(null),
        ]);
      });
}
