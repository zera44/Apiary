/// Офлайн-розпізнавання мови Vosk (Android). Коротка копія плагіна
/// vosk_flutter (Apache-2.0, alphacep): модель (zip, скачує застосунок)
/// розпаковується один раз; мікрофон читає власний потік плагіна, текст
/// розпізнає Vosk SDK (`org.vosk.Recognizer`).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

/// Подія розпізнавання.
class VoskEvent {
  /// partial - проміжний текст (змінюється, поки людина говорить);
  /// result - фраза завершилась (пауза); final - слухання завершено;
  /// error - помилка.
  final String type;
  final String text;
  const VoskEvent(this.type, this.text);

  bool get isPartial => type == 'partial';
  bool get isFinal => type == 'final';
  bool get isError => type == 'error';
}

class Vosk {
  Vosk._();

  static const _channel = MethodChannel('vosk_flutter');
  static const _events = EventChannel('vosk_flutter/events');

  static Stream<VoskEvent>? _stream;

  /// Події розпізнавання (одна підписка на весь застосунок).
  static Stream<VoskEvent> get events => _stream ??= _events
      .receiveBroadcastStream()
      .map((e) {
        final m = Map<String, Object?>.from(e as Map);
        final type = m['type'] as String? ?? 'error';
        final raw = m['text'] as String? ?? '';
        return VoskEvent(type, type == 'error' ? raw : textOf(raw));
      })
      .asBroadcastStream();

  /// Текст із JSON Vosk: {"partial": "..."} або {"text": "..."}.
  static String textOf(String json) {
    try {
      final m = jsonDecode(json);
      if (m is Map) return ((m['text'] ?? m['partial']) as String? ?? '').trim();
    } catch (_) {}
    return '';
  }

  /// Чи модель [version] уже є: розпакована на телефоні або вкладена в APK.
  static Future<bool> ready(String version) async =>
      (await _channel.invokeMethod<bool>('ready', {'version': version})) ?? false;

  /// Чи модель [version] уже розпакована (голос стартує одразу).
  static Future<bool> unpacked(String version) async =>
      (await _channel.invokeMethod<bool>('unpacked', {'version': version})) ?? false;

  /// Завантажити модель [version]. Якщо її ще не розпаковано - розпакувати
  /// (кілька секунд) скачаний архів [zip] (потім видаляється), а без нього -
  /// вкладений в APK. Нова назва версії - модель розпакується заново, стара
  /// видалиться.
  static Future<void> init({required String version, String? zip}) =>
      _channel.invokeMethod('init', {'zip': zip, 'version': version});

  /// Дозвіл на мікрофон (за потреби - системний запит). true - є.
  static Future<bool> permission() async =>
      (await _channel.invokeMethod<bool>('permission')) ?? false;

  static Future<void> start() => _channel.invokeMethod('start');

  /// Зупинити: остаточний текст прийде подією final.
  static Future<void> stop() => _channel.invokeMethod('stop');

  /// Зупинити без результату.
  static Future<void> cancel() => _channel.invokeMethod('cancel');
}
