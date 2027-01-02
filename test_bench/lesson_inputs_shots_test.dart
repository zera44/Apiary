// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:apiary/data/database.dart';
import 'package:apiary/data/models.dart';
import 'package:apiary/data/fin_accounts.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/screens/apiary_list_screen.dart';
import 'package:apiary/screens/fin_accounts_screen.dart';
import 'package:apiary/screens/fin_add_screen.dart';
import 'package:apiary/data/finance.dart';
import 'package:apiary/screens/fin_pick_category_screen.dart';
import 'package:apiary/screens/fin_categories_screen.dart';
import 'package:apiary/screens/fin_transfers_screen.dart';
import 'package:apiary/screens/fin_stats_screen.dart';
import 'package:apiary/screens/finance_screen.dart';
import 'package:apiary/logic/fin_period.dart';
import 'package:apiary/ui/fin_category_row.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/services/receipt_ocr.dart';
import 'package:apiary/screens/parameters_screen.dart';
import 'package:apiary/screens/qr_generate_screen.dart';
import 'package:apiary/screens/qr_scan_screen.dart';
import 'package:apiary/screens/settings_screen.dart';
import 'package:apiary/screens/stock_screen.dart';
import 'package:apiary/screens/tutorial_screen.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/tutorial/guided.dart';
import 'package:apiary/services/voice_input.dart';
import 'package:apiary/ui/apiary_settings.dart';
import 'package:apiary/ui/voice_input_bar.dart';
import 'package:apiary/ui/common.dart' show AddFab, AssistantSlot, CircleIconButton, HoneyRing, PillButton;
import 'package:apiary/ui/fill_values_dialog.dart';
import 'package:apiary/ui/first_hints.dart';
import 'package:apiary/ui/guide_bubble.dart';
import 'package:apiary/ui/text_scale.dart';
import 'package:apiary/ui/settings_part.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test/widget_test.dart' show FakeAuth;

/// ЗНІМКИ ЕКРАНІВ УРОКІВ ІЗ ПОЛЯМИ: найбільший шрифт, без клавіатури й з нею
/// (клавіатуру дорисовує tool/lesson_inputs_shots.py сірим прямокутником знизу).
/// Перевірка правила: картка пасічника внизу (з клавіатурою - над нею), вікно/форма
/// над карткою, поле видно, кнопки або цілі, або сховані повністю.
/// Запуск: SHOTS_OUT=/tmp/shots flutter test test_bench/lesson_inputs_shots_test.dart
/// Розпізнавач чека, що чекає на відповідь.
class _SlowOcr implements ReceiptOcr {
  final done = Completer<String>();
  @override
  bool get supported => true;
  @override
  Future<String> read(String imagePath) => done.future;
  @override
  Future<MarkedReceipt?> mark(String imagePath) async => null;
}

void main() {
  final out = Platform.environment['SHOTS_OUT'] ?? '${Directory.systemTemp.path}/lesson_inputs_shots';
  Directory(out).createSync(recursive: true);
  final index = File('$out/index.jsonl');
  if (index.existsSync()) index.deleteSync();
  final boundary = GlobalKey();
  late Repository repo;
  var size = const Size(412, 915);
  // клавіатура телефона (логічні пікселі): з рядком «Голосовий ввід» - близько 400
  final kbHeight = double.tryParse(Platform.environment['KB'] ?? '') ?? 340.0; // системна клавіатура; смужку «Натисни й скажи» малює сам застосунок
  /// Де має бути низ картки (після клавіатури - там само, де й до неї); null - не перевіряти.
  double? cardBottomShould;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
    await _loadFonts();
    Hints.enabled = false;
    WhatsNewScreen.enabled = false;
    HomeScreen.mapBackdrop = false;
    HomeScreen.autoIntro = false;
  });

  setUp(() async {
    cardBottomShould = null;
    VoiceInput.instance.debugAvailable = true;
    final db = await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
    repo = Repository(db);
    VoiceInputHost.repo = repo;
    await repo.init();
    AppTextScale.value.value = AppTextScale.levels.last;
  });

  tearDown(() async {
    AppTextScale.lessons.value = 0;
    AppTextScale.value.value = AppTextScale.levels.first;
    await repo.db.close();
  });

  Future<void> settle(WidgetTester tester, [int n = 5]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(Duration(milliseconds: n >= 8 ? 200 : 50));
    }
  }

  Widget wrap(Widget child) => RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        theme: buildAppTheme(),
        // смужка «Натисни й скажи» над клавіатурою - як на телефоні
        builder: (context, c) => AppTextScale.apply(VoiceInputHost(child: c!)),
        home: child,
      ));

  Future<Repository> sandbox() async {
    final r = Repository(await AppDatabase.openSandbox(databaseFactoryFfiNoIsolate));
    await r.prepareLikeFreshInstall();
    return r;
  }

  // розмір «телефона» - самого вікна (з нього застосунок рахує клавіатуру), а не лише поверхні малювання
  Future<void> phone(WidgetTester tester) async {
    tester.view.devicePixelRatio = 2.625;
    tester.view.physicalSize = size * 2.625;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  String said(WidgetTester tester) => [
        for (final e in find.byType(RichText).evaluate()) (e.widget as RichText).text.toPlainText()
      ].where((t) => t.length > 12).join(' | ');

  /// Клавіатура: відкрити (поле [field] у фокусі) чи закрити.
  Future<void> keyboard(WidgetTester tester, bool on, {Finder? field}) async {
    if (on) {
      if (field != null) {
        await tester.showKeyboard(field);
      }
      tester.view.viewInsets = FakeViewPadding(bottom: kbHeight * tester.view.devicePixelRatio);
    } else {
      tester.view.resetViewInsets();
      FocusManager.instance.primaryFocus?.unfocus();
    }
    await tester.pump(const Duration(milliseconds: 100));
    await settle(tester, 6);
  }

  /// Знімок екрана + записи: де картка пасічника й поле, щоб перевірити накладання.
  Future<void> snap(WidgetTester tester, String name, {bool kb = false}) async {
    final b = boundary.currentContext?.findRenderObject();
    if (b is! RenderRepaintBoundary) return;
    final file = '${size.width.toInt()}x${size.height.toInt()}_$name.png';
    // тіні - як на телефоні (у тестах вони суцільні: ободок виглядав би залитим)
    debugDisableShadows = false;
    void repaint(RenderObject o) {
      o.markNeedsPaint();
      o.visitChildren(repaint);
    }

    repaint(b);
    await tester.pump();
    debugDisableShadows = true;
    await tester.runAsync(() async {
      final img = await b.toImage(pixelRatio: 1);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      if (data != null) File('$out/$file').writeAsBytesSync(data.buffer.asUint8List());
      img.dispose();
    });
    Rect? rectOf(Finder f) => f.evaluate().isEmpty ? null : tester.getRect(f.last);
    final card = rectOf(find.byType(LessonCard));
    // лише коли справді пишуть у полі: інакше фокус - увесь екран, і знімок позначався дарма
    final focused = FocusManager.instance.primaryFocus?.context;
    final focus = focused?.widget is EditableText || focused?.findAncestorWidgetOfExactType<EditableText>() != null
        ? focused?.findRenderObject()
        : null;
    final field = focus is RenderBox && focus.attached ? focus.localToGlobal(Offset.zero) & focus.size : null;
    final kbTop = kb ? size.height - kbHeight : size.height;
    final problems = <String>[
      if (card == null) 'немає картки пасічника',
      if (card != null && card.bottom > kbTop + 1) 'картка під клавіатурою',
      if (card != null && field != null && field.bottom > card.top + 1 && field.top < card.bottom)
        'картка закриває поле',
      if (field != null && field.bottom > kbTop + 1) 'поле під клавіатурою',
      if (find.byKey(const ValueKey('lesson-hint')).evaluate().isNotEmpty) 'рядок-підказка вгорі',
      if (find.byType(LessonCard).evaluate().length > 1) 'дві картки',
      // те, що в медовому ободку, - або видно цілим, або сховано під карткою повністю
      if (card != null)
        for (final r in tester.widgetList<HoneyRing>(find.byType(HoneyRing)))
          if (r.on)
            ...() {
              final e = find.byWidget(r);
              if (e.evaluate().isEmpty) return <String>[];
              final rr = tester.getRect(e.first);
              return [
                if (rr.top < card.top - 1 && rr.bottom > card.top + 1) 'ободок наполовину під карткою',
                if (kb && rr.top < kbTop - 1 && rr.bottom > kbTop + 1) 'ободок наполовину під клавіатурою',
              ];
            }(),
      if (card != null && cardBottomShould != null && (card.bottom - cardBottomShould!).abs() > 2)
        'картка не на своєму місці (${card.bottom.toStringAsFixed(0)} замість ${cardBottomShould!.toStringAsFixed(0)})',
    ];
    print('SHOT|$file|${problems.isEmpty ? 'ок' : problems.join('; ')}|${said(tester)}');
    index.writeAsStringSync(
        '${jsonEncode({'file': file, 'kb': kb ? kbHeight : 0, 'problems': problems, 'said': said(tester)})}\n',
        mode: FileMode.append);
  }

  Future<void> openTutorial(WidgetTester tester) async {
    await tester.pumpWidget(wrap(TutorialScreen(realRepo: repo, openSandbox: sandbox)));
    await settle(tester);
  }

  Future<void> openSectionWith(WidgetTester tester, String title) async {
    for (final sec in ['rounds', 'settings', 'modules']) {
      if (find.text(title).evaluate().isNotEmpty) return;
      final header = find.descendant(of: find.byKey(ValueKey('lessons-section-$sec')), matching: find.byType(InkWell));
      await tester.scrollUntilVisible(find.byKey(ValueKey('lessons-section-$sec')), 120,
          scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(header.first);
      await settle(tester, 2);
      await tester.tap(header.first);
      await settle(tester, 2);
    }
  }

  Future<void> resumeAt(WidgetTester tester, String id, String title, int n, [Map<String, String>? extra]) async {
    await tester.runAsync(() => repo.setMeta('lesson_$id', jsonEncode({'step': n, 'data': extra ?? const <String, String>{}})));
    await openTutorial(tester);
    await openSectionWith(tester, title);
    await tester.ensureVisible(find.text(title).last);
    await tester.tap(find.text(title).last);
    await settle(tester);
    await tester.tap(find.text('Продовжити'));
    await settle(tester, 15);
  }

  Future<void> nextGuided(WidgetTester tester) async {
    await tester.tap(find.descendant(of: find.byType(GuideHost), matching: find.text('Далі')).last);
    await settle(tester, 8);
  }

  // інші розміри: SIZE=360x640
  final only = Platform.environment['SIZE']?.split('x').map(double.parse).toList();
  for (final s in only != null ? [Size(only[0], only[1])] : const [Size(412, 915), Size(360, 780)]) {
    final tag = '${s.width.toInt()}x${s.height.toInt()}';

    testWidgets('$tag «Новий параметр»: назва, тип, одиниці', (tester) async {
      size = s;
      await phone(tester);
      await resumeAt(tester, 'params', 'Групи показників', 3);
      await tester.tap(find.byTooltip('Створити параметр'));
      await settle(tester, 8);
      await snap(tester, 'param_name');
      await keyboard(tester, true, field: find.byType(TextField).first);
      await snap(tester, 'param_name_kb', kb: true);
      // не та назва - підказка під полем
      await tester.enterText(find.byType(TextField).first, 'ррп');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester, 4);
      await snap(tester, 'param_name_wrong_kb', kb: true);
      await keyboard(tester, true, field: find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, 'Медові рамки');
      await keyboard(tester, false);
      await snap(tester, 'param_type');
      await tester.ensureVisible(find.text('Ціле число'));
      await tester.tap(find.text('Ціле число'));
      await settle(tester, 6);
      await snap(tester, 'param_unit');
      await keyboard(tester, true, field: find.byType(TextField).last);
      await snap(tester, 'param_unit_kb', kb: true);
      await tester.enterText(find.byType(TextField).last, 'ва');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester, 4);
      await snap(tester, 'param_unit_wrong_kb', kb: true);
      await keyboard(tester, true, field: find.byType(TextField).last);
      await tester.enterText(find.byType(TextField).last, 'шт');
      await keyboard(tester, false);
      await snap(tester, 'param_save');
    });

    testWidgets('$tag «Без групи» над карткою, меню «Шаблонів», «Зворотний зв\'язок», «Склад»', (tester) async {
      size = s;
      await phone(tester);
      await tester.runAsync(() => repo.setMeta(
          'lesson_params',
          jsonEncode({
            'step': 14,
            'data': {'param': 'Медові рамки', 'param_type': DataTypes.int_, 'param_unit': 'шт'}
          })));
      await openTutorial(tester);
      await openSectionWith(tester, 'Групи показників');
      await tester.tap(find.text('Групи показників').last);
      await settle(tester);
      await tester.tap(find.text('Продовжити'));
      await settle(tester, 15);
      await snap(tester, 'loose_14');
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 3);
      await resumeAt(tester, 'templates', 'Шаблони', 2);
      await tester.tap(find.byIcon(TablerIcons.menu_2).first);
      await settle(tester, 8);
      await snap(tester, 'templates_menu');
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 3);
      await resumeAt(tester, 'templates', 'Шаблони', 15, {'template': 'Новий шаблон'});
      await snap(tester, 'templates_done');
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 3);
      for (final (title, name, n) in [('Зворотний зв\'язок', 'feedback', 3), ('Склад', 'stock_first', 2)]) {
        await openTutorial(tester);
        await openSectionWith(tester, title);
        await tester.ensureVisible(find.text(title).last);
        await settle(tester, 2);
        await tester.tap(find.text(title).last);
        await settle(tester, 12);
        for (var i = 0; i < n; i++) {
          await snap(tester, '${name}_$i');
          if (i + 1 < n) await nextGuided(tester);
        }
        await tester.pumpWidget(const SizedBox());
        await settle(tester, 3);
      }
    });

    testWidgets('$tag Форма огляду (Базові поняття): вулички', (tester) async {
      size = s;
      await phone(tester);
      AppTextScale.lessons.value = 1;
      final date = (await tester.runAsync(() => repo.baseParameterId('hive', 'visit_start')))!;
      final mark = (await tester.runAsync(() => repo.baseParameterId('hive', 'queen_mark')))!;
      final frames = await tester.runAsync(() => repo.baseParameterId('hive', 'bee_frames'));
      final all = (await tester.runAsync(() => repo.listParameters()))!;
      final params = [for (final p in all) if (p.id == date || p.id == mark || p.id == frames) p];
      await tester.pumpWidget(wrap(Scaffold(
        body: Builder(
            builder: (ctx) => Center(
                child: ElevatedButton(
                    onPressed: () => showFillValuesDialog(ctx,
                        params: params,
                        latest: const {},
                        title: 'Вулик 1',
                        lesson: FillLesson(dateParamId: date, colorParamId: mark, beeFramesParamId: frames)),
                    child: const Text('open')))),
      )));
      await settle(tester);
      await tester.tap(find.text('open'));
      await settle(tester, 8);
      await snap(tester, 'fill_queen');
      final colors = find.byWidgetPredicate((w) =>
          w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('queen-color-'));
      await tester.tap(colors.at(2), warnIfMissed: false);
      await settle(tester, 8);
      await snap(tester, 'fill_frames');
    });

    testWidgets('$tag «Навчання»: пасічник пропонує урок', (tester) async {
      size = s;
      await phone(tester);
      await tester.runAsync(() => repo.setMeta('lesson_basics_done', '1'));
      await tester.pumpWidget(wrap(TutorialScreen(realRepo: repo, openSandbox: sandbox, offerApiaries: true)));
      await settle(tester, 10);
      await snap(tester, 'tutorial_offer');
    });

    testWidgets('$tag «Навчання»: пропозиція «Групи показників»', (tester) async {
      size = s;
      await phone(tester);
      await tester.pumpWidget(wrap(TutorialScreen(realRepo: repo, openSandbox: sandbox, offer: 'params')));
      await settle(tester, 10);
      await snap(tester, 'tutorial_offer_params');
    });

    testWidgets('$tag «Групи показників»: перетягування в «Загальне»', (tester) async {
      size = s;
      await phone(tester);
      await tester.runAsync(() => repo.setMeta('lesson_params',
          jsonEncode({'step': 9, 'data': {'param': 'Медові рамки', 'param_type': DataTypes.int_, 'param_unit': 'шт'}})));
      await openTutorial(tester);
      await openSectionWith(tester, 'Групи показників');
      await tester.ensureVisible(find.text('Групи показників').last);
      await tester.tap(find.text('Групи показників').last);
      await settle(tester);
      await tester.tap(find.text('Продовжити'));
      await settle(tester, 15);
      await snap(tester, 'drag_10_grab');
      final grip = find.descendant(
          of: find.widgetWithText(ParamRow, 'Медові рамки'), matching: find.byIcon(TablerIcons.grip_vertical));
      final g = await tester.startGesture(tester.getCenter(grip));
      await tester.pump();
      await g.moveBy(const Offset(0, 12));
      await settle(tester, 3);
      await snap(tester, 'drag_11_folders');
      await g.moveTo(tester.getCenter(find.byKey(const ValueKey('drop-general'))));
      await tester.pump(const Duration(milliseconds: 400));
      await snap(tester, 'drag_11_hold');
      await g.up();
      await settle(tester, 8);
      await snap(tester, 'drag_13_done');
      await tester.tap(find.text('Далі'));
      await settle(tester, 8);
      await snap(tester, 'drag_14_off');
      await tester.tap(find.descendant(
          of: find.widgetWithText(ParamRow, 'Кількість відкритого розплоду'), matching: find.byType(Switch)));
      await settle(tester, 8);
      await snap(tester, 'drag_15_back');
      await tester.tap(find.byWidgetPredicate((w) => w is CircleIconButton && w.icon == 'back_arrow').first);
      await settle(tester, 12);
      await snap(tester, 'drag_16_card');
    });

    testWidgets('$tag чек: розпізнається, готово, не вийшло', (tester) async {
      size = s;
      await phone(tester);
      for (final bad in [false, true]) {
        final ocr = _SlowOcr();
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(wrap(FinAddScreen(repo: repo, imagePath: '/x.jpg', ocr: ocr)));
        await settle(tester, 6);
        final line = tester.getTopLeft(find.byType(Divider).first).dy;
        if (!bad) await snap(tester, 'chek_1_wait');
        if (bad) {
          ocr.done.completeError(StateError('boom'));
        } else {
          ocr.done.complete('Цукор білий 1кг\n2.000 х 45.50  91.00 А\nСироп 1л  3 x 80.00\nСУМА 331.00\n');
        }
        await settle(tester, 8);
        await snap(tester, bad ? 'chek_3_failed' : 'chek_2_done');
        // екран не стрибає: лінія під сумою - на тому ж місці в усіх трьох станах
        expect(tester.getTopLeft(find.byType(Divider).first).dy, closeTo(line, 1), reason: 'bad=$bad');
      }
    });

    testWidgets('$tag допомога: картка на головному й «?» у шапках', (tester) async {
      size = s;
      await phone(tester);
      AssistantSlot.shown.value = true; // найтісніше: у куті ще й помічник
      addTearDown(() => AssistantSlot.shown.value = false);
      await tester.runAsync(() => repo.setMeta('intro_done', '1'));
      final apiary = await tester.runAsync(() async => repo.getApiary(await repo.addApiary('Біля хати')));
      for (final (name, w) in <(String, Widget)>[
        ('help_1_home', HomeScreen(repo: repo, auth: FakeAuth(signedIn: true))),
        ('help_2_apiaries', ApiaryListScreen(repo: repo)),
        ('help_3_stock', StockScreen(repo: repo)),
        ('help_4_finance', FinanceScreen(repo: repo)),
        ('help_5_settings', SettingsScreen(repo: repo)),
        ('help_6_qr', QrGenerateScreen(repo: repo, apiary: apiary!)),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(wrap(w));
        await settle(tester, 8);
        await snap(tester, name);
        expect(tester.takeException(), isNull, reason: name);
      }
      // без ШІ-помічника в куті (модуль не доданий)
      AssistantSlot.shown.value = false;
      for (final (name, w) in <(String, Widget)>[
        ('help_7_finance_wide', FinanceScreen(repo: repo)),
        ('help_9_stats', FinStatsScreen(repo: repo)),
        ('help_8_fin_add', FinAddScreen(repo: repo)),
        ('help_10_receipt', QrScanScreen(receiptPick: true, onHiveCode: (_) {})),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(wrap(w));
        await settle(tester, 8);
        await snap(tester, name);
        expect(tester.takeException(), isNull, reason: name);
      }
    });

    testWidgets('$tag «Новий переказ»', (tester) async {
      size = s;
      await phone(tester);
      AssistantSlot.shown.value = false;
      Future<void> pick(String key, String name) async {
        await tester.tap(find.byKey(ValueKey(key)));
        await settle(tester, 8);
        await tester.tap(find.text(name).last);
        await settle(tester, 8);
      }

      await tester.runAsync(() async {
        await repo.defaultFinAccountId();
        await repo.addFinAccount('Головний', startBalance: 2947, color: 'green');
        await repo.addFinAccount('Побутові витрати', startBalance: 4237.15, color: 'honey');
        await repo.addFinAccount('Монобанк валютна картка', startBalance: 125300.5, currency: 'USD', color: 'blue');
      });
      await tester.runAsync(() async {
        await repo.addFinAccount('Резервні кошти', startBalance: 1594.2, color: 'nut', inTotal: false);
        await repo.addFinAccount('Євро безпека', startBalance: 100, currency: 'EUR', color: 'nut', inTotal: false);
        await repo.setMeta('fin_rates',
            '{"at":${DateTime.now().millisecondsSinceEpoch},"rates":{"EUR":47.98,"USD":42}}');
      });
      await tester.pumpWidget(wrap(FinAccountsScreen(repo: repo)));
      await settle(tester, 8);
      await tester.drag(find.byType(ListView).first, const Offset(0, -1500));
      await settle(tester, 4);
      await snap(tester, 'accounts_eye');
      expect(tester.takeException(), isNull);

      for (final (name, a, b) in const [
        ('transfer_1', 'Готівка', 'Головний'),
        ('transfer_3_usd', 'Головний', 'Монобанк валютна картка · USD'),
        ('transfer_2', 'Готівка', 'Побутові витрати'),
        ('transfer_4_hint', 'Готівка', 'Головний'),
      ]) {
        // остання - з разовою підказкою про голос над клавіатурою
        await tester.runAsync(() => name == 'transfer_4_hint'
            ? repo.db.delete('app_meta', where: 'key = ?', whereArgs: [VoiceInputHost.hintKey])
            : repo.setMeta(VoiceInputHost.hintKey, '1'));
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(wrap(FinTransferScreen(repo: repo)));
        await settle(tester, 8);
        if (name == 'transfer_1') await snap(tester, 'transfer_0_empty');

        await pick('fin-transfer-from', a);
        await pick('fin-transfer-to-account', b);
        await snap(tester, '${name}_nokb');
        expect(tester.takeException(), isNull, reason: name);
        await tester.tap(find.byKey(const ValueKey('fin-transfer-sum')));
        await keyboard(tester, true);
        await settle(tester, 8);
        await tester.enterText(find.byKey(const ValueKey('fin-transfer-sum')), '500');
        await settle(tester, 6);
        await snap(tester, name, kb: true);
        expect(tester.takeException(), isNull, reason: name);
        final left = tester
            .state<ScrollableState>(
                find.descendant(of: find.byType(SingleChildScrollView), matching: find.byType(Scrollable)).first)
            .position
            .maxScrollExtent;
        print('TRANSFER|$tag|$name|не вміщується: ${left.toStringAsFixed(0)}');
        await keyboard(tester, false);
      }
    });

    testWidgets('$tag категорії', (tester) async {
      size = s;
      await phone(tester);
      AssistantSlot.shown.value = false;
      await tester.runAsync(() async {
        for (final (n, i, c) in const [
          ('Інші інвестиції', 'bank', 'terra'),
          ('Продукти харчування', 'cart', 'green'),
          ('Логістика', 'car', 'honey'),
          ('Побутові витрати', 'other', 'nut'),
        ]) {
          final id = await repo.addFinCategory(n, kFinExpense, icon: i, color: c, sortOrder: -1);
          if (n == 'Інші інвестиції') continue;
          for (var k = 0; k < (n == 'Логістика' ? 3 : 2); k++) {
            await repo.addFinOp(kind: kFinExpense, categoryId: id, amount: 10, date: DateTime.now());
          }
        }
      });
      final cats = (await tester.runAsync(() => repo.listFinCategories(kind: kFinExpense)))!;
      final often = (await tester.runAsync(repo.oftenFinCategories))!;
      for (final (name, w) in [
        ('cats_pick', FinPickCategoryScreen(categories: cats, selected: cats[1].id, often: often)),
        ('cats_manage', FinCategoriesScreen(repo: repo)),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(wrap(w));
        await settle(tester, 8);
        await snap(tester, name);
        expect(tester.takeException(), isNull, reason: name);
      }
    });

    testWidgets('$tag «Операції»: виписка, фільтр, пошук', (tester) async {
      size = s;
      await phone(tester);
      await tester.runAsync(() async {
        await repo.db.delete('fin_ops');
        final now = DateTime.now();
        final cash = await repo.addFinAccount('Гаманець');
        final card = await repo.addFinAccount('Картка', icon: 'card', color: 'olive');
        Future<void> op(String kind, String name, String icon, String color, String acc, double sum, int ago, [String? n]) async =>
            repo.addFinOp(
                kind: kind,
                categoryId: await repo.addFinCategory(name, kind, icon: icon, color: color),
                accountId: acc,
                amount: sum,
                date: DateTime(now.year, now.month, now.day - ago),
                comment: n);
        await op(kFinExpense, 'Продукти харчування', 'feed', 'sky', card, 430, 0, 'молоко, хліб');
        await op(kFinExpense, 'Логістика', 'train', 'olive', cash, 100, 0);
        await op(kFinIncome, 'Продаж пилку', 'drop', 'honey', cash, 12750.5, 1, '5 банок');
        await op(kFinExpense, 'Мобільний', 'phone', 'olive', card, 200, 1);
        await op(kFinExpense, 'Побутові витрати', 'repair', 'terra', card, 640, 2);
      });
      finSessionSel.setCustom(DateTime.now().subtract(const Duration(days: 6)), DateTime.now());
      addTearDown(finSessionReset);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(wrap(FinHistoryScreen.thisMonth(repo: repo)));
      await settle(tester, 8);
      await snap(tester, 'ops_1');
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await settle(tester, 2);
        await tester.tap(f);
        await settle(tester, 8);
      }

      await tap(find.byKey(const ValueKey('ops-period')));
      await snap(tester, 'ops_2_period');
      await tester.tapAt(const Offset(100, 20)); // повз вікно - закрити
      await settle(tester, 8);
      await tap(find.byKey(const ValueKey('ops-filter-account')));
      await snap(tester, 'ops_3_account');
      await tap(find.widgetWithText(FinCategoryRow, 'Картка').last);
      await snap(tester, 'ops_4_filtered');
      await tap(find.byKey(const ValueKey('ops-filter-category')));
      await snap(tester, 'ops_5_category');
      await tester.scrollUntilVisible(find.widgetWithText(FinCategoryRow, 'Продукти харчування'), 150,
          scrollable: find.byType(Scrollable).last);
      await tap(find.widgetWithText(FinCategoryRow, 'Продукти харчування').last);
      await snap(tester, 'ops_6_both');
      await tester.tap(find.byKey(const ValueKey('ops-search')));
      await keyboard(tester, true);
      await settle(tester, 8);
      await tester.enterText(find.byKey(const ValueKey('ops-search-field')), 'про');
      await settle(tester, 8);
      await snap(tester, 'ops_7_search', kb: true);
      expect(tester.takeException(), isNull);
      await keyboard(tester, false);
    });

    testWidgets('$tag жовтий «+»: порожні й повні списки', (tester) async {
      size = s;
      await phone(tester);
      Future<void> shot(String name, Widget w) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(wrap(w));
        await settle(tester, 8);
        final list = find.byType(Scrollable);
        if (name.endsWith('_end') && list.evaluate().isNotEmpty) {
          await tester.drag(list.first, const Offset(0, -3000));
          await settle(tester, 4);
        }
        await snap(tester, name);
        expect(find.byType(AddFab), findsOneWidget, reason: name);
        expect(tester.takeException(), isNull, reason: name);
      }

      await shot('plus_1_apiaries_empty', ApiaryListScreen(repo: repo));
      await shot('plus_2_stock_empty', StockScreen(repo: repo));
      await shot('plus_3_basics', ApiaryListScreen(repo: repo, tutorial: true));
      await tester.runAsync(() async {
        for (var i = 1; i <= 6; i++) {
          await repo.addApiary('Пасіка $i');
          await repo.addStockItem('Позиція $i', 'шт');
          await repo.addTemplate('Шаблон $i', 2, 2, {for (var x = 0; x < 2; x++) '$x,0': 'Вулик'});
        }
      });
      await shot('plus_4_apiaries_end', ApiaryListScreen(repo: repo));
      await shot('plus_5_stock_end', StockScreen(repo: repo));
      // переоблік: ті самі значки вигляду в шапці, окремого ряду кнопок немає
      for (final list in [false, true]) {
        await tester.runAsync(() => repo.setMeta('stock_view', list ? 'list' : 'tiles'));
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(wrap(StockScreen(repo: repo)));
        await settle(tester, 8);
        await tester.tap(find.text('Переоблік'));
        await settle(tester, 6);
        await snap(tester, 'inv_${list ? 'list' : 'tiles'}');
        expect(tester.takeException(), isNull);
      }
      await shot('plus_6_templates_end', SettingsScreen(repo: repo, part: SettingsPart.templates));
    });

    testWidgets('$tag головний і меню, системний шрифт 1,4', (tester) async {
      size = s;
      await phone(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      AssistantSlot.shown.value = false;
      await tester.pumpWidget(wrap(HomeScreen(repo: repo, auth: FakeAuth(signedIn: true))));
      await settle(tester, 8);
      AssistantSlot.shown.value = true;
      await settle(tester, 4);
      await snap(tester, 'home_sys14');
      // усі вітання (uk і en) - не більше двох рядків; ширина - як у панелі головного
      final greets = [
        for (final lang in ['uk', 'en'])
          ...() {
            L10n.use(lang);
            return [tr.greetNight, tr.greetMorning, tr.greetDay, tr.greetEvening];
          }(),
      ];
      L10n.use('uk');
      await tester.pumpWidget(wrap(Scaffold(
          body: Padding(
              padding: const EdgeInsets.fromLTRB(32, 40, 32, 0),
              child: ListView(children: [
                for (final g in greets) ...[HomeBanner(text: g, onSettings: () {}), const SizedBox(height: 10)],
              ])))));
      await settle(tester, 3);
      await snap(tester, 'home_greets');
      for (final e in find.descendant(of: find.byType(HomeBanner), matching: find.byType(RichText)).evaluate()) {
        final r = e.renderObject;
        if (r is! RenderParagraph || r.text.toPlainText().length < 5) continue;
        final n = r.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: r.text.toPlainText().length))
            .map((b) => b.top.round()).toSet().length;
        expect(n, lessThanOrEqualTo(2), reason: r.text.toPlainText());
      }
      AssistantSlot.shown.value = false;
      await tester.pumpWidget(wrap(FinanceScreen(repo: repo)));
      await settle(tester, 8);
      await tester.tap(find.byIcon(TablerIcons.menu_2).first);
      await settle(tester, 8);
      await snap(tester, 'menu_sys14');
    });

    testWidgets('$tag урок «Налаштування»: ободок по обрису, календар', (tester) async {
      size = s;
      await phone(tester);
      await openTutorial(tester);
      // «Налаштування» - і назва розділу «Навчання», і назва уроку: спершу розгорнути розділ
      final header = find.descendant(
          of: find.byKey(const ValueKey('lessons-section-settings')), matching: find.byType(InkWell));
      await tester.scrollUntilVisible(find.byKey(const ValueKey('lessons-section-settings')), 120,
          scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(header.first);
      await settle(tester, 2);
      await tester.tap(header.first);
      await settle(tester, 2);
      await tester.ensureVisible(find.text('Налаштування').last);
      await tester.tap(find.text('Налаштування').last);
      await settle(tester, 12);
      Finder target(String n) => find.byWidgetPredicate((w) => w is TourTarget && w.name == n);
      await snap(tester, 'set_0_menu');
      await tester.tap(target('apiaries-menu'));
      await settle(tester, 8);
      await snap(tester, 'set_1_settings');
      await tester.tap(target('nav-settings-row'));
      await settle(tester, 8);
      await snap(tester, 'set_2_general');
      await tester.tap(target('nav-set-look'));
      await settle(tester, 10);
      await snap(tester, 'set_3_language');
      await nextGuided(tester);
      await snap(tester, 'set_4_start');
      await nextGuided(tester);
      await snap(tester, 'set_5_notif');
      await tester.tap(target('settings-notifications'));
      await settle(tester, 8);
      await snap(tester, 'set_6_enable');
      await tester.tap(find.byKey(const ValueKey('notif-enabled')));
      await settle(tester, 8);
      await snap(tester, 'set_7_morning');
      await nextGuided(tester);
      await snap(tester, 'set_8_repeat');
      await nextGuided(tester);
      await snap(tester, 'set_9_days');
      await nextGuided(tester);
      await snap(tester, 'set_10_cal');
      for (final m in ['w52', 'w22', 'custom']) {
        // невисокий екран: режими прокручено за верх списку
        if (find.byKey(ValueKey('notif-mode-$m')).evaluate().isEmpty) continue;
        await tester.tap(find.byKey(ValueKey('notif-mode-$m')), warnIfMissed: false);
        await settle(tester, 4);
        await snap(tester, 'set_10_cal_$m');
      }
      await nextGuided(tester);
      await snap(tester, 'set_11_own');
      await nextGuided(tester);
      await snap(tester, 'set_12_save');
    });

    testWidgets('$tag урок «Статистика»: усі кроки й пропозиція', (tester) async {
      size = s;
      await phone(tester);
      await tester.pumpWidget(wrap(TutorialScreen(realRepo: repo, offer: 'stats')));
      await settle(tester, 12);
      await snap(tester, 'stats_offer');
      await openTutorial(tester);
      await openSectionWith(tester, 'Статистика');
      await tester.ensureVisible(find.text('Статистика').last);
      await tester.tap(find.text('Статистика').last);
      await settle(tester, 12);
      for (var i = 0; i < 11; i++) {
        final host = tester.state<GuideHostState>(find.byType(GuideHost));
        expect(host.step, i);
        final step = host.current;
        await snap(tester, 'stats_${i.toString().padLeft(2, '0')}');
        if (step.done) break;
        if (step.tap) {
          await tester.tap(find.byWidgetPredicate((w) => w is TourTarget && w.name == step.target).last);
        } else {
          await nextGuided(tester);
        }
        await settle(tester, 12);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('$tag урок «Фінанси»: усі кроки', (tester) async {
      size = s;
      await phone(tester);
      await openTutorial(tester);
      await openSectionWith(tester, 'Фінанси');
      await tester.ensureVisible(find.text('Фінанси').last);
      await tester.tap(find.text('Фінанси').last);
      await settle(tester, 12);
      Finder target(String n) => find.byWidgetPredicate((w) => w is TourTarget && w.name == n);
      const fields = {
        3: ('fin-account-name', 'Картка'),
        4: ('fin-account-sum', '1000'),
        9: ('fin-category-name', 'Вощина'),
        14: ('fin-sum', '2000'),
        20: ('fin-sum', '500'),
      };
      for (var i = 0; i < 27; i++) {
        final host = tester.state<GuideHostState>(find.byType(GuideHost));
        expect(host.step, i);
        final step = host.current;
        await snap(tester, 'fin_${i.toString().padLeft(2, '0')}');
        if (step.done) break;
        final f = fields[i];
        if (f != null) {
          final field = find.byKey(ValueKey(f.$1));
          await tester.tap(field);
          tester.view.viewInsets = FakeViewPadding(bottom: kbHeight * tester.view.devicePixelRatio);
          await settle(tester, 8); // форма плавно стала на місце
          await snap(tester, 'fin_${i.toString().padLeft(2, '0')}_kb', kb: true);
          await tester.enterText(field, f.$2);
          tester.view.resetViewInsets();
          await settle(tester, 6);
        } else if (step.free) {
          await tester.tap(find.descendant(of: target(step.target!), matching: find.byType(PillButton)).last);
        } else if (step.tap) {
          await tester.tap(target(step.target!).last);
        } else {
          await nextGuided(tester);
        }
        await settle(tester, 10);
      }
    });

    testWidgets('$tag «Склад»: нова номенклатура і списання', (tester) async {
      size = s;
      await phone(tester);
      await openTutorial(tester);
      await openSectionWith(tester, 'Склад');
      await tester.scrollUntilVisible(find.text('Склад').last, 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Склад').last);
      await settle(tester, 12);
      for (var i = 0; i < 6 && find.textContaining('Купив щось нове').evaluate().isEmpty; i++) {
        await nextGuided(tester);
      }
      await tester.tap(find.byTooltip('Додати номенклатуру'));
      await settle(tester, 8);
      await snap(tester, 'stock_name');
      await keyboard(tester, true, field: find.byType(TextField).first);
      await snap(tester, 'stock_name_kb', kb: true);
      VoiceInputHost.debugSpeech.value = 'Корпус триста перший з двома нижніми рамками і запасною маткою'; // довге - у два рядки
      await settle(tester, 3);
      await snap(tester, 'stock_name_listen_long', kb: true);
      VoiceInputHost.debugSpeech.value = null;
      await settle(tester, 3);
      await tester.enterText(find.byType(TextField).first, 'Корпус 300-й');
      await keyboard(tester, false);
      await settle(tester, 6); // список плавно став на місце - тоді й торкатися
      await snap(tester, 'stock_unit');
      await tester.tap(find.text('шт').last);
      await settle(tester);
      await snap(tester, 'stock_save');
      await tester.tap(find.text('Зберегти').last);
      await settle(tester, 8);
      await nextGuided(tester);
      await tester.tap(find.text('Списати').first);
      await settle(tester, 8);
      await snap(tester, 'stock_writeoff');
      await keyboard(tester, true, field: find.byType(TextField).first);
      await snap(tester, 'stock_writeoff_kb', kb: true);
      await tester.enterText(find.byType(TextField).first, '1');
      await settle(tester);
      await keyboard(tester, false);
      await snap(tester, 'stock_writeoff_wrong');
      await tester.enterText(find.byType(TextField).first, '5');
      await settle(tester);
      await snap(tester, 'stock_writeoff_done');
      await tester.tap(find.text('Списати').last);
      await settle(tester, 8);
      await nextGuided(tester);
      await tester.tap(find.text('Прихід').first);
      await settle(tester, 8);
      await snap(tester, 'stock_receive');
    });

    testWidgets('$tag голос: моделі ще немає', (tester) async {
      size = s;
      await phone(tester);
      VoiceInput.instance.debugModel = false;
      addTearDown(() => VoiceInput.instance.debugModel = null);
      await tester.pumpWidget(wrap(const Scaffold(
          body: SafeArea(
              child: Padding(
                  padding: EdgeInsets.all(16),
                  child: TextField(decoration: InputDecoration(labelText: 'Коментар')))))));
      await settle(tester);
      await keyboard(tester, true, field: find.byType(TextField).first);
      await snap(tester, 'voice_first_hint', kb: true);
      await tester.tap(find.byKey(const ValueKey('voice-mic')));
      await settle(tester, 4);
      await snap(tester, 'voice_offer', kb: true);
    });

    testWidgets('$tag «Налаштувати огляд» (Базові поняття)', (tester) async {
      size = s;
      await phone(tester);
      await tester.runAsync(() => repo.addApiary('Пасіка 1'));
      final a = (await tester.runAsync(() => repo.listApiaries()))!.first;
      AppTextScale.lessons.value = 1; // урок - найбільший шрифт
      await tester.pumpWidget(wrap(Scaffold(
        body: Builder(
            builder: (ctx) => Center(
                child: ElevatedButton(
                    onPressed: () => editApiarySettings(ctx, repo, a, lesson: true), child: const Text('open')))),
      )));
      await settle(tester);
      await tester.tap(find.text('open'));
      await settle(tester, 8);
      await snap(tester, 'round_days');
      await keyboard(tester, true, field: find.byKey(const ValueKey('round-days-field')));
      await snap(tester, 'round_days_kb', kb: true);
      VoiceInputHost.debugSpeech.value = ''; // слухає, ще нічого не сказано
      await settle(tester, 3);
      await snap(tester, 'round_days_listen', kb: true);
      VoiceInputHost.debugSpeech.value = 'сім';
      await settle(tester, 3);
      await snap(tester, 'round_days_listen_text', kb: true);
      VoiceInputHost.debugSpeech.value = null;
      await settle(tester, 3);
      await tester.enterText(find.byKey(const ValueKey('round-days-field')), '7');
      await settle(tester, 3);
      await snap(tester, 'round_days_typed_kb', kb: true);
      // поки клавіатура закриває кнопки, про «Зберегти» картка не каже
      expect(find.textContaining('Натисни «Зберегти»'), findsNothing);
      await tester.pump(const Duration(seconds: 3)); // дописав - клавіатура ховається сама
      expect(FocusManager.instance.primaryFocus?.context?.widget is EditableText, isFalse);
      await keyboard(tester, false);
      await snap(tester, 'round_save');
    });
  }
}

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  ByteData bytes(File f) => ByteData.sublistView(f.readAsBytesSync());
  if (root != null) {
    final dir = Directory('$root/bin/cache/artifacts/material_fonts');
    if (dir.existsSync()) {
      final roboto = FontLoader('Roboto');
      for (final f in dir.listSync().whereType<File>()) {
        final n = f.uri.pathSegments.last;
        if (n.startsWith('Roboto-') && n.endsWith('.ttf') && !n.contains('Italic') && !n.contains('Condensed')) {
          roboto.addFont(Future.value(bytes(f)));
        }
      }
      await roboto.load();
      final mi = File('${dir.path}/MaterialIcons-Regular.otf');
      if (mi.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(bytes(mi)))).load();
    }
  }
  final home = Platform.environment['HOME'] ?? '';
  final caches = [Platform.environment['PUB_CACHE'], '$home/.pub-cache'].whereType<String>();
  for (final pc in caches) {
    final dir = Directory('$pc/hosted/pub.dev');
    if (!dir.existsSync()) continue;
    for (final d in dir.listSync().whereType<Directory>()) {
      if (!d.path.contains('flutter_tabler_icons-')) continue;
      final f = File('${d.path}/assets/fonts/tabler-icons.ttf');
      if (f.existsSync()) {
        await (FontLoader('packages/flutter_tabler_icons/tabler-icons')..addFont(Future.value(bytes(f)))).load();
        return;
      }
    }
  }
}
