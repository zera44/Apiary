import 'package:apiary/screens/qr_scan_screen.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// «Сканувати чек»: готове фото чека - кнопкою «З галереї» поруч зі «Зняти».
void main() {
  tearDown(() => QrScanScreen.debugGallery = null);

  Future<List<String?>> open(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size * 2;
    addTearDown(tester.view.reset);
    final out = <String?>[];
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => AppTextScale.apply(child!),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => out.add(await Navigator.of(context)
              .push<String>(MaterialPageRoute(
                  builder: (_) => QrScanScreen(receiptPick: true)))),
          child: const Text('відкрити'),
        ),
      ),
    ));
    await tester.tap(find.text('відкрити'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    return out;
  }

  Future<void> tick(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  testWidgets('обране фото повертається у витрату', (tester) async {
    final out = await open(tester, const Size(360, 800));
    QrScanScreen.debugGallery = () async => '/tmp/chek.jpg';
    await tester.tap(find.text('З галереї'));
    await tick(tester);
    expect(out, ['/tmp/chek.jpg']);
    expect(find.byType(QrScanScreen), findsNothing);
  });

  testWidgets('це лише чек: перемикача «Код вулика» тут немає', (tester) async {
    await open(tester, const Size(360, 800));
    expect(find.text('Код вулика'), findsNothing);
    expect(find.text('Зняти'), findsOneWidget);
  });

  testWidgets('вибір скасовано чи галерея не відкрилась - екран камери лишається', (tester) async {
    final out = await open(tester, const Size(360, 800));
    QrScanScreen.debugGallery = () async => null;
    await tester.tap(find.text('З галереї'));
    await tick(tester);
    QrScanScreen.debugGallery = () async => throw Exception('немає дозволу');
    await tester.tap(find.text('З галереї'));
    await tick(tester);
    expect(tester.takeException(), isNull);
    expect(out, isEmpty);
    expect(find.text('Зняти'), findsOneWidget);
    // і після цього вибір працює
    QrScanScreen.debugGallery = () async => '/tmp/2.jpg';
    await tester.tap(find.text('З галереї'));
    await tick(tester);
    expect(out, ['/tmp/2.jpg']);
  });

  testWidgets('кнопки цілі на всіх розмірах', (tester) async {
    for (final s in const [Size(320, 640), Size(360, 640), Size(360, 800), Size(412, 915), Size(430, 932)]) {
      await open(tester, s);
      for (final t in const ['З галереї', 'Зняти']) {
        final r = tester.getRect(find.text(t));
        expect(r.left, greaterThanOrEqualTo(0), reason: '$s $t');
        expect(r.right, lessThanOrEqualTo(s.width), reason: '$s $t');
        expect(r.bottom, lessThanOrEqualTo(s.height), reason: '$s $t');
      }
      expect(tester.takeException(), isNull, reason: '$s');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
