import 'dart:math' as math;

import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/theme.dart';
import 'package:apiary/ui/time_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<ValueNotifier<int?>> open(WidgetTester tester, Size size, int initial,
      {double? scale}) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final result = ValueNotifier<int?>(-1);
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale ?? AppTextScale.levels.last)),
          child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async => result.value = await showAppTimePicker(context, initial),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  /// Видимі числа барабана не налазять одне на одне (ширину цифр тут не
  /// перевірити: у тестах шрифт Ahem із квадратними цифрами).
  void expectNoOverlap(WidgetTester tester, String wheelKey, String prefix, int count) {
    final wheel = tester.getRect(find.byKey(ValueKey(wheelKey)));
    final rects = <Rect>[];
    for (var v = 0; v < count; v++) {
      final texts = find.descendant(of: find.byKey(ValueKey('$prefix$v')), matching: find.byType(Text));
      for (final e in texts.evaluate()) {
        final box = e.renderObject! as RenderBox;
        final t = box.localToGlobal(Offset.zero) & box.size;
        if (!wheel.overlaps(t)) continue;
        rects.add(t);
      }
    }
    expect(rects.length, greaterThanOrEqualTo(3));
    for (var i = 0; i < rects.length; i++) {
      for (var j = i + 1; j < rects.length; j++) {
        final a = rects[i], b = rects[j];
        final o = math.min(a.bottom, b.bottom) - math.max(a.top, b.top);
        expect(o > 0.5, isFalse, reason: 'налазять: ${rects[i]} і ${rects[j]}');
      }
    }
  }

  for (final size in const [Size(360, 780), Size(412, 915), Size(393, 851)]) {
    testWidgets('вибір часу на найбільшому шрифті $size: цифри не налазять', (tester) async {
      await open(tester, size, 7 * 60 + 30);
      expect(tester.takeException(), isNull);
      expectNoOverlap(tester, 'time-hour-wheel', 'time-h-', 24);
      expectNoOverlap(tester, 'time-minute-wheel', 'time-m-', 60);
      // уся форма вміщується на екрані
      final done = tester.getRect(find.byKey(const ValueKey('time-done')));
      expect(done.bottom, lessThanOrEqualTo(size.height));
    });
  }

  testWidgets('вибір часу: прокрутка барабанів і «Готово» - хвилини від півночі', (tester) async {
    final r = await open(tester, const Size(412, 915), 7 * 60 + 30, scale: 1);
    final hourWheel = find.byKey(const ValueKey('time-hour-wheel'));
    final extent = tester.getSize(hourWheel).height / 3;
    // на рядок вгору - наступна година
    await tester.drag(hourWheel, Offset(0, -extent));
    await tester.pumpAndSettle();
    // дотик по блідому сусіду знизу (31) - докрутити до нього
    await tester.tap(find.byKey(const ValueKey('time-m-31')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('time-done')));
    await tester.pumpAndSettle();
    expect(r.value, 8 * 60 + 31);
  });

  testWidgets('вибір часу: по колу (23 → 00) і «Скасувати» - null', (tester) async {
    final r = await open(tester, const Size(412, 915), 23 * 60 + 59, scale: 1);
    await tester.tap(find.byKey(const ValueKey('time-h-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('time-m-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('time-done')));
    await tester.pumpAndSettle();
    expect(r.value, 0);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Скасувати').evaluate().isEmpty ? find.text('Cancel') : find.text('Скасувати'));
    await tester.pumpAndSettle();
    expect(r.value, isNull);
  });
}
