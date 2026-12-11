import 'package:apiary/data/database.dart';
import 'package:apiary/data/repository.dart';
import 'package:apiary/tutorial/auto_lessons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Repository repo;
  setUpAll(sqfliteFfiInit);
  setUp(() async {
    repo = Repository(await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath));
    await repo.init();
  });
  tearDown(() async => repo.db.close());

  test('«Базові поняття»: вступ пройдено раніше, позначок уроку немає - 100%', () async {
    await repo.setMeta('intro_done', '1');
    expect(await lessonProgress(repo, 'basics'), 100);
  });

  test('«Базові поняття»: свіжа установка - 0%, інші уроки без вступу не 100%', () async {
    expect(await lessonProgress(repo, 'basics'), 0);
    await repo.setMeta('intro_done', '1');
    expect(await lessonProgress(repo, 'stock'), 0);
  });

  test('«Базові поняття»: урок запускали - показує свій відсоток, «спочатку» скидає на 0', () async {
    await repo.setMeta('intro_done', '1');
    await restartLessonProgress(repo, 'basics');
    expect(await lessonProgress(repo, 'basics'), 0);
    await saveLessonProgress(repo, 'basics', 45);
    expect(await lessonProgress(repo, 'basics'), 45);
    await repo.setMeta(lessonDoneKey('basics'), '1');
    expect(await lessonProgress(repo, 'basics'), 100);
  });
}
