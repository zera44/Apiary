import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:vosk_flutter/vosk_flutter.dart';

import '../assistant/assistant_voice.dart' show VoiceText;
import '../l10n/l10n.dart';
import 'voice_input.dart';

/// Голос обходу: вуха (мікрофон, без інтернету) й голос застосунку (синтезатор телефона).

/// Чи можна слухати просто зараз.
enum EarsState {
  ready,

  /// модель голосу ще не завантажено
  noModel,

  /// немає дозволу на мікрофон
  noMic,

  /// не Android чи не вдалося
  unavailable,
}

abstract class RoundEars {
  /// Підготувати голос (перший раз у запуску - кілька секунд) і спитати дозвіл.
  Future<EarsState> prepare();

  /// Слухати, поки не [stop]. Фрази приходять по черзі ([VoiceText.isPhrase]), між ними - поточний текст.
  Future<bool> start(void Function(VoiceText t) onText);
  Future<void> stop();
  void dispose();
}

abstract class RoundMouth {
  /// Сказати вголос і дочекатися кінця. false - голосу немає: сигнал і вібрація замість нього.
  Future<bool> say(String text);
  Future<void> stop();
}

/// Тести й знімки: замість мікрофона й синтезатора телефона.
RoundEars Function()? debugEars;
RoundMouth Function()? debugMouth;

/// Vosk на телефоні.
class PhoneEars implements RoundEars {
  StreamSubscription<VoskEvent>? _sub;
  void Function(VoiceText)? _onText;
  Timer? _again;
  int _fails = 0;

  @override
  Future<EarsState> prepare() async {
    final v = VoiceInput.instance;
    try {
      if (!await v.available()) return EarsState.unavailable;
      if (!await v.modelOnPhone()) return EarsState.noModel;
      await v.ensureReady();
      return await Vosk.permission() ? EarsState.ready : EarsState.noMic;
    } on PlatformException catch (e) {
      debugPrint('Обхід голосом: ${e.code} ${e.message}');
      return e.code == 'NOMODEL' || e.code == 'MODEL' ? EarsState.noModel : EarsState.unavailable;
    } on MissingPluginException {
      return EarsState.unavailable;
    }
  }

  @override
  Future<bool> start(void Function(VoiceText t) onText) async {
    _again?.cancel();
    _onText = onText;
    _sub ??= Vosk.events.listen(_event);
    try {
      await Vosk.start();
      _fails = 0;
      return true;
    } on PlatformException catch (e) {
      debugPrint('Обхід голосом: ${e.code} ${e.message}');
      _retry();
      return false;
    }
  }

  void _event(VoskEvent e) {
    final on = _onText;
    if (on == null) return;
    if (e.isError) {
      _retry(); // мікрофон на мить забрав дзвінок чи інша програма
    } else {
      on(VoiceText(e.text, isFinal: e.isFinal, isPhrase: !e.isPartial && !e.isFinal));
    }
  }

  /// Мікрофон зайнятий - ще кілька спроб, а не мовчання до кінця обходу.
  void _retry() {
    final on = _onText;
    if (on == null || ++_fails > 20) return;
    _again?.cancel();
    _again = Timer(const Duration(seconds: 1), () {
      if (_onText != null) unawaited(start(on));
    });
  }

  @override
  Future<void> stop() async {
    _again?.cancel();
    if (_onText == null) return;
    _onText = null;
    try {
      await Vosk.cancel();
    } catch (_) {}
  }

  @override
  void dispose() {
    unawaited(stop());
    unawaited(_sub?.cancel());
    _sub = null;
  }
}

/// Синтезатор телефона мовою застосунку.
class PhoneMouth implements RoundMouth {
  FlutterTts? _tts;
  bool? _can;
  String? _lang;

  @override
  Future<bool> say(String text) async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final tts = _tts ??= FlutterTts();
      final lang = L10n.language.value == 'en' ? 'en-US' : 'uk-UA';
      if (_lang != lang) {
        _can = (await tts.isLanguageAvailable(lang)) == true;
        _lang = lang;
        if (_can!) {
          await tts.setLanguage(lang);
          await tts.awaitSpeakCompletion(true);
        }
      }
      if (_can != true) return false;
      // синтезатор інколи не повідомляє про кінець - не чекати вічно
      await tts.speak(text).timeout(Duration(seconds: 4 + text.length ~/ 8), onTimeout: () => null);
      return true;
    } catch (e) {
      debugPrint('Синтезатор: $e');
      return false;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts?.stop();
    } catch (_) {}
  }
}
