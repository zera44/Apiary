import 'package:apiary/data/database.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/assistant/assistant_tools.dart';
import 'package:apiary/logic/modules.dart';
import 'package:apiary/services/backups.dart';
import 'package:apiary/tutorial/auto_lessons.dart';
import 'package:apiary/ui/modules_tab.dart';
import 'package:apiary/ui/settings_part.dart';
import 'package:apiary/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Модулі: початковий набір, збереження, зв'язок із уроками й помічником.
void main() {
  late Repository repo;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    await AppIcons.load();
  });

  setUp(() async {
    final db = await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
    repo = Repository(db);
    await repo.init();
  });

  tearDown(() async {
    await Modules.setAll(repo, AppModule.values.toSet());
    await repo.db.close();
  });

  test('encode/decode кругом, зайве ігнорується', () {
    final s = {AppModule.stock, AppModule.qr};
    expect(Modules.decode(Modules.encode(s)), s);
    expect(Modules.decode('x,ai, '), {AppModule.ai});
    expect(Modules.decode(null), isEmpty);
  });

  test('новий користувач - усе є одразу, нічого не треба додавати', () async {
    await Modules.load(repo);
    expect(Modules.installed, AppModule.values.toSet());
  });

  test('давній користувач (є пасіка) - усі модулі', () async {
    await repo.addApiary('Біля хати');
    await Modules.load(repo);
    expect(Modules.installed, AppModule.values.toSet());
  });

  test('додати й прибрати модуль зберігається', () async {
    await Modules.setAll(repo, {});
    await Modules.add(repo, AppModule.fin);
    expect(Modules.has(AppModule.fin), isTrue);
    await repo.setMeta(Modules.partsKey, '1');
    await repo.setMeta(Modules.scanKey, '1');
    await Modules.load(repo);
    expect(Modules.installed, {AppModule.fin});
    await Modules.remove(repo, AppModule.fin);
    expect(Modules.has(AppModule.fin), isFalse);
  });

  test('стан модулів лише на телефоні, не в резервній копії', () {
    expect(BackupService.isDeviceLocalMeta('modules'), isTrue);
  });

  test('без модуля немає розділу й автоуроку', () async {
    await Modules.setAll(repo, {});
    for (final sec in ['stock', 'finances', 'assistant', 'qr']) {
      expect(sectionAvailable(sec), isFalse, reason: sec);
    }
    expect(sectionAvailable('settings'), isTrue);
    expect(lessonAvailable('stock'), isFalse);
    expect(lessonAvailable('apiaries'), isTrue);
    await Modules.add(repo, AppModule.stock);
    expect(sectionAvailable('stock'), isTrue);
    expect(lessonAvailable('stock'), isTrue);
  });

  test('інструменти помічника прив\'язані до модулів', () {
    expect(AssistantTools.moduleOfTool('stock_list', {}), AppModule.stock);
    expect(AssistantTools.moduleOfTool('finance_summary', {}), AppModule.fin);
    expect(AssistantTools.moduleOfTool('add_finance_entry', {}), AppModule.fin);
    expect(AssistantTools.moduleOfTool('open_screen', {'screen': 'scanner'}), AppModule.qr);
  });

  test('налаштування: три підрозділи; модулі - в «Додатково»', () {
    expect(SettingsPart.values.map((p) => p.name),
        ['look', 'modules', 'templates', 'account']);
    expect(SettingsPart.visible.map((p) => p.name), ['look', 'templates', 'account']);
    expect(SettingsPart.account.label, 'Акаунт і дані');
  });

  testWidgets('налаштування помічника з\'являються під карткою модуля ШІ', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() => Modules.setAll(repo, {}));
    await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
            body: ModulesTab(
                repo: repo, aiExtra: () => const SizedBox(key: ValueKey('ai-extra'), height: 10)))));
    await tester.pump();
    expect(find.byKey(const ValueKey('ai-extra')), findsNothing);
    await tester.runAsync(() => Modules.add(repo, AppModule.ai));
    await tester.pump();
    expect(find.byKey(const ValueKey('ai-extra')), findsOneWidget);
  });
}
