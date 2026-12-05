// Чек Checkbox «Домінос» (05.12.2026): каса переносить хвіст суми на наступний рядок
// («449» + «.00 Д», «449.» + «00 ГРН»). Рамки й тексти - з розпізнавання фото чека.
import 'package:apiary/logic/fz2/frag_text.dart';
import 'package:apiary/logic/fz2/fz2.dart';
import 'package:apiary/logic/fz2/receipt_rows.dart';
import 'package:apiary/logic/fz2/wrapped_sums.dart';
import 'package:apiary/logic/receipt_parser.dart';
import 'package:flutter_test/flutter_test.dart';

Frag _b(double x0, double x1, double y, double h, String t) =>
    Frag(text: t, x: (x0 + x1) / 2, y: y, w: x1 - x0, h: h, xLeft: x0, xRight: x1);

List<Frag> _dominos() => [
  _b(708, 1226, 411, 63, 'ТОВАРИСТВО З ОБМЕЖЕНОЮ ВІДПОВІДАЛЬНІСТЮ "Д'),
  _b(707, 790, 422, 35, 'ОМІНОС'),
  _b(921, 1090, 459, 41, 'ПІЦЦА ЮКРЕЙН"'),
  _b(835, 1150, 484, 49, 'Закусочна "Домінос піцца"'),
  _b(747, 1222, 509, 61, 'м. Київ, Шевченківський район, проспек'),
  _b(830, 1159, 559, 48, 'Берестейський, 28 Літера А'),
  _b(889, 1084, 584, 42, 'ПН 366769426550'),
  _b(690, 873, 649, 43, '1.000 x 449.00'),
  _b(688, 933, 677, 49, 'Піца 5 Сирів велика'),
  _b(1164, 1217, 693, 39, '449'),
  _b(689, 775, 698, 43, '.00 Д'),
  _b(680, 744, 774, 38, 'Банк'),
  _b(1146, 1213, 798, 43, 'Прив'),
  _b(680, 765, 800, 35, 'атБанк'),
  _b(678, 764, 826, 38, 'Еквайр'),
  _b(1043, 1210, 846, 48, 'АТ КБ "Прива'),
  _b(677, 764, 850, 37, 'тБанк"'),
  _b(675, 788, 876, 43, 'Термінал'),
  _b(671, 762, 901, 42, 'K902YN'),
  _b(1164, 1206, 901, 41, 'S1'),
  _b(668, 869, 931, 52, 'Комісія еквайра'),
  _b(692, 755, 953, 36, '0.00'),
  _b(667, 754, 978, 39, 'Продаж'),
  _b(668, 715, 1002, 35, 'ЕПЗ'),
  _b(1061, 1202, 1029, 40, '4403******'),
  _b(661, 751, 1028, 43, '**2676'),
  _b(659, 871, 1058, 49, 'ПЛАТІЖНА СИСТЕМА'),
  _b(682, 747, 1080, 39, 'VISA'),
  _b(656, 766, 1107, 44, 'КОД АВТ.'),
  _b(655, 743, 1132, 42, '010641'),
  _b(654, 705, 1157, 35, 'RRN'),
  _b(650, 740, 1184, 43, '347330'),
  _b(1106, 1196, 1188, 43, '120393'),
  _b(647, 812, 1214, 45, 'Безготівкова'),
  _b(646, 735, 1238, 39, '00 ГРН'),
  _b(1128, 1192, 1243, 40, '449.'),
  _b(639, 731, 1297, 42, 'Картка'),
  _b(639, 703, 1323, 39, 'СУМА'),
  _b(636, 729, 1351, 43, '00 ГРН'),
  _b(1122, 1192, 1357, 47, '449.'),
  _b(634, 852, 1384, 50, 'ПДВ 20% Д 20.00%'),
  _b(644, 723, 1407, 43, '74.83'),
  _b(817, 1053, 1545, 54, 'Чек № mrMB0n7FcII'),
  _b(618, 764, 1555, 49, '05.12.2026'),
  _b(621, 709, 1585, 42, '-02-53'),
  _b(1147, 1185, 1592, 39, '14'),
  _b(889, 986, 1631, 47, 'ОНЛАЙН'),
  _b(609, 719, 1642, 46, 'ФН ПРРО'),
  _b(608, 703, 1671, 46, '074919'),
  _b(1114, 1183, 1677, 48, '4001'),
  _b(832, 1032, 1721, 52, 'ФІСКАЛЬНИЙ ЧЕК'),
  _b(869, 992, 1750, 46, 'CHECKBOX'),
    ];

Frag _f(String t, double x, double y, double w, {double h = 30}) =>
    Frag(text: t, x: x, y: y, w: w, h: h, xLeft: x - w / 2, xRight: x + w / 2);

void main() {
  test('розірвані суми зливаються, хвости прибрано', () {
    final fr = _dominos();
    expect(joinWrappedSums(fr), 3);
    final t = [for (final f in fr) f.text];
    expect(t, containsAll(['449.00 Д', '449.00 ГРН']));
    expect(t.where((s) => s == '449.00 ГРН').length, 2);
    expect(t, isNot(contains('.00 Д')));
    expect(t, isNot(contains('00 ГРН')));
    expect(t, contains('74.83'));
  });

  test('розмітка: одна позиція 449, підсумок 449', () {
    final fr = _dominos();
    joinWrappedSums(fr);
    final r = markReceipt(fr);
    // ignore: avoid_print
    print([for (final l in r.labels) '${l.cls}:${l.f.text}'].join(' | '));
    expect(r.total, 449);
    expect(r.rows.length, 1);
    expect(r.rows.first.sum, closeTo(449, 0.001));
  });

  test('розбір тексту з тих самих рамок: позиція 449, сума чека 449', () {
    final fr = _dominos();
    joinWrappedSums(fr);
    final text = fragLines(fr).join('\n');
    final rows = parseReceipt(text, fillMissing: false);
    expect(rows.length, 1, reason: text);
    expect(rows.first.total, closeTo(449, 0.001));
    expect(receiptDeclaredTotal(text), 449);
  });

  test('текст рядками каси (без рамок) теж склеюється', () {
    const text = '1.000 x 449.00\nПіца 5 Сирів велика   449\n.00 Д\nБезготівкова\n00 ГРН   449.\n'
        'Картка\nСУМА\n00 ГРН   449.\nПДВ 20% Д 20.00%\n74.83';
    final rows = parseReceipt(text, fillMissing: false);
    expect(rows.length, 1, reason: rows.toString());
    expect(rows.first.total, closeTo(449, 0.001));
    expect(receiptDeclaredTotal(text), 449);
  });

  test('інші чеки не змінюються', () {
    // NOVUS: знижка «-34.» + «34» - не ціле число праворуч, не чіпаємо
    final novus = ['Кулінарія,Гриль -40% з 20:00: -34.', '34', 'Знижка групи А -173.79 *'];
    expect(joinWrappedSumLines(novus), novus);
    // звичайний чек: сума з копійками, час, номери - без змін
    final fr = [
      _f('Хліб', 200, 100, 200), _f('25.00 А', 900, 100, 120),
      _f('-02-53', 150, 200, 100), _f('14', 900, 205, 40),
      _f('074919', 150, 260, 100), _f('4001', 900, 265, 70),
      _f('10 Б', 150, 320, 60), _f('12', 900, 322, 40),
    ];
    final before = [for (final f in fr) f.text];
    expect(joinWrappedSums(fr), 0);
    expect([for (final f in fr) f.text], before);
    expect(joinWrappedSumLines(['Хліб   25', '00 А', 'СУМА 25.00']), ['Хліб   25', '00 А', 'СУМА 25.00']);
  });
}
