import 'dart:async';
import 'package:apiary/data/database.dart';
import 'package:apiary/ui/nav_drawer.dart';
import 'package:apiary/ui/settings_part.dart';
import 'package:apiary/data/models.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/data/sharing.dart';
import 'package:apiary/data/notes.dart';
import 'package:apiary/l10n/l10n.dart';
import 'package:apiary/services/invite_link.dart';
import 'package:apiary/services/sharing.dart';
import 'package:apiary/logic/cell_value.dart';
import 'package:apiary/logic/hive_objects.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/main.dart';
import 'package:apiary/screens/settings_main_tab.dart';
import 'package:apiary/screens/apiary_list_screen.dart';
import 'package:apiary/screens/feedback_screen.dart';
import 'package:apiary/screens/home_screen.dart';
import 'package:apiary/services/auth.dart';
import 'package:apiary/services/reminders.dart';
import 'package:apiary/screens/history_hub_screen.dart';
import 'package:apiary/screens/stock_screen.dart';
import 'package:apiary/services/feedback.dart';
import 'package:apiary/screens/history_screen.dart';
import 'package:apiary/screens/map_screen.dart';
import 'package:apiary/screens/parameters_screen.dart';
import 'package:apiary/screens/qr_generate_screen.dart';
import 'package:apiary/services/qr_labels.dart';
import 'package:apiary/screens/template_editor_screen.dart';
import 'package:apiary/screens/templates_screen.dart';
import 'package:apiary/tutorial/auto_lessons.dart' show basicsPercent;
import 'package:apiary/ui/app_drawer.dart';
import 'package:apiary/ui/fill_values_dialog.dart';
import 'package:apiary/screens/whats_new_screen.dart';
import 'package:apiary/ui/characteristics_panel.dart';
import 'package:apiary/ui/common.dart';
import 'package:apiary/ui/grid_view.dart';
import 'package:apiary/ui/menu_pill.dart';
import 'package:apiary/ui/mode_toggle.dart';
import 'package:apiary/ui/theme.dart';
import 'dart:io';

import 'package:apiary/ui/text_scale.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/fake_sharing_server.dart';
import 'fake_auth.dart';

/// Димові тести: кожен екран будується без винятків розкладки.
void main() {
  late Repository repo;
  late String apiaryId;
  late String groupId;
  late String templateId;
  late String paramId;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load(); // SVG-іконки з assets/icons
    // підказки першого запуску й «Що нового» мають свої тести (вмикаються там)
    WhatsNewScreen.enabled = false;
    HomeScreen.autoIntro = false; // перший вхід - свій тест
    ApiaryApp.listenLinks = false; // плагіна посилань у тесті немає
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }
  /// Увесь застосунок у вікні як у телефона (головний екран з усіма
  /// кнопками вміщується без прокрутки).
  Future<void> pumpApp(WidgetTester tester, Widget app) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app);
  }

  /// Меню ☰ карти чи списку.
  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byType(MenuPill).first);
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Меню уже відкрите: «QR-код» → [action] (Сканувати / Генерувати / Прив'язати).
  Future<void> qrMenu(WidgetTester tester, String action) async {
    final drawer = find.byType(Drawer);
    await tester.tap(find.descendant(of: drawer, matching: find.text('QR-код')));
    await settle(tester);
    // «QR-код» розкривається в меню: дії - підпунктами
    final item = find.descendant(of: drawer, matching: find.text(action));
    await tester.ensureVisible(item);
    await settle(tester);
    await tester.tap(item);
    await settle(tester);
  }

  setUp(() async {
    final db = await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
    repo = Repository(db);
    await repo.init();
    apiaryId = await repo.addApiary('Тестова пасіка');
    groupId = await repo.addGroup(
        apiaryId, {'0,0': 'hive', '1,0': 'hive', '0,1': 'obstacle:trees'}, 0, 0,
        groupLabel: 'Лежак 1');
    templateId = await repo.addTemplate('Лежак', 2, 2, {'0,0': 'hive', '1,0': 'hive', '0,1': 'obstacle:trees'});
    paramId = await repo.addParameter('Вага', unit: 'кг', dataType: DataTypes.float_);
    await repo.addParameterRecord(paramId, '12', EntityRef.group(groupId));
  });

  tearDown(() async {
    HomeScreen.signedInMail = null;
    // знайомство ставить найбільший шрифт насовсім - наступному тесту звичайний
    AppTextScale.value.value = AppTextScale.levels.first;
    AppTextScale.endIntro();
    AppTextScale.lessons.value = 0; // урок (найбільший шрифт) не переходить у наступний тест
    await repo.db.close();
  });

  Widget wrap(Widget child) => MaterialApp(theme: buildAppTheme(), home: child);

  testWidgets('склад: додати номенклатуру, прихід і списання', (tester) async {
    await tester.pumpWidget(wrap(StockScreen(repo: repo)));
    await settle(tester);
    expect(find.text('Прихід і списання'), findsWidgets);
    expect(find.textContaining('Ще немає жодної номенклатури'), findsOneWidget);

    await tester.tap(find.byTooltip('Додати номенклатуру'));
    await settle(tester);
    // без назви не зберігається
    await tester.tap(find.text('Зберегти'));
    await settle(tester);
    expect(find.text('Вкажи назву'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Цукор');
    await tester.tap(find.text('кг'));
    await settle(tester);
    await tester.tap(find.text('Зберегти'));
    await settle(tester);
    expect(find.text('Цукор'), findsOneWidget);
    expect(find.text('-'), findsOneWidget);

    // поки приходу не було — «Списати» вимкнено
    expect(tester.widget<PillButton>(find.widgetWithText(PillButton, 'Списати')).onPressed, isNull);
    // прихід: жодного «перезаписати» — лише кількість
    await tester.tap(find.widgetWithText(PillButton, 'Прихід').last);
    await settle(tester);
    expect(find.text('Прихід: Цукор'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '5');
    await tester.enterText(find.byType(TextField).at(1), '150');
    await tester.pump();
    expect(find.text('Ціна за одиницю: 30 грн/кг'), findsOneWidget);
    await tester.tap(find.text('Зберегти'));
    await settle(tester);
    expect(find.text('5 кг'), findsOneWidget);
    await tester.tap(find.widgetWithText(PillButton, 'Прихід').last);
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, '2,5');
    await tester.tap(find.text('Зберегти'));
    await settle(tester);
    // вартість необов'язкова - без неї 0 грн
    expect(find.text('Вкажіть загальну вартість приходу'), findsNothing);
    expect(find.text('7,5 кг'), findsOneWidget);

    // списання: не більше залишку; поля — дата, кількість, коментар
    await tester.tap(find.widgetWithText(PillButton, 'Списати'));
    await settle(tester);
    expect(find.text('Списання: Цукор'), findsOneWidget);
    expect(find.text('Кількість, кг'), findsOneWidget);
    expect(find.textContaining('Загальна вартість'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '10');
    await tester.tap(find.widgetWithText(PillButton, 'Списати').last);
    await settle(tester);
    expect(find.text('Можна списати не більше 7,5 кг'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '2');
    await tester.tap(find.widgetWithText(PillButton, 'Списати').last);
    await settle(tester);
    expect(find.text('5,5 кг'), findsOneWidget);

    // переоблік: фактично 5 → нестача 0,5
    await tester.tap(find.widgetWithText(PillButton, 'Переоблік'));
    await settle(tester);
    await tester.tap(find.widgetWithText(PillButton, 'Перерахувати'));
    await settle(tester);
    expect(find.text('За обліком: 5,5 кг'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '5');
    await tester.tap(find.text('Зберегти'));
    await settle(tester);
    expect(find.text('5 кг'), findsOneWidget);
    final moves = await repo.stockMoves((await repo.listStockItems()).single.id);
    expect(moves.last['kind'], 'inv');
    expect(moves.last['amount'], -0.5);
  });

  testWidgets('історія: вкладки «Характеристики» і «Склад», записи складу', (tester) async {
    final id = await repo.addStockItem('Цукор', 'кг');
    await repo.receiveStock(id, 5, total: 150);
    await repo.receiveStock(id, 2, total: 60);
    await repo.writeOffStock(id, 3, comment: 'підгодівля');
    final params = await repo.listParameters();
    await tester.pumpWidget(wrap(HistoryHubScreen(repo: repo)));
    await settle(tester);
    expect(find.text(params.first.nameWithUnit), findsOneWidget);

    await tester.tap(find.text('Склад'));
    await settle(tester);
    expect(find.text('Залишок: 4 кг'), findsOneWidget);
    await tester.tap(find.text('Цукор'));
    await settle(tester);
    expect(find.text('Історія: Цукор'), findsOneWidget);
    expect(find.text('Прихід'), findsNWidgets(2));
    expect(find.text('+2 кг'), findsOneWidget);
    expect(find.text('Списано'), findsOneWidget);
    expect(find.text('−3 кг'), findsOneWidget);
    expect(find.text('стало: 4 кг'), findsOneWidget);
    expect(find.textContaining('60 грн · 30 грн/кг'), findsOneWidget);

    // скасувати помилкове списання (найновіший запис — перший)
    await tester.tap(find.byTooltip('Скасувати запис').first);
    await settle(tester);
    await tester.tap(find.widgetWithText(PillButton, 'Скасувати запис'));
    await settle(tester);
    expect(find.text('Скасування запису'), findsOneWidget);
    expect(find.text('стало: 7 кг'), findsNWidgets(2)); // скасування і другий прихід
    expect(find.textContaining('скасовано'), findsOneWidget);
    expect((await repo.getStockItem(id))!.quantity, 7);
  });

  testWidgets('вхід не налаштовано в збірці - одразу головний екран', (tester) async {
    await pumpApp(tester, ApiaryApp(repo: repo, auth: FakeAuth(configured: false)));
    await settle(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Увійти через Google'), findsNothing);
    expect(find.text('Вийти'), findsNothing);
  });

  testWidgets('вже увійшов - одразу головний екран, без заставки', (tester) async {
    await pumpApp(tester, ApiaryApp(repo: repo, auth: FakeAuth(signedIn: true)));
    await settle(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Увійти через Google'), findsNothing);
  });

  testWidgets('вхід скасовано - лишаємось на заставці без помилки; збій - пояснення', (tester) async {
    final auth = FakeAuth(fail: const SignInCancelled());
    await pumpApp(tester, ApiaryApp(repo: repo, auth: auth));
    await settle(tester);
    await tester.tap(find.text('Увійти через Google'));
    await settle(tester);
    expect(find.byType(HomeScreen), findsNothing);
    expect(find.textContaining('Не вдалося'), findsNothing);
    auth.fail = const SocketException('offline');
    await tester.tap(find.text('Увійти через Google'));
    await settle(tester);
    expect(find.textContaining('Не вдалося увійти'), findsOneWidget);
  });

  testWidgets('натискання на нагадування відкриває карту пасіки з вуликами для обходу', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final hive = (await tester.runAsync(() => repo.listElements(apiaryId)))!
        .firstWhere((e) => e.isHive);
    await tester.runAsync(() async {
      final period = (await repo.baseParameterId('hive', 'visit_period'))!;
      final start = (await repo.baseParameterId('hive', 'visit_start'))!;
      await repo.addParameterRecord(period, '7', EntityRef.group(groupId));
      await repo.addParameterRecord(start, '01.01.2020', EntityRef.group(groupId));
    });
    await pumpApp(tester, ApiaryApp(repo: repo, auth: FakeAuth(signedIn: true)));
    await settle(tester);
    ReminderService.instance.openHiveRequest.value = hive.id;
    for (var i = 0; i < 4; i++) {
      await settle(tester);
    }
    expect(ReminderService.instance.openHiveRequest.value, isNull);
    expect(find.byType(MapScreen), findsOneWidget);
    expect(find.text('Заповнити параметри'), findsNothing); // форма - лише після скану
    expect(find.text('Оглянути: 1 вулик (червоні)'), findsNothing); // сірої підказки немає
    expect(find.text('Сканувати'), findsNothing); // напису під квадратом немає
    expect(find.byKey(const ValueKey('map-scan-hive')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('нагадування без входу - нічого не відкриває', (tester) async {
    final hive = (await tester.runAsync(() => repo.listElements(apiaryId)))!
        .firstWhere((e) => e.isHive);
    await pumpApp(tester, ApiaryApp(repo: repo, auth: FakeAuth()));
    await settle(tester);
    ReminderService.instance.openHiveRequest.value = hive.id;
    await settle(tester);
    expect(find.byType(MapScreen), findsNothing);
    expect(find.text('Увійти через Google'), findsOneWidget);
  });

  testWidgets('гість після перезапуску - одразу головний екран', (tester) async {
    final auth = FakeAuth()..fail = null;
    await auth.continueAsGuest();
    await pumpApp(tester, ApiaryApp(repo: repo, auth: auth));
    await settle(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Продовжити без входу'), findsNothing);
  });

  testWidgets('карта: довгий дотик до вулика - одразу редагування й перетягування', (tester) async {
    final a = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
    await tester.pumpWidget(wrap(MapScreen(repo: repo, apiary: a)));
    await settle(tester);
    final done = find.byKey(const ValueKey('tray-done'));
    expect(done, findsNothing);
    // вулик (0,0): камера по центру (1,0), клітинка 34
    final g = await tester.startGesture(tester.getCenter(find.byType(InfiniteGrid)) + const Offset(-17, -17));
    await tester.pump(const Duration(milliseconds: 700));
    expect(done, findsOneWidget); // «Змінити» відкрито, вулик уже в руці
    await g.moveBy(const Offset(0, 120));
    await tester.pump();
    await g.up();
    await settle(tester);
    // «назад» телефона - вийти з редагування, а не з карти
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(done, findsNothing);
    expect(find.byType(MapScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('карта: квадрат днів до обходу пасіки внизу праворуч - прочерк без періодичності, число з нею', (tester) async {
    final a = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
    await tester.pumpWidget(wrap(MapScreen(repo: repo, apiary: a)));
    await settle(tester);
    final sq = find.byKey(const ValueKey('map-round-days'));
    expect(sq, findsOneWidget);
    expect(find.descendant(of: sq, matching: find.text('–')), findsOneWidget);
    // квадрат унизу праворуч
    final r = tester.getRect(sq);
    final screen = tester.getRect(find.byType(InfiniteGrid));
    expect(r.right, greaterThan(screen.center.dx));
    expect(r.top, greaterThan(screen.center.dy));
    await tester.runAsync(() => repo.updateApiary(apiaryId, visitPeriod: (10,)));
    final b = (await tester.runAsync<Apiary?>(() => repo.getApiary(apiaryId)))!;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(wrap(MapScreen(repo: repo, apiary: b)));
    await settle(tester);
    expect(find.descendant(of: sq, matching: find.text('–')), findsNothing);
    expect(find.descendant(of: sq, matching: find.text('10')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('панель: «Оглянуто, змін немає» - дата огляду сьогодні', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final a = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
    final hive = (await tester.runAsync(() => repo.listElements(apiaryId)))!.firstWhere((e) => e.isHive);
    await tester.pumpWidget(wrap(MapScreen(repo: repo, apiary: a, focusElementId: hive.id)));
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    await tester.tap(find.text('Без змін'));
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    final visitId = (await tester.runAsync(() => repo.baseParameterId('hive', 'visit_start')))!;
    final latest = (await tester.runAsync(() => repo.latestParameterValues(EntityRef.group(groupId))))!;
    expect(latest[visitId], Repository.formatVisitDate(DateTime.now()));
  });

  testWidgets('форма: «Зберегти» в обході з карти - наступний вулик одразу з формою', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // другий вулик нижче лежака — наступний за порядком (зверху вниз)
    await tester.runAsync(() => repo.addGroup(apiaryId, {'0,0': 'hive'}, 0, -4, groupLabel: 'Вулик 2'));
    final a = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
    final hive = (await tester.runAsync(() => repo.listElements(apiaryId)))!
        .firstWhere((e) => e.isHive && e.groupId == groupId);
    await tester.pumpWidget(wrap(MapScreen(repo: repo, apiary: a, focusElementId: hive.id, openFill: true)));
    for (var i = 0; i < 4; i++) {
      await settle(tester);
    }
    expect(find.text('Заповнити параметри'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fill-save-inspection')));
    for (var i = 0; i < 5; i++) {
      await settle(tester);
    }
    // та сама форма — вже з даними наступного вулика (вікно не закривалось)
    expect(find.text('Заповнити параметри'), findsOneWidget);
    expect(find.byKey(const ValueKey('fill-form')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('fill-form')), matching: find.text('Вулик 2')),
        findsOneWidget);
    await tester.tap(find.byTooltip('Закрити'));
    await settle(tester);
    expect(find.text('Вулик 2'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('форма: в обході видно «… збережено», «Відмінити» повертає попередній вулик', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() => repo.addGroup(apiaryId, {'0,0': 'hive'}, 0, -4, groupLabel: 'Вулик 2'));
    final a = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
    final hive = (await tester.runAsync(() => repo.listElements(apiaryId)))!
        .firstWhere((e) => e.isHive && e.groupId == groupId);
    final today = Repository.formatVisitDate(DateTime.now());
    Future<bool> visited() async => (await tester.runAsync(() => repo.visitTargets()))!
        .any((t) => t.key == 'g:$groupId' && t.lastVisit == today);
    await tester.pumpWidget(wrap(MapScreen(repo: repo, apiary: a, focusElementId: hive.id, openFill: true)));
    for (var i = 0; i < 4; i++) {
      await settle(tester);
    }
    await tester.tap(find.byKey(const ValueKey('fill-save-inspection')));
    for (var i = 0; i < 5; i++) {
      await settle(tester);
    }
    expect(await visited(), isTrue);
    expect(find.byKey(const ValueKey('fill-notice')), findsOneWidget);
    expect(find.textContaining('збережено · оглянуто 1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fill-undo')));
    for (var i = 0; i < 5; i++) {
      await settle(tester);
    }
    // огляд відмінено: вулик знову не оглянутий, форма - знову на ньому
    expect(await visited(), isFalse);
    expect(find.byKey(const ValueKey('fill-notice')), findsNothing);
    expect(find.descendant(of: find.byKey(const ValueKey('fill-form')), matching: find.text('Вулик 2')),
        findsNothing);
    await tester.tap(find.byTooltip('Закрити'));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('меню: «Прив\'язати» - вибір вуликів без коду й сканер', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final a = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
    await tester.pumpWidget(wrap(MapScreen(repo: repo, apiary: a)));
    await settle(tester);
    await openMenu(tester);
    await qrMenu(tester, 'Прив\'язати');
    await tester.pump(const Duration(seconds: 1)); // меню закрилось
    // одразу карта з вибором: вулики без коду, нічого ще не обрано
    expect(find.byKey(const ValueKey('bind-bar')), findsOneWidget);
    expect(find.text('Без коду: 1 · обрано: 0'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bind-all')));
    await settle(tester);
    expect(find.text('Без коду: 1 · обрано: 1'), findsOneWidget);
    await tester.tap(find.text('Сканувати (1)'));
    await settle(tester);
    // сканер: назва вулика вгорі, прогрес
    expect(find.textContaining('Наліпка для:'), findsOneWidget);
    expect(find.byKey(const ValueKey('bind-progress')), findsOneWidget);
    // у тестах камери немає - код вводиться вручну
    await tester.tap(find.text('Ввести код вручну'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'https://pasika.example/h/1');
    await tester.tap(find.text('Зберегти'));
    for (var i = 0; i < 4; i++) {
      await settle(tester);
    }
    // єдиний вулик готовий - підсумок
    expect(find.textContaining('Прив\'язано наліпок: 1'), findsOneWidget);
    await tester.tap(find.text('Готово'));
    await settle(tester);
    expect(find.byKey(const ValueKey('bind-bar')), findsNothing);
    final found = await tester.runAsync(() => repo.findByQr('https://pasika.example/h/1'));
    expect(found?.element.groupId, groupId);
    expect(tester.takeException(), isNull);
  });

  testWidgets('«Прив\'язати»: пропустити, список і «Продовжити»', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() => repo.addGroup(apiaryId, {'0,0': 'hive'}, 0, -4, groupLabel: 'Вулик 2'));
    final a = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
    await tester.pumpWidget(wrap(MapScreen(repo: repo, apiary: a)));
    await settle(tester);
    await openMenu(tester);
    await qrMenu(tester, 'Прив\'язати');
    await tester.pump(const Duration(seconds: 1)); // меню закрилось
    expect(find.text('Без коду: 2 · обрано: 0'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bind-all')));
    await settle(tester);
    await tester.tap(find.text('Сканувати (2)'));
    await settle(tester);
    expect(find.text('0 з 2 · прив\'язано 0 · пропущено 0'), findsOneWidget);
    // «Пропустити» - наступний вулик
    await tester.tap(find.text('Пропустити'));
    await settle(tester);
    expect(find.text('1 з 2 · прив\'язано 0 · пропущено 1'), findsOneWidget);
    // «Список» лишає обидва (жоден не прив'язано), пропущений позначений
    await tester.tap(find.text('☰ Список'));
    await settle(tester);
    expect(find.text('пропущено'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('bind-search')), 'Вулик 2');
    await settle(tester);
    await tester.tap(find.textContaining('Вулик 2').last);
    await settle(tester);
    await tester.tap(find.text('Ввести код вручну'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'https://pasika.example/h/2');
    await tester.tap(find.text('Зберегти'));
    for (var i = 0; i < 4; i++) {
      await settle(tester);
    }
    // прив'язано один, один пропущений лишився: підсумок і «Продовжити»
    expect(find.textContaining('Лишилось: 1'), findsOneWidget);
    expect(find.text('Продовжити'), findsOneWidget);
    await tester.tap(find.text('Готово'));
    await settle(tester);
    expect(find.byKey(const ValueKey('bind-bar')), findsNothing);
    final found = await tester.runAsync(() => repo.findByQr('https://pasika.example/h/2'));
    expect(found, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('форма вулика: підгодівля списується зі складу', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final sugar = (await tester.runAsync(() async {
      final id = await repo.addStockItem('Цукор', 'кг');
      await repo.receiveStock(id, 5, total: 150);
      return id;
    }))!;
    final a = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
    final hive = (await tester.runAsync(() => repo.listElements(apiaryId)))!.firstWhere((e) => e.isHive);
    await tester.pumpWidget(wrap(MapScreen(repo: repo, apiary: a, focusElementId: hive.id, openFill: true)));
    for (var i = 0; i < 4; i++) {
      await settle(tester);
    }
    expect(find.text('Підгодівля зі складу'), findsOneWidget);
    await tester.tap(find.text('Не списувати'));
    await settle(tester);
    await tester.tap(find.text('Цукор (є 5 кг)').last);
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('feed-amount')), '2'); // рядок «Скільки, кг»
    // нотатка до огляду стає нотаткою вулика з міткою «Огляд»
    await tester.enterText(find.byKey(const ValueKey('fill-note')), 'Дали сироп');
    await tester.tap(find.byKey(const ValueKey('fill-save-inspection')));
    for (var i = 0; i < 4; i++) {
      await settle(tester);
    }
    final item = (await tester.runAsync(() => repo.getStockItem(sugar)))!;
    expect(item.quantity, 3);
    final moves = (await tester.runAsync(() => repo.stockMoves(sugar)))!;
    expect(moves.last['reason'], 'Підгодівля');
    final notes = (await tester.runAsync(() => repo.listHiveNotes(hive.entity)))!;
    expect(notes.single.text, 'Дали сироп');
    final labels = (await tester.runAsync(() => repo.listNoteLabels()))!;
    expect(labels.single.name, kInspectionNoteLabel);
    expect(notes.single.labelId, labels.single.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets('переоблік списком: записуються лише розбіжності', (tester) async {
    final (sugar, frames) = (await tester.runAsync(() async {
      final a = await repo.addStockItem('Цукор', 'кг');
      await repo.receiveStock(a, 5, total: 150);
      final b = await repo.addStockItem('Рамки', 'шт');
      await repo.receiveStock(b, 10, total: 300);
      return (a, b);
    }))!;
    await tester.pumpWidget(wrap(StockScreen(repo: repo, op: StockOp.inventory)));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('stock-view-list')));
    await settle(tester);
    expect(find.text('За обліком: 5 кг'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '5'), '4');
    await tester.tap(find.text('Зберегти переоблік'));
    await settle(tester);
    await settle(tester);
    expect((await tester.runAsync(() => repo.getStockItem(sugar)))!.quantity, 4);
    expect((await tester.runAsync(() => repo.getStockItem(frames)))!.quantity, 10);
    final moves = (await tester.runAsync(() => repo.stockMoves(frames)))!;
    expect(moves.where((m) => m['kind'] == 'inv'), isEmpty); // збіглось — без запису
  });

  testWidgets('нова номенклатура: одиниця перемикачем і з «⋯», мінімум кнопками', (tester) async {
    await tester.pumpWidget(wrap(StockScreen(repo: repo)));
    await settle(tester);
    await tester.tap(find.byTooltip('Додати номенклатуру'));
    await settle(tester);
    // у новій формі немає «Одразу прихід» і фото
    expect(find.textContaining('Одразу прихід'), findsNothing);
    expect(find.text('З галереї'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'Вощина'); // підпис «Назва» - над полем
    // «рамка» - за «⋯», вікном знизу
    await tester.tap(find.text('⋯'));
    await settle(tester);
    await tester.tap(find.text('рамка'));
    await settle(tester);
    expect(find.text('⋯'), findsNothing, reason: 'обрана одиниця - на місці «⋯»');
    // «+» форми (на екрані під нею - ще й жовтий «+»)
    await tester.tap(find.byIcon(TablerIcons.plus).last);
    await tester.tap(find.byIcon(TablerIcons.plus).last);
    await tester.tap(find.byIcon(TablerIcons.minus));
    await settle(tester);
    await tester.tap(find.text('Зберегти'));
    await settle(tester);
    await settle(tester);
    final item = (await tester.runAsync(() => repo.listStockItems()))!.firstWhere((i) => i.name == 'Вощина');
    expect(item.unit, 'рамка');
    expect(item.minQuantity, 1);
  });

  testWidgets('меню: розділи вище розкритого лишаються, нижчі - в «Інших функціях»', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(wrap(NavDrawer(repo: repo, current: NavSection.apiaries)));
    await settle(tester);
    await tester.tap(find.text('QR-код'));
    await settle(tester);
    for (final t in ['Мої пасіки', 'QR-код', 'Сканувати', 'Інші функції']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    for (final t in ['Склад', 'Фінанси', 'Історія', 'ШІ-помічник', 'Навчання', 'Налаштування', 'Зворотний зв\'язок']) {
      expect(find.text(t), findsNothing, reason: t); // «Історія» сховано зовсім
    }
    // під «Іншими функціями» переліку схованого немає
    expect(find.textContaining('Навчання'), findsNothing);
    await tester.tap(find.text('Інші функції'));
    await settle(tester);
    expect(find.text('Навчання'), findsOneWidget);
    expect(find.text('Сканувати'), findsNothing);
    // «Налаштування» - під «Навчанням»: усе вище лишається, ховається лише «Зворотний зв'язок»
    await tester.tap(find.text('Налаштування'));
    await settle(tester);
    expect(find.text('Загальне'), findsOneWidget);
    for (final t in ['Мої пасіки', 'QR-код', 'ШІ-помічник', 'Навчання']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.textContaining('Зворотний зв'), findsNothing); // сховано в «Інших функціях»
    expect(find.text('Інші функції'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('шаблони', (tester) async {
    await tester.pumpWidget(wrap(TemplatesScreen(repo: repo)));
    await settle(tester);
    expect(find.text('Лежак'), findsOneWidget);
    // плитка — мініатюра шматка карти з шаблоном
    expect(find.byType(SceneThumbnail), findsOneWidget);
    expect(find.text('2×2'), findsOneWidget);
    expect(find.byTooltip('Створити шаблон'), findsOneWidget);
    // кнопки «Змінити» й «Видалити» - під плиткою, а не на ній (стандарт плиток)
    final thumb = tester.getRect(find.byType(SceneThumbnail));
    for (final tip in ['Перейменувати', 'Видалити']) {
      expect(tester.getTopLeft(find.byTooltip(tip)).dy, greaterThanOrEqualTo(thumb.bottom - 1), reason: tip);
    }
    final t = (await tester.runAsync(() => repo.getTemplate(templateId)))!;
    expect(templateSceneCells(t).length, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('редактор шаблону', (tester) async {
    await tester.pumpWidget(wrap(TemplateEditorScreen(repo: repo, templateId: templateId)));
    await settle(tester);
    expect(find.text('Лежак'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('історія', (tester) async {
    final p = (await tester.runAsync(() => repo.getParameter(paramId)))!;
    await tester.pumpWidget(wrap(HistoryScreen(repo: repo, parameter: p)));
    await settle(tester);
    expect(find.text('12'), findsOneWidget);
  });

  testWidgets('довга назва пасіки не переповнює верхню панель карти', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final id = (await tester.runAsync(() => repo.addApiary('Дуже-дуже довга назва пасіки '
        'на схилі біля річки, де багато липи та гречки')))!;
    final a = (await tester.runAsync(() => repo.getApiary(id)))!;
    await tester.pumpWidget(wrap(MapScreen(repo: repo, apiary: a)));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('редактор шаблону: кнопки внизу - назад, додати, перемістити, зберегти', (tester) async {
    await tester.pumpWidget(wrap(TemplateEditorScreen(repo: repo)));
    await settle(tester);
    double x(String tip) => tester.getCenter(find.byTooltip(tip)).dx;
    expect(x('Скасувати'), lessThan(x('Додати')));
    expect(x('Додати'), lessThan(x('Переміщення')));
    expect(x('Переміщення'), lessThan(x('Зберегти')));
  });

  testWidgets('редактор шаблону: порожній шаблон не зберігається', (tester) async {
    await tester.pumpWidget(wrap(TemplateEditorScreen(repo: repo)));
    await settle(tester);
    await tester.tap(find.byTooltip('Зберегти'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Додай хоча б одну клітинку'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2)); // таймер попередження
    final list = (await tester.runAsync(() => repo.listTemplates()))!;
    expect(list.length, 1); // лише шаблон із setUp
  });

  testWidgets('тип для малювання: картка вуликів за замовчуванням, перешкоди - свайпом', (tester) async {
    Future<void> swiped() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50)); // картка догортається
      }
    }

    await tester.pumpWidget(wrap(TemplateEditorScreen(repo: repo)));
    await settle(tester);
    await tester.tap(find.byTooltip('Додати'));
    await settle(tester);
    expect(find.byTooltip('Стільник'), findsOneWidget);
    expect(find.byTooltip('Річка'), findsNothing);
    await tester.drag(find.byType(PageView), const Offset(-250, 0));
    await swiped();
    // на картці - перешкоди
    expect(find.byTooltip('Річка'), findsOneWidget);
    expect(find.byTooltip('Стільник'), findsNothing);
    // перемикач угорі теж гортає: назад до вуликів - «Стільник» малює вулик із цією іконкою
    await tester.tap(find.text('Вулики'));
    await swiped();
    await tester.tap(find.byTooltip('Стільник'));
    await settle(tester);
    expect(find.textContaining('Додаємо: Вулик - Стільник'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.byType(InfiniteGrid)));
    await settle(tester);
    await tester.tap(find.byTooltip('Зберегти'));
    await settle(tester);
    await tester.tap(find.widgetWithText(PillButton, 'Зберегти').last);
    await settle(tester);
    final t = (await tester.runAsync(() => repo.listTemplates()))!
        .singleWhere((t) => t.name == 'Новий шаблон');
    expect(CellValue.parse(t.cells.values.single).icon, 'hexagon');
    expect(tester.takeException(), isNull);
  });

  testWidgets('список пасік: «Змінити» → «Видалити» - з підтвердженням, одразу з бази', (tester) async {
    await pumpApp(tester, wrap(ApiaryListScreen(repo: repo, root: true)));
    await settle(tester);
    Future<void> ask() async {
      await tester.tap(find.text('Змінити'));
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Видалити'));
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Видалити пасіку?'), findsOneWidget);
    }

    // «Скасувати» в підтвердженні — пасіка лишається
    await ask();
    await tester.tap(find.text('Скасувати'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect((await tester.runAsync(() => repo.listApiaries()))!.length, 1);

    // підтвердили — пасіку видалено з бази одразу
    await ask();
    await tester.tap(find.widgetWithText(PillButton, 'Видалити'));
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    expect((await tester.runAsync(() => repo.listApiaries()))!, isEmpty);
    expect(find.textContaining('Ще немає жодної пасіки'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('«Оглянути»: спорожнене поле записує порожнє значення, «Скасувати» в календарі - нічого',
      (tester) async {
    const text = Parameter(id: 't', name: 'Нотатка');
    const date = Parameter(id: 'd', name: 'Дата огляду', dataType: DataTypes.date);
    const untouched = Parameter(id: 'u', name: 'Вага', dataType: DataTypes.text);
    FillResult? result;
    await tester.pumpWidget(wrap(Builder(
      builder: (ctx) => Center(
        child: ElevatedButton(
          onPressed: () async => result = await showFillValuesDialog(
            ctx,
            params: const [text, date, untouched],
            latest: const {'t': 'привіт', 'd': '01.02.2026', 'u': '5'},
          ),
          child: const Text('відкрити'),
        ),
      ),
    )));
    await tester.tap(find.text('відкрити'));
    await settle(tester);

    // спорожнюємо текстове поле
    await tester.enterText(find.byType(TextField).first, '');
    // календар: «Скасувати» лишає дату як була
    await tester.tap(find.text('01.02.2026')); // клітинка дати відкриває календар
    await settle(tester);
    await tester.tap(find.text('Скасувати').last);
    await settle(tester);
    await tester.tap(find.text('Зберегти'));
    await settle(tester);
    expect(result?.values, {'t': ''}); // дата й "Вага" не змінювались — їх немає
  });

  testWidgets('вибір іконки: вулику - лише вулики, перешкоді - лише перешкоди, різне - дві плитки',
      (tester) async {
    Future<void> open(String? type) async {
      await tester.pumpWidget(wrap(Builder(
        builder: (ctx) => Center(
          child: ElevatedButton(
              onPressed: () => pickIcon(ctx, elType: type), child: const Text('іконка')),
        ),
      )));
      await tester.tap(find.text('іконка'));
      await settle(tester);
    }

    await open('hive');
    expect(find.byTooltip('Вулик'), findsOneWidget);
    expect(find.byTooltip('Гора'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);
    await open('obstacle');
    expect(find.byTooltip('Гора'), findsOneWidget);
    expect(find.byTooltip('Вулик'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);
    await open(null);
    expect(find.text('Вулики'), findsOneWidget);
    expect(find.text('Перешкоди'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('«Оглянути»: «Так / Ні» кнопками, «Список» - випадаючим списком', (tester) async {
    const yn = Parameter(id: 'b', name: 'Є розплід', dataType: DataTypes.bool_);
    const ch = Parameter(
        id: 'c', name: 'Сила сім\'ї', dataType: DataTypes.choice, options: ['Слабка', 'Сильна']);
    FillResult? result;
    await tester.pumpWidget(wrap(Builder(
      builder: (ctx) => Center(
        child: ElevatedButton(
          onPressed: () async => result =
              await showFillValuesDialog(ctx, params: const [yn, ch], latest: const {}),
          child: const Text('відкрити'),
        ),
      ),
    )));
    await tester.tap(find.text('відкрити'));
    await settle(tester);
    await tester.tap(find.text('Так'));
    await settle(tester);
    await tester.tap(find.text('Обрати'));
    await settle(tester);
    await tester.tap(find.text('Сильна').last);
    await settle(tester);
    await tester.tap(find.text('Зберегти'));
    await settle(tester);
    expect(result?.values, {'b': 'Так', 'c': 'Сильна'});
    expect(tester.takeException(), isNull);
  });

  testWidgets('«Мітка матки» каскадом: спершу «Є матка» / «Немає матки», колір - лише коли матка є',
      (tester) async {
    const mark = Parameter(
        id: 'q', name: 'Мітка матки', dataType: DataTypes.color, isBase: true, baseType: 'hive', baseKey: 'queen_mark');
    Future<FillResult?> fill(Future<void> Function() choose) async {
      FillResult? result;
      await tester.pumpWidget(wrap(Builder(
        builder: (ctx) => Center(
          child: ElevatedButton(
            onPressed: () async =>
                result = await showFillValuesDialog(ctx, params: const [mark], latest: const {}),
            child: const Text('відкрити'),
          ),
        ),
      )));
      await tester.tap(find.text('відкрити'));
      await settle(tester);
      // кольорів спершу не видно - лише «Є матка» / «Немає матки»
      expect(find.byTooltip('Біла'), findsNothing);
      expect(find.text('Є матка'), findsOneWidget);
      expect(find.text('Немає матки'), findsOneWidget);
      await choose();
      await tester.tap(find.text('Зберегти'));
      await settle(tester);
      return result;
    }

    // є матка -> кольори; за замовчуванням «Без кольору», обрали білий
    var r = await fill(() async {
      await tester.tap(find.byKey(const ValueKey('queen-present')));
      await settle(tester);
      expect(find.byTooltip('Біла'), findsOneWidget);
      await tester.tap(find.byTooltip('Біла'));
      await settle(tester);
    });
    expect(r?.values, {'q': 'Білий'});

    // є матка без мітки
    r = await fill(() async {
      await tester.tap(find.byKey(const ValueKey('queen-present')));
      await settle(tester);
    });
    expect(r?.values, {'q': 'Без кольору'});

    // немає матки -> кольорів немає
    r = await fill(() async {
      await tester.tap(find.byKey(const ValueKey('queen-absent')));
      await settle(tester);
      expect(find.byTooltip('Біла'), findsNothing);
    });
    expect(r?.values, {'q': 'Немає матки'});
    expect(tester.takeException(), isNull);
  });

  testWidgets('новий параметр «Список»: варіанти задаються в самій формі', (tester) async {
    await tester.pumpWidget(wrap(ParametersScreen.catalog(repo: repo)));
    await settle(tester);
    await tester.tap(find.byTooltip('Створити параметр'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'Сила сім\'ї');
    await tester.tap(find.text('Список'));
    await settle(tester);
    expect(find.text('Варіанти списку'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Слабка');
    await tester.tap(find.byTooltip('Додати варіант'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'Сильна'); // недописаний — теж збережеться
    await tester.tap(find.text('Зберегти'));
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    final p = (await tester.runAsync(() => repo.listParameters()))!
        .firstWhere((p) => p.name == 'Сила сім\'ї');
    expect(p.dataType, DataTypes.choice);
    expect(p.options, ['Слабка', 'Сильна']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('«Оглянути»: старе значення не того типу не блокує збереження інших полів',
      (tester) async {
    const n = Parameter(id: 'n', name: 'Рамки', dataType: DataTypes.int_);
    const note = Parameter(id: 't', name: 'Нотатка');
    FillResult? result;
    await tester.pumpWidget(wrap(Builder(
      builder: (ctx) => Center(
        child: ElevatedButton(
          onPressed: () async => result = await showFillValuesDialog(
            ctx,
            params: const [n, note],
            latest: const {'n': 'багато', 't': ''},
          ),
          child: const Text('відкрити'),
        ),
      ),
    )));
    await tester.tap(find.text('відкрити'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'огляд');
    await tester.tap(find.text('Зберегти'));
    await settle(tester);
    expect(result?.values, {'t': 'огляд'});
    expect(result?.next, isFalse);
  });

  test('числові поля: зайве не «з\'їдає» введене', () {
    final f = WholeValueFormatter(RegExp(r'^-?\d*$'));
    TextEditingValue v(String t) => TextEditingValue(text: t);
    expect(f.formatEditUpdate(v('1'), v('1.')).text, '1'); // крапку не приймає
    expect(f.formatEditUpdate(v('1'), v('15')).text, '15');
    expect(f.formatEditUpdate(v(''), v(' 25')).text, '25'); // вставка з пробілом
    expect(f.formatEditUpdate(v('2'), v('2-5')).text, '2');
    final g = WholeValueFormatter(RegExp(r'^-?\d*[.,]?\d*$'));
    expect(g.formatEditUpdate(v('12'), v('12,5')).text, '12,5');
    expect(g.formatEditUpdate(v('12,5'), v('12,5,')).text, '12,5');
  });

  testWidgets('список параметрів перешкоди: без обов\'язкових характеристик вулика', (tester) async {
    final obstacle = (await tester.runAsync(() => repo.getGroupElements(groupId)))!
        .firstWhere((e) => !e.isHive);
    await tester.pumpWidget(wrap(ParametersScreen.forElement(repo: repo, element: obstacle)));
    await settle(tester);
    expect(find.text('Вага'), findsOneWidget);
    expect(find.text('Мітка матки'), findsNothing);
    expect(find.byType(LockMark), findsNothing);
  });

  testWidgets('генератор QR: вулики без коду обрані одразу -> «Згенерувати» -> наліпки', (tester) async {
    final a = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
    await tester.pumpWidget(wrap(QrGenerateScreen(repo: repo, apiary: a)));
    await settle(tester);
    // дві сусідні клітинки-вулики групи злиті в ОДИН вулик: один код
    expect(find.textContaining('0 з 1'), findsOneWidget);
    // вулики без коду обрані одразу
    expect(find.text('Згенерувати (1)'), findsOneWidget);
    await tester.tap(find.text('Згенерувати (1)'));
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    expect(find.text('Наліпки (1)'), findsOneWidget);
    final ids = (await tester.runAsync(() => repo.elementIdsWithQr(apiaryId)))!;
    expect(ids.length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('наліпка малюється в PNG, а PDF збирається', (tester) async {
    final res = await tester.runAsync(() async {
      final png = await renderLabelPng(
          const QrLabel(code: 'MYAPIARY:H:1:abcdef12', name: 'Лежак 1 · 2', number: 1));
      final pdf = await buildLabelsPdf(List.filled(13, png)); // 2 сторінки
      return (png, pdf);
    });
    final (png, pdf) = res!;
    expect(png.sublist(1, 4), 'PNG'.codeUnits);
    expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
  });

  test('PDF наліпок: сітка вміщається на A4 повністю (12 на аркуш)', () {
    final (cols, rows) = labelsGridA4();
    expect((cols, rows), (3, 4));
    // жоден ряд/стовпець не виходить за поля
    expect(cols * kPdfLabelWmm + (cols - 1) * kPdfGapMm, lessThanOrEqualTo(210 - 2 * kPdfMarginMm));
    expect(rows * pdfLabelHmm + (rows - 1) * kPdfGapMm, lessThanOrEqualTo(297 - 2 * kPdfMarginMm));
  });

  test('назва вулика на наліпці: номер вулика-об\'єкта в групі', () {
    // три окремі вулики групи (не сусіди) і перешкода
    const g1 = MapElement(id: 'a', x: 0, y: 2, label: 'Лежак 1', groupId: 'g');
    const g2 = MapElement(id: 'b', x: 2, y: 2, label: 'Лежак 1', groupId: 'g');
    const g3 = MapElement(id: 'c', x: 0, y: 0, label: 'Лежак 1', groupId: 'g');
    const o = MapElement(id: 'o', x: 1, y: 0, type: 'obstacle', label: 'Лежак 1', groupId: 'g');
    const solo = MapElement(id: 's', x: 5, y: 5);
    final all = [g3, o, g2, g1, solo];
    expect(hiveLabelName(g1, all), 'Лежак 1 · 1');
    expect(hiveLabelName(g2, all), 'Лежак 1 · 2');
    expect(hiveLabelName(g3, all), 'Лежак 1 · 3');
    expect(hiveLabelName(solo, all), 'Вулик');
    // сусідні клітинки — один вулик, без номера
    const m1 = MapElement(id: 'm1', x: 0, y: 0, label: 'Довгий', groupId: 'h');
    const m2 = MapElement(id: 'm2', x: 1, y: 0, label: 'Довгий', groupId: 'h');
    expect(hiveLabelName(m2, [m1, m2]), 'Довгий');
    expect(hiveObjects([m2, m1, solo]).map((o) => [for (final e in o) e.id]).toList(), [
      ['s'],
      ['m1', 'm2'],
    ]);
  });

  testWidgets('генератор QR з меню карти відкриває цю ж пасіку без питання', (tester) async {
    await tester.runAsync(() => repo.addApiary('Друга пасіка')); // пасік кілька
    final a = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
    await tester.pumpWidget(wrap(MapScreen(repo: repo, apiary: a)));
    await settle(tester);
    await openMenu(tester);
    await qrMenu(tester, 'Генерувати');
    await settle(tester);
    expect(find.text('Для якої пасіки?'), findsNothing);
    expect(find.text('QR-коди: Тестова пасіка'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('генератор QR: перегенерація питає підтвердження й вимикає старі коди',
      (tester) async {
    final els = (await tester.runAsync(() => repo.getGroupElements(groupId)))!;
    final hives = els.where((e) => e.isHive).toList()..sort((a, b) => a.x.compareTo(b.x));
    final old = (await tester.runAsync(() => repo.generateQrForElements(hives)))!;
    final a = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
    await tester.pumpWidget(wrap(QrGenerateScreen(repo: repo, apiary: a)));
    await settle(tester);
    expect(find.textContaining('1 з 1'), findsOneWidget); // один злитий вулик

    // вулики (0,0) і (1,0), перешкода (0,-1): камера центрована на (1, 0),
    // клітинка 34 px -> центри вуликів на (-17,-17) і (+17,-17) від центру
    final c = tester.getCenter(find.byType(InfiniteGrid));
    await tester.tapAt(c + const Offset(17, -17)); // будь-яка клітинка — весь вулик
    await tester.pump();
    await tester.tapAt(c + const Offset(-17, 17)); // перешкода — не обирається
    await tester.pump();
    expect(find.text('Згенерувати (1)'), findsOneWidget);

    await tester.tap(find.text('Згенерувати (1)'));
    await settle(tester);
    expect(find.text('Перегенерувати коди?'), findsOneWidget);
    await tester.tap(find.text('Скасувати')); // скасували — старі коди живі
    await settle(tester);
    expect((await tester.runAsync(() => repo.findByQr(old.first.code))), isNotNull);

    await tester.tap(find.text('Згенерувати (1)'));
    await settle(tester);
    await tester.tap(find.text('Перегенерувати'));
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    expect(find.text('Наліпки (1)'), findsOneWidget);
    // старі коди обох клітинок вимкнено, новий — один на весь вулик
    for (var i = 0; i < hives.length; i++) {
      expect((await tester.runAsync(() => repo.findByQr(old[i].code))), isNull);
    }
    final now = (await tester.runAsync(() => repo.qrForObject(hives)))!;
    expect(old.map((c) => c.code), isNot(contains(now)));
    expect((await tester.runAsync(() => repo.qrForElement(hives[1]))), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('редактор шаблону: тап - інформація, режим переміщення - тягнути й кнопки',
      (tester) async {
    await tester.pumpWidget(wrap(TemplateEditorScreen(repo: repo, templateId: templateId)));
    await settle(tester);
    // вулики шаблону — клітинки (0,1),(1,1), камера по центру (1,1), клітинка 32
    final hive = tester.getCenter(find.byType(InfiniteGrid)) + const Offset(-16, -16);
    await tester.tapAt(hive);
    await settle(tester);
    expect(find.byType(CharacteristicsPanel), findsOneWidget);
    expect(find.byTooltip('Повернути'), findsNothing);
    // картка на весь екран: закрити хрестиком
    await tester.tap(find.byKey(const ValueKey('panel-close')));
    await settle(tester);
    // у режимі інформації перетягування не рухає вулик — лише зсуває поле
    await tester.dragFrom(hive, const Offset(0, -96));
    await settle(tester);
    final undo = find.byWidgetPredicate((w) => w is CircleIconButton && w.tooltip == 'Скасувати');
    expect(tester.widget<CircleIconButton>(undo).onPressed, isNull); // змін немає
    final moved = hive + const Offset(0, -96); // поле зсунулось разом із пальцем

    await tester.tap(find.byTooltip('Переміщення'));
    await settle(tester);
    expect(find.byType(CharacteristicsPanel), findsNothing);
    await tester.tapAt(moved);
    await settle(tester);
    expect(find.byTooltip('Повернути'), findsOneWidget); // над обраним
    expect(find.byType(CharacteristicsPanel), findsNothing);
    await tester.dragFrom(moved, const Offset(0, -96));
    await settle(tester);
    await tester.tap(find.byTooltip('Зберегти'));
    await settle(tester);
    final t = (await tester.runAsync(() => repo.getTemplate(templateId)))!;
    expect(t.height, 5); // вулики піднялись на 3 клітинки над деревами
    expect(tester.takeException(), isNull);
  });

  testWidgets('редагування карти: над обраним об\'єктом - «Повернути» й «Видалити»', (tester) async {
    final a = (await tester.runAsync(() => repo.getApiary(apiaryId)))!;
    await tester.pumpWidget(wrap(MapScreen(repo: repo, apiary: a)));
    await settle(tester);
    await tester.tap(find.byType(ModeToggle));
    await settle(tester);
    expect(find.byTooltip('Повернути'), findsNothing); // унизу «Повернути» немає
    // вулик (0,0): камера по центру (1,0), клітинка 34
    await tester.tapAt(tester.getCenter(find.byType(InfiniteGrid)) + const Offset(-17, -17));
    await settle(tester);
    expect(find.byTooltip('Повернути'), findsOneWidget); // лише над обраним об'єктом
    expect(find.byTooltip('Видалити'), findsOneWidget);
    expect(find.byType(CharacteristicsPanel), findsNothing); // інформація не відкривається
    expect(tester.takeException(), isNull);
  });

  testWidgets('збій відкриття бази: пояснення й «Спробувати ще раз» замість порожнього екрана',
      (tester) async {
    var retried = 0;
    await tester.pumpWidget(StartupErrorApp(
      error: 'database is locked',
      onRetry: () async => retried++,
    ));
    expect(find.text('Не вдалося відкрити дані пасіки'), findsOneWidget);
    expect(find.text('database is locked'), findsOneWidget);
    await tester.tap(find.text('Спробувати ще раз'));
    await tester.pump();
    expect(retried, 1);
  });

  testWidgets('база новішої версії: пояснення «оновіть застосунок», без марного повтору',
      (tester) async {
    await tester.pumpWidget(StartupErrorApp(
      error: const DatabaseTooNewException(5, 2),
      onRetry: () async {},
    ));
    expect(find.text('Не вдалося відкрити дані пасіки'), findsOneWidget);
    expect(find.textContaining('Онови застосунок'), findsOneWidget);
    expect(find.text('Спробувати ще раз'), findsNothing);
  });

  group("зворотний зв'язок", () {
    Widget host(Future<FeedbackResult> Function(String) send) => MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(ctx)
                      .push(MaterialPageRoute(builder: (_) => FeedbackScreen(send: send))),
                  child: const Text('відкрити'),
                ),
              ),
            ),
          ),
        );

    testWidgets('напис, порожній текст і успішна відправка', (tester) async {
      final sent = <String>[];
      await tester.pumpWidget(host((m) async {
        sent.add(m);
        return FeedbackResult.sent;
      }));
      await tester.tap(find.text('відкрити'));
      await tester.pumpAndSettle();
      expect(find.text(FeedbackScreen.intro), findsOneWidget);

      await tester.tap(find.text('Надіслати'));
      await tester.pump();
      expect(find.text('Напиши хоча б кілька слів'), findsOneWidget);
      expect(sent, isEmpty);

      await tester.enterText(find.byType(TextField), 'Додайте темну тему');
      await tester.tap(find.text('Надіслати'));
      await tester.pumpAndSettle();
      expect(sent, ['Додайте темну тему']);
      // повідомлення внизу, без вікна «Гаразд»; екран закрився сам
      expect(find.text('Дякуємо! Твоє повідомлення надіслано.'), findsOneWidget);
      expect(find.text('Гаразд'), findsNothing);
      expect(find.byType(FeedbackScreen), findsNothing);
    });

    testWidgets('не вдалося - текст лишається, можна скопіювати', (tester) async {
      await tester.pumpWidget(host((_) async => FeedbackResult.failed));
      await tester.tap(find.text('відкрити'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Не працює сканер');
      await tester.tap(find.text('Надіслати'));
      await tester.pumpAndSettle();
      expect(find.text('Не надіслано'), findsOneWidget);
      expect(find.textContaining(FeedbackService.email), findsOneWidget);
      await tester.tap(find.text('Гаразд'));
      await tester.pumpAndSettle();
      expect(find.byType(FeedbackScreen), findsOneWidget);
      expect(find.text('Не працює сканер'), findsOneWidget);
    });
  });

  testWidgets('«Що нового»: після оновлення один раз, на новому встановленні - ні', (tester) async {
    WhatsNewScreen.enabled = true;
    addTearDown(() => WhatsNewScreen.enabled = false);
    // у setUp уже є пасіка — це оновлення, а не нове встановлення
    await pumpApp(tester, ApiaryApp(repo: repo, auth: FakeAuth(signedIn: true)));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(WhatsNewScreen), findsOneWidget);
    expect(find.textContaining('Що нового ·'), findsOneWidget);
    // «Ще: …» є лише коли записів більше за видимі (залежить від глибини git-історії в CI)
    await tester.tap(find.text('До роботи'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(WhatsNewScreen), findsNothing);
    expect(await tester.runAsync(() => repo.getMeta('whats_new_seen_n')), isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('P14: «Звіт по пасіці» - у налаштуваннях пасіки (розділ «Історія» сховано)', (tester) async {
    final a = (await tester.runAsync(() => repo.listApiaries()))!.first;
    await pumpApp(tester, wrap(MapScreen(repo: repo, apiary: a)));
    await settle(tester);
    // звіт - у вікні «Налаштувати огляд» (квадрат із днями)
    await tester.tap(find.byKey(const ValueKey('map-round-days')));
    await settle(tester);
    await tester.tap(find.text('Звіт по пасіці (Excel)'));
    await settle(tester);
    expect(find.text('Поділитися'), findsOneWidget);
    expect(find.text('Зберегти у файл'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('головний: утримання «Фінанси» - одразу нова витрата', (tester) async {
    await pumpApp(tester, ApiaryApp(repo: repo, auth: FakeAuth(signedIn: true)));
    await settle(tester);
    await tester.longPress(find.text('Фінанси'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Нова витрата'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('посилання-запрошення: відкрили - питає, «Приєднатися» - одразу помічник', (tester) async {
    final server = FakeSharingServer()
      ..register('u-olena', 'olena@gmail.com')
      ..register('u-petro', 'petro@gmail.com');
    final olena = SharingService(server.as('olena@gmail.com'), repo);
    final made = (await tester.runAsync(() => olena.createLink(rights: const HelperRights(stock: true))))!;
    final token = InviteLink.tokenFrom(made.$2!)!;
    SharingService.current = SharingService(server.as('petro@gmail.com'), repo);
    addTearDown(() {
      SharingService.current = SharingService(null, null);
      InviteLink.pending.value = null;
    });

    await pumpApp(tester, ApiaryApp(repo: repo, auth: FakeAuth(signedIn: true)));
    await settle(tester);
    // посилання відкрили, поки застосунок працює
    InviteLink.pending.value = token;
    await settle(tester);
    expect(find.text(tr.joinConfirmTitle), findsOneWidget);
    // передумали - нічого не сталось, посилання «з'їдено» на цьому телефоні
    await tester.tap(find.text(tr.cancel));
    await settle(tester);
    expect(server.members, isEmpty);
    expect(InviteLink.pending.value, isNull);
    // знову - «Приєднатися»
    InviteLink.pending.value = token;
    await settle(tester);
    await tester.tap(find.text(tr.joinConfirm));
    await settle(tester);
    await settle(tester);
    expect(server.members.values.single.userId, 'u-petro');
    expect(server.members.values.single.rights.stock, isTrue);
    expect(find.textContaining(tr.joinDone('olena@gmail.com', const [])), findsOneWidget);
    // те саме посилання вдруге - не діє для іншого (тут: уже використане
    // цією ж людиною - без помилки, але й без другого запису)
    expect(tester.takeException(), isNull);
  });

  testWidgets('посилання-запрошення, що вже не діє: зрозуміле повідомлення', (tester) async {
    final server = FakeSharingServer()
      ..register('u-olena', 'olena@gmail.com')
      ..register('u-petro', 'petro@gmail.com');
    final olena = SharingService(server.as('olena@gmail.com'), repo);
    final made = (await tester.runAsync(() => olena.createLink()))!;
    final token = InviteLink.tokenFrom(made.$2!)!;
    server.links[token]!.expired = true;
    SharingService.current = SharingService(server.as('petro@gmail.com'), repo);
    addTearDown(() {
      SharingService.current = SharingService(null, null);
      InviteLink.pending.value = null;
    });
    // відкрили ще до входу застосунку - чекає, поки головний екран з'явиться
    InviteLink.pending.value = token;
    await pumpApp(tester, ApiaryApp(repo: repo, auth: FakeAuth(signedIn: true)));
    await settle(tester);
    await tester.tap(find.text(tr.joinConfirm));
    await settle(tester);
    await settle(tester);
    expect(find.text(tr.joinInvalid), findsOneWidget);
    expect(server.members, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('P13/P17: козирьок на карті - шестерні немає, «Налаштування» з вкладками - у меню ☰', (tester) async {
    final a = (await tester.runAsync(() => repo.listApiaries()))!.first;
    await pumpApp(tester, wrap(MapScreen(repo: repo, apiary: a)));
    await settle(tester);
    expect(find.byTooltip('Перейменувати пасіку'), findsOneWidget);
    // олівець біля назви - перейменування; дні обходу - квадрат («Налаштувати огляд»)
    await tester.tap(find.byTooltip('Перейменувати пасіку'));
    await settle(tester);
    expect(find.text('Перейменувати пасіку'), findsWidgets);
    await tester.tap(find.text('Скасувати'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('map-round-days')));
    await settle(tester);
    expect(find.text('Налаштувати огляд'), findsOneWidget);
    expect(find.byKey(const ValueKey('round-days-field')), findsOneWidget);
    await tester.tap(find.text('Скасувати'));
    await settle(tester);
    expect(find.byTooltip('Налаштування'), findsNothing); // на місці шестерні - помічник
    await tester.tap(find.byTooltip('Меню'));
    await settle(tester);
    // тап розкриває розділи Налаштувань - обираємо «Вигляд»
    await tester.tap(find.descendant(of: find.byType(AppDrawer), matching: find.text('Налаштування')));
    await settle(tester);
    await tester.tap(find.descendant(of: find.byType(AppDrawer), matching: find.text(SettingsPart.look.label)));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(SettingsPart.look.label), findsOneWidget); // назва розділу на плашці
    expect(find.byKey(const ValueKey('text-size-0')), findsNothing); // вибору розміру шрифту немає
    expect(SettingsPart.look.label, 'Загальне');
    await tester.scrollUntilVisible(find.byKey(const ValueKey('notifications-open')), 200);
    expect(find.byKey(const ValueKey('notifications-open')), findsOneWidget); // сповіщення - у «Загальному»
    // «Акаунт і дані»: дві картки; без сервера синхронізація вимкнена
    await tester.tap(find.text(SettingsPart.look.label));
    await settle(tester);
    await tester.tap(find.descendant(
        of: find.byType(NavDrawer), matching: find.text(SettingsPart.account.label)));
    await settle(tester);
    expect(find.byKey(const ValueKey('account-hub-account')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-hub-sync')), findsOneWidget);
    expect(find.text(tr.privacyPolicy), findsOneWidget);
    expect(find.text('Синхронізація'), findsNothing); // деталі - на підсторінці
    // «Налаштування» - передостанні: вищі розділи лишаються, нижчий сховано в «Інших функціях»
    expect(find.descendant(of: find.byType(NavDrawer), matching: find.text('Зворотний зв\'язок')), findsNothing);
    expect(find.descendant(of: find.byType(NavDrawer), matching: find.text('Інші функції')), findsOneWidget);
    await tester.pump(const Duration(seconds: 1)); // меню закрилося
    await tester.tap(find.byKey(const ValueKey('account-hub-sync')));
    await settle(tester);
    expect(find.text('Синхронізація'), findsOneWidget);
    expect(find.descendant(of: find.byType(AccountSettingsTab), matching: find.text(tr.syncDisabled)),
        findsOneWidget);
    expect(find.textContaining('з\'являться тут згодом'), findsNothing);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop(); // назад з підсторінки
    await settle(tester);
    await tester.tap(find.descendant(of: find.byType(NavTopBar), matching: find.text(SettingsPart.account.label)));
    await settle(tester);
    await tester.tap(find.descendant(of: find.byType(NavDrawer), matching: find.text('Шаблони')));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('P16: вулики, поставлені з шаблону, знаходяться за назвою «<назва> N»', (tester) async {
    final n = await tester.runAsync(() async {
      await repo.placeTemplate(apiaryId, {'0,0': 'hive', '1,0': 'hive'}, 20, 20, name: 'Дадан');
      await repo.placeTemplate(apiaryId, {'0,0': 'hive'}, 30, 30, name: 'Дадан плюс');
      return (await repo.hivesPlacedFrom('Дадан')).length;
    });
    expect(n, 1); // дві сусідні клітинки - один вулик; «Дадан плюс» - інший шаблон
  });
}
