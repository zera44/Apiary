import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/models.dart' show Apiary;
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../tutorial/auto_lessons.dart';
import '../tutorial/guided.dart';
import '../tutorial/lesson.dart';
import '../tutorial/lesson_list.dart';
import '../tutorial/lessons.dart';
import '../ui/common.dart';
import '../ui/lesson_sheet.dart';
import '../ui/text_scale.dart';
import 'apiary_list_screen.dart';
import 'home_screen.dart';
import 'map_screen.dart';

/// Відкриває порожню «пісочницю» для уроку (див. [AppDatabase.openSandbox]).
typedef SandboxOpener = Future<Repository> Function();

/// Пісочниця = щойно встановлений застосунок: порожня база з усім, що дає
/// перший запуск поточної версії (шаблони, базові характеристики). Екрани
/// уроку — ті самі, що й у роботі, тож навчання завжди показує актуальну
/// версію.
Future<Repository> openSandboxRepository() async {
  final repo = Repository(await AppDatabase.openSandbox());
  await repo.prepareLikeFreshInstall();
  return repo;
}

/// Веде один урок: відкриває пісочницю (тимчасову порожню базу, справжні пасіки не змінюються) і після уроку
/// закривається сам - людина там, звідки почала. Самого списку уроків немає: їх показує «?» на кожному екрані.
class TutorialScreen extends StatefulWidget {
  /// Підміняється в тестах.
  final SandboxOpener? openSandbox;

  /// Справжня база: кінець «Першого вулика» переносить у неї пасіку з уроку.
  final Repository? realRepo;

  /// Без анімації переходу: урок стає на місце сторінки, з якої його почали (вибір пігулки, порожній список).
  final bool autoStart;

  /// Урок: null - «Перший вулик».
  final String? startLessonId;
  const TutorialScreen({super.key, this.openSandbox, this.realRepo, this.autoStart = false, this.startLessonId});

  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends State<TutorialScreen> {
  bool _opening = false;
  SandboxOpener get _sandbox => widget.openSandbox ?? defaultSandboxOpener;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start(widget.startLessonId ?? 'basics');
    });
  }

  void _start(String id) {
    switch (id) {
      case 'basics':
        unawaited(_basics());
      case 'inspect':
        unawaited(_inspect());
      default:
        final g = guidedLessonById(id);
        final def = kLessons.where((d) => d.id == id).firstOrNull;
        if (g != null) {
          unawaited(_startGuided(g));
        } else if (def != null) {
          unawaited(_startLesson(def));
        } else if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop(); // уроку немає - порожній екран не лишаємо
        }
    }
  }

  /// Урок скінчився: цей екран порожній - закрити. Не закривати те, що лежить під уроком: «Завершити» могло вже
  /// зняти й цей екран (popUntil).
  void _leave(NavigatorState nav, ModalRoute<Object?>? route) {
    if (mounted && (route?.isActive ?? false) && nav.canPop()) nav.pop();
  }

  /// «Перший вулик»: починаємо з порожнього списку «Мої пасіки», де пасічник підказує створити першу карту;
  /// пасіка з уроку стає справжньою.
  Future<void> _basics() async {
    if (_opening) return;
    final real = widget.realRepo;
    // урок уже проходили: наприкінці спитати, чи зберегти пасіку з уроку
    final wasDone = real != null && await real.getMeta(lessonDoneKey('basics')) == '1';
    await restartLessonProgress(real, 'basics');
    if (!mounted) return;
    setState(() => _opening = true);
    Repository? sandbox;
    try {
      sandbox = await _sandbox();
      if (!mounted) return;
      final repo = sandbox;
      final nav = Navigator.of(context);
      final lessonsRoute = ModalRoute.of(context);
      var finishing = false; // подвійний тап по фіналу не імпортує пасіку двічі
      Future<void> onDone(String apiaryId) async {
        if (finishing) return;
        if (real == null) {
          nav.popUntil((r) => r == lessonsRoute);
          return;
        }
        finishing = true;
        try {
          await _keepApiary(nav, repo, real, apiaryId, wasDone: wasDone);
        } catch (_) {
          finishing = false;
          rethrow;
        }
      }

      // пасіка з уроку зветься так, як зватиметься справжня (наступний вільний номер)
      final name = await (real ?? repo).nextApiaryName();
      Widget page(BuildContext _) => ApiaryListScreen(
          repo: repo,
          tutorial: true,
          onLessonProgress: (p) => saveLessonProgress(real, 'basics', p),
          onLessonDone: onDone,
          newApiaryName: name);
      // одразу після вибору пігулки - без анімації переходу: екран «Мої пасіки» уроку стає на місце такого
      // самого порожнього, нічого не смикається
      await nav.push(widget.autoStart
          ? PageRouteBuilder<void>(
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
              pageBuilder: (ctx, _, _) => page(ctx))
          : MaterialPageRoute<void>(builder: page));
      if (!finishing) AppTextScale.endIntro(); // урок кинули - знайомство скінчилось
      _leave(nav, lessonsRoute);
    } finally {
      await sandbox?.db.close();
      if (mounted) setState(() => _opening = false);
    }
  }

  /// Кінець «Першого вулика»: пасіка з уроку стає справжньою (перше проходження - сама, повтор - питає),
  /// далі пасічник питає «Що далі?» ([showLessonSheet]).
  Future<void> _keepApiary(NavigatorState nav, Repository sandbox, Repository real, String apiaryId,
      {required bool wasDone}) async {
    await real.setMeta(lessonDoneKey('basics'), '1');
    AppTextScale.endIntro();
    // початкове навчання пройдено - більше не пропонувати з нуля
    await real.setMeta('intro_done', '1');
    // навчання скинули: дані вже є, пасіку з уроку вдруге не переносимо
    final replay = await real.getMeta(kIntroReplayKey) == '1';
    await real.setMeta(kIntroReplayKey, null);
    final had = await real.listApiaries();
    var keep = !(replay && had.isNotEmpty);
    if (keep && (wasDone || had.isNotEmpty)) {
      keep = nav.mounted &&
          await showConfirm(nav.context,
              title: tr.lessonKeepApiaryAsk,
              text: tr.lessonKeepApiaryText,
              cancelText: tr.answerNo,
              confirmText: tr.lessonKeepApiaryYes,
              danger: false);
    }
    Apiary? kept;
    if (keep) kept = await real.getApiary(await real.importApiaryFrom(sandbox, apiaryId));
    if (!nav.mounted) return;
    nav.popUntil((r) => r.isFirst);
    await HomeScreen.sync();
    if (!nav.mounted) return;
    // пасік кілька - карта нової поверх списку; одна - вона вже і є коренем
    if (kept != null && !HomeScreen.showsMapOf(kept.id)) {
      unawaited(nav.push(MaterialPageRoute<void>(builder: (_) => MapScreen(repo: real, apiary: kept!))));
    }
    // далі - уроки карти, наступний уже в медовій рамці
    unawaited(showLessonSheet(nav, real, LessonPlace.map, title: tr.lessonSheetNext));
  }

  /// «Огляд вулика»: пісочниця, де вулик уже стоїть, - відкрити, оглянути, задати дні між обходами.
  Future<void> _inspect() async {
    if (_opening) return;
    final real = widget.realRepo;
    await restartLessonProgress(real, 'inspect');
    if (!mounted) return;
    setState(() => _opening = true);
    Repository? sandbox;
    try {
      sandbox = await _sandbox();
      if (!mounted) return;
      final repo = sandbox;
      final nav = Navigator.of(context);
      final lessonsRoute = ModalRoute.of(context);
      final aid = await repo.addApiary(await repo.nextApiaryName());
      final ts = await repo.listTemplates();
      final t = ts.where((t) => t.name == 'Вулик').firstOrNull ?? ts.first;
      await repo.placeTemplate(aid, t.cells, 0, 0, name: t.name);
      final apiary = (await repo.getApiary(aid))!;
      if (!mounted) return;
      await nav.push(MaterialPageRoute<void>(
          builder: (_) => MapScreen(
              repo: repo,
              apiary: apiary,
              tutorial: true,
              inspectHive: '${t.name} 1',
              onLessonProgress: (p) => saveLessonProgress(real, 'inspect', p),
              onLessonDone: (_) async {
                await real?.setMeta(lessonDoneKey('inspect'), '1');
                nav.popUntil((r) => r == lessonsRoute);
              })));
      _leave(nav, lessonsRoute);
    } finally {
      await sandbox?.db.close();
      if (mounted) setState(() => _opening = false);
    }
  }

  /// Чи продовжити перерваний урок: true - продовжити, false - спочатку,
  /// null - передумали.
  Future<bool?> _askResume(LessonDef def) => showConfirmOrDismiss(context,
      title: def.title,
      text: tr.lessonResumeAsk,
      cancelText: tr.fromStart,
      confirmText: tr.continueAction,
      danger: false);

  /// Урок із [kLessons]: пісочниця, карта уроку, пасічник веде крок за кроком.
  /// Перерваний урок («завершити» чи вихід) запам'ятовується - наступного
  /// разу пропонуємо продовжити або почати спочатку.
  ///
  /// [at] - урок наново з цього кроку (без питання «Продовжити?»): «Назад»,
  /// що повертає зроблене в пісочниці ([LessonBackMode.relaunch]).
  Future<void> _startLesson(LessonDef def, {(int, Map<String, String>)? at}) async {
    if (def.soon) {
      await showInfo(context, tr.lessonSoon, title: def.title);
      return;
    }
    if (_opening || def.script == null || def.setup == null) return;
    final real = widget.realRepo;
    final metaKey = 'lesson_${def.id}';
    var step = at?.$1 ?? 1;
    var data = at?.$2 ?? <String, String>{};
    final saved = real == null || at != null ? null : await real.getMeta(metaKey);
    if (saved != null) {
      try {
        final j = jsonDecode(saved) as Map;
        step = (j['step'] as num).toInt();
        data = {
          for (final e in (j['data'] as Map? ?? const {}).entries) '${e.key}': '${e.value}'
        };
      } catch (_) {
        step = 1;
      }
      if (step > 1) {
        if (!mounted) return;
        final cont = await _askResume(def);
        if (cont == null) return;
        if (!cont) {
          step = 1;
          data = {};
        }
      }
    }
    if (step <= 1 && at == null) await restartLessonProgress(real, def.id);
    if (!mounted) return;
    setState(() => _opening = true);
    Repository? sandbox;
    (int, Map<String, String>)? relaunch;
    try {
      sandbox = await _sandbox();
      if (!mounted) return;
      final sb = sandbox;
      final nav = Navigator.of(context);
      final lessonsRoute = ModalRoute.of(context);
      final lesson = LessonController(
        id: def.id,
        script: def.script!,
        // «Назад» з перезапуском - саме з того кроку; «Продовжити» - з кроку, з якого видно, що робити
        step: at != null ? step : def.checkpoint(step),
        data: data,
        backPlan: def.back,
        onRelaunch: (s, d) {
          relaunch = (s, d);
          nav.popUntil((r) => r == lessonsRoute);
        },
        onSave: (c) {
          real?.setMeta(metaKey, jsonEncode({'step': c.step, 'data': c.data}));
          saveLessonProgress(real, def.id, math.min(99, (c.step - 1) * 100 ~/ def.steps));
        },
        onExit: () => nav.popUntil((r) => r == lessonsRoute),
        onComplete: (c) async {
          // урок пройдено - наступного разу почнеться спочатку
          await real?.setMeta(metaKey, null);
          await real?.setMeta(lessonDoneKey(def.id), '1');
          if (def.id == 'templates') {
            // створений шаблон - у справжні шаблони, лише якщо людина хоче
            final name = c.data['template'];
            final t = (await sb.listTemplates()).where((t) => t.name == name).firstOrNull;
            if (t != null &&
                real != null &&
                nav.mounted &&
                await showConfirm(nav.context,
                    title: tr.lessonKeepTemplateAsk,
                    text: tr.lessonKeepTemplateText,
                    cancelText: tr.answerNo,
                    confirmText: tr.save,
                    danger: false)) {
              // така назва вже є у своїх шаблонах - додаємо номер
              final taken = {for (final x in await real.listTemplates()) x.name};
              var name = t.name;
              for (var n = 2; taken.contains(name); n++) {
                name = '${t.name} $n';
              }
              await real.addTemplate(name, t.width, t.height, t.cells);
            }
          }
          nav.popUntil((r) => r == lessonsRoute);
        },
      );
      final apiary = await def.setup!(sb, lesson);
      if (!mounted) return;
      lesson.onSave(lesson);
      await nav.push(MaterialPageRoute<void>(
          builder: (_) => MapScreen(repo: sb, apiary: apiary, lesson: lesson)));
      if (relaunch == null) _leave(nav, lessonsRoute);
    } finally {
      await sandbox?.db.close();
      if (mounted) setState(() => _opening = false);
    }
    // «Назад»: урок наново з попереднього кроку - нова пісочниця, як на його початку
    final r = relaunch;
    if (r != null && mounted) await _startLesson(def, at: r);
  }

  Future<void> _startGuided(GuidedLesson def) async {
    if (_opening) return;
    _opening = true;
    final nav = Navigator.of(context);
    final route = ModalRoute.of(context);
    try {
      await runGuidedLesson(nav, def, real: widget.realRepo, openSandbox: _sandbox);
    } finally {
      _opening = false;
      _leave(nav, route);
    }
  }

  /// Під уроком - порожній екран із шапкою, як у «Моїх пасік»: з нього починається «Перший вулик».
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Stack(children: [
            ScreenColumn(children: [
              TopBar(title: tr.myApiaries, onBack: () => Navigator.of(context).pop()),
            ]),
            const Positioned.fill(child: ScreenFrame()),
          ]),
        ),
      );
}
