import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../logic/app_part.dart';
import '../data/repository.dart';
import '../logic/modules.dart';
import '../screens/feedback_chat_screen.dart' show openFeedback;
import '../screens/tutorial_screen.dart' show SandboxOpener, openSandboxRepository;
import 'guided.dart';
import 'guided_lessons.dart';

/// Вибір пігулки в знайомстві: `on` - пройти навчання, `off` - без навчання
/// (див. [migrateBasicsMarks]). Уроки розділів самі не стартують - лише з «Навчання».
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
/// підказки й вибір пігулки - усе як на першому запуску. Дані
/// (пасіки, склад, фінанси, нотатки) не чіпаються. Після цього застосунок
/// треба перезапустити: знайомство почнеться, як уперше.
Future<void> resetTutorial(Repository repo) async {
  await repo.db.delete('app_meta',
      where: "key LIKE 'lesson\\_%' ESCAPE '\\' OR key LIKE 'hint:%'");
  for (final k in ['intro_done', kTutorialModeKey, 'hints_off', AppParts.key]) {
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

/// «Базові поняття»: 10 екранів уроку (поставити вулик - 5, відкрити вулик,
/// картка вулика, форма огляду, періодичність обходу, «основа Vulyk»). Відсоток = пройдені
/// екрани до всіх: на екрані з номером [passed] (з нуля) пройдено [passed] із 10.
const kBasicsScreens = 10;

int basicsPercent(int passed) => (passed * 100 / kBasicsScreens).round().clamp(0, 99);

/// З якого блоку «Продовжити» (за відсотком): вулик поставлено (екран 5) -
/// 'openHive', огляд зроблено (8) - 'round', періодичність задано (9) - 'core'.
/// null - продовжувати нема з чого (урок на початку чи пройдений).
/// Відсотки, збережені за старих схем екранів, потрапляють у найближчі блоки.
String? basicsResumeStage(int pct) {
  if (pct < basicsPercent(5) || pct >= 100) return null;
  if (pct < basicsPercent(8)) return 'openHive';
  return pct < basicsPercent(9) ? 'round' : 'core';
}

/// Одноразово, на запуску: «Базові поняття», пройдені ще до відсотків (вступ є,
/// позначок уроку немає).
///  * обрали «без навчання» - урок не проходили: 0%;
///  * обрали навчання і є справжня пасіка - її дає кінець уроку: пройдено (100%);
///  * пасіки немає - урок кинули посередині: пісочниця жила лише в пам'яті й
///    зникла, тож скільки пройдено, вже не відновити - 0%.
/// Позначка '0' каже, що урок запускали (далі відсоток росте як завжди).
/// Не відрізнити лише «кинули посередині й завели свою пасіку» від «пройшли»:
/// у справжній базі від уроку нічого не лишається.
Future<void> migrateBasicsMarks(Repository real) async {
  if (await real.getMeta('intro_done') == null) return;
  if (await real.getMeta(lessonDoneKey('basics')) != null) return;
  if (await real.getMeta(lessonProgressKey('basics')) != null) return;
  final skipped = await real.getMeta(kTutorialModeKey) == 'off';
  if (!skipped && (await real.listApiaries()).isNotEmpty) {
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

/// Ще уроки модулів (крім головного з [kModuleLesson]): id уроку -> модуль.
const kExtraModuleLessons = <String, AppModule>{
  'stats': AppModule.fin,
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
  return kExtraModuleLessons[lessonId];
}

/// Урок показується: це урок ядра або його модуль встановлено.
bool lessonAvailable(String lessonId) {
  final m = lessonModule(lessonId);
  return m == null || Modules.has(m);
}

/// Чим відкривати пісочницю для уроку-екскурсії; у тестах підміняється (там базу
/// відкривають зі своєю фабрикою).
SandboxOpener defaultSandboxOpener = openSandboxRepository;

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
          if (def.id == 'feedback' && !closed) {
            // «Напиши відгук» - одразу справжня розмова, а не назад у «Навчання»
            closed = true;
            nav.popUntil(AppParts.isBase);
            unawaited(openFeedback(nav, real));
            return;
          }
          close();
        },
      ),
    ));
  } finally {
    await sandbox?.db.close();
  }
}
