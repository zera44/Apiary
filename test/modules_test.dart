import 'package:apiary/data/database.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/icons/app_icons.dart';
import 'package:apiary/assistant/assistant_tools.dart';
import 'package:apiary/logic/modules.dart';
import 'package:apiary/services/backups.dart';
import 'package:apiary/tutorial/auto_lessons.dart';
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

  test('новий користувач - лише ядро', () async {
    await Modules.load(repo);
    expect(Modules.installed, isEmpty);
    expect(await repo.getMeta(Modules.metaKey), '');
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
}
