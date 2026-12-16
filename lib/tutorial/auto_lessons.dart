import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../logic/modules.dart';
import '../screens/tutorial_screen.dart' show SandboxOpener, openSandboxRepository;
import 'guided.dart';
import 'guided_lessons.dart';

/// Режим навчання по розділах: `on` - при першому відкритті розділу його урок
/// стартує сам. Ставиться з вибором на першому запуску («червона» - `on`,
/// «синя» - `off`) і вмикається перемикачем у «Навчанні». У тих, хто вже
/// пройшов перший запуск раніше, не заданий - тобто вимкнений.
const kTutorialModeKey = 'tutorial_mode';

/// Навчання скинуто кнопкою в акаунті: знайомство треба пройти знову, хоч дані
/// (пасіки, склад, фінанси) на місці. Знімається, коли знайомство скінчилось.
const kIntroReplayKey = 'intro_replay';

/// Стан знайомства лише в пам'яті цього запуску.
/// Підпис «Завершити урок можна будь-коли» біля кнопки виходу: на першому кроці
/// першого відкритого уроку («Базові поняття» чи будь-який інший), один раз.
/// «Скинути навчання» повертає (ключ `hint:` - лише на телефоні).
abstract final class LessonExitHint {
  static const key = 'hint:lesson_exit';
  static Repository? _real;
  static bool _pending = false;

  static Future<void> load(Repository real) async {
    _real = real;
    _pending = await real.getMeta(key) == null;
  }

  /// Чи показати підпис у цьому уроці (так - лише першому); позначає показаним.
  static bool take() {
    if (!_pending) return false;
    _pending = false;
    _real?.setMeta(key, '1');
    return true;
  }
}

abstract final class IntroState {
  /// Знайомство вже пропонувалось у цьому запуску (не повторювати при поверненні).
  static bool offered = false;
}

/// Чи треба зараз запропонувати знайомство: ще не пройдене й або це щойно
/// встановлений застосунок (немає пасік), або навчання скинули.
Future<bool> introPending(Repository repo) async {
  if (await repo.getMeta('intro_done') != null) return false;
  return (await repo.listApiaries()).isEmpty || await repo.getMeta(kIntroReplayKey) == '1';
}

/// Скинути навчання: знайомство, уроки (пройдені, запущені, перервані),
/// підказки й режим «по розділах» - усе як на першому запуску. Дані
/// (пасіки, склад, фінанси, нотатки) не чіпаються. Після цього застосунок
/// треба перезапустити: знайомство почнеться, як уперше.
Future<void> resetTutorial(Repository repo) async {
  await repo.db.delete('app_meta',
      where: "key LIKE 'lesson\\_%' ESCAPE '\\' OR key LIKE 'hint:%'");
  for (final k in ['intro_done', kTutorialModeKey, 'hints_off']) {
    await repo.setMeta(k, null);
  }
  await repo.setMeta(kIntroReplayKey, '1');
  IntroState.offered = false;
}

String lessonDoneKey(String lessonId) => 'lesson_${lessonId}_done';

/// Відсоток проходження уроку (лише зростає; пройдений - 100).
String lessonProgressKey(String lessonId) => 'lesson_${lessonId}_progress';

Future<int> lessonProgress(Repository real, String lessonId) async {
  if (await real.getMeta(lessonDoneKey(lessonId)) == '1') return 100;
  return int.tryParse(await real.getMeta(lessonProgressKey(lessonId)) ?? '') ?? 0;
}

/// «Базові поняття»: 11 екранів уроку (поставити вулик - 5, вітання, відкрити
/// вулик, огляд - 2, параметри, «основа Vulyk»). Відсоток = пройдені екрани
/// до всіх: на екрані з номером [passed] (з нуля) пройдено [passed] із 11.
const kBasicsScreens = 11;

int basicsPercent(int passed) => (passed * 100 / kBasicsScreens).round().clamp(0, 99);

/// З якого блоку «Продовжити» (за відсотком): вулик поставлено (екран 6) -
/// 'openHive', огляд зроблено (9) - 'params', параметри (10) - 'core'.
/// null - продовжувати нема з чого (урок на початку чи пройдений).
String? basicsResumeStage(int pct) {
  if (pct < basicsPercent(6) || pct >= 100) return null;
  return pct < basicsPercent(9) ? 'openHive' : (pct < basicsPercent(10) ? 'params' : 'core');
}

/// Одноразово, на запуску: «Базові поняття», пройдені ще до відсотків (вступ є,
/// позначок уроку немає).
///  * обрали «синю» (режим навчання вимкнено) - урок не проходили: 0%;
///  * «червона» і є справжня пасіка - її дає кінець уроку: пройдено (100%);
///  * пасіки немає - урок кинули посередині: пісочниця жила лише в пам'яті й
///    зникла, тож скільки пройдено, вже не відновити - 0%.
/// Позначка '0' каже, що урок запускали (далі відсоток росте як завжди).
/// Не відрізнити лише «кинули посередині й завели свою пасіку» від «пройшли»:
/// у справжній базі від уроку нічого не лишається.
Future<void> migrateBasicsMarks(Repository real) async {
  if (await real.getMeta('intro_done') == null) return;
  if (await real.getMeta(lessonDoneKey('basics')) != null) return;
  if (await real.getMeta(lessonProgressKey('basics')) != null) return;
  final blue = await real.getMeta(kTutorialModeKey) == 'off';
  if (!blue && (await real.listApiaries()).isNotEmpty) {
    await real.setMeta(lessonDoneKey('basics'), '1');
  } else {
    await real.setMeta(lessonProgressKey('basics'), '0');
  }
}

/// Урок починають спочатку (чи перепроходять): відсоток і «пройдено» скидаються,
/// далі смужка показує поточне проходження.
Future<void> restartLessonProgress(Repository? real, String lessonId) async {
  if (real == null) return;
  await real.setMeta(lessonProgressKey(lessonId), '0');
  await real.setMeta(lessonDoneKey(lessonId), null);
}

Future<void> saveLessonProgress(Repository? real, String lessonId, int percent) async {
  if (real == null) return;
  final p = percent.clamp(0, 100);
  final cur = int.tryParse(await real.getMeta(lessonProgressKey(lessonId)) ?? '') ?? 0;
  if (p > cur) await real.setMeta(lessonProgressKey(lessonId), '$p');
}

/// Урок уже запускався сам (проходив чи ні) - удруге сам не стартує.
String lessonSeenKey(String lessonId) => 'lesson_${lessonId}_seen';

/// Розділи меню, у яких є свій урок: розділ -> id уроку з [kGuidedLessons].
/// «Навчання» уроку не має (це сам список уроків), «Історія» сховано.
const kSectionLessons = <String, String>{
  'apiaries': 'apiaries',
  'stock': 'stock',
  'finances': 'finance',
  'qr': 'qr',
  'assistant': 'assistant',
  'settings': 'settings',
  'feedback': 'feedback',
};

/// Урок кожного модуля (ядро - уроки без модуля).
const kModuleLesson = <AppModule, String>{
  AppModule.stock: 'stock',
  AppModule.fin: 'finance',
  AppModule.ai: 'assistant',
  AppModule.qr: 'qr',
};

/// Розділ меню ([kSectionLessons]-ключ) -> модуль, якому він належить.
const kSectionModule = <String, AppModule>{
  'stock': AppModule.stock,
  'finances': AppModule.fin,
  'assistant': AppModule.ai,
  'qr': AppModule.qr,
};

/// Розділ є в застосунку: це ядро або його модуль встановлено.
bool sectionAvailable(String section) {
  final m = kSectionModule[section];
  return m == null || Modules.has(m);
}

/// Модуль уроку за його id; null - урок ядра.
AppModule? lessonModule(String lessonId) {
  for (final e in kModuleLesson.entries) {
    if (e.value == lessonId) return e.key;
  }
  return null;
}

/// Урок показується: це урок ядра або його модуль встановлено.
bool lessonAvailable(String lessonId) {
  final m = lessonModule(lessonId);
  return m == null || Modules.has(m);
}

/// Чим відкривати пісочницю, коли урок стартує сам (з екрана розділу); у тестах
/// підміняється (там базу відкривають зі своєю фабрикою).
SandboxOpener defaultSandboxOpener = openSandboxRepository;

/// Автозапуск уроків розділів вимкнено (зараз сам стартує лише вступ);
/// уроки відкриваються тільки з розділу «Навчання». Увімкнути - `true`.
bool autoSectionLessonsEnabled = false;

Future<bool> tutorialModeOn(Repository real) async => await real.getMeta(kTutorialModeKey) == 'on';

Future<void> setTutorialMode(Repository real, bool on) =>
    real.setMeta(kTutorialModeKey, on ? 'on' : 'off');

GuidedLesson? guidedLessonById(String id) {
  for (final l in kGuidedLessons) {
    if (l.id == id) return l;
  }
  return null;
}

/// Урок-екскурсія: пісочниця з прикладом даних, справжні екрани, пасічник веде
/// поверх них ([GuideHost]). Нічого з уроку в справжню базу не потрапляє.
/// Повертається, коли урок закрито (дійшли до кінця чи вийшли).
Future<void> runGuidedLesson(
  NavigatorState nav,
  GuidedLesson def, {
  Repository? real,
  SandboxOpener? openSandbox,
}) async {
  Repository? sandbox;
  try {
    await restartLessonProgress(real, def.id);
    sandbox = await (openSandbox ?? defaultSandboxOpener)();
    final first = await def.start(sandbox);
    if (!nav.mounted) return;
    final steps = def.steps();
    var closed = false;
    void close() {
      if (closed) return;
      closed = true;
      nav.pop();
    }

    await nav.push(MaterialPageRoute<void>(
      builder: (_) => GuideHost(
        steps: steps,
        first: first,
        onExit: close,
        onStep: (i, total) =>
            saveLessonProgress(real, def.id, total <= 1 ? 0 : math.min(99, i * 100 ~/ (total - 1))),
        onDone: () {
          real?.setMeta(lessonDoneKey(def.id), '1');
          close();
        },
      ),
    ));
  } finally {
    await sandbox?.db.close();
  }
}

/// Режим навчання ввімкнено, урок цього розділу ще не запускався сам -
/// запускає його й повертає true, коли він закрився. Інакше - false.
Future<bool> maybeAutoLesson(
  NavigatorState nav,
  Repository real,
  String section, {
  SandboxOpener? openSandbox,
}) async {
  if (!autoSectionLessonsEnabled || !sectionAvailable(section)) return false;
  final id = kSectionLessons[section];
  final def = id == null ? null : guidedLessonById(id);
  if (def == null || !await tutorialModeOn(real)) return false;
  if (await real.getMeta(lessonSeenKey(def.id)) != null) return false;
  await real.setMeta(lessonSeenKey(def.id), '1'); // раз на розділ, як би не закрили
  if (!nav.mounted) return false;
  await runGuidedLesson(nav, def, real: real, openSandbox: openSandbox);
  return true;
}

/// Екран розділу щойно відкрито: у режимі навчання - його урок (раз).
/// Викликається з `initState` екрана розділу; без режиму нічого не робить.
void autoLessonOnOpen(BuildContext context, Repository repo, String section) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    maybeAutoLesson(Navigator.of(context), repo, section).ignore();
  });
}
