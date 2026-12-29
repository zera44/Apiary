import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/database.dart';
import '../data/models.dart' show Apiary;
import '../data/repository.dart';
import '../tutorial/lesson.dart';
import '../tutorial/auto_lessons.dart';
import '../tutorial/guided.dart';
import '../tutorial/guided_lessons.dart';
import '../tutorial/lessons.dart';
import '../ui/common.dart';
import '../ui/guide_bubble.dart';
import '../ui/nav_drawer.dart';
import '../ui/text_scale.dart';
import '../ui/theme.dart';
import '../ui/whole_words.dart';
import 'apiary_list_screen.dart';
import 'map_screen.dart';
import '../l10n/l10n.dart';
import '../logic/modules.dart';
import '../ui/settings_part.dart';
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

/// Режим навчання: плитки з уроками. Кожен урок проходить у «пісочниці» —
/// тимчасовій порожній базі, тож справжні пасіки не змінюються.
class TutorialScreen extends StatefulWidget {
  /// Підміняється в тестах.
  final SandboxOpener openSandbox;

  /// Справжня база: «Я сам собі маг пасіки» переносить у неї пасіку з уроку.
  final Repository? realRepo;

  /// Одразу почати урок «Базові поняття» (після червоної пігулки).
  final bool autoStart;

  /// Разом з [autoStart]: урок відкрили з головного - розпочатий питає «Продовжити?», а не йде спочатку.
  final bool askResume;

  /// Одразу відкрити урок з [kLessons] з таким id (напр., з кроку знайомства).
  final String? startLessonId;

  /// Щойно пройдено «Базові поняття»: пасічник пропонує урок «Мої пасіки»
  /// («Пізніше»; урок відкриває плитка в ободку), поки його не пройдено; після «Моїх пасік» - «Групи показників».
  final bool offerApiaries;

  /// Одразу ця пропозиція ('apiaries' / 'params' / 'stats') - для знімків перевірки вигляду.
  final String? offer;
  const TutorialScreen(
      {super.key,
      this.openSandbox = openSandboxRepository,
      this.realRepo,
      this.autoStart = false,
      this.askResume = false,
      this.startLessonId,
      this.offerApiaries = false,
      this.offer});

  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends State<TutorialScreen> {
  bool _opening = false;

  @override
  void dispose() {
    _listCtrl.dispose();
    super.dispose();
  }

  /// Картка пасічника з пропозицією уроку: 'apiaries' («Мої пасіки») чи 'params'
  /// («Групи показників»); null - немає (див. [TutorialScreen.offerApiaries]).
  late String? _offer = widget.offer ?? (widget.offerApiaries ? 'apiaries' : null);

  /// Плитка, на яку вказує пасічник: прокручується вище за його картку.
  final _offerTileKey = GlobalKey();
  String? _offerShown;

  void _showOfferTile() {
    if (_offer == _offerShown) return;
    _offerShown = _offer;
    if (_offer == null) return;
    _offerTicks = 30;
    _offerTick();
  }

  /// Картка пасічника з пропозицією: її верх - межа, вище за яку має стати плитка.
  final _offerCardKey = GlobalKey();
  final _listCtrl = ScrollController();
  double _offerCardHeight = 0;
  int _offerTicks = 0;

  /// Плитку в ободку - цілою над карткою (не наполовину під нею): кілька кадрів
  /// поспіль, поки розкладка й запас під карткою доходять до розміру.
  void _offerTick() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _offer == null) return;
      final card = _offerCardKey.currentContext?.findRenderObject();
      if (card is RenderBox && card.attached && card.hasSize && (card.size.height - _offerCardHeight).abs() > 0.5) {
        setState(() => _offerCardHeight = card.size.height);
      }
      final c = _offerTileKey.currentContext;
      final box = c?.findRenderObject();
      // сам список уроків (плитки лежать у сітці зі своєю, не гортаною прокруткою)
      final pos = _listCtrl.hasClients ? _listCtrl.position : null;
      final view = pos?.context.notificationContext?.findRenderObject();
      if (card is RenderBox && card.attached && box is RenderBox && box.attached && view is RenderBox && pos != null) {
        final limit = card.localToGlobal(Offset.zero).dy;
        final top = box.localToGlobal(Offset.zero).dy;
        final viewTop = view.localToGlobal(Offset.zero).dy;
        // низ плитки - над карткою, але верх не вище за верх списку
        final by = math.min(top + box.size.height + 12 - limit, top - viewTop - 8);
        if (by > 0.5) {
          final to = (pos.pixels + by).clamp(pos.minScrollExtent, pos.maxScrollExtent);
          if (to != pos.pixels) pos.jumpTo(to);
        }
      }
      if (--_offerTicks > 0) {
        _offerTick();
        WidgetsBinding.instance.scheduleFrame();
      }
    });
  }

  /// Розгорнутий розділ «Навчання» (rounds / settings / modules); null - усі згорнуті.
  late String? _openSection = widget.offer == 'stats' ? 'modules' : 'rounds';

  /// Відсотки проходження уроків (id -> 0..100).
  final Map<String, int> _progress = {};

  Future<void> _loadProgress() async {
    final real = widget.realRepo;
    if (real == null) return;
    final ids = ['basics', for (final d in kLessons) d.id, for (final g in kGuidedLessons) g.id];
    final out = <String, int>{};
    for (final id in ids) {
      out[id] = await lessonProgress(real, id);
    }
    if (!mounted) return;
    setState(() {
      _progress
        ..clear()
        ..addAll(out);
      // запропонований урок уже пройдено - пропонувати нічого
      if (_offer != null && (out[_offer!] ?? 0) >= 100) _offer = null;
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
      if (def != null && !def.soon && def.script != null && def.setup != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _startLesson(def);
        });
      } else {
        // уроку немає - порожній екран не лишаємо
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
        });
      }
    }
  }

  /// «Базові поняття»: починаємо з порожнього списку «Мої пасіки», де
  /// пасічник підказує створити першу карту.
  Future<void> _basics() async {
    if (_opening) return;
    // перерваний урок: продовжити з початку блоку (вулик поставлено / огляд зроблено…)
    String? stage;
    final real0 = widget.realRepo;
    // урок уже проходили: наприкінці спитати, чи зберегти пасіку з уроку
    final wasDone = real0 != null && await real0.getMeta(lessonDoneKey('basics')) == '1';
    if (real0 != null && (!widget.autoStart || widget.askResume)) {
      final pct = await lessonProgress(real0, 'basics');
      if (basicsResumeStage(pct) != null) {
        if (!mounted) return;
        final cont = await showConfirmOrDismiss(context,
            title: tr.lessonBasics,
            text: tr.lessonResumeAsk,
            cancelText: tr.fromStart,
            confirmText: tr.continueAction,
            danger: false);
        if (cont == null) {
          // передумали: під вікном лише порожній екран - назад на головний
          if (widget.autoStart && mounted) Navigator.of(context).pop();
          return;
        }
        if (cont) {
          stage = basicsResumeStage(pct);
        } else {
          await real0.setMeta(lessonProgressKey('basics'), '0');
          unawaited(_loadProgress());
        }
      }
    }
    if (!mounted) return;
    if (stage == null) await restartLessonProgress(real0, 'basics');
    if (!mounted) return;
    setState(() => _opening = true);
    // найбільший шрифт - лише вперше (зі знайомства, autoStart); повтор із
    // «Навчання» - на шрифті, який обрала людина
    Repository? sandbox;
    try {
      sandbox = await widget.openSandbox();
      if (!mounted) return;
      final repo = sandbox;
      final nav = Navigator.of(context);
      final lessonsRoute = ModalRoute.of(context);
      var finishing = false; // подвійний тап по фіналу не імпортує пасіку двічі
      // одразу після вибору пігулки — без анімації переходу: екран «Мої пасіки»
      // уроку стає на місце такого самого порожнього, нічого не смикається
      void onProgress(int p) => saveLessonProgress(widget.realRepo, 'basics', p);
      Future<void> onDone(String apiaryId) async {
            if (finishing) return;
            // Кінець уроку: пасіка з уроку стає справжньою, далі —
            // справжня карта (пасічник уже не веде)
            final real = widget.realRepo;
            if (real == null) {
              nav.popUntil((r) => r == lessonsRoute);
              return;
            }
            finishing = true;
            await real.setMeta(lessonDoneKey('basics'), '1');
            // урок пройдено - знайомство скінчилось, шрифт знову свій
            AppTextScale.endIntro();
            // початкове навчання пройдено — більше не пропонувати з нуля
            await real.setMeta('intro_done', '1');
            // навчання скинули: дані вже є, пасіку з уроку вдруге не переносимо
            final replay = await real.getMeta(kIntroReplayKey) == '1';
            await real.setMeta(kIntroReplayKey, null);
            final Apiary? a;
            final existing = replay
                ? (await real.startApiary() ?? (await real.listApiaries()).firstOrNull)
                : null;
            if (existing == null &&
                (wasDone || (await real.listApiaries()).isNotEmpty)) {
              // повтор уроку: нову «Пасіку N» - лише за згодою (перше
              // проходження переносить її саме)
              final keep = nav.mounted &&
                  await showConfirm(nav.context,
                      title: tr.lessonKeepApiaryAsk,
                      text: tr.lessonKeepApiaryText,
                      cancelText: tr.answerNo,
                      confirmText: tr.lessonKeepApiaryYes,
                      danger: false);
              if (!keep) {
                if (!nav.mounted) return;
                // нічого не переносимо - назад до «Навчання»
                if (lessonsRoute != null && lessonsRoute.isActive) {
                  nav.popUntil((r) => r == lessonsRoute);
                } else {
                  nav.popUntil((r) => r.isFirst);
                }
                final next = TutorialRequests.afterIntro;
                TutorialRequests.afterIntro = null;
                if (next != null) {
                  nav.push(MaterialPageRoute<void>(
                      builder: (_) => TutorialScreen(
                          realRepo: real, openSandbox: widget.openSandbox, startLessonId: next)));
                } else if (mounted) {
                  // назад у це «Навчання»: пасічник пропонує «Групи показників»
                  setState(() => _offer = 'apiaries');
                  unawaited(_loadProgress());
                }
                return;
              }
            }
            if (existing != null) {
              a = existing;
            } else {
              final String id;
              try {
                id = await real.importApiaryFrom(repo, apiaryId);
              } catch (_) {
                finishing = false;
                rethrow;
              }
              a = await real.getApiary(id);
            }
            final apiary = a;
            if (apiary == null || !nav.mounted) return;
            nav.popUntil((r) => r.isFirst);
            // справжня карта зі своїм вуликом
            nav.push(MaterialPageRoute(
                builder: (_) => MapScreen(repo: real, apiary: apiary)));
            // крок 12 знайомства: «Почати» урок «Групи показників» - одразу поверх карти
            final next = TutorialRequests.afterIntro;
            TutorialRequests.afterIntro = null;
            if (next != null) {
              nav.push(MaterialPageRoute<void>(
                  builder: (_) => TutorialScreen(
                      realRepo: real, openSandbox: widget.openSandbox, startLessonId: next)));
            } else {
              // після першого уроку - одразу «Навчання»: усі уроки відкриті
              nav.push(MaterialPageRoute<void>(
                  builder: (_) => TutorialScreen(realRepo: real, openSandbox: widget.openSandbox, offerApiaries: true)));
            }
      }
      // пасіка з уроку зветься так, як зватиметься справжня (наступний вільний номер)
      final lessonApiaryName =
          await (widget.realRepo ?? repo).nextApiaryName();
      Widget lessonPage(BuildContext _) => ApiaryListScreen(
          repo: repo,
          tutorial: true,
          onLessonProgress: onProgress,
          onLessonDone: onDone,
          newApiaryName: lessonApiaryName);
      Route<void>? resumeRoute;
      if (stage != null) {
        // пісочниця з уже зробленим: вулик стоїть, урок - з потрібного блоку
        final aid = await repo.addApiary(lessonApiaryName);
        final ts = await repo.listTemplates();
        final hiveT = ts.where((t) => t.name == 'Вулик').firstOrNull ?? ts.firstOrNull;
        if (hiveT != null) await repo.placeTemplate(aid, hiveT.cells, 0, 0, name: hiveT.name);
        final apiary = await repo.getApiary(aid);
        final st = stage;
        if (apiary != null) {
          resumeRoute = MaterialPageRoute<void>(
              builder: (_) => MapScreen(
                  repo: repo,
                  apiary: apiary,
                  tutorial: true,
                  resumeLesson: st,
                  resumeHive: '${hiveT?.name ?? tr.hive} 1',
                  onLessonDone: onDone,
                  onLessonProgress: onProgress));
        }
      }
      await nav.push(resumeRoute ?? (widget.autoStart
          ? PageRouteBuilder<void>(
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
              pageBuilder: (ctx, _, __) => lessonPage(ctx))
          : MaterialPageRoute<void>(builder: lessonPage)));
      // вийшли з уроку, що почався з пігулки, — назад на головний, а не до плиток
      if (!finishing) AppTextScale.endIntro(); // урок кинули - знайомство скінчилось
      // не закривати те, що лежить під уроком: «Завершити» вже зняло й цей екран
      // (popUntil), і зайвий pop лишав порожній навігатор - чорний екран
      if (widget.autoStart && mounted && (lessonsRoute?.isActive ?? false)) nav.pop();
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
            // і назад на свою карту (туди, звідки відкривали «Навчання»)
            nav.popUntil((r) => r == lessonsRoute);
            if (nav.canPop()) nav.pop();
            return;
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

  /// Урок-екскурсія: пісочниця з прикладом даних, справжні екрани, пасічник
  /// веде поверх них ([GuideHost]). Нічого з уроку в справжню базу не потрапляє.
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
      // «Мої пасіки» пройдено (дотик по «Навчанню» в меню) - далі «Групи показників»
      if (mounted && def.id == 'apiaries' && (_progress['apiaries'] ?? 0) >= 100 && (_progress['params'] ?? 0) < 100) {
        setState(() => _offer = 'params');
      }
      // «Фінанси» пройдено - далі «Статистика»: куди йдуть записані гроші
      if (mounted && def.id == 'finance' && (_progress['finance'] ?? 0) >= 100 && (_progress['stats'] ?? 0) < 100) {
        setState(() {
          _openSection = 'modules';
          _offer = 'stats';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    _showOfferTile();
    // після червоної пігулки: поки відкривається урок — той самий порожній
    // екран «Мої пасіки», що й під пасічником із пігулками
    // урок відкривають одразу (з картки вулика чи знайомства): список «Навчання»
    // не показуємо ні до уроку, ні після - повертаємось туди, звідки прийшли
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
    return AppTextScale.pinned(
      Scaffold(
      drawer: widget.realRepo == null
          ? null
          : NavDrawer(repo: widget.realRepo!, current: NavSection.tutorial),
      body: SafeArea(
        child: Stack(children: [
          ScreenColumn(children: [
            widget.realRepo == null
                ? TopBar(title: tr.tutorial, onBack: () => Navigator.of(context).pop())
                : NavTopBar(title: tr.tutorial),
            Expanded(
              child: ValueListenableBuilder<Set<AppModule>>(
                valueListenable: Modules.notifier,
                builder: (context, _, __) {
                  // висота плитки - за шрифтом: малюнок + 3 рядки назви + відсоток
                  // (з фіксованим співвідношенням на великому шрифті назва
                  // витісняла малюнок і плитка переповнювалась)
                  // три в ряд; на великому шрифті, коли найдовше слово назви не
                  // вміщується, - по дві (а не розрив слова «Налашту|вання»)
                  Widget grid(List<Widget> tiles) => LayoutBuilder(builder: (context, box) {
                        var need = 0.0;
                        for (final t in tiles.whereType<_LessonTile>()) {
                          need = math.max(need, widestWordOf(context, t.title, _LessonTile.titleStyle) + 20);
                        }
                        var cols = 3;
                        while (cols > 1 && (box.maxWidth - 10 * (cols - 1)) / cols < need) {
                          cols--;
                        }
                        // одна колонка (найбільший шрифт): плитки рядками - малюнок
                        // ліворуч, назва праворуч, а не малюнок на всю ширину
                        if (cols == 1) {
                          return Column(children: [
                            for (final t in tiles) ...[
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: t is _LessonTile ? t.asRow() : t),
                            ],
                          ]);
                        }
                        final w = (box.maxWidth - 10 * (cols - 1)) / cols;
                        final lines = _LessonTile.linesFor(
                            context, [for (final t in tiles) if (t is _LessonTile) t.title], w);
                        final h = w * 0.62 + _LessonTile.textHeight(context, lines) + 20;
                        return _TitleLines(lines: lines, child: GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: EdgeInsets.zero,
                          crossAxisCount: cols,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: w / h,
                          children: tiles,
                        ));
                      });
                  // розділ: заголовок (назва, «N з M», стрілка) і плитки; розгорнутий
                  // лише один, решта згорнуті
                  Widget section(String id, String title, List<String> lessonIds, Widget Function() body) {
                    final open = _openSection == id;
                    final done = lessonIds.where((l) => (_progress[l] ?? 0) >= 100).length;
                    return Padding(
                      key: ValueKey('lessons-section-$id'),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Semantics(
                            button: true,
                            expanded: open,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => setState(() => _openSection = open ? null : id),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 48),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  child: Row(children: [
                                    Expanded(
                                      child: Text(title,
                                          style: TextStyle(
                                              color: AppColors.create,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800)),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(tr.tutorialSectionCount(done, lessonIds.length),
                                        style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                                    const SizedBox(width: 4),
                                    Icon(open ? Icons.expand_less : Icons.expand_more,
                                        color: AppColors.create),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                          if (open)
                            Padding(padding: const EdgeInsets.fromLTRB(10, 2, 10, 12), child: body()),
                        ]),
                      ),
                    );
                  }

                  _LessonTile guided(GuidedLesson g, {bool ring = false}) => _LessonTile(
                        key: ring ? _offerTileKey : null,
                        title: g.title(),
                        image: g.image,
                        ring: ring,
                        progress: _progress[g.id],
                        onTap: _opening
                            ? null
                            : () {
                                if (ring) setState(() => _offer = null);
                                _startGuided(g);
                              },
                      );
                  _LessonTile plain(LessonDef def, {bool ring = false}) => _LessonTile(
                        key: ring ? _offerTileKey : null,
                        title: def.title,
                        image: def.image,
                        soon: def.soon,
                        ring: ring,
                        progress: _progress[def.id],
                        onTap: _opening
                            ? null
                            : () {
                                if (ring) setState(() => _offer = null);
                                _startLesson(def);
                              },
                      );
                  LessonDef lessonDef(String id) => kLessons.firstWhere((d) => d.id == id);
                  // уроки модулів - лише встановлених
                  final mods = [for (final g in kGuidedLessons) if (lessonModule(g.id) != null && lessonAvailable(g.id)) g];
                  // поки пасічник пропонує урок, список не гортається (сам виводить плитку вище)
                  return ListView(
                      controller: _listCtrl,
                      physics: _offer != null ? const NeverScrollableScrollPhysics() : null,
                      padding: const EdgeInsets.all(12),
                      children: [
                    section('rounds', tr.tutorialGroupBasics, ['basics', 'apiaries', 'params'], () => grid([
                          _LessonTile(
                            title: tr.lessonBasics,
                            image: 'assets/guide/beekeeper.webp',
                            progress: _progress['basics'],
                            onTap: _opening ? null : _basics,
                          ),
                          guided(guidedLessonById('apiaries')!, ring: _offer == 'apiaries'),
                          plain(lessonDef('params'), ring: _offer == 'params'),
                        ])),
                    section('settings', tr.tutorialGroupSettings, ['settings', 'templates', 'feedback'], () => grid([
                          guided(guidedLessonById('settings')!),
                          plain(lessonDef('templates')),
                          guided(guidedLessonById('feedback')!),
                        ])),
                    section('modules', tr.tutorialGroupModules, [for (final g in mods) g.id], () => Column(children: [
                          grid([
                            for (final g in mods) guided(g, ring: _offer == g.id),
                            if (widget.realRepo != null) _AddModuleTile(repo: widget.realRepo!),
                          ]),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                            child: Text(tr.tutorialModulesNote,
                                style: TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.35)),
                          ),
                        ])),
                    // навчання з початку: дані лишаються
                    if (widget.realRepo != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(0, 18, 0, 0),
                        child: PillButton(
                          key: const ValueKey('tutorial-reset'),
                          text: tr.tutorialResetButton,
                          bg: AppColors.neutralBtn,
                          fg: AppColors.text,
                          height: 40,
                          width: double.infinity,
                          onPressed: _resetTutorial,
                        ),
                      ),
                    // місце під картку пасічника: нижні плитки не ховаються під нею
                    // (висота картки пасічника - [LessonSlack]-запас; до виміру - 340)
                    if (_offer != null) SizedBox(height: _offerCardHeight > 0 ? _offerCardHeight + 160 : 340),
                  ]);
                },
              ),
            ),
          ]),
          // пасічник пропонує наступний урок: «Мої пасіки» чи «Групи показників»
          if (_offer != null)
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Material(
                key: _offerCardKey,
                type: MaterialType.transparency,
                child: LessonCard(
                  avatar: kLessonBeekeeper,
                  mascot: true,
                  text: _offer == 'apiaries'
                      ? [
                          TextSpan(text: tr.offerApiariesA),
                          GuideBubble.highlight(tr.quoted(tr.myApiaries)),
                          const TextSpan(text: '.'),
                        ]
                      : _offer == 'stats'
                      ? [
                          TextSpan(text: tr.offerStatsA),
                          GuideBubble.highlight(tr.quoted(tr.finStats)),
                          const TextSpan(text: '.'),
                        ]
                      : [
                          TextSpan(text: tr.basicsParamsA),
                          GuideBubble.highlight(tr.quoted(tr.lessonParamsTitle)),
                        ],
                  buttons: [
                    LessonBubbleButton(
                        label: tr.later, quiet: true, onPressed: () => setState(() => _offer = null)),
                  ],
                ),
              ),
            ),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
      ),
    );
  }
}

/// Скільки рядків під назву в плитках сітки (однаково в усіх, без порожнього місця).
class _TitleLines extends InheritedWidget {
  final int lines;
  const _TitleLines({required this.lines, required super.child});

  static int of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TitleLines>()?.lines ?? 2;

  @override
  bool updateShouldNotify(_TitleLines old) => old.lines != lines;
}

/// Плитка уроку: малюнок і назва.
class _LessonTile extends StatelessWidget {
  final String title;
  final String image;
  final VoidCallback? onTap;

  /// Урок ще готується: плитка бліда, з позначкою «скоро».
  final bool soon;

  /// Відсоток проходження (null - не показувати).
  final int? progress;
  /// Рядком: малюнок ліворуч, назва й відсоток праворуч (одна колонка).
  final bool row;

  /// Медовий ободок: на плитку вказує пасічник (пропозиція уроку).
  final bool ring;
  const _LessonTile(
      {super.key,
      required this.title,
      required this.image,
      this.onTap,
      this.soon = false,
      this.progress,
      this.row = false,
      this.ring = false});

  _LessonTile asRow() => _LessonTile(
      key: key, title: title, image: image, onTap: onTap, soon: soon, progress: progress, row: true, ring: ring);

  static const titleStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.bold);

  /// Скільки рядків займає найдовша назва в плитках сітки (без порожнього місця під назвою).
  static int linesFor(BuildContext context, Iterable<String> titles, double tileWidth) {
    var most = 1;
    for (final t in titles) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: titleStyle),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 3,
      )..layout(maxWidth: math.max(20.0, tileWidth - 18));
      most = math.max(most, tp.computeLineMetrics().length);
      tp.dispose();
    }
    return most.clamp(1, 3);
  }

  static double _titleHeight(BuildContext context, [int lines = 2]) =>
      MediaQuery.textScalerOf(context).scale(12) * 1.3 * lines;

  /// Висота під текст плитки (назва, смужка, відсоток) - для сітки.
  static double textHeight(BuildContext context, [int lines = 2]) =>
      4 + _titleHeight(context, lines) + 4 + 4 + 2 + MediaQuery.textScalerOf(context).scale(11) * 1.3;

  Widget _progressBar({required bool start}) =>
      Column(crossAxisAlignment: start ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
        SizedBox(
          width: double.infinity,
          child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            key: ValueKey('lesson-progress-$title'),
            value: progress! / 100,
            minHeight: 4,
            backgroundColor: AppColors.darkBtn,
            color: progress! >= 100 ? const Color(0xFF2E9E4F) : AppColors.create,
          ),
        )),
        const SizedBox(height: 2),
        Text('$progress%',
            style: TextStyle(
                color: progress! >= 100 ? const Color(0xFF2E9E4F) : AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700)),
      ]);

  Widget _rowBody(BuildContext context) => Row(children: [
        SizedBox.square(
          dimension: 72,
          child: Opacity(
            opacity: soon ? 0.4 : 1,
            child: Image.asset(image, filterQuality: FilterQuality.medium),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: titleStyle.copyWith(color: AppColors.text)),
            if (soon)
              Text(tr.soon, style: TextStyle(color: AppColors.accent, fontSize: 12, fontWeight: FontWeight.bold)),
            if (progress != null && !soon) ...[const SizedBox(height: 6), _progressBar(start: true)],
          ]),
        ),
      ]);

  @override
  Widget build(BuildContext context) =>
      ring ? HoneyRing(on: true, radius: 18, child: _tile(context)) : _tile(context);

  Widget _tile(BuildContext context) {
    if (row) {
      return Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.darkBtn, width: 3),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(8), child: _rowBody(context))),
      );
    }
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppColors.darkBtn, width: 3),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(children: [
            Expanded(
              child: Stack(alignment: Alignment.topRight, children: [
                Positioned.fill(
                  child: Opacity(
                    opacity: soon ? 0.4 : 1,
                    child: Image.asset(image, filterQuality: FilterQuality.medium),
                  ),
                ),
                if (soon)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: AppColors.accent, borderRadius: BorderRadius.circular(10)),
                    child: Text(tr.soon,
                        style: TextStyle(
                            color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
              ]),
            ),
            const SizedBox(height: 4),
            // місце під назву однакове в усіх плитках - малюнки однакового розміру
            SizedBox(
              height: _titleHeight(context, _TitleLines.of(context)),
              child: Text(title,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.text, fontSize: 12, fontWeight: FontWeight.bold)),
            ),
            if (progress != null && !soon) ...[
              const SizedBox(height: 4),
              _progressBar(start: false),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Плитка «Додати модуль»: веде в Налаштування → Модулі.
class _AddModuleTile extends StatelessWidget {
  final Repository repo;
  const _AddModuleTile({required this.repo});

  @override
  Widget build(BuildContext context) => Material(
        key: const ValueKey('lessons-add-module'),
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => SettingsScreen(repo: repo, part: SettingsPart.modules))),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.rename, width: 2),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(TablerIcons.plus, size: 38, color: AppColors.create),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(tr.tutorialAddModule,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.create, fontSize: 13, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        ),
      );
}
