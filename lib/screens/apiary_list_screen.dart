import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../logic/app_part.dart';
import '../ui/part_bar.dart';
import '../data/models.dart';
import '../data/repository.dart';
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
  const ApiaryListScreen(
      {super.key,
      required this.repo,
      this.tutorial = false,
      this.onLessonDone,
      this.onLessonProgress,
      this.newApiaryName});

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
    _reload();
  }

  @override
  void dispose() {
    widget.repo.mapChanges.removeListener(_reload);
    super.dispose();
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
      await _reload();
      if (created != null && mounted) await _open(created);
    } finally {
      _creating = false;
    }
  }

  /// Видалення пасіки — з підтвердженням (зникає вся карта з вуликами й
  /// записами), після «Видалити» — одразу й остаточно.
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
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: SnackText(tr.apiaryDeleted(a.name))));
    }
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
              help: widget.tutorial ? null : LessonHelpButton(repo: widget.repo, lessonId: 'apiaries'),
              trailingWidth: widget.tutorial ? null : 48,
              // помічники: запросити, хто вже має доступ (в уроці - ні)
              trailing: widget.tutorial
                  ? null
                  : TourTarget('apiaries-helper', child: Builder(builder: (bc) {
                      // лише значок (без напису під ним); підпис «Додати помічника» -
                      // для диктора й підказка за довгим дотиком
                      return Tooltip(
                        message: tr.addHelper,
                        child: TapZone(
                          label: tr.addHelper,
                          onTap: () => HelpersScreen.open(context, widget.repo),
                          child: Material(
                            color: AppColors.roundBtn,
                            shape: const CircleBorder(),
                            child: SizedBox.square(
                                dimension: 44,
                                child: Icon(TablerIcons.user_plus, size: 22, color: AppColors.text)),
                          ),
                        ),
                      );
                    })),
            )),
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
                          bottom: AddFab.space,
                          // урок: кнопки під картою - цілими над карткою пасічника
                          footer: context.findAncestorStateOfType<GuideHostState>() == null ? null : const LessonSlack(),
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

  /// Плитка пасіки - та сама, що й шаблону: тап - карта, олівець - назва, кошик - видалити.
  Widget _tile(Apiary a) => MapTile(
        name: a.name,
        cells: _cells[a.id] ?? const <SceneCell>[],
        tooltip: tr.open,
        onTap: () => _open(a),
        onLongPress: () => _rename(a),
        onRename: () => _rename(a),
        onDelete: () => _delete(a),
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
