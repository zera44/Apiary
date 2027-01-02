import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../tutorial/lesson_list.dart';
import '../logic/app_part.dart';
import '../logic/visit_reminders.dart';
import '../services/sharing.dart';
import '../tutorial/auto_lessons.dart' show lessonDoneKey;
import '../ui/apiary_report.dart';
import '../ui/apiary_settings.dart';
import '../ui/invitations_sheet.dart';
import '../ui/keyboard_dialog.dart';
import '../ui/notice_strip.dart';
import 'home_screen.dart';
import 'tutorial_screen.dart';
import '../ui/part_bar.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/sharing.dart';
import '../l10n/l10n.dart';
import '../logic/merge_layout.dart';
import '../ui/common.dart';
import '../ui/lesson_help_button.dart';
import '../ui/nav_drawer.dart';
import '../ui/grid_view.dart';
import '../ui/guide_bubble.dart';
import '../ui/map_tile.dart';
import '../ui/whole_words.dart';
import '../ui/theme.dart';
import 'helpers_screen.dart';
import 'map_screen.dart';
import '../tutorial/guided.dart';

/// Список пасік застосунку: тап відкриває карту, "+" — створює нову.
class ApiaryListScreen extends StatefulWidget {
  final Repository repo;

  /// Урок «Базові поняття» (режим навчання): [repo] — пісочниця; поки
  /// пасік немає, пасічник підказує створити карту; «назад» — до уроків.
  final bool tutorial;

  /// Урок: що робити наприкінці (див. [MapScreen.onLessonDone]).
  final Future<void> Function(String apiaryId)? onLessonDone;
  final void Function(int percent)? onLessonProgress;

  /// Назва пасіки, яку створює «+» (урок: як стане справжньою); без
  /// неї - «Пасіка N» за пасіками [repo].
  final String? newApiaryName;

  /// Корінь застосунку (пасік кілька чи жодної), а не екран поверх карти єдиної пасіки.
  final bool root;
  const ApiaryListScreen(
      {super.key,
      required this.repo,
      this.tutorial = false,
      this.onLessonDone,
      this.onLessonProgress,
      this.newApiaryName,
      this.root = false});

  /// Перша підказка уроку «Базові поняття».
  static List<InlineSpan> get tutorialHello => [
    TextSpan(text: tr.apiaryListHello),
    GuideBubble.highlight(tr.createMapQuoted),
  ];
  @override
  State<ApiaryListScreen> createState() => _ApiaryListScreenState();
}

class _ApiaryListScreenState extends State<ApiaryListScreen> {
  List<Apiary>? apiaries;
  final Map<String, List<SceneCell>> _cells = {};

  @override
  void initState() {
    super.initState();
    widget.repo.mapChanges.addListener(_reload);
    widget.repo.remindersChanged.addListener(_loadDue);
    _reload();
    _loadDue();
    _loadLearn();
  }

  @override
  void dispose() {
    widget.repo.mapChanges.removeListener(_reload);
    widget.repo.remindersChanged.removeListener(_loadDue);
    super.dispose();
  }

  bool get _inLesson => widget.tutorial || context.findAncestorStateOfType<GuideHostState>() != null;

  /// Вулики, яким сьогодні пора огляд («Сьогодні оглянути: N»); хрестик ховає, поки число не зміниться.
  List<VisitTarget> _due = const [];
  int _dueHidden = 0;

  Future<void> _loadDue() async {
    if (widget.tutorial || !widget.repo.db.isOpen) return;
    final now = DateTime.now();
    final List<VisitTarget> all;
    try {
      all = await widget.repo.visitTargets();
    } catch (_) {
      if (!widget.repo.db.isOpen) return;
      rethrow;
    }
    final due = [
      for (final t in all)
        if (dueReminder(t, now: now) case final d?) (t: t, at: d.when)
    ]..sort((a, b) => a.at.compareTo(b.at));
    if (mounted) setState(() => _due = [for (final d in due) d.t]);
  }

  /// «Сьогодні оглянути»: карта пасіки з червоними вуликами; прострочені на кількох пасіках - спершу список.
  Future<void> _showDue() async {
    var pick = _due.first;
    if ({for (final d in _due) d.apiaryName}.length > 1) {
      final t = await showAppDialog<VisitTarget>(
        context: context,
        builder: (ctx) => SimpleDialog(title: Text(tr.dueToday), children: [
          for (final d in _due)
            ListTile(
              minTileHeight: 56,
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: Text(d.name, style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w600)),
              subtitle: Text(d.apiaryName.isEmpty ? tr.myApiary : d.apiaryName,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
              trailing: Icon(TablerIcons.chevron_right, color: AppColors.textMuted),
              onTap: () => Navigator.pop(ctx, d),
            ),
        ]),
      );
      if (t == null || !mounted) return;
      pick = t;
    }
    final el = await widget.repo.getElement(pick.elementId);
    final a = el?.apiaryId == null ? null : await widget.repo.getApiary(el!.apiaryId!);
    if (a != null && mounted) await _open(a);
  }

  /// Пасік ще немає й «Перший вулик» не пройдено - пропонуємо урок (хрестик ховає; «Скинути навчання» повертає).
  static const _offerKey = 'hint:learn_offer';
  bool _learn = false;

  Future<void> _loadLearn() async {
    final real = widget.repo;
    if (widget.tutorial || !real.db.isOpen) return;
    final on = await real.getMeta('intro_done') != null &&
        await real.getMeta(lessonDoneKey('basics')) != '1' &&
        await real.getMeta(_offerKey) == null;
    if (mounted && on != _learn) setState(() => _learn = on);
  }

  Widget _learnCard() => Container(
        key: const ValueKey('learn-offer'),
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.create, width: 1.5),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(tr.learnOffer,
                    style: TextStyle(color: AppColors.text, fontSize: 15, height: 1.25, fontWeight: FontWeight.w700)),
              ),
            ),
            IconButton(
              key: const ValueKey('learn-offer-close'),
              tooltip: tr.close,
              onPressed: () async {
                setState(() => _learn = false);
                await widget.repo.setMeta(_offerKey, '1');
              },
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: Icon(TablerIcons.x, size: 22, color: AppColors.textMuted),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 8, right: 8),
            child: PillButton(
              key: const ValueKey('learn-offer-show'),
              text: tr.learnOfferShow,
              bg: AppColors.accent,
              width: double.infinity,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => TutorialScreen(realRepo: widget.repo, autoStart: true))),
            ),
          ),
        ]),
      );

  bool _wasTop = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // повернулись (з уроку, з карти) - пропозиція уроку й прострочені могли змінитись
    final top = ModalRoute.isCurrentOf(context) ?? true;
    if (top && !_wasTop) {
      _loadLearn();
      _loadDue();
    }
    _wasTop = top;
  }

  // пасіки, що видаляються (чекають кінця «Відмінити»): _reload їх не повертає
  final Set<String> _hiding = {};

  Future<void> _reload() async {
    // урок: пісочницю закривають, щойно урок скінчився, а екран ще може
    // доживати анімацію закриття — тоді просто нічого не читаємо
    if (!mounted || !widget.repo.db.isOpen) return;
    final List<Apiary> list;
    final Map<String, List<MapElement>> els;
    try {
      list = await widget.repo.listApiaries();
      // один запит на всі пасіки; клітинки для мініатюр рахуються тут раз,
      // а не при кожному перемальовуванні списку
      els = await widget.repo.listElementsByApiary([for (final a in list) a.id]);
    } catch (_) {
      if (!widget.repo.db.isOpen) return; // базу закрили під час читання
      rethrow;
    }
    if (!mounted) return;
    setState(() {
      apiaries = [for (final a in list) if (!_hiding.contains(a.id)) a];
      _cells
        ..clear()
        ..addAll({for (final e in els.entries) e.key: _cellsOf(e.value)});
    });
  }

  Future<void> _open(Apiary a) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => MapScreen(
          repo: widget.repo,
          apiary: a,
          tutorial: widget.tutorial,
          onLessonDone: widget.onLessonDone,
          onLessonProgress: widget.onLessonProgress),
    ));
    await _reload();
  }

  bool _creating = false;

  /// «+ Створити карту»: одразу пасіка «Пасіка N» і її карта (без окремого
  /// екрана назви; перейменувати — олівцем на плитці).
  Future<void> _create() async {
    if (_creating) return;
    _creating = true;
    try {
      final name = widget.newApiaryName;
      final id = name == null ? await widget.repo.addApiaryQuick() : await widget.repo.addApiary(name);
      final created = await widget.repo.getApiary(id);
      if (!mounted) return;
      // змінилось, чим є корінь (карта єдиної пасіки чи список), - спершу він, тоді карта
      if (!_inLesson) {
        final count = (await widget.repo.listApiaries()).length;
        if (!mounted) return;
        final nav = Navigator.of(context);
        if (widget.root && count == 1) {
          await HomeScreen.sync();
          return;
        }
        if (!widget.root && HomeScreen.live) {
          await HomeScreen.sync();
          if (!nav.mounted) return;
          nav.popUntil((r) => r.isFirst);
          if (count == 1 || created == null) return;
          await nav.push(MaterialPageRoute<void>(builder: (_) => MapScreen(repo: widget.repo, apiary: created)));
          return;
        }
      }
      await _reload();
      if (created != null && mounted) await _open(created);
    } finally {
      _creating = false;
    }
  }

  /// Видалення пасіки — з підтвердженням (зникає вся карта з вуликами й
  /// записами), після «Видалити» — одразу й остаточно.
  /// Я тут помічник: вийти з пасіки, а не видалити її у власника.
  Future<void> _leave(Apiary a) async {
    final repo = widget.repo;
    final all = (await repo.myAccess(a.ownerId!, a.id)).any((m) => m['apiary_id'] == null);
    final gone = [for (final x in apiaries ?? const <Apiary>[]) if (x.id == a.id || (all && x.ownerId == a.ownerId)) x];
    if (!mounted) return;
    final ok = await showConfirm(context,
        title: tr.leaveApiaryTitle,
        text: tr.leaveApiaryText([for (final x in gone) '«${x.name}»'].join(', ')),
        confirmText: tr.leaveApiary);
    if (!ok || !mounted) return;
    var left = SharingService.current.available;
    try {
      if (left) await SharingService.current.leave(a);
    } catch (e) {
      debugPrint('Вийти з пасіки: $e');
      left = false;
    }
    if (!mounted) return;
    if (left) {
      await _reload();
      if (!mounted) return;
    }
    _afterGone(left ? tr.leftApiary(a.name) : tr.leaveApiaryFailed, gone: left);
  }

  /// Пасіки більше немає: повідомлення, а якщо під списком лежала її карта - у корінь.
  void _afterGone(String text, {required bool gone}) {
    final nav = Navigator.of(context);
    if (gone && !widget.root && !_inLesson && HomeScreen.live) {
      unawaited(HomeScreen.sync());
      nav.popUntil((r) => r.isFirst);
    }
    ScaffoldMessenger.of(nav.context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: SnackText(text, kind: gone ? SnackKind.info : SnackKind.error)));
  }

  Future<void> _delete(Apiary a) async {
    final ok = await showConfirm(context,
        title: tr.deleteApiaryTitle, text: tr.deleteApiaryText(a.name));
    if (!ok || !mounted) return;
    _hiding.add(a.id);
    setState(() => apiaries = [...?apiaries]..removeWhere((x) => x.id == a.id));
    // урок: пісочницю могли закрити, поки висіло підтвердження
    try {
      await widget.repo.deleteApiary(a.id);
    } catch (_) {
      if (widget.repo.db.isOpen) rethrow;
      return;
    }
    _hiding.remove(a.id);
    if (!mounted) return;
    await _reload();
    if (mounted) _afterGone(tr.apiaryDeleted(a.name), gone: true);
  }


  @override
  Widget build(BuildContext context) {
    final list = apiaries;
    // урок: системне «назад» не працює — лише кнопка вгорі ліворуч
    return PopScope(
      canPop: !widget.tutorial,
      child: Scaffold(
      drawer: widget.tutorial ? null : NavDrawer(repo: widget.repo, current: NavSection.apiaries),
      bottomNavigationBar: widget.tutorial ? null : PartBar(repo: widget.repo, part: AppPart.rounds),
      body: SafeArea(
        child: Stack(children: [
          ScreenColumn(children: [
            Builder(builder: (bc) => TopBar(
              title: tr.myApiaries,
              // ціль уроку - лише плашка «≡ Мої пасіки», а не вся шапка
              decorateTitle: (w) => TourTarget('apiaries-menu', child: w),
              onBack: widget.tutorial ? () => Navigator.of(context).pop() : null,
              onTitleTap: widget.tutorial ? null : () => Scaffold.of(bc).openDrawer(),
              help: widget.tutorial ? null : LessonHelpButton(repo: widget.repo, place: LessonPlace.apiaries),
            )),
            if (!_inLesson) ..._notices(),
            Expanded(
              child: list == null
                  ? const Center(child: CircularProgressIndicator())
                  : list.isEmpty && widget.tutorial
                      // привітання: репліка згори, пасічник (beekeeper.webp; «укуси мене
                      // бджола») на зріст займає решту екрана над низом екрана
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                          child: LayoutBuilder(builder: (context, box) => Column(
                              // репліка згори, пасічник - до низу екрана, «+» - праворуч
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            // тісний екран і найбільший шрифт: репліка зменшується, а не
                            // вилазить за край (до 3/5 висоти, решта - пасічнику)
                            Flexible(
                              flex: 3,
                              child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.topCenter,
                              child: SizedBox(
                              width: box.maxWidth,
                              child: Container(
                              key: const ValueKey('lesson-bubble'),
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                              decoration: BoxDecoration(
                                color: AppColors.popupBg,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppColors.create, width: 2),
                              ),
                              child: WholeWordsText(TextSpan(children: ApiaryListScreen.tutorialHello),
                                  style: TextStyle(color: AppColors.text, fontSize: 17, height: 1.35)),
                            ),
                            ),
                            ),
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              flex: 2,
                              child: Image.asset('assets/guide/beekeeper.webp',
                                  key: const ValueKey('hello-beekeeper'),
                                  fit: BoxFit.contain,
                                  alignment: Alignment.bottomCenter,
                                  filterQuality: FilterQuality.medium),
                            ),
                          ])),
                        )
                  : list.isEmpty
                      ? Center(
                          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
                            if (_learn && !_inLesson) ...[_learnCard(), const SizedBox(height: 16)],
                            // ведмедик розгубився: пасіки ще немає
                            Image.asset('assets/guide/bear_surprised_mess.webp',
                                width: 200, filterQuality: FilterQuality.medium),
                            const SizedBox(height: 12),
                            Text('${tr.noApiariesYet}\n${tr.tapPlusToAdd}',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.textMuted)),
                          ])),
                        )
                      : MapTileGrid(
                          itemCount: list.length,
                          // урок: кнопки під картою - цілими над карткою пасічника
                          footer: Column(children: [
                            if (!widget.tutorial) _helperButton(),
                            SizedBox(height: _inLesson ? 0 : AddFab.space),
                            if (_inLesson) const LessonSlack(),
                          ]),
                          itemBuilder: (_, i) =>
                              i == 0 ? TourTarget('apiaries-card-0', child: _tile(list[i])) : _tile(list[i]),
                        ),
            ),
          ]),
          AddFab(
            label: tr.createMapButton,
            onPressed: _create,
            // «Базові поняття»: репліка каже натиснути «+» - він в ободку
            wrap: (w) => TourTarget('apiaries-new',
                child: HoneyRing(on: widget.tutorial && (list?.isEmpty ?? false), clear: true, child: w)),
          ),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    ),
    );
  }

  /// Запрошення стати помічником і прострочені огляди - смужками вгорі (на карті єдиної пасіки цього немає:
  /// там вулики й так червоні).
  List<Widget> _notices() => [
        ValueListenableBuilder<int>(
          valueListenable: SharingService.current.pending,
          builder: (context, n, _) => n == 0
              ? const SizedBox.shrink()
              : NoticeStrip(
                  key: const ValueKey('notice-invites'), text: tr.invitesMail(n), onTap: () => showInvitations(context)),
        ),
        if (_due.isNotEmpty && _due.length != _dueHidden)
          NoticeStrip(
            key: const ValueKey('notice-due'),
            text: tr.dueTodayCount(_due.length),
            urgent: true,
            onTap: _showDue,
            onClose: () => setState(() => _dueHidden = _due.length),
          ),
      ];

  /// «Запросити помічника» - під пасіками, словами.
  Widget _helperButton() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: TourTarget(
          'apiaries-helper',
          child: PillButton(
            text: tr.addHelper,
            bg: AppColors.neutralBtn,
            fg: AppColors.text,
            height: 48,
            radius: 16,
            fontSize: 14,
            width: double.infinity,
            onPressed: () => HelpersScreen.open(context, widget.repo),
          ),
        ),
      );

  /// Плитка пасіки - та сама, що й шаблону: тап - карта, «Змінити» - дії словами.
  Widget _tile(Apiary a) => MapTile(
        name: a.name,
        cells: _cells[a.id] ?? const <SceneCell>[],
        tooltip: tr.open,
        onTap: () => _open(a),
        // чужа пасіка (я - помічник): назву, обхід і саму пасіку міняє власник
        onLongPress: a.isMine ? () => _rename(a) : null,
        onRename: a.isMine ? () => _rename(a) : null,
        onDelete: () => a.isMine ? _delete(a) : _leave(a),
        deleteLabel: a.isMine ? null : tr.leaveApiary,
        more: [
          if (a.isMine)
            ((id: 'round', icon: TablerIcons.calendar_event, label: tr.apiaryActRound, danger: false), () async {
            await editApiarySettings(context, widget.repo, a);
          }),
          ((id: 'report', icon: TablerIcons.table, label: tr.apiaryReportExcel, danger: false), () {
            showApiaryReport(context, widget.repo, a);
          }),
        ],
      );

  Future<void> _rename(Apiary a) async {
    final name = await showTextPrompt(context, title: tr.apiaryRename, initial: a.name);
    if (name == null || !mounted) return;
    await widget.repo.updateApiary(a.id, name: name);
    await _reload();
  }

  /// Клітинки для знімка: та сама логіка злиття, що й на карті.
  List<SceneCell> _cellsOf(List<MapElement> elements) {
    final items = [
      for (final e in elements)
        MergeItem<String>(
          e.id,
          e.x,
          e.y,
          '${e.groupId ?? e.id}|${e.type}|${e.isHive ? '' : (e.variant ?? '')}|${e.icon ?? ''}|${e.color ?? ''}',
        )
    ];
    final look = {
      for (final e in elements)
        e.id: (type: e.type, variant: e.variant, icon: e.icon, color: e.color)
    };
    return buildScene<String>(items: items, look: look, selected: const {});
  }
}
