import 'dart:async';

import 'package:apiary/assistant/assistant_voice.dart' show VoiceText;
import 'package:apiary/services/round_voice.dart';

/// Мікрофон, у який «говорить» тест.
class FakeEars implements RoundEars {
  EarsState state;
  FakeEars([this.state = EarsState.ready]);
  void Function(VoiceText)? _on;
  int starts = 0;
  bool disposed = false;

  bool get listening => _on != null;

  @override
  Future<EarsState> prepare() async => state;

  @override
  Future<bool> start(void Function(VoiceText t) onText) async {
    starts++;
    _on = onText;
    return true;
  }

  @override
  Future<void> stop() async => _on = null;

  @override
  void dispose() {
    _on = null;
    disposed = true;
  }

  /// Договорена фраза. false - мікрофон зараз мовчить (застосунок не слухає).
  bool phrase(String text) {
    final on = _on;
    on?.call(VoiceText(text, isFinal: false, isPhrase: true));
    return on != null;
  }

  /// Ще говорять.
  void partial(String text) => _on?.call(VoiceText(text, isFinal: false, isPhrase: false));
}

/// Голос застосунку: запам'ятовує, що сказав.
class FakeMouth implements RoundMouth {
  final said = <String>[];

  /// Говорить, поки не [done].
  bool wait = false;
  Completer<bool>? _now;

  @override
  Future<bool> say(String text) {
    said.add(text);
    if (!wait) return Future.value(true);
    return (_now = Completer<bool>()).future;
  }

  void done() {
    wait = false;
    final c = _now;
    _now = null;
    if (c != null && !c.isCompleted) c.complete(true);
  }

  @override
  Future<void> stop() async => done();
}
