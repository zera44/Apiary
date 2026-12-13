import 'package:apiary/logic/fin_analytics.dart';
import 'package:apiary/ui/fin_control_chart.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const labels = ['Січ', 'Лют', 'Бер', 'Кві', 'Тра', 'Чер', 'Лип', 'Сер', 'Вер', 'Жов', 'Лис', 'Гру'];
  final values = [for (var i = 0; i < 12; i++) (i + 1) * 100.0];

  Future<void> pump(WidgetTester tester, double scale, {ValueChanged<int>? onTap}) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      builder: (c, child) =>
          MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
      home: Scaffold(
        body: SizedBox(
          width: 340,
          child: FinControlChart(
            values: values,
            labels: labels,
            stats: finControlStats(values),
            color: Colors.blue,
            selected: const {},
            onTap: onTap ?? (_) {},
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  testWidgets('стовпчики: звичайний шрифт - без прокрутки, найбільший - гортаються вбік, спершу останні',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pump(tester, 1.0);
    expect(find.byKey(const ValueKey('fin-control-scroll')), findsNothing);
    var tapped = -1;
    await pump(tester, 1.725, onTap: (i) => tapped = i);
    expect(find.byKey(const ValueKey('fin-control-scroll')), findsOneWidget);
    // графік ширший за екран
    expect(tester.getSize(find.byKey(const ValueKey('fin-control-chart'))).width, greaterThan(340));
    // спершу видно останні місяці: тап біля правого краю - грудень
    await tester.tapAt(const Offset(330, 140));
    await tester.pump();
    expect(tapped, 11);
    expect(tester.takeException(), isNull);
  });
}
