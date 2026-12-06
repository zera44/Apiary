import 'package:apiary/tutorial/lesson.dart';
import 'package:apiary/ui/whole_words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _box(double w, double scale, Widget child) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Center(child: SizedBox(width: w, child: child)),
      ),
    );

double _scaleOf(WidgetTester t) {
  final rt = t.widget<RichText>(find.byType(RichText).first);
  return rt.textScaler.scale(10) / 10;
}

void main() {
  const span = TextSpan(text: 'увімкнувши режим «Редагування» унизу ліворуч');
  const style = TextStyle(fontSize: 15);

  testWidgets('широка хмарка: шрифт не змінюється', (t) async {
    await t.pumpWidget(_box(400, 1.5, const WholeWordsText(span, style: style)));
    expect(_scaleOf(t), closeTo(1.5, 0.001));
  });

  testWidgets('вузька хмарка на великому шрифті: найдовше слово вміщується цілим', (t) async {
    await t.pumpWidget(_box(110, 2.0, const WholeWordsText(span, style: style)));
    final k = _scaleOf(t);
    expect(k, lessThan(2.0));
    final widest = WholeWordsText.widestWord(span, style, TextScaler.linear(k));
    expect(widest, lessThanOrEqualTo(110 * 1.03));
  });

  test('знайомство позначене перевіреним', () {
    expect(kVerifiedLessons, contains('basics'));
  });
}
