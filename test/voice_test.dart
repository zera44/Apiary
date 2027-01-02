import 'dart:io';
import 'dart:typed_data';

import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/logic/spoken_numbers.dart';
import 'package:apiary/services/voice_input.dart';
import 'package:apiary/ui/voice_input_bar.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vosk_flutter/vosk_flutter.dart';

void main() {
  group('число словами', () {
    final cases = {
      'дванадцять': '12',
      'сто двадцять п\'ять': '125',
      'п’ять': '5',
      'тисяча двісті': '1200',
      'дві тисячі двадцять шість': '2026',
      'два кома п\'ять': '2,5',
      'два кома нуль п\'ять': '2,05',
      'три цілих двадцять п\'ять сотих': '3,25',
      'нуль цілих п\'ять десятих': '0,5',
      'півтора': '1,5',
      'сто з половиною': '100,5',
      'мінус три': '-3',
      '12': '12',
      '2.5': '2,5',
      'сорок два': '42',
      'два кома десять': '2,10',
      'одна ціла дві десятих': '1,2',
      "один і п'ять": '1,5',
      '1 і 5': '1,5',
      "два і нуль п'ять": '2,05',
      "три крапка п'ять": '3,5',
      "сто й п'ять": '100,5',
    };
    for (final e in cases.entries) {
      test(e.key, () => expect(spokenToNumber(e.key), e.value));
    }
    test('не число', () {
      expect(spokenToNumber('мед гречаний'), isNull);
      expect(spokenToNumber(''), isNull);
    });
    test('ціле поле не бере дробу', () {
      expect(spokenToNumber('два кома п\'ять', decimal: false), isNull);
      expect(spokenToNumber('сім', decimal: false), '7');
      expect(spokenToNumber("один і п'ять", decimal: false), isNull);
    });
  });

  group('вставка сказаного', () {
    TextEditingValue v(String t, [int? at]) =>
        TextEditingValue(text: t, selection: TextSelection.collapsed(offset: at ?? t.length));

    test('у порожнє поле - з великої літери', () {
      final r = insertSpoken(v(''), 'бджоли спокійні', capitalize: true);
      expect(r.text, 'Бджоли спокійні');
      expect(r.selection.baseOffset, r.text.length);
    });
    test('продовження - через пробіл, без великої', () {
      expect(insertSpoken(v('Матка є'), 'черва гарна', capitalize: true).text, 'Матка є черва гарна');
    });
    test('після крапки - з великої', () {
      expect(insertSpoken(v('Матка є. '), 'черва гарна', capitalize: true).text,
          'Матка є. Черва гарна');
    });
    test('у середину тексту', () {
      final r = insertSpoken(v('рамки вощина', 6), 'чотири');
      expect(r.text, 'рамки чотири вощина');
    });
    test('виділене замінюється', () {
      const val = TextEditingValue(
          text: 'старе слово', selection: TextSelection(baseOffset: 0, extentOffset: 5));
      expect(insertSpoken(val, 'нове').text, 'нове слово');
    });
  });

  test('JSON Vosk', () {
    expect(Vosk.textOf('{"partial" : "два кома"}'), 'два кома');
    expect(Vosk.textOf('{\n  "text" : "дванадцять"\n}'), 'дванадцять');
    expect(Vosk.textOf('не json'), '');
  });

  testWidgets('без Android і моделі застосунок не змінюється', (tester) async {
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => VoiceInputHost(child: child!),
      home: const Scaffold(body: TextField()),
    ));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(find.byKey(const ValueKey('voice-mic')), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
  });

  test('підказка про мікрофон: лише поза навчанням, якщо «Базові поняття» не проходили', () {
    bool a(bool l, bool d) => VoiceInputHost.hintAllowed(inLesson: l, basicsDone: d);
    expect(a(true, false), isFalse); // в уроці про мікрофон каже картка пасічника
    expect(a(true, true), isFalse);
    expect(a(false, false), isTrue); // звичайна робота, навчання не проходили
    expect(a(false, true), isFalse); // «Базові» пройдено - не показуємо
  });

  group('завантаження моделі голосу', () {
    final data = Uint8List.fromList([for (var i = 0; i < 300000; i++) i % 251]);
    final sha = '${sha256.convert(data)}';
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('voice'));
    tearDown(() => dir.deleteSync(recursive: true));
    File part() => File('${dir.path}/$kVoskModelName.zip.part');

    Future<File> get(http.Client c, {bool Function()? cancelled}) =>
        fetchVoiceModel(c, dir, onProgress: (_) {}, cancelled: cancelled ?? () => false, sha: sha);

    test('з початку', () async {
      final f = await get(MockClient((_) async => http.Response.bytes(data, 200)));
      expect(f.readAsBytesSync(), data);
      expect(part().existsSync(), isFalse);
    });
    test('перерване докачується з того ж місця', () async {
      part().writeAsBytesSync(data.sublist(0, 100000));
      String? range;
      final f = await get(MockClient((r) async {
        range = r.headers['Range'];
        return http.Response.bytes(data.sublist(100000), 206);
      }));
      expect(range, 'bytes=100000-');
      expect(f.readAsBytesSync(), data);
    });
    test('сервер не вміє докачувати - з початку, а не дописано вдруге', () async {
      part().writeAsBytesSync(data.sublist(0, 100000));
      final f = await get(MockClient((_) async => http.Response.bytes(data, 200)));
      expect(f.readAsBytesSync(), data);
    });
    test('усе вже докачано (416)', () async {
      part().writeAsBytesSync(data);
      final f = await get(MockClient((_) async => http.Response('', 416)));
      expect(f.readAsBytesSync(), data);
    });
    test('цілий архів уже є - мережі не чіпає', () async {
      File('${dir.path}/$kVoskModelName.zip').writeAsBytesSync(data);
      final f = await get(MockClient((_) async => fail('зайвий запит')));
      expect(f.readAsBytesSync(), data);
    });
    test('пошкоджене не розпаковується й не лишається', () async {
      Object? err;
      try {
        await get(MockClient((_) async => http.Response.bytes(data.sublist(1), 200)));
      } catch (e) {
        err = e;
      }
      expect(voiceDownloadError(err!), tr.voiceModelBroken);
      expect(dir.listSync(), isEmpty);
    });
    test('зупинили - недокачане лишається', () async {
      Object? err;
      try {
        await get(MockClient((_) async => http.Response.bytes(data, 200)), cancelled: () => true);
      } catch (e) {
        err = e;
      }
      expect(isVoiceDownloadCancelled(err!), isTrue);
      expect(part().existsSync(), isTrue);
    });
    test('помилки - словами', () {
      expect(voiceDownloadError(const SocketException('x')), tr.voiceDownloadNoNet);
      expect(voiceDownloadError(http.ClientException('x')), tr.voiceDownloadNoNet);
      expect(voiceDownloadError(PlatformException(code: 'NOSPACE')), tr.voiceDownloadNoSpace);
      expect(voiceDownloadError(const FileSystemException('x')), tr.voiceDownloadNoSpace);
    });
  });

  testWidgets('моделі немає: дотик по мікрофону пропонує її завантажити', (tester) async {
    VoiceInput.instance.debugAvailable = true;
    VoiceInput.instance.debugModel = false;
    addTearDown(() {
      VoiceInput.instance.debugAvailable = null;
      VoiceInput.instance.debugModel = null;
      VoiceInput.instance.modelHere.value = false;
    });
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => VoiceInputHost(child: child!),
      home: const Scaffold(body: TextField()),
    ));
    await tester.pump();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(find.text(tr.voiceTapSay), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('voice-mic')));
    await tester.pump();
    await tester.pump();
    expect(find.text(tr.voiceModelOnce(kVoskModelMb)), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
