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

  testWidgets('кнопка виходу питає «Вийти з уроку?» (найбільший шрифт, без переповнень)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var exits = 0;
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(AppTextScale.levels.last)),
        child: child!,
      ),
      home: Scaffold(
        body: Stack(children: [
          ...lessonScene(
            pose: LessonPose.leaning,
            text: const [TextSpan(text: 'Крок уроку')],
            onContinue: () {},
            onFinish: () => exits++,
          ),
        ]),
      ),
    ));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('lesson-finish')));
    await settle();
    expect(find.text('Вийти з уроку?'), findsOneWidget);
    expect(find.text('Прогрес збережеться.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Лишитися'));
    await settle();
    expect(exits, 0);
    // повз кнопки - теж лишаємось
    await tester.tap(find.byKey(const ValueKey('lesson-finish')));
    await settle();
    await tester.tapAt(const Offset(5, 5));
    await settle();
    expect(exits, 0);
    await tester.tap(find.byKey(const ValueKey('lesson-finish')));
    await settle();
    await tester.tap(find.text('Вийти'));
    await settle();
    expect(exits, 1);
  });
}
