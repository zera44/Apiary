import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:vosk_flutter/vosk_flutter.dart';

import '../l10n/l10n.dart';

/// Українська модель Vosk. В APK її немає (застосунок був би втричі більший): перший дотик
/// по мікрофону пропонує завантажити її один раз, далі голос працює без інтернету.
const kVoskModelName = 'vosk-model-small-uk-v3-small';
const kVoskModelUrl = 'https://alphacephei.com/vosk/models/$kVoskModelName.zip';

/// Приблизний розмір архіву (для підказки й відсотків, якщо сервер не
/// назвав розмір).
const kVoskModelMb = 137;

/// Контрольна сума архіву: недокачане чи підмінене не розпаковуємо.
const kVoskModelSha256 = 'ee05b6a8c796c53c61cd1c821d38e897e5bd67b4d691d8797ec8f9e5100d4247';

/// Назва версії моделі на телефоні: інша назва - модель розпакується заново.
const kVoskModelVersion = 'uk-v3-small';

/// Голосовий ввід (Vosk, офлайн): лише Android.
class VoiceInput {
  VoiceInput._();
  static final instance = VoiceInput._();

  bool get platformOk => !kIsWeb && Platform.isAndroid;

  /// Для знімків перевірки вигляду: смужка є й не на Android.
  bool? debugAvailable;

  /// Для тестів і знімків: чи модель «на телефоні».
  bool? debugModel;

  Future<bool> available() async {
    final ok = debugAvailable ?? platformOk;
    if (ok) unawaited(modelOnPhone().then((_) {}, onError: (Object _) {}));
    return ok;
  }

  /// Чи модель уже на телефоні: уроки й підказки кажуть «натисни мікрофон», лише коли він одразу слухає.
  final ValueNotifier<bool> modelHere = ValueNotifier(false);

  bool _loaded = false;
  Future<void>? _loading;

  /// Чи модель уже є на телефоні - скачувати нічого не треба.
  Future<bool> modelOnPhone() async =>
      modelHere.value = _loaded || (debugModel ?? debugAvailable ?? await Vosk.ready(kVoskModelVersion));

  /// Чи голос уже готовий без розпакування (ним уже користувались).
  Future<bool> modelUnpacked() async => _loaded || await Vosk.unpacked(kVoskModelVersion);

  /// Завантажити розпаковану модель у пам'ять (одночасні виклики чекають
  /// той самий). Моделі немає або вона пошкоджена - помилка (тоді
  /// [download]; пошкоджену модель плагін уже прибрав).
  Future<void> ensureReady() {
    if (_loaded) return Future.value();
    return _loading ??= _init(null).whenComplete(() => _loading = null);
  }

  Future<void> _init(String? zip) async {
    await Vosk.init(version: kVoskModelVersion, zip: zip);
    _loaded = true;
    modelHere.value = true;
    unawaited(_dropLeftovers());
  }

  /// Модель розпаковано - архіви (і недокачані) більше не потрібні.
  Future<void> _dropLeftovers() async {
    try {
      final dir = await getApplicationSupportDirectory();
      for (final n in ['$kVoskModelName.zip.part', '$kVoskModelName.zip']) {
        final f = File('${dir.path}/$n');
        if (await f.exists()) await f.delete();
      }
    } catch (_) {
      // не вийшло - приберемо наступного разу
    }
  }

  /// Скільки вже скачано (0..1); null - зараз не качається. Одне скачування на весь застосунок: почате у знайомстві
  /// видно і в обході голосом.
  final ValueNotifier<double?> progress = ValueNotifier(null);
  Future<void>? _fetching;
  bool _stopFetch = false;

  /// Скачати голос (чи приєднатись до скачування, що вже йде).
  Future<void> fetch() => _fetching ??= () async {
        _stopFetch = false;
        progress.value = 0;
        try {
          await download(onProgress: (p) => progress.value = p, cancelled: () => _stopFetch);
        } finally {
          _fetching = null;
          progress.value = null;
        }
      }();

  bool get fetching => _fetching != null;

  /// Зупинити: скачане лишається, далі - з того ж місця.
  void stopFetch() => _stopFetch = true;

  bool _downloading = false;

  /// Скачати модель (докачує перерваний файл), розпакувати й завантажити.
  /// [onProgress] - частка 0..1; [cancelled] - перевіряється під час
  /// скачування (true - зупинитись, недокачане лишається для докачки).
  Future<void> download({
    required void Function(double progress) onProgress,
    required bool Function() cancelled,
  }) async {
    if (_downloading) throw StateError('модель уже скачується');
    _downloading = true;
    try {
      await _download(onProgress, cancelled);
    } finally {
      _downloading = false;
    }
  }

  Future<void> _download(void Function(double) onProgress, bool Function() cancelled) async {
    // уже завантажено в іншому місці (чат помічника, «Модулі») - не качати вдруге
    if (await modelOnPhone()) return ensureReady();
    final dir = await getApplicationSupportDirectory();
    final client = http.Client();
    final File zip;
    try {
      zip = await fetchVoiceModel(client, dir, onProgress: onProgress, cancelled: cancelled);
    } finally {
      client.close();
    }
    try {
      await _init(zip.path);
    } on PlatformException catch (e) {
      // бракує місця - архів лишається: звільнять місце, і качати знову не треба
      if (e.code != 'NOSPACE' && await zip.exists()) await zip.delete();
      rethrow;
    }
  }
}

/// Скачати архів моделі в [dir] (докачує перерваний `.part`) і звірити контрольну суму. Уже скачаний
/// цілий архів повертається одразу.
Future<File> fetchVoiceModel(
  http.Client client,
  Directory dir, {
  required void Function(double progress) onProgress,
  required bool Function() cancelled,
  String sha = kVoskModelSha256,
  Duration silence = const Duration(seconds: 30),
}) async {
  final part = File('${dir.path}/$kVoskModelName.zip.part');
  final zip = File('${dir.path}/$kVoskModelName.zip');
  // архів уже скачано (застосунок закрили під час розпакування чи забракло місця)
  if (await zip.exists()) {
    onProgress(1);
    if (await _shaOf(zip.path) == sha) return zip;
    await zip.delete();
  }
  var have = await part.exists() ? await part.length() : 0;
  final req = http.Request('GET', Uri.parse(kVoskModelUrl));
  if (have > 0) req.headers['Range'] = 'bytes=$have-';
  final resp = await client.send(req).timeout(silence);
  if (resp.statusCode == 200) {
    have = 0; // сервер віддає з початку
  } else if (resp.statusCode == 416 && have > 0) {
    // уже докачано повністю
  } else if (resp.statusCode != 206) {
    throw HttpException('сервер відповів ${resp.statusCode}');
  }
  if (resp.statusCode != 416) {
    final len = resp.contentLength;
    final total = len == null || len <= 0 ? kVoskModelMb * 1024 * 1024 : have + len;
    final sink = part.openWrite(mode: have == 0 ? FileMode.write : FileMode.append);
    try {
      var got = have;
      var lastReport = 0;
      // зв'язок «завис» - помилка, якщо довго немає даних
      await for (final chunk in resp.stream.timeout(silence)) {
        if (cancelled()) throw const _Cancelled();
        sink.add(chunk);
        got += chunk.length;
        if (got - lastReport > 512 * 1024) {
          lastReport = got;
          onProgress((got / total).clamp(0.0, 0.99));
          // запис у файл не відстає від мережі - інакше архів збирався б у пам'яті
          await sink.flush();
        }
      }
    } finally {
      await sink.close();
    }
  }
  onProgress(1);
  if (await _shaOf(part.path) != sha) {
    await part.delete();
    throw const _Damaged();
  }
  return part.rename(zip.path);
}

/// SHA-256 файла - в окремому потоці: 137 МБ рахуються кілька секунд.
Future<String> _shaOf(String path) =>
    Isolate.run(() async => '${await sha256.bind(File(path).openRead()).first}');

/// Скачаний архів не зійшовся з контрольною сумою.
class _Damaged implements Exception {
  const _Damaged();
}

/// Чому не завантажилось - словами для людини (а не «SocketException: …»).
String voiceDownloadError(Object e) => switch (e) {
      SocketException() || TimeoutException() || http.ClientException() || HttpException() => tr.voiceDownloadNoNet,
      PlatformException(code: 'NOSPACE') || FileSystemException() => tr.voiceDownloadNoSpace,
      StateError() => tr.voiceDownloadBusy,
      _Damaged() => tr.voiceModelBroken,
      _ => tr.voiceDownloadFailed('$e'),
    };

/// Скачування зупинив користувач.
class _Cancelled implements Exception {
  const _Cancelled();
}

/// Чи помилка - це зупинка скачування користувачем.
bool isVoiceDownloadCancelled(Object e) => e is _Cancelled;
