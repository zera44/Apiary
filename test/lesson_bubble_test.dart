import 'package:apiary/ui/guide_bubble.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Хмарка уроку не виходить за верх екрана (під рядок стану) навіть із довгим
/// текстом на найбільшому шрифті - вона стискається.
void main() {
  testWidgets('довга хмарка помічника лишається на екрані: знизу, під рядком стану', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const topPad = 40.0;
    final long = 'Пиши мені як людині: «відкрий склад», «додай витрату 200 грн на корм». ' * 6;
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 640),
          padding: const EdgeInsets.only(top: topPad),
          textScaler: TextScaler.linear(AppTextScale.levels.last),
        ),
        child: Scaffold(
          body: Stack(children: [
            ...lessonScene(
              pose: LessonPose.bear,
              text: [TextSpan(text: long)],
              onContinue: () {},
              onFinish: () {},
            ),
          ]),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    final rect = tester.getRect(find.byKey(const ValueKey('lesson-bubble')));
    expect(rect.top, greaterThanOrEqualTo(topPad - 0.5));
    expect(rect.bottom, lessThanOrEqualTo(640 + 0.5));
  });
}
