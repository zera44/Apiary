/// Суми, розірвані переносом рядка (вузькі чеки Checkbox, напр. «Домінос»).
///
/// Каса друкує «449.00 Д» в кінці рядка і переносить хвіст на початок наступного:
/// праворуч лишається «449» чи «449.», ліворуч на тій самій висоті - «.00 Д» чи «00 ГРН».
/// Тут така пара зливається в одну суму («449.00 Д») праворуч, а хвіст прибирається.
///
/// Ознака дуже вузька, щоб не чіпати інші чеки: праворуч - саме ціле число (без копійок),
/// ліворуч - лише дві цифри копійок з літерою групи чи «ГРН», і крапка рівно одна:
/// або в кінці числа («449.» + «00 ГРН»), або на початку хвоста («449» + «.00 Д»).
library;

import 'fz2.dart';

final _whole = RegExp(r'^\s*(\d{1,6})\s*(\.)?\s*$');
final _tail = RegExp(r'^\s*(\.)?\s*(\d{2})\s*([A-ZА-ЯІЇЄҐ]|ГРН\.?|грн\.?)?\s*$');

/// Зливає розірвані суми у [frags] на місці. Повертає кількість злитих пар.
int joinWrappedSums(List<Frag> frags) {
  if (frags.length < 2) return 0;
  var xl = frags.first.xLeft, xr = frags.first.xRight;
  for (final f in frags) {
    if (f.xLeft < xl) xl = f.xLeft;
    if (f.xRight > xr) xr = f.xRight;
  }
  final mid = (xl + xr) / 2;
  final used = Set<Frag>.identity();
  var n = 0;
  for (final r in frags) {
    final w = _whole.firstMatch(r.text);
    if (w == null || r.x <= mid || used.contains(r)) continue;
    Frag? best;
    var bestDy = double.infinity;
    for (final t in frags) {
      if (identical(t, r) || used.contains(t) || t.x >= mid || t.xRight >= r.xLeft) continue;
      final m = _tail.firstMatch(t.text);
      if (m == null) continue;
      // крапка рівно одна: в кінці числа або на початку хвоста
      if ((w.group(2) != null) == (m.group(1) != null)) continue;
      final dy = (t.y - r.y).abs();
      if (dy < 0.6 * (r.h > t.h ? r.h : t.h) && dy < bestDy) {
        best = t;
        bestDy = dy;
      }
    }
    if (best == null) continue;
    final m = _tail.firstMatch(best.text)!;
    final g = m.group(3);
    r.text = '${w.group(1)}.${m.group(2)}${g == null ? '' : ' $g'}';
    used
      ..add(r)
      ..add(best);
    n++;
  }
  if (n > 0) frags.removeWhere((f) => used.contains(f) && _tail.hasMatch(f.text));
  return n;
}

/// Те саме для готового тексту чека (рядки зверху вниз):
/// «Піца 5 Сирів велика   449» + «.00 Д» -> «Піца 5 Сирів велика   449.00 Д»;
/// «00 ГРН   449.» -> «449.00 ГРН».
List<String> joinWrappedSumLines(List<String> lines) {
  final out = <String>[];
  final endInt = RegExp(r'^(.*\S)\s+(\d{1,6})$');
  final dotTail = RegExp(r'^\.\s?(\d{2})\s*([A-ZА-ЯІЇЄҐ])?$');
  final grnFirst = RegExp(r'^(\d{2})\s*(ГРН|грн)\.?\s+(\d{1,6})\.$');
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i].trim();
    final g = grnFirst.firstMatch(l);
    if (g != null) {
      out.add('${g.group(3)}.${g.group(1)} ${g.group(2)}');
      continue;
    }
    final e = endInt.firstMatch(l);
    if (e != null && i + 1 < lines.length) {
      final t = dotTail.firstMatch(lines[i + 1].trim());
      if (t != null) {
        out.add('${e.group(1)}   ${e.group(2)}.${t.group(1)}${t.group(2) == null ? '' : ' ${t.group(2)}'}');
        i++;
        continue;
      }
    }
    out.add(lines[i]);
  }
  return out;
}
