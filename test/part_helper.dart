import 'package:apiary/logic/app_part.dart';
import 'package:apiary/tutorial/lesson_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// У якій частині застосунку урок [id] («Навчання» показує лише уроки своєї частини).
AppPart partOfLesson(String id) => AppPart.values.firstWhere((p) {
      final l = lessonPlan(p);
      return l.main.contains(id) || l.more.contains(id);
    });

/// Рядок уроку [id] у «Навчанні»: потрібна частина застосунку, розкриті «Ще уроки», рядок на екрані.
Future<Finder> lessonRow(WidgetTester tester, String id) async {
  AppParts.current.value = partOfLesson(id);
  await tester.pump(const Duration(milliseconds: 50));
  final row = find.byKey(ValueKey('lesson-$id'));
  final more = find.byKey(const ValueKey('lessons-more'));
  final list = find.byType(Scrollable).first;
  for (final f in [if (!lessonPlan(partOfLesson(id)).main.contains(id)) more, row]) {
    if (f.evaluate().isEmpty) {
      if (f == more) {
        await tester.drag(list, const Offset(0, -2000));
        await tester.pump(const Duration(milliseconds: 300));
        if (more.evaluate().isEmpty) continue; // уже розкриті
      } else {
        await tester.scrollUntilVisible(row, 120, scrollable: list);
      }
    }
    await tester.ensureVisible(f);
    await tester.pump(const Duration(milliseconds: 300));
    if (f == more) {
      await tester.tap(more);
      await tester.pump(const Duration(milliseconds: 300));
    }
  }
  return row;
}
