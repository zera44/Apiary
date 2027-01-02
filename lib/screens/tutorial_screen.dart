import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/database.dart';
import '../data/models.dart' show Apiary;
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/app_part.dart';
import '../logic/modules.dart';
import '../tutorial/auto_lessons.dart';
import '../tutorial/guided.dart';
import '../tutorial/lesson.dart';
import '../tutorial/lesson_list.dart';
import '../tutorial/lessons.dart';
import '../ui/common.dart';
import '../ui/nav_drawer.dart';
import '../ui/settings_part.dart';
import '../ui/text_scale.dart';
import '../ui/theme.dart';
import 'apiary_list_screen.dart';
import 'home_screen.dart';
import 'map_screen.dart';
import 'settings_screen.dart';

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

/// «Навчання»: угорі - наступний урок із великою кнопкою «Почати», нижче уроки цієї частини застосунку по
/// порядку (пройдені - з галочкою) і «Ще уроки». Кожен урок проходить у «пісочниці» - тимчасовій порожній базі,
/// тож справжні пасіки не змінюються.
class TutorialScreen extends StatefulWidget {
  /// Підміняється в тестах.
  final SandboxOpener openSandbox;

  /// Справжня база: кінець «Першого вулика» переносить у неї пасіку з уроку.
  final Repository? realRepo;

  /// Одразу почати урок «Перший вулик» (після синьої пігулки чи «Показати»).
  final bool autoStart;

  /// Одразу відкрити урок з [kLessons] з таким id («?» у шапці розділу).
  final String? startLessonId;
  const TutorialScreen(
      {super.key,
      this.openSandbox = openSandboxRepository,
      this.realRepo,
      this.autoStart = false,
      this.startLessonId});

  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends State<TutorialScreen> {
  bool _opening = false;
  bool _more = false;

  /// Пройдені уроки.
  final Set<String> _done = {};
  bool _loaded = false;

  Future<void> _loadProgress() async {
    final real = widget.realRepo;
    final out = <String>{};
    if (real != null) {
      if (!real.db.isOpen) return;
      for (final part in AppPart.values) {
        final plan = lessonPlan(part);
        for (final id in {...plan.main, ...plan.more}) {
          if (await lessonProgress(real, id) >= 100) out.add(id);
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _done
        ..clear()
        ..addAll(out);
      _loaded = true;
    });
  }

  @override
  void initState() {
    super.initState();
    _loadProgress();
    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _basics();
      });
    }
    final start = widget.startLessonId;
    if (start != null) {
      final def = kLessons.where((d) => d.id == start).firstOrNull;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (def != null) {
          _startLesson(def);
        } else if (start == 'inspect') {
          _inspect();
        } else if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop(); // уроку немає - порожній екран не лишаємо
        }
      });
    }
  }

  void _start(String id) {
    if (_opening) return;
    switch (id) {
      case 'basics':
        unawaited(_basics());
      case 'inspect':
        unawaited(_inspect());
      default:
        final g = guidedLessonById(id);
        if (g != null) {
          unawaited(_startGuided(g));
        } else {
          unawaited(_startLesson(kLessons.firstWhere((d) => d.id == id)));
        }
    }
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
      sandbox = await widget.openSandbox();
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
      // вийшли з уроку, що почався з пігулки, - у «Обходи», а не до списку уроків. Не закривати те, що лежить
      // під уроком: «Завершити» вже зняло й цей екран (popUntil), і зайвий pop лишав порожній навігатор
      if (widget.autoStart && mounted && (lessonsRoute?.isActive ?? false)) nav.pop();
    } finally {
      await sandbox?.db.close();
      if (mounted) setState(() => _opening = false);
      unawaited(_loadProgress());
    }
  }

  /// Кінець «Першого вулика»: пасіка з уроку стає справжньою (перше проходження - сама, повтор - питає),
  /// далі «Навчання», де вже чекає «Огляд вулика».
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
    unawaited(nav.push(MaterialPageRoute<void>(
        builder: (_) => TutorialScreen(realRepo: real, openSandbox: widget.openSandbox))));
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
      sandbox = await widget.openSandbox();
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
      if (widget.startLessonId != null && mounted && (lessonsRoute?.isActive ?? false)) nav.pop();
    } finally {
      await sandbox?.db.close();
      if (mounted) setState(() => _opening = false);
      unawaited(_loadProgress());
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
      sandbox = await widget.openSandbox();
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
      if (relaunch == null && widget.startLessonId != null && mounted && (lessonsRoute?.isActive ?? false)) {
        nav.pop();
      }
    } finally {
      await sandbox?.db.close();
      if (mounted) setState(() => _opening = false);
      unawaited(_loadProgress());
    }
    // «Назад»: урок наново з попереднього кроку - нова пісочниця, як на його початку
    final r = relaunch;
    if (r != null && mounted) await _startLesson(def, at: r);
  }

  /// «Скинути навчання»: дані лишаються, застосунок закривається - після нового
  /// запуску знайомство й уроки йдуть як уперше.
  Future<void> _resetTutorial() async {
    final repo = widget.realRepo;
    if (repo == null) return;
    final ok = await showConfirm(context,
        title: tr.tutorialResetAsk,
        text: tr.tutorialResetAskText,
        confirmText: tr.tutorialResetConfirm,
        danger: false);
    if (!ok || !mounted) return;
    await resetTutorial(repo);
    if (!mounted) return;
    await showInfo(context, tr.tutorialResetDone);
    await SystemNavigator.pop();
  }

  Future<void> _startGuided(GuidedLesson def) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      await runGuidedLesson(Navigator.of(context), def,
          real: widget.realRepo, openSandbox: widget.openSandbox);
    } finally {
      if (mounted) setState(() => _opening = false);
      await _loadProgress();
    }
  }

  @override
  Widget build(BuildContext context) {
    // урок відкривають одразу (зі знайомства, з «?»): список «Навчання» не показуємо ні до уроку, ні після -
    // повертаємось туди, звідки прийшли
    if (widget.autoStart || widget.startLessonId != null) {
      return Scaffold(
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
    return AppTextScale.pinned(Scaffold(
      drawer: widget.realRepo == null ? null : NavDrawer(repo: widget.realRepo!, current: NavSection.tutorial),
      body: SafeArea(
        child: Stack(children: [
          ScreenColumn(children: [
            widget.realRepo == null
                ? TopBar(title: tr.tutorial, onBack: () => Navigator.of(context).pop())
                : NavTopBar(title: tr.tutorial),
            Expanded(
              child: !_loaded
                  ? const SizedBox.shrink()
                  : ListenableBuilder(
                      listenable: Listenable.merge([Modules.notifier, AppParts.current]),
                      builder: (context, _) => _list()),
            ),
          ]),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    ));
  }

  Widget _list() {
    final plan = lessonPlan(AppParts.current.value);
    final next = plan.main.where((id) => !_done.contains(id)).firstOrNull;
    final more = _more || next == null;
    return ListView(
      key: const ValueKey('lessons-list'),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      children: [
        if (next != null) _nextCard(lessonEntry(next)) else _allDone(),
        const SizedBox(height: 12),
        for (final (i, id) in plan.main.indexed) _row(lessonEntry(id), number: i + 1),
        if (!more)
          TextButton(
            key: const ValueKey('lessons-more'),
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: () => setState(() => _more = true),
            child: Text(tr.lessonsMore,
                style: TextStyle(color: AppColors.create, fontSize: 15, fontWeight: FontWeight.w700)),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
            child: Text(tr.lessonsMore,
                style: TextStyle(color: AppColors.textMuted, fontSize: 14, fontWeight: FontWeight.w700)),
          ),
          for (final id in plan.more) _row(lessonEntry(id)),
          if (widget.realRepo != null && Modules.installed.length < AppModule.values.length)
            _card(
              key: const ValueKey('lessons-add-module'),
              leading: Icon(TablerIcons.plus, size: 24, color: AppColors.create),
              title: tr.tutorialAddModule,
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => SettingsScreen(repo: widget.realRepo!, part: SettingsPart.modules))),
            ),
          // навчання з початку: дані лишаються
          if (widget.realRepo != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: PillButton(
                key: const ValueKey('tutorial-reset'),
                text: tr.tutorialResetButton,
                bg: AppColors.neutralBtn,
                fg: AppColors.text,
                height: 48,
                width: double.infinity,
                onPressed: _resetTutorial,
              ),
            ),
        ],
      ],
    );
  }

  /// Наступний урок: малюнок, назва, скільки триває і велика кнопка.
  Widget _nextCard(LessonEntry e) => Container(
        key: const ValueKey('lessons-next'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.create, width: 2),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ExcludeSemantics(child: Image.asset(e.image, height: 92, filterQuality: FilterQuality.medium)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr.lessonsNext, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                Text(e.title,
                    style: TextStyle(
                        color: AppColors.text, fontSize: 17, height: 1.15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(tr.lessonMinutes(e.minutes), style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          PillButton(
            key: const ValueKey('lessons-start'),
            text: tr.openLesson,
            bg: AppColors.accent,
            height: 56,
            radius: 18,
            fontSize: 16,
            width: double.infinity,
            onPressed: _opening ? null : () => _start(e.id),
          ),
        ]),
      );

  Widget _allDone() => Container(
        key: const ValueKey('lessons-all-done'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          ExcludeSemantics(
              child: Image.asset('assets/guide/beekeeper.webp', height: 92, filterQuality: FilterQuality.medium)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(tr.lessonsAllDone,
                style: TextStyle(color: AppColors.text, fontSize: 16, height: 1.2, fontWeight: FontWeight.w700)),
          ),
        ]),
      );

  /// Урок рядком: номер чи галочка, назва.
  Widget _row(LessonEntry e, {int? number}) {
    final done = _done.contains(e.id);
    return _card(
      key: ValueKey('lesson-${e.id}'),
      leading: done
          ? const Icon(TablerIcons.check, size: 22, color: Colors.white)
          : number == null
              ? Icon(TablerIcons.school, size: 20, color: AppColors.text)
              : Text('$number',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w700)),
      leadingColor: done ? const Color(0xFF2E9E4F) : null,
      title: e.title,
      semantics: done ? tr.lessonDoneMark : null,
      onTap: _opening ? null : () => _start(e.id),
    );
  }

  Widget _card({
    required Key key,
    required Widget leading,
    required String title,
    required VoidCallback? onTap,
    Color? leadingColor,
    String? semantics,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: key,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(children: [
                  Semantics(
                    label: semantics,
                    child: Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: leadingColor ?? AppColors.darkBtn, shape: BoxShape.circle),
                      child: leading,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(title,
                        style: TextStyle(
                            color: AppColors.text, fontSize: 15, height: 1.15, fontWeight: FontWeight.w600)),
                  ),
                  Icon(TablerIcons.chevron_right, color: AppColors.textMuted, size: 22),
                ]),
              ),
            ),
          ),
        ),
      );
}
