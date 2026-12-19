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

  test('міграція: вступ є й пасіка є (пройшли до відсотків) - 100%', () async {
    await repo.setMeta('intro_done', '1');
    await repo.addApiary('Моя');
    await migrateBasicsMarks(repo);
    expect(await lessonProgress(repo, 'basics'), 100);
  });

  test('міграція: обрали «без навчання», пасіка є - 0%', () async {
    await repo.setMeta('intro_done', '1');
    await repo.setMeta(kTutorialModeKey, 'off');
    await repo.addApiary('Моя');
    await migrateBasicsMarks(repo);
    expect(await lessonProgress(repo, 'basics'), 0);
    expect(await repo.getMeta(lessonProgressKey('basics')), '0');
  });

  test('міграція: «пройти навчання» і пасіка є - 100%', () async {
    await repo.setMeta('intro_done', '1');
    await repo.setMeta(kTutorialModeKey, 'on');
    await repo.addApiary('Моя');
    await migrateBasicsMarks(repo);
    expect(await lessonProgress(repo, 'basics'), 100);
  });

  test('міграція: вступ є, пасіки немає (кинули посередині) - 0% і позначка запуску', () async {
    await repo.setMeta('intro_done', '1');
    await migrateBasicsMarks(repo);
    expect(await lessonProgress(repo, 'basics'), 0);
    expect(await repo.getMeta(lessonProgressKey('basics')), '0');
    expect(await repo.getMeta(lessonDoneKey('basics')), isNull);
  });

  test('міграція: свіжа установка і вже відмічений урок не чіпаються', () async {
    await migrateBasicsMarks(repo);
    expect(await repo.getMeta(lessonProgressKey('basics')), isNull);
    await repo.setMeta('intro_done', '1');
    await repo.addApiary('Моя');
    await saveLessonProgress(repo, 'basics', 45);
    await migrateBasicsMarks(repo);
    expect(await lessonProgress(repo, 'basics'), 45);
  });

  test('«Інші уроки» без позначок - 0%', () async {
    await repo.setMeta('intro_done', '1');
    await repo.addApiary('Моя');
    await migrateBasicsMarks(repo);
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

  test('«Базові поняття»: відсоток = пройдені екрани до всіх (11), росте рівно', () {
    expect([for (var i = 0; i < kBasicsScreens; i++) basicsPercent(i)],
        [0, 9, 18, 27, 36, 45, 55, 64, 73, 82, 91]);
    // ніколи не 100: це лише «Завершити» в кінці
    expect(basicsPercent(kBasicsScreens), 99);
    // кожен наступний екран - більший відсоток
    for (var i = 1; i < kBasicsScreens; i++) {
      expect(basicsPercent(i), greaterThan(basicsPercent(i - 1)));
    }
  });

  test('«Продовжити з того місця»: блок за відсотком', () {
    expect(basicsResumeStage(0), isNull);
    expect(basicsResumeStage(basicsPercent(4)), isNull); // вулик ще не підтверджено - нема з чого
    expect(basicsResumeStage(basicsPercent(5)), 'openHive');
    expect(basicsResumeStage(basicsPercent(7)), 'openHive');
    expect(basicsResumeStage(basicsPercent(8)), 'round');
    expect(basicsResumeStage(basicsPercent(9)), 'params');
    expect(basicsResumeStage(basicsPercent(10)), 'core');
    expect(basicsResumeStage(100), isNull);
    // відсотки, збережені раніше, потрапляють у найближчий блок
    expect(basicsResumeStage(36), isNull);
    expect(basicsResumeStage(55), 'openHive');
    expect(basicsResumeStage(64), 'openHive');
    expect(basicsResumeStage(73), 'round');
    expect(basicsResumeStage(82), 'params');
    expect(basicsResumeStage(91), 'core');
  });
}
