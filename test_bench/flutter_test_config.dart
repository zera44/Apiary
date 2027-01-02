import 'dart:async';

import 'package:apiary/logic/app_part.dart';
import 'package:apiary/logic/fin_period.dart';
import 'package:apiary/ui/lesson_blink.dart';
import 'package:flutter_test/flutter_test.dart';

/// Спільний для всіх тестів: сеансовий період фінансів щоразу з нуля,
/// щоб вибір в одному тесті не впливав на інший.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(finSessionReset);
  setUp(() => LessonBlink.enabled = false); // ободок уроку не блимає: інакше екран ніколи не «заспокоїться»
  // вибір частини на першому вході - лише в його тестах; щоразу починаємо з «Обходів»
  setUp(() {
    AppParts.ask = false;
    AppParts.repo = null;
    AppParts.current.value = AppPart.rounds;
  });
  await testMain();
}
