/// Дрібниці Android: екран, що не гасне, і віджет «Почати обхід». На інших платформах і в тестах - нічого.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract final class VulykAndroid {
  static const _channel = MethodChannel('vulyk_android');

  static bool get _here => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Екран не гасне, поки [on].
  static Future<void> keepScreenOn(bool on) => _call('keepScreenOn', {'on': on});

  /// Написи віджета: [title] - «Почати обхід», [note] - «Пора оглянути: 3» (null - без нього).
  static Future<void> widget({required String title, String? note}) =>
      _call('widget', {'title': title, 'note': note});

  static Future<void> _call(String method, Map<String, Object?> args) async {
    if (!_here) return;
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // тести, фонове завдання без цього плагіна
    } on PlatformException catch (e) {
      debugPrint('Android: $e');
    }
  }
}
