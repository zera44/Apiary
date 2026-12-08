import 'dart:async';

import 'package:apiary/logic/fin_period.dart';
import 'package:flutter_test/flutter_test.dart';

/// Спільний для всіх тестів: сеансовий період фінансів щоразу з нуля,
/// щоб вибір в одному тесті не впливав на інший.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(finSessionReset);
  await testMain();
}
