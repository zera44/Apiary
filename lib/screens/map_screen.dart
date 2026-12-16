import 'dart:math' as math;
import '../logic/modules.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/models.dart';
import '../data/notes.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/cell_value.dart' show parseCellKey;
import '../logic/geometry.dart';
import '../logic/hive_objects.dart';
import '../logic/merge_layout.dart';
import '../logic/visit_reminders.dart';
import '../services/reminders.dart';
import '../ui/apiary_settings.dart';
import '../tutorial/auto_lessons.dart';
import '../ui/app_drawer.dart';
import '../ui/characteristics_panel.dart';
import '../ui/common.dart';
import '../ui/date_picker.dart' show formatDdMmYyyy;
import '../ui/first_hints.dart';
import '../ui/guide_bubble.dart';
import '../ui/hive_notes.dart';
import '../ui/icons.dart';
import 'settings_screen.dart';
import '../ui/fill_values_dialog.dart';
import '../ui/grid_view.dart';
import '../ui/scan_hive_button.dart';
import '../ui/mode_toggle.dart';
import '../ui/pill_choice.dart';
import '../ui/text_scale.dart';
import '../ui/theme.dart';
import '../tutorial/lesson.dart';
import 'history_screen.dart';
import 'parameters_screen.dart';
import 'qr_scan_screen.dart';
import 'template_editor_screen.dart';
import 'templates_screen.dart' show TemplateTile;

/// Головний екран: карта пасіки (порт map_screen.py).
///
///  * Зліва внизу: «Додати» (одразу вибір шаблону й розміщення) і
///    «Редагувати». Список шаблонів — у меню ☰ → «Шаблони».
///  * "Редагувати": натиснути на об'єкт — обрати його (разом з усією групою)
///    і тим самим дотиком перетягувати; знизу — панель дій: додати об'єкт
///    із шаблону, повернути, перейменувати, крок назад, видалити, готово.
///  * Поза режимом редагування тап по об'єкту відкриває панель
///    "Характеристики".
/// Куди веде «Зберегти й далі» у формі вулика (обхід ланцюжком).
enum NextHive {
  /// наступний вулик на карті за розташуванням (зверху вниз, зліва направо)
  order,

  /// знову камера — наступна наліпка
  qr,

  /// наступний вулик із простроченим оглядом (з нагадування чи «Сьогодні оглянути»)
  overdue,
}

/// Ключ власника значень: група вуликів чи окремий вулик (як у VisitTarget).
String ownerKeyOf(MapElement e) => e.groupId != null ? 'g:${e.groupId}' : 'e:${e.id}';

/// Колір днів до огляду: 7 і більше - зелений, 2-6 - жовтий, 1 і менше - червоний.
Color visitDaysColor(int days) => days >= 7
    ? const Color(0xFF4B8A3A)
    : days >= 2
        ? const Color(0xFFD9A21B)
        : AppColors.danger;

class MapScreen extends StatefulWidget {
  final Repository repo;
  final Apiary apiary;

  /// Одразу показати цей об'єкт і відкрити його панель (після сканування
  /// QR-коду вулика).
  final String? focusElementId;

  /// Разом із [focusElementId]: одразу відкрити форму «Оглянути» цього
  /// вулика (після сканування QR чи натискання на нагадування — людина
  /// прийшла саме заповнити).
  final bool openFill;

  /// Відсканований код, якого ще немає в базі: на карті пасічник торкається
  /// вулика — код прив'язується, і одразу відкривається огляд.
  final String? bindCode;

  /// Одразу почати «Прив'язати підряд» (з розділу «QR-код»).
  final bool bindRowOnOpen;

  /// Куди веде «Зберегти й далі».
  final NextHive next;

  /// Урок «Базові поняття» (пісочниця): пасічник веде крок за кроком,
  /// звичайні підказки першого запуску не показуються.
  final bool tutorial;

  /// Кінець уроку: пасіка [apiaryId] з пісочниці переноситься у справжні.
  /// [magic] — урок пройшов повний огляд меню («червона пігулка»), інакше
  /// «синя пігулка» (меню ще покаже справжня карта).
  final Future<void> Function(bool magic, String apiaryId)? onLessonDone;

  /// «Базові поняття»: відсоток проходження (0..99) на кожному кроці.
  final void Function(int percent)? onLessonProgress;

  /// «Продовжити» «Базові поняття»: з якого блоку (openHive / params / core) і як
  /// називається вулик, що вже стоїть у пісочниці.
  final String? resumeLesson;
  final String? resumeHive;

  /// Після «Я сам собі маг пасіки»: на справжній карті пасічник востаннє
  /// просить відкрити меню навігації (кнопка в медовому ободку).
  final bool menuTour;

  /// Урок із «Навчання» (пісочниця): пасічник веде за сценарієм [LessonController].
  final LessonController? lesson;

  /// Фон під меню головного екрана: карту лише видно - вона не стає «останньою
  /// відкритою», не показує підказок і, зникаючи, не повідомляє про зміну
  /// карти (інакше закриття будь-якого вікна над меню перепланувало б
  /// нагадування й знову питало дозвіл на сповіщення).
  final bool backdrop;

  /// Фон: інше значення - перечитати вулики на місці (без порожнього кадру).
  final int refresh;
  const MapScreen(
      {super.key,
      required this.repo,
      required this.apiary,
      this.focusElementId,
      this.openFill = false,
      this.bindCode,
      this.bindRowOnOpen = false,
      this.next = NextHive.order,
      this.tutorial = false,
      this.menuTour = false,
      this.lesson,
      this.onLessonDone,
      this.onLessonProgress,
      this.resumeLesson,
      this.resumeHive,
      this.backdrop = false,
      this.refresh = 0});

  /// Урок: на карті ще немає вуликів.
  static List<InlineSpan> get tutorialNoHives => [
    TextSpan(text: tr.mapNoHivesA),
    GuideBubble.highlight(tr.editingQuoted),
    TextSpan(text: tr.mapNoHivesB),
  ];
  @override
  State<MapScreen> createState() => _MapScreenState();
}


/// Урок: панель вулика закінчується над пасічником і його хмаркою.
const kLessonPanelBottom = 290.0;

/// Висота прикріплених кнопок картки вулика («Оглянути / Без змін»).
const kCardActionsHeight = 70.0;

/// Кроки уроку «Базові поняття» на карті.
enum _Lesson { place, congrats, openHive, inspect, magic, params, core, ask, choose, chooseDrawer, menu, drawer, gear }

/// Знімок кроку уроку «Базові поняття»: що було на екрані й у пісочниці на
/// початку кроку (для кнопки «Назад»).
class _LessonSnap {
  final _Lesson lesson;
  final bool selectMode, placed, moved, fillSaved, inspectRead, panelOpen;
  final ApiaryTemplate? pending;
  final (int, int)? target;
  final String hiveName;
  final String? panelElementId;
  final Future<Map<String, List<Map<String, Object?>>>> db;
  _LessonSnap(this.lesson, this.selectMode, this.placed, this.moved, this.fillSaved,
      this.inspectRead, this.panelOpen, this.pending, this.target, this.hiveName,
      this.panelElementId, this.db);
}

class _Undo {
  final List<MapElement>? restore;
  // ВИПРАВЛЕНО: знімок прив'язок параметрів на момент видалення — без
  // нього "крок назад" після видалення міг повернути об'єкт без
  // призначених йому (не базових) параметрів.
  final List<Map<String, Object?>>? paramRows;
  /// Прибрати ці групи (крок назад після розміщення шаблону — він дає
  /// кілька окремих об'єктів).
  final List<String>? deleteGroupIds;
  const _Undo.restore(this.restore, {this.paramRows}) : deleteGroupIds = null;
  const _Undo.deleteGroups(this.deleteGroupIds)
      : restore = null,
        paramRows = null;
}

class _Drag {
  final List<Cell> cells;
  final Set<Cell> occupied;
  Cell shown = (0, 0);
  _Drag(this.cells, this.occupied);
}

class _MapScreenState extends State<MapScreen> with SingleTickerProviderStateMixin {
  Repository get repo => widget.repo;

  /// Будь-який урок: «Базові поняття» чи урок із [MapScreen.lesson].
  bool get _guided => widget.tutorial || widget.lesson != null;

  /// Куди веде «Зберегти й далі»: як відкрили карту, а після «Сканувати
  /// вулик» - знову камера.
  late NextHive _next = widget.next;

  final grid = GridController(cellSize: 34, minCell: 18, maxCell: 56);
  List<MapElement> elements = [];

  bool selectMode = false;
  ApiaryTemplate? pendingTemplate;

  // ---- урок «Базові поняття» ----
  _Lesson _lesson = _Lesson.place;

  /// «Базові поняття» - перший відкритий урок: на першому кроці біля кнопки виходу
  /// підпис «завершити урок можна будь-коли».
  late final bool _exitHint = widget.tutorial && widget.resumeLesson == null && LessonExitHint.take();
  bool _lessonPlaced = false; // у цьому редагуванні вже поставили шаблон
  bool _fillSaved = false; // форму «Заповнити параметри» збережено
  bool _menuHint = false; // меню відкрито після уроку: одна репліка пасічника
  late bool _tourMenu = widget.menuTour; // пасічник просить відкрити меню
  bool _lessonFormOpen = false; // відкрита форма огляду (у ній свій пасічник)
  bool _chooserOpen = false; // відкрите вікно «Оберіть шаблон» (у ньому свій пасічник)
  (int, int)? _lessonTarget; // куди перетягнути щойно поставлений вулик
  bool _lessonMoved = false; // перетягнули на підсвічену клітинку
  final List<_LessonSnap> _snaps = [];
  String? _snapKey;
  bool _restoring = false;

  // ключі кнопок, які урок дозволяє натиснути (решта — під «завісою»)
  final _gateKey = GlobalKey();
  final _backKey = GlobalKey();
  final _editKey = GlobalKey();
  final _fillKey = GlobalKey();
  final _actionBarKey = GlobalKey();
  final _zoomKey = GlobalKey();
  final _menuKey = GlobalKey();
  final _panelBoxKey = GlobalKey();
  bool _inspectRead = false; // урок: перша хмарка про панель прочитана
  final _topKey = GlobalKey();

  /// Урок: що зараз можна натиснути (у координатах карти).
  bool _lessonAllows(Offset p) {
    final ref = _gateKey.currentContext?.findRenderObject();
    if (ref is! RenderBox) return true;
    bool inKey(GlobalKey k) => rectOfKey(k, ref)?.contains(p) ?? false;
    bool onHive() {
      final el = elements.where((e) => e.isHive).firstOrNull;
      if (el == null) return false;
      return mergedObjectOf(el, elements).any((c) => grid.cellRect(c.x, c.y).contains(p));
    }

    if (inKey(_backKey)) return true; // вийти з уроку можна завжди
    if (selectMode) {
      if (pendingTemplate == null) return false; // вибір шаблону — у вікні
      if (!_lessonPlaced) {
        // будь-де на карті, але не кнопки й не під хмаркою пасічника
        final bubble = lessonBubbleTop.value;
        if (bubble > 0 && p.dy >= ref.globalToLocal(Offset(0, bubble - 56)).dy) return false;
        return !inKey(_actionBarKey) && !inKey(_editKey) && !inKey(_zoomKey) && !inKey(_topKey);
      }
      if (!_lessonMoved) return onHive(); // лише тягнути свій вулик
      return inKey(_editKey); // підтвердити — перемкнути в робочий режим
    }
    switch (_lesson) {
      case _Lesson.place:
        return inKey(_editKey);
      case _Lesson.openHive:
        return !panelOpen && onHive();
      case _Lesson.inspect:
        // панель можна гортати вниз до «Оглянути»; решта кнопок у ній вимкнені
        // спершу хмарка пасічника, але панель гортати можна й тоді
        if (!_inspectRead) return panelOpen && inKey(_panelBoxKey);
        return inKey(_fillKey) || (panelOpen && inKey(_panelBoxKey));
      case _Lesson.menu:
      case _Lesson.choose:
        return inKey(_menuKey); // лише кнопка меню навігації
      case _Lesson.congrats:
      case _Lesson.magic:
      case _Lesson.params:
      case _Lesson.core:
      case _Lesson.ask:
      case _Lesson.chooseDrawer:
      case _Lesson.gear:
      case _Lesson.drawer:
        return false; // відповідь — у хмарці пасічника
    }
  }

  /// Урок: підсвічена клітинка, куди перетягнути вулик.
  List<Widget> _lessonTargetCell() {
    final t = _lessonTarget;
    if (!widget.tutorial || !selectMode || !_lessonPlaced || _lessonMoved || t == null) {
      return const [];
    }
    return [
      AnimatedBuilder(
        animation: grid,
        builder: (context, _) {
          final r = grid.cellRect(t.$1, t.$2).inflate(2);
          return Positioned.fromRect(
            key: const ValueKey('lesson-target'),
            rect: r,
            child: IgnorePointer(
              child: SpotlightHole(
                radius: 6,
                child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.create.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.create, width: 3),
                  boxShadow: [
                    BoxShadow(color: AppColors.create.withValues(alpha: 0.6), blurRadius: 10)
                  ],
                ),
              ),
              ),
            ),
          );
        },
      ),
    ];
  }
  /// Урок «Натисни на свій вулик»: медове сяйво навколо вулика.
  static const _backable = {_Lesson.place, _Lesson.congrats, _Lesson.openHive, _Lesson.inspect, _Lesson.params, _Lesson.core};

  String _stepKey() =>
      '${_lesson.index}|$selectMode|${pendingTemplate?.name}|$_lessonPlaced|$_lessonMoved|$panelOpen|$_fillSaved';

  /// Новий крок уроку (змінилась хмарка) - зберегти знімок його початку.
  /// Відсоток «Базових понять»: пройдені екрани до всіх (див. [basicsPercent]).
  int _lessonPercent() {
    switch (_lesson) {
      case _Lesson.place:
        if (!selectMode) return basicsPercent(0);
        if (pendingTemplate == null) return basicsPercent(1);
        return basicsPercent(!_lessonPlaced ? 2 : (_lessonMoved ? 4 : 3));
      case _Lesson.congrats:
        return basicsPercent(5);
      case _Lesson.openHive:
        return basicsPercent(6);
      case _Lesson.inspect:
        return basicsPercent(panelOpen ? 8 : 7);
      case _Lesson.magic:
      case _Lesson.params:
        return basicsPercent(9);
      default:
        return basicsPercent(10);
    }
  }

  int _reportedPercent = -1;

  void _trackLessonStep() {
    if (!mounted || !widget.tutorial) return;
    final pct = _lessonPercent();
    if (pct > _reportedPercent) {
      _reportedPercent = pct;
      widget.onLessonProgress?.call(pct);
    }
    if (_restoring || !repo.db.isOpen) return;
    if (!_backable.contains(_lesson)) {
      _snaps.clear();
      _snapKey = null;
      return;
    }
    final key = _stepKey();
    if (key == _snapKey) return;
    _snapKey = key;
    _snaps.add(_LessonSnap(_lesson, selectMode, _lessonPlaced, _lessonMoved, _fillSaved, _inspectRead,
        panelOpen, pendingTemplate, _lessonTarget, _lessonHive, panelElement?.id, repo.dumpAll()));
    if (_snaps.length > 40) _snaps.removeAt(0);
  }

  bool get _canLessonBack =>
      widget.tutorial && _backable.contains(_lesson) && _snaps.length > 1 && !_restoring && !_lessonFormOpen;

  /// «Назад»: екран і пісочниця - як були на початку попереднього кроку.
  Future<void> _lessonBack() async {
    if (!_canLessonBack) return;
    _restoring = true;
    setState(() {});
    final target = _snaps[_snaps.length - 2];
    try {
      final dump = await target.db;
      await repo.restoreAll(dump);
      if (!mounted) return;
      _snaps.removeLast();
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      setState(() {
        _lesson = target.lesson;
        selectMode = target.selectMode;
        pendingTemplate = target.pending;
        _lessonPlaced = target.placed;
        _lessonMoved = target.moved;
        _fillSaved = target.fillSaved;
        _inspectRead = target.inspectRead;
        _lessonTarget = target.target;
        _lessonHive = target.hiveName;
        panelOpen = false;
        selectedId = null;
        selectedGroupId = null;
        _placedGids = const {};
        _drag = null;
      });
      await _reload();
      final id = target.panelElementId;
      if (target.panelOpen && id != null && mounted) {
        final el = await repo.getElement(id);
        if (el != null) {
          await _loadPanel(el);
          if (mounted) setState(() => panelOpen = true);
        }
      }
      _snapKey = _stepKey();
      // крок повертається повністю: на кроці вибору шаблону знову відкрито вікно
      if (mounted && target.selectMode && target.pending == null && !elements.any((e) => e.isHive)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_chooserOpen) _onAddObject();
        });
      }
    } finally {
      _restoring = false;
      if (mounted) setState(() {});
    }
  }

  List<Widget> _lessonHiveGlow() {
    if (!widget.tutorial || selectMode || panelOpen || _lesson != _Lesson.openHive) {
      return const [];
    }
    final hive = elements.where((e) => e.isHive).firstOrNull;
    if (hive == null) return const [];
    final cells = mergedObjectOf(hive, elements);
    return [
      for (final c in cells)
        AnimatedBuilder(
          animation: grid,
          builder: (context, _) => Positioned.fromRect(
            key: ValueKey('lesson-hive-glow-${c.id}'),
            rect: grid.cellRect(c.x, c.y).inflate(3),
            child: IgnorePointer(
              child: SpotlightHole(
                radius: 8,
                child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.create, width: 3),
                  boxShadow: [
                    BoxShadow(color: AppColors.create.withValues(alpha: 0.7), blurRadius: 14)
                  ],
                ),
              ),
              ),
            ),
          ),
        ),
    ];
  }

  String _lessonHive = tr.hive;

  /// Підтвердити розміщення: перемикач у медовому ободку.
  bool get _lessonConfirm => widget.tutorial && selectMode && _lessonPlaced && _lessonMoved;

  /// Кнопки панелі нічого не роблять: крок уроку «Оглянути» або урок із
  /// «Навчання» (у ньому з панелі - лише «Параметри»).
  bool get _panelLocked => _lessonInspect || widget.lesson != null;

  /// Огляд: «Оглянути» на панелі в медовому ободку.
  bool get _lessonInspect => widget.tutorial && _lesson == _Lesson.inspect && panelOpen;

  /// Навчання необов'язкове: «завершити навчання» під хмаркою — на головний.
  void _finishLesson() => Navigator.of(context).popUntil((r) => r.isFirst);

  /// Урок: кроки, на яких відкривається меню навігації.
  bool get _lessonMenuOpenable => const {
        _Lesson.menu,
        _Lesson.drawer,
        _Lesson.choose,
        _Lesson.chooseDrawer,
      }.contains(_lesson);

  /// Урок: пасічник просить обрати розділ (меню - у режимі вибору).
  bool get _lessonChoosing => _lesson == _Lesson.choose || _lesson == _Lesson.chooseDrawer;

  /// Розділ обрано - меню закривається, але назад до «Відкрий меню» не повертаємось.
  bool _chosenStarted = false;

  /// Кінець знайомства з вибором розділу: пасіка з уроку стає справжньою
  /// (як після огляду меню), а поверх справжньої карти одразу - урок обраного розділу.
  Future<void> _startChosenLesson(String section) async {
    _chosenStarted = true;
    final nav = Navigator.of(context);
    await widget.onLessonDone?.call(true, widget.apiary.id);
    final id = kSectionLessons[section];
    final def = id == null ? null : guidedLessonById(id);
    if (def == null || !nav.mounted) return;
    await runGuidedLesson(nav, def);
  }

  /// Підказка пасічника для поточного кроку уроку.
  List<Widget> _lessonOverlay() {
    if (!widget.tutorial) return const [];
    // поки відкрите вікно «Оберіть шаблон» чи форма огляду — пасічник у ньому,
    // на тому ж місці (а не двоє одночасно). Саме відкрите (позначка), а не
    // «мало б бути відкритим»: інакше після «Назад» лишався екран без підказки.
    if (_chooserOpen) return const [];
    if (_lessonFormOpen) return const [];
    // увесь урок пасічник спирається на перемикач режимів
    final pose = _lesson == _Lesson.gear ? LessonPose.newspaper : LessonPose.leaning;
    final msg = _lessonMessage();
    const up = 0.0;
    // картка вулика на весь екран: хмарка над її кнопками «Оглянути / Без змін»
    final double? over = panelOpen && panelData != null
        ? kCardActionsHeight
        : null;
    // «Завершити» - під кнопкою «Продовжити» (без кнопки - без неї)
    final VoidCallback? finish = _lesson == _Lesson.congrats ? null : _finishLesson;
    if (msg == null) {
      return lessonScene(
        onBack: _canLessonBack ? _lessonBack : null,
        pose: pose, bottomInset: selectMode ? 0 : up, onFinish: finish, overBottom: over);
    }
    final (text, onTap) = msg;
    if (_lesson == _Lesson.params && !selectMode) {
      // не вистачає параметрів - урок «Групи показників» одразу або згодом
      return lessonScene(
        onBack: _canLessonBack ? _lessonBack : null,
        overBottom: over,
        pose: pose,
        bottomInset: up,
        text: text,
        onFinish: finish,
        // «Пізніше» і «Почати» - в один рядок (за браку місця рядок зменшується)
        below: Align(
          alignment: Alignment.centerRight,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
          LessonBubbleButton(
              label: tr.later, quiet: true, onPressed: () => setState(() => _lesson = _Lesson.core)),
          const SizedBox(width: 8),
          LessonBubbleButton(
              key: const ValueKey('lesson-open-params'),
              label: tr.openLesson,
              icon: TablerIcons.chevron_right,
              yellow: true,
              onPressed: () {
                TutorialRequests.afterIntro = 'params';
                widget.onLessonDone?.call(true, widget.apiary.id);
              }),
            ]),
          ),
        ),
      );
    }
    if (_lesson == _Lesson.core && !selectMode) {
      // основа Vulyk названа: далі - огляд модулів по одному й вибір
      return lessonScene(
        onBack: _canLessonBack ? _lessonBack : null,
        overBottom: over,
        pose: pose,
        bottomInset: up,
        text: text,
        // основа пройдена: лише золота «Завершити» внизу праворуч (як фінал
        // кожного уроку) - пасіка з уроку стає справжньою
        done: true,
        onContinue: () {
          final done = widget.onLessonDone;
          if (done == null) {
            _finishLesson();
          } else {
            done(true, widget.apiary.id);
          }
        },
      );
    }
    if (_lesson == _Lesson.ask && !selectMode) {
      // базові поняття пройдено: «Далі» - обрати розділ для уроку,
      // «Завершити» - кінець навчання (шаблони - в Налаштуваннях)
      return lessonScene(
        onBack: _canLessonBack ? _lessonBack : null,
        overBottom: over,
        pose: pose,
        bottomInset: up,
        text: text,
        onContinue: () => setState(() => _lesson = _Lesson.choose),
        onFinish: () => setState(() => _lesson = _Lesson.gear),
      );
    }
    if (_lesson == _Lesson.magic && !selectMode) {
      // фінал уроку: дві відповіді під хмаркою
      final done = widget.onLessonDone;
      return lessonScene(
        onBack: _canLessonBack ? _lessonBack : null,
        overBottom: over,
        pose: pose,
        bottomInset: selectMode ? 0 : up,
        text: text,
        below: Row(children: [
          Expanded(
            child: PillChoice(
              text: tr.pillBlue,
              color: kPillBlue,
              onPressed: () => setState(() => _lesson = _Lesson.menu),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: PillChoice(
              text: tr.pillRed,
              color: kPillRed,
              onPressed: done == null ? null : () => done(false, widget.apiary.id),
            ),
          ),
        ]),
      );
    }
    return lessonScene(
        onBack: _canLessonBack ? _lessonBack : null,
      overBottom: over,
      pose: pose,
      bottomInset: selectMode ? 0 : up,
      onFinish: finish,
      // перший крок: пояснити кнопку виходу (завершити урок можна будь-коли)
      finishHint: _exitHint && !selectMode && _lesson == _Lesson.place,
      text: text,
      onTap: onTap,
      onContinue: onTap,
      done: _lesson == _Lesson.congrats,
    );
  }

  /// Що каже пасічник на поточному кроці уроку (і що робить тап по хмарці),
  /// або null — мовчить.
  (List<InlineSpan>, VoidCallback?)? _lessonMessage() {
    final hasHive = elements.any((e) => e.isHive);
    if (selectMode) {
      // редагування увімкнено, шаблон ще не обрано (вікно закрили) - натиснути «+»
      if (pendingTemplate == null && !hasHive) {
        return ([TextSpan(text: tr.mapTapPlusA), GuideBubble.highlight('«+»'), TextSpan(text: tr.mapTapPlusB)], null);
      }
      if (!_lessonPlaced) {
        return ([TextSpan(text: tr.mapTapAnywhere)], null);
      }
      if (!_lessonMoved) {
        return (
[TextSpan(text: tr.mapWrongPlace)],
          null
        );
      }
      return (
        [
          TextSpan(text: tr.mapConfirmA),
          GuideBubble.highlight(tr.workModeQuoted),
          // на перемикачі лише значки: кажемо, який із них
          TextSpan(text: tr.mapConfirmB),
        ],
        null
      );
    }
    switch (_lesson) {
      case _Lesson.place:
        return hasHive ? null : (MapScreen.tutorialNoHives, null);
      case _Lesson.congrats:
        return (
          [TextSpan(text: tr.mapGoodStart)],
          // кінець уроку (після огляду меню): справжня карта зі своїм вуликом
          () => widget.onLessonDone?.call(true, widget.apiary.id)
        );
      case _Lesson.openHive:
        if (panelOpen) return null;
        return (
          [
            TextSpan(text: tr.mapNoRest),
            GuideBubble.highlight(tr.quoted(_lessonHive)),
          ],
          null
        );
      case _Lesson.params:
        return (
          [
            TextSpan(text: tr.basicsParamsA),
            GuideBubble.highlight(tr.quoted(tr.lessonParamsTitle)),
          ],
          null
        );
      case _Lesson.core:
        return (
          [
            TextSpan(text: tr.basicsCoreA),
            GuideBubble.highlight(tr.basicsCoreB),
            TextSpan(text: tr.basicsCoreC),
          ],
          null
        );
      case _Lesson.ask:
        return ([TextSpan(text: tr.mapAskContinue)], null);
      case _Lesson.choose:
        return (
          [
            TextSpan(text: tr.mapChooseSection),
            GuideBubble.highlight(tr.mapOpenNavMenu),
          ],
          null
        );
      case _Lesson.chooseDrawer:
        return null;
      case _Lesson.menu:
        return (
          [
            TextSpan(text: tr.mapTellShort),
            GuideBubble.highlight(tr.mapOpenNavMenu),
          ],
          null
        );
      case _Lesson.drawer:
        return null;
      case _Lesson.gear:
        return (
          [
            TextSpan(text: tr.mapTemplatesInA),
            GuideBubble.highlight(tr.settingsQuoted),
            TextSpan(text: tr.mapTemplatesInB),
          ],
          () => setState(() => _lesson = _Lesson.congrats)
        );
      case _Lesson.magic:
        return (
          [
            // синя - продовжити навчання, червона - завершити
            ...pillChoiceSpans(tr.mapLessonDone,
                onBlue: () => setState(() => _lesson = _Lesson.menu),
                onRed: () => widget.onLessonDone?.call(false, widget.apiary.id)),
          ],
          null
        );
      case _Lesson.inspect:
        if (!panelOpen) return null;
        // один крок: що це за картка і «Оглянути» (підсвічена, без «Далі»)
        return (
          [
            TextSpan(text: tr.mapScrollDown),
            GuideBubble.highlight(tr.mapDoInspect),
            const TextSpan(text: '.'),
          ],
          null
        );
    }
  }

  String? selectedId;
  String? selectedGroupId;
  // щойно поставлений шаблон: поки його не відпустили, усі його вулики й
  // перешкоди тягнуться/повертаються/видаляються разом. Це лише на час
  // розміщення — після цього кожен об'єкт вибирається окремо.
  Set<String> _placedGids = const {};
  final List<_Undo> undoStack = [];
  // ВИПРАВЛЕНО: захищає від гонки при швидких повторних діях (два тапи
  // "Повернути" чи два тапи розміщення шаблону підряд) — без цього друга
  // дія стартувала на застарілому [elements], ще до того, як перша
  // встигала оновити стан, і губила крок undo або дозволяла накладання
  // об'єктів.
  bool _busy = false;

  _Drag? _drag;
  bool _blocked = false;
  late final AnimationController _shake;
  Timer? _blockedFlash;

  String? _warning;
  Timer? _warnTimer;

  // панель "Характеристики"
  bool panelOpen = false;
  MapElement? panelElement;
  PanelData? panelData;

  /// Вкладка панелі (0 - характеристики, 1 - нотатки) і кількість нотаток вулика.
  int _panelTab = 0;
  int _notesCount = 0;

  /// Нотатки - лише для вулика в робочому режимі, не в уроках.
  bool get _notesOn => !_guided && !selectMode && (panelElement?.isHive ?? false);

  Future<void> _loadNotesCount() async {
    final el = panelElement;
    if (el == null || !el.isHive || !repo.db.isOpen) return;
    final n = await repo.countHiveNotes(el.entity);
    if (mounted && panelElement?.id == el.id) setState(() => _notesCount = n);
  }

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 320))
      ..addListener(() => setState(() {}));
    repo.notesChanges.addListener(_loadNotesCount);
    if (widget.tutorial) LessonLevel.reset(); // «Базові поняття»: картка на одному рівні
    if (widget.tutorial && widget.resumeLesson != null) {
      _lesson = switch (widget.resumeLesson) {
        'params' => _Lesson.params,
        'core' => _Lesson.core,
        _ => _Lesson.openHive,
      };
      _lessonHive = widget.resumeHive ?? tr.hive;
      _inspectRead = _lesson != _Lesson.openHive;
      _fillSaved = _lesson != _Lesson.openHive;
    }
    widget.lesson?.addListener(_onLessonStep);
    if (widget.lesson != null) lessonBubbleTop.addListener(_keepHivesAboveBubble);
    _init();
  }

  /// Планшет: на першому показі - 20×20 клітинок (по коротшій стороні), щоб
  /// вулики не були дрібними; віддалити можна, як завжди.
  static const tabletFitCells = 20;
  bool _fitChecked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_fitChecked) return;
    _fitChecked = true;
    // уроки - у своєму масштабі (їхні підказки розраховані на нього)
    if (!_guided && MediaQuery.sizeOf(context).shortestSide >= 600) {
      grid.fitCells = tabletFitCells;
    }
  }

  Future<void> _init() async {
    _bindCode = widget.bindCode;
    if (_bindCode != null) _warning = tr.mapTapHiveToBind;
    // «Почати» на головному екрані відкриватиме цю пасіку
    if (!widget.backdrop) unawaited(repo.setMeta('last_apiary', widget.apiary.id));
    await _reload();
    _centerOnElements();
    if (widget.backdrop) return;
    if (mounted && !_guided) await Hints.show(context, repo, Hints.map);
    if (widget.lesson != null) {
      if (mounted) setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) => _resumeLesson());
      return;
    }
    if (widget.bindRowOnOpen && mounted) {
      await _bindQrInRow();
      return;
    }
    final focusId = widget.focusElementId;
    if (focusId != null && mounted) {
      final el = elements.where((e) => e.id == focusId).firstOrNull;
      if (el != null) {
        grid.centerOnGrid(el.x + 0.5, el.y + 0.5);
        if (widget.openFill && el.isHive && mounted) {
          await _fillThenPanel(el);
        } else {
          await _onInfoRequest(el);
        }
      }
    }
  }

  /// В уроці карта сама зсувається вгору, щоб вулики не ховались під хмаркою
  /// пасічника (і над її «Завершити»).
  void _keepHivesAboveBubble() {
    if (!mounted || widget.lesson == null || panelOpen || _drag != null) return;
    final bubble = lessonBubbleTop.value;
    if (bubble <= 0 || elements.isEmpty || grid.viewSize.isEmpty) return;
    final box = context.findRenderObject();
    final originY = box is RenderBox && box.attached ? box.localToGlobal(Offset.zero).dy : 0.0;
    final limit = bubble - originY - 64;
    var low = double.negativeInfinity, high = double.infinity;
    for (final e in elements) {
      final r = grid.cellRect(e.x, e.y);
      if (r.bottom > low) low = r.bottom;
      if (r.top < high) high = r.top;
    }
    var shift = low - limit;
    if (shift <= 0.5) return;
    // не вище за шапку
    shift = math.min(shift, high - (MediaQuery.paddingOf(context).top + 90));
    if (shift > 0.5) grid.panBy(Offset(0, -shift));
  }

  /// Вулики посередині екрана.
  void _centerOnElements() {
    if (elements.isEmpty) return;
    var minX = elements.first.x, maxX = minX, minY = elements.first.y, maxY = minY;
    for (final e in elements) {
      if (e.x < minX) minX = e.x;
      if (e.x > maxX) maxX = e.x;
      if (e.y < minY) minY = e.y;
      if (e.y > maxY) maxY = e.y;
    }
    grid.centerOnGrid((minX + maxX + 1) / 2, (minY + maxY + 1) / 2);
  }

  @override
  void didUpdateWidget(MapScreen old) {
    super.didUpdateWidget(old);
    if (widget.backdrop && widget.refresh != old.refresh) unawaited(_refreshBackdrop());
  }

  Future<void> _refreshBackdrop() async {
    await _reload();
    if (mounted) _centerOnElements();
  }

  @override
  void dispose() {
    repo.notesChanges.removeListener(_loadNotesCount);
    widget.lesson?.removeListener(_onLessonStep);
    if (widget.lesson != null) lessonBubbleTop.removeListener(_keepHivesAboveBubble);
    // огляд меню закрито (знайомство скінчилось) - шрифт знову користувацький
    if (widget.menuTour) AppTextScale.endIntro();
    _shake.dispose();
    _warnTimer?.cancel();
    _blockedFlash?.cancel();
    grid.dispose();
    // список пасік оновить мініатюру цієї карти (фон нічого не змінює)
    if (!widget.backdrop) repo.mapChanges.value++;
    super.dispose();
  }

  Future<void> _reload() async {
    if (!repo.db.isOpen) return; // урок: пісочницю вже закрили
    final els = await repo.listElements(widget.apiary.id);
    final overdue = await _loadOverdue();
    if (!mounted) return;
    setState(() {
      elements = els;
      _overdue = overdue;
      _blocked = false;
      // урок: вулик уже на підсвіченій клітинці
      final t = _lessonTarget;
      if (widget.tutorial && t != null && !_lessonMoved &&
          els.any((e) => e.isHive && e.x == t.$1 && e.y == t.$2)) {
        _lessonMoved = true;
      }
    });
  }

  /// Вулики (ключі власників) із простроченим оглядом — червоний ободок.
  Set<String> _overdue = const {};

  /// Обхід цієї пасіки: вулики з власною періодичністю (кружечок з днями) і
  /// періодичність усієї пасіки (квадрат угорі праворуч).
  List<VisitTarget> _visitHere = const [];
  int? _apiaryPeriod;

  Future<Set<String>> _loadOverdue() async {
    final now = DateTime.now();
    final all = await repo.visitTargets();
    _visitHere = [for (final t in all) if (t.apiaryId == widget.apiary.id) t];
    _apiaryPeriod = (await repo.getApiary(widget.apiary.id))?.visitPeriod;
    return {
      for (final t in all)
        if (dueReminder(t, now: now) != null) t.key
    };
  }

  /// Днів до загального обходу пасіки: найменше серед вуликів, що йдуть за
  /// періодичністю пасіки; null - періодичність пасіки не задано.
  int? get _apiaryDaysLeft {
    final p = _apiaryPeriod;
    if (p == null || p <= 0) return null;
    final now = DateTime.now();
    int? best;
    for (final t in _visitHere) {
      if (t.ownPeriod) continue;
      final d = visitDaysLeft(t, now);
      if (d != null && (best == null || d < best)) best = d;
    }
    return best ?? p;
  }

  /// Кружечки на вуликах із власною періодичністю: {id клітинки: (днів, колір)}.
  Map<String, (String, Color)> get _visitBadges {
    final now = DateTime.now();
    final left = <String, int>{
      for (final t in _visitHere)
        if (t.ownPeriod && visitDaysLeft(t, now) != null) t.key: visitDaysLeft(t, now)!
    };
    if (left.isEmpty) return const {};
    return {
      for (final e in elements)
        if (e.isHive && left.containsKey(ownerKeyOf(e)))
          e.id: ('${left[ownerKeyOf(e)]}', visitDaysColor(left[ownerKeyOf(e)]!))
    };
  }

  Future<void> _refreshOverdue() async {
    final o = await _loadOverdue();
    if (!mounted) return;
    setState(() {
      _overdue = o;
      _sceneBase = null; // перебудувати сцену з новими ободками
    });
  }

  // ---------------------------------------------------------------------
  // вибір
  // ---------------------------------------------------------------------

  List<MapElement> get selection {
    if (selectedGroupId != null) {
      final gids = _selGids;
      return elements.where((e) => gids.contains(e.groupId)).toList();
    }
    if (selectedId != null) return elements.where((e) => e.id == selectedId).toList();
    return const [];
  }

  Set<String> get _selGids => selectedGroupId == null
      ? const {}
      : (_placedGids.contains(selectedGroupId) ? _placedGids : {selectedGroupId!});

  bool get hasSelection => selectedGroupId != null || selectedId != null;

  MapElement? _elementAt((int, int) cell) {
    for (final e in elements) {
      if (e.x == cell.$1 && e.y == cell.$2) return e;
    }
    return null;
  }

  void _select(MapElement el) {
    if (el.groupId == null || !_placedGids.contains(el.groupId)) _placedGids = const {};
    if (el.groupId != null) {
      selectedGroupId = el.groupId;
      selectedId = null;
    } else {
      selectedId = el.id;
      selectedGroupId = null;
    }
  }

  // ---------------------------------------------------------------------
  // дотики по карті
  // ---------------------------------------------------------------------

  /// Довгий дотик до об'єкта: одразу режим редагування, об'єкт обрано й
  /// його можна тягнути тим самим дотиком (без «Редагувати» й вибору шаблону).
  bool _onLongPress(GridPress p) {
    // урок: довгий дотик вивів би з кроку й заблокував завісу
    if (widget.tutorial || _busy || _elementAt(p.cell) == null) return false;
    if (!selectMode) _enterEdit();
    return _onPressDown(p);
  }

  bool _onPressDown(GridPress p) {
    // поки триває інша дія (запис у базу), нове перетягування не починаємо —
    // воно спиралось би на застарілий список об'єктів
    // у режимі розміщення шаблону теж: щойно поставлений (чи будь-який
    // інший) об'єкт можна одразу перетягнути; тап по порожньому — новий
    if (!selectMode || _busy) return false;
    final match = _elementAt(p.cell);
    if (match == null) return false;
    // вибір і початок перетягування — одним дотиком
    setState(() {
      _select(match);
      panelOpen = false; // панель властивостей - лише для щойно обраного
    });
    final sel = selection;
    final ids = {for (final e in sel) e.id};
    _drag = _Drag(
      [for (final e in sel) (e.x, e.y)],
      {for (final e in elements) if (!ids.contains(e.id)) (e.x, e.y)},
    );
    return true;
  }

  /// Урок: клітинка під хмаркою пасічника - вулик туди не поставити.
  bool _underLessonBubble(int x, int y) {
    if (!widget.tutorial && widget.lesson == null) return false;
    final bubble = lessonBubbleTop.value;
    final ref = _gateKey.currentContext?.findRenderObject();
    if (bubble <= 0 || ref is! RenderBox) return false;
    final limit = ref.globalToLocal(Offset(0, bubble - 56)).dy;
    return grid.cellRect(x, y).bottom > limit;
  }

  /// Куди стане об'єкт: найближча клітинка, якщо там вільно; інакше
  /// лишається в останній вільній позиції.
  (Cell, bool) _dragTarget(Offset delta) {
    final d = _drag!;
    final cand = grid.screenDeltaToCells(delta);
    final hit = d.cells.any((c) =>
        d.occupied.contains((c.$1 + cand.$1, c.$2 + cand.$2)) ||
        _underLessonBubble(c.$1 + cand.$1, c.$2 + cand.$2));
    return hit ? (d.shown, true) : (cand, false);
  }

  void _onPressMove(Offset delta) {
    if (_drag == null) return;
    final (target, blocked) = _dragTarget(delta);
    setState(() => _drag!.shown = target);
    if (blocked != _blocked) {
      setState(() => _blocked = blocked);
      if (blocked) {
        _shake.forward(from: 0);
        _showWarning(tr.mapCellHasOther);
      } else {
        _clearWarning();
      }
    }
  }

  Future<void> _onPressUp(Offset delta) async {
    final d = _drag;
    if (d == null) return;
    if (_busy) {
      setState(() {
        _drag = null;
        _blocked = false;
      });
      _clearWarning();
      return;
    }
    final (target, _) = _dragTarget(delta);
    final releasedBlocked = _blocked;
    // _drag лишається, поки база не оновиться: об'єкт показується на новому
    // місці без "стрибка" назад на кілька кадрів
    setState(() => _busy = true);
    try {
      final (dx, dy) = target;
      if (dx != 0 || dy != 0) {
        final sel = selection;
        final ids = {for (final e in sel) e.id};
        // перевірка по СВІЖОМУ стану: поки один палець тягнув, другим могли
        // повернути фігуру чи "кроком назад" відновити інший об'єкт
        final occupied = {for (final e in elements) if (!ids.contains(e.id)) (e.x, e.y)};
        final sameShape = sel.length == d.cells.length && sel.every((e) => d.cells.contains((e.x, e.y)));
        final free = sel.isNotEmpty &&
            sameShape &&
            !sel.any((e) => occupied.contains((e.x + dx, e.y + dy)));
        if (!free) {
          _showWarning(tr.mapCellHasOther, duration: const Duration(seconds: 1));
        } else if (selectedGroupId != null) {
          _pushUndo(_Undo.restore(sel));
          for (final gid in _selGids) {
            await repo.moveGroup(gid, dx, dy);
          }
        } else if (selectedId != null) {
          final el = sel.first;
          _pushUndo(_Undo.restore([el]));
          await repo.moveElement(el.id, el.x + dx, el.y + dy);
        }
      }
      final els = await repo.listElements(widget.apiary.id);
      if (!mounted) return;
      // нові позиції й зняття зсуву — одним кадром
      setState(() {
        elements = els;
        _drag = null;
        _blocked = false;
        // урок: вулик перетягнули на підсвічену клітинку
        final t = _lessonTarget;
        if (widget.tutorial && t != null && !_lessonMoved &&
            els.any((e) => e.isHive && e.x == t.$1 && e.y == t.$2)) {
          _lessonMoved = true;
        }
      });
      if (releasedBlocked) {
        _showWarning(tr.mapCellHasOther, duration: const Duration(seconds: 1));
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _drag = null;
        });
      }
    }
  }

  Future<void> _onTap(GridPress p) async {
    if (_bindPick) {
      final hit = _elementAt(p.cell);
      if (hit != null && hit.isHive) _toggleBind(hit);
      return;
    }
    if (!selectMode) {
      final hit = _elementAt(p.cell);
      if (_bindCode != null) {
        if (hit != null && hit.isHive) await _bindScannedTo(hit);
        return; // чекаємо вулик для коду
      }
      await _onInfoRequest(hit);
      return;
    }
    final tpl = pendingTemplate;
    if (_busy) return;
    if (tpl == null) {
      // тап по стрілці біля обраного (сусідня клітинка) — зсув на клітинку
      final step = _nudgeStep(p.cell);
      if (step != null) await _nudge(step.$1, step.$2);
      return;
    }
    // порожній шаблон (без жодної клітинки) не має що розміщувати
    if (!tpl.cells.keys.any((k) => parseCellKey(k) != null)) {
      _showWarning(tr.mapTemplateEmpty, duration: const Duration(seconds: 1));
      return;
    }
    setState(() => _busy = true);
    try {
      final (gx, gy) = p.cell;
      // заборонити розміщення поверх існуючого об'єкта
      final occupied = {for (final e in elements) (e.x, e.y)};
      for (final key in tpl.cells.keys) {
        final parts = key.split(',');
        if (parts.length != 2) continue;
        final col = int.tryParse(parts[0]) ?? 0, row = int.tryParse(parts[1]) ?? 0;
        if (occupied.contains((gx + col, gy - row))) {
          _showWarning(tr.mapCellBusy, duration: const Duration(seconds: 1));
          return;
        }
      }
      // одна дія — кілька окремих об'єктів (кожен вулик і перешкода окремо)
      final gids = await repo.placeTemplate(widget.apiary.id, tpl.cells, gx, gy, name: tpl.name);
      if (gids.isEmpty) return;
      _pushUndo(_Undo.deleteGroups(gids));
      selectedId = null;
      selectedGroupId = gids.first; // щойно поставлений шаблон обраний цілим
      _placedGids = {...gids};
      if (widget.tutorial) {
        _lessonPlaced = true;
        // урок: сусідня вільна клітинка — сюди перетягнути
        final occupied = {for (final e in elements) (e.x, e.y)};
        _lessonTarget = [(gx + 1, gy), (gx - 1, gy), (gx, gy + 1), (gx, gy - 1)]
            .firstWhere((c) => !occupied.contains(c), orElse: () => (gx + 2, gy));
      }
      await _reload();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Напрямок зсуву, якщо [cell] — сусідня клітинка збоку від обраного
  /// (там, де намальовано стрілку); інакше null.
  (int, int)? _nudgeStep(Cell cell) {
    final sel = selection;
    if (sel.isEmpty) return null;
    var minX = sel.first.x, maxX = minX, minY = sel.first.y, maxY = minY;
    for (final e in sel) {
      if (e.x < minX) minX = e.x;
      if (e.x > maxX) maxX = e.x;
      if (e.y < minY) minY = e.y;
      if (e.y > maxY) maxY = e.y;
    }
    final (cx, cy) = cell;
    final inRows = cy >= minY && cy <= maxY, inCols = cx >= minX && cx <= maxX;
    if (inRows && cx == maxX + 1) return (1, 0);
    if (inRows && cx == minX - 1) return (-1, 0);
    if (inCols && cy == maxY + 1) return (0, 1);
    if (inCols && cy == minY - 1) return (0, -1);
    return null;
  }

  /// Зсув обраного на одну клітинку (стрілки біля об'єкта).
  Future<void> _nudge(int dx, int dy) async {
    final sel = selection;
    if (sel.isEmpty) return;
    final ids = {for (final e in sel) e.id};
    final occupied = {for (final e in elements) if (!ids.contains(e.id)) (e.x, e.y)};
    if (sel.any((e) => occupied.contains((e.x + dx, e.y + dy)))) {
      _flashBlocked();
      _showWarning(tr.mapCellHasOther, duration: const Duration(seconds: 2));
      return;
    }
    setState(() => _busy = true);
    try {
      if (selectedGroupId != null) {
        _pushUndo(_Undo.restore(sel));
        for (final gid in _selGids) {
          await repo.moveGroup(gid, dx, dy);
        }
      } else if (selectedId != null) {
        final el = sel.first;
        _pushUndo(_Undo.restore([el]));
        await repo.moveElement(el.id, el.x + dx, el.y + dy);
      }
      await _reload();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------------------------------------------------------------------
  // попередження / статус
  // ---------------------------------------------------------------------

  void _showWarning(String text, {Duration? duration}) {
    if (!mounted) return;
    _warnTimer?.cancel();
    setState(() => _warning = text);
    if (duration != null) {
      _warnTimer = Timer(duration, _clearWarning);
    }
  }

  void _clearWarning() {
    _warnTimer?.cancel();
    if (mounted) setState(() => _warning = null);
  }

  String get _statusText {
    if (_bindPick) return tr.bindPickHint;
    // перегляд: сірої підказки «Оглянути: N вуликів» немає - за неї червоні ободки,
    // кружечки днів і квадрат обходу пасіки
    if (!selectMode) return '';
    // в уроці сірої підказки немає: за неї говорить хмарка пасічника
    if (_guided) return '';
    if (pendingTemplate != null) {
      return tr.mapPlaceTemplate(pendingTemplate!.name);
    }
    if (selectedGroupId != null) {
      final sel = selection;
      final label = sel.map((e) => e.label).firstWhere((l) => l != null && l.isNotEmpty,
          orElse: () => null);
      return label ?? tr.mapGroupN(sel.length);
    }
    if (selectedId != null) {
      final el = selection.firstOrNull;
      if (el == null) return '';
      return (el.label?.isNotEmpty ?? false) ? el.label! : (el.isHive ? tr.hive : tr.obstacle);
    }
    return tr.mapChooseHive;
  }

  void _flashBlocked() {
    _blockedFlash?.cancel();
    setState(() => _blocked = true);
    _shake.forward(from: 0);
    _blockedFlash = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _blocked = false);
    });
  }

  // ---------------------------------------------------------------------
  // undo
  // ---------------------------------------------------------------------

  void _pushUndo(_Undo u) {
    undoStack.add(u);
    if (undoStack.length > 30) undoStack.removeAt(0);
  }

  Future<void> _onUndo() async {
    if (undoStack.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final u = undoStack.removeLast();
      if (u.restore != null) {
        await repo.restoreElements(u.restore!);
        if (u.paramRows != null && u.paramRows!.isNotEmpty) {
          await repo.restoreParameterBindings(u.paramRows!);
        }
      } else if (u.deleteGroupIds != null) {
        for (final gid in u.deleteGroupIds!) {
          await repo.deleteGroup(gid);
        }
        if (u.deleteGroupIds!.contains(selectedGroupId)) selectedGroupId = null;
      }
      _placedGids = const {};
      await _reload();
      // вибір міг зникнути (об'єкта більше немає)
      if (selectedId != null && !elements.any((e) => e.id == selectedId)) selectedId = null;
      if (selectedGroupId != null && !elements.any((e) => e.groupId == selectedGroupId)) {
        selectedGroupId = null;
      }
      // урок: крок повертається разом із дією (поставили/перемістили заново)
      if (widget.tutorial && mounted) {
        final t = _lessonTarget;
        setState(() {
          if (!elements.any((e) => e.isHive)) {
            _lessonPlaced = false;
            _lessonMoved = false;
            _lessonTarget = null;
          } else if (t != null && !elements.any((e) => e.isHive && e.x == t.$1 && e.y == t.$2)) {
            _lessonMoved = false;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------------------------------------------------------------------
  // режим редагування і дії
  // ---------------------------------------------------------------------

  void _enterEdit() {
    setState(() {
      _lessonPlaced = false;
      _lessonMoved = false;
      _lessonTarget = null;
      panelOpen = false;
      selectMode = true;
      selectedId = null;
      selectedGroupId = null;
      _placedGids = const {};
    });
  }

  void _exitEdit() {
    // урок: вулик поставили й підтвердили — далі відкрити його
    if (widget.tutorial && _lesson == _Lesson.place && elements.any((e) => e.isHive)) {
      final hive = elements.firstWhere((e) => e.isHive);
      _lessonHive = (hive.label?.trim().isNotEmpty ?? false) ? hive.label!.trim() : tr.hive;
      _lesson = _Lesson.openHive;
    }
    // «Відмінити» під видаленням діє лише в режимі редагування
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      selectMode = false;
      panelOpen = false;
      pendingTemplate = null;
      selectedId = null;
      selectedGroupId = null;
      _placedGids = const {};
      undoStack.clear();
    });
    _clearWarning();
  }

  /// Позначка "користувач натиснув «Створити шаблон»" у діалозі вибору.
  static final ApiaryTemplate _createTemplate =
      ApiaryTemplate(id: '', name: '', width: 0, height: 0, cells: const {});

  /// Урок: під вікном вибору шаблону — пасічник: «Я трохи про тебе
  /// потурбувався. Створив «Вулик» і «Лежак». Обери «Вулик»» (назви
  /// шаблонів — жирним медовим).
  Widget _withTutorialGuide(List<ApiaryTemplate> templates, Widget dialog) {
    if (!widget.tutorial || templates.isEmpty) return dialog;
    final names = [for (final t in templates) t.name];
    final pick = names.contains('Вулик') ? 'Вулик' : names.first;
    // радимо перший — його й називаємо першим
    names
      ..remove(pick)
      ..insert(0, pick);
    final spans = <InlineSpan>[
      TextSpan(text: tr.mapTemplatesCreatedA),
      for (var i = 0; i < names.length; i++) ...[
        if (i > 0) TextSpan(text: i == names.length - 1 ? tr.and : ', '),
        GuideBubble.highlight(tr.quoted(names[i])),
      ],
      TextSpan(text: tr.mapTemplatesCreatedB),
      GuideBubble.highlight(tr.quoted(pick)),
    ];
    return Stack(children: [
      // вікно вибору — вище, щоб пасічник унизу його не закривав
      Positioned.fill(child: Padding(padding: const EdgeInsets.only(bottom: 300), child: dialog)),
      // те саме місце, що й на карті: і карта, і вікно (showDialog) — у SafeArea,
      // тож системний відступ знизу вже врахований
      ...lessonScene(
          pose: LessonPose.leaning, text: spans, onFinish: _finishLesson),
    ]);
  }

  Future<void> _onAddObject() async {
    final templates = await repo.listTemplates();
    if (!mounted) return;
    // урок: вибрати можна лише запропонований шаблон, закрити вікно — ні
    final lessonPick = widget.tutorial && templates.isNotEmpty
        ? (templates.where((t) => t.name == 'Вулик').firstOrNull ?? templates.first)
        : null;
    if (mounted) setState(() => _chooserOpen = true);
    final picked = await showDialog<ApiaryTemplate>(
      context: context,
      barrierDismissible: lessonPick == null,
      builder: (ctx) => PopScope(
          canPop: lessonPick == null,
          child: _withTutorialGuide(
          templates,
          AlertDialog(
        // ширше за звичайне вікно — щоб плитки шаблонів по 2 в ряд були більшими
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(tr.mapChooseTemplate),
        content: SizedBox(
          width: 274,
          child: templates.isEmpty
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(tr.mapNoTemplate,
                      textAlign: TextAlign.center, style: TextStyle(color: AppColors.text)),
                  const SizedBox(height: 16),
                  PillButton(
                    text: tr.templateCreate,
                    bg: AppColors.accent,
                    height: 44,
                    width: double.infinity,
                    onPressed: () => Navigator.pop(ctx, _createTemplate),
                  ),
                ])
              // плитки — ті самі, що в списку «Шаблони» (мініатюра й розмір)
              // (Wrap, а не GridView: вікно міряє вміст, а сітка цього не вміє)
              : SingleChildScrollView(
                  // як усюди ([MapTileGrid]): по 2 в ряд, мініатюра квадратна,
                  // над нею назва до двох рядків
                  child: Wrap(spacing: 8, runSpacing: 10, children: [
                    for (final t in templates)
                      SizedBox(
                        width: (274 - 8) / 2,
                        height: MediaQuery.textScalerOf(ctx).scale(13) * 1.25 * 2 + 5 + (274 - 8) / 2,
                        // урок: потрібну плитку обведено медовим
                        child: HoneyRing(
                          on: lessonPick != null && t.id == lessonPick.id,
                          radius: 20,
                          child: TemplateTile(
                            template: t,
                            onTap: lessonPick != null && t.id != lessonPick.id
                                ? null
                                : () => Navigator.pop(ctx, t),
                          ),
                        ),
                      ),
                  ]),
                ),
        ),
      ))),
    ).whenComplete(() {
      if (mounted) setState(() => _chooserOpen = false);
    });
    if (picked == null) return;
    if (identical(picked, _createTemplate)) {
      // "Створити шаблон" → екран "Новий шаблон"; якщо шаблон з'явився —
      // одразу знову показуємо вибір, щоб його можна було поставити на карту
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => TemplateEditorScreen(repo: repo),
      ));
      if (!mounted) return;
      if ((await repo.listTemplates()).isNotEmpty && mounted) await _onAddObject();
      return;
    }
    setState(() {
      pendingTemplate = picked;
      selectedId = null;
      selectedGroupId = null;
      _placedGids = const {};
    });
  }

  Future<void> _onRotate() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (selectedGroupId != null) {
        final els = selection;
        if (els.isEmpty) return;
        // спершу перевіряємо, чи повернута фігура не накладеться на інший об'єкт
        final newPos = rotatedPositions({for (final e in els) e.id: (e.x, e.y)});
        final ids = {for (final e in els) e.id};
        final occupied = {for (final e in elements) if (!ids.contains(e.id)) (e.x, e.y)};
        if (newPos.values.any(occupied.contains)) {
          _showWarning(tr.mapNoRoomRotate, duration: const Duration(seconds: 1));
          _flashBlocked();
          return;
        }
        _pushUndo(_Undo.restore(els));
        await repo.rotateGroups(_selGids.toList());
      } else if (selectedId != null) {
        final el = selection.firstOrNull;
        if (el == null) return;
        _pushUndo(_Undo.restore([el]));
        await repo.rotateElement(el.id);
      }
      await _reload();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _onDelete() async {
    final sel = selection;
    if (sel.isEmpty || _busy) return;
    final isGroup = selectedGroupId != null;
    // без «Точно видалити?»: одразу, а внизу «Відмінити»
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      // ВИПРАВЛЕНО: знімок прив'язок параметрів ПЕРЕД видаленням, щоб
      // "крок назад" міг відновити їх, навіть якщо фонова синхронізація
      // встигне остаточно прибрати їх із бази до натискання undo.
      final paramRows = [
        for (final e in sel) ...await repo.attachedParameterRows(e.entity),
      ];
      _pushUndo(_Undo.restore(sel, paramRows: paramRows));
      if (isGroup) {
        for (final gid in _selGids) {
          await repo.deleteGroup(gid);
        }
      } else {
        await repo.deleteElement(sel.first.id);
      }
      selectedId = null;
      selectedGroupId = null;
      _placedGids = const {};
      await _reload();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
        content: SnackText(isGroup ? tr.mapGroupDeleted : tr.mapObjectDeleted),
        duration: const Duration(seconds: 5),
        // з дією SnackBar інакше висить, доки не натиснуть — а видалення має
        // завершитись само через 5 с
        persist: false,
        action: SnackBarAction(
          label: tr.undoDelete,
          onPressed: () {
            if (mounted) _onUndo();
          },
        ),
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------------------------------------------------------------------
  // панель "Характеристики"
  // ---------------------------------------------------------------------

  /// Режим редагування: панель властивостей (назва, значок, колір, параметри)
  /// обраного об'єкта.
  Future<void> _openProperties() async {
    final el = selection.firstOrNull;
    if (el == null || _busy) return;
    await _loadPanel(el);
    if (!mounted) return;
    setState(() => panelOpen = true);
  }

  Future<void> _onInfoRequest(MapElement? el) async {
    if (el == null) {
      if (panelOpen) setState(() => panelOpen = false);
      return;
    }
    // той самий об'єкт (будь-яка його клітинка) — закрити; інший вулик тієї ж
    // групи — показати його (QR-код у панелі — свій для кожного вулика)
    if (panelOpen &&
        panelElement != null &&
        mergedObjectOf(panelElement!, elements).any((e) => e.id == el.id)) {
      setState(() => panelOpen = false);
      return;
    }
    await _loadPanel(el);
    if (!mounted) return;
    setState(() {
      panelOpen = true;
      // урок: відкрили свій вулик — тепер огляд
      if (_lesson == _Lesson.openHive && el.isHive) {
        _lesson = _Lesson.inspect;
        _inspectRead = true; // окремої хмарки «Це картка вулика» більше немає
      }
    });
    if (_isLessonHive(el)) widget.lesson?.advance(1, 2);
    if (!_guided) await Hints.show(context, repo, Hints.panel);
  }

  Future<void> _loadPanel(MapElement el) async {
    final fresh = await repo.getElement(el.id) ?? el;
    final entity = fresh.entity;
    String title;
    if (fresh.groupId != null) {
      final members = await repo.getGroupElements(fresh.groupId!);
      title = members.map((e) => e.label).firstWhere((l) => l != null && l.isNotEmpty,
              orElse: () => null) ??
          (fresh.isHive ? tr.hive : tr.obstacle);
    } else {
      title = (fresh.label?.isNotEmpty ?? false) ? fresh.label! : (fresh.isHive ? tr.hive : tr.obstacle);
    }
    final params = await repo.attachedParameters(entity, elType: fresh.type);
    final latest = await repo.latestParameterValues(entity);
    // «Кількість днів до обходу» - розрахункове значення
    if (fresh.isHive) {
      final leftId = await repo.baseParameterId('hive', 'visit_left');
      if (leftId != null) {
        final left = await repo.daysToVisit(entity);
        latest[leftId] = left?.toString();
      }
    }
    final last = await repo.lastUpdated(entity);
    final groups = await repo.paramGroups();
    // «Періодичність обходу» на панелі не показуємо: вона у вікні «Кількість днів до обходу».
    // Лише коли її самі поклали в групу (урок «Групи показників» - в «Обходи») - у групі,
    // зі значенням, що діє (своє чи пасіки)
    final periodId = fresh.isHive ? await repo.baseParameterId('hive', 'visit_period') : null;
    final periodGrouped = periodId != null && groups.any((g) => g.ids.contains(periodId));
    final hidePeriod = periodGrouped ? null : periodId;
    if (periodGrouped) {
      final key = entity.groupId != null ? 'g:${entity.groupId}' : 'e:${entity.elementId}';
      final t = (await repo.visitTargets()).where((t) => t.key == key).firstOrNull;
      if (t?.periodDays != null) latest[periodId] = '${t!.periodDays}';
    }
    // вулик на кілька клітинок — один код на весь вулик
    final qr = fresh.isHive
        ? await repo.qrForObject(hiveObjectOf(fresh, elements))
        : await repo.qrForElement(fresh);
    final qrNum = qr == null ? null : await repo.qrNumberOf(qr);
    final notesCount = fresh.isHive ? await repo.countHiveNotes(entity) : 0;
    if (!mounted) return;
    setState(() {
      _notesCount = notesCount;
      panelElement = fresh;
      panelData = PanelData(
        type: fresh.type,
        variant: fresh.variant,
        icon: fresh.icon,
        color: fresh.color,
        title: title,
        params: [for (final p in params) if (p.id != hidePeriod) (p, latest[p.id])],
        placed: true,
        lastUpdated: last,
        qrCode: qr,
        qrNumber: qrNum,
        groups: groups,
      );
    });
  }

  bool _panelBusy = false;

  /// Дія панелі, яка не запускається вдруге, поки перша не завершилась.
  Future<void> _panelGuard(Future<void> Function() action) async {
    if (_panelBusy) return;
    _panelBusy = true;
    try {
      await action();
    } finally {
      _panelBusy = false;
    }
  }

  /// Повернення з екранів, відкритих через меню ☰ (шаблони, характеристики,
  /// генератор QR): дані могли змінитись — оновити карту, панель і шаблон,
  /// обраний для розміщення.
  Future<void> _afterExternalChange() async {
    if (!mounted) return;
    final tpl = pendingTemplate;
    if (tpl != null) {
      final fresh = (await repo.listTemplates()).where((t) => t.id == tpl.id).firstOrNull;
      if (!mounted) return;
      setState(() => pendingTemplate = fresh);
      if (fresh == null) _showWarning(tr.mapTemplateDeleted, duration: const Duration(seconds: 1));
    }
    if (panelOpen && panelElement != null) {
      await _refreshPanel();
    } else {
      await _reload();
    }
  }

  Future<void> _refreshPanel() async {
    await _reload();
    final el = panelElement;
    if (el != null) await _loadPanel(el);
  }

  Future<void> _panelRename() async {
    final el = panelElement;
    if (el == null) return;
    final name = await showTextPrompt(context,
        title: tr.mapRenameObject, initial: panelData?.title ?? '');
    if (name == null) return;
    if (el.groupId != null) {
      await repo.renameGroup(el.groupId!, name);
    } else {
      await repo.updateElement(el.id, {'label': name});
    }
    await _refreshPanel();
  }

  Future<void> _panelIcon() async {
    final el = panelElement;
    if (el == null) return;
    final r = await pickIcon(context, elType: el.type); // лише іконки свого типу
    if (r == null) return;
    // лише цей об'єкт (усі його злиті клітинки), а не вся група: інші вулики
    // й перешкоди шаблону зберігають свій вигляд
    await repo.updateElements(
        [for (final e in mergedObjectOf(el, elements)) e.id], {'icon': r.$1});
    await _refreshPanel();
  }

  Future<void> _panelColor() async {
    final el = panelElement;
    if (el == null) return;
    final r = await pickObjectColor(context);
    if (r == null) return;
    await repo.updateElements(
        [for (final e in mergedObjectOf(el, elements)) e.id], {'color': r.$1});
    await _refreshPanel();
  }

  /// «Вигляд» вулика: назва, значок і колір в одному вікні знизу.
  Future<void> _panelAppearance() async {
    final el = panelElement;
    final d = panelData;
    if (el == null || d == null) return;
    final r = await showAppearanceSheet(context,
        type: d.type, variant: d.variant, icon: d.icon, color: d.color, name: d.title);
    if (r == null) return;
    if (r.name != d.title) {
      if (el.groupId != null) {
        await repo.renameGroup(el.groupId!, r.name);
      } else {
        await repo.updateElement(el.id, {'label': r.name});
      }
    }
    // лише цей об'єкт (усі його злиті клітинки), а не вся група
    final ids = [for (final e in mergedObjectOf(el, elements)) e.id];
    if (r.icon != d.icon || r.color != d.color) {
      await repo.updateElements(ids, {'icon': r.icon, 'color': r.color});
    }
    await _refreshPanel();
  }

  Future<void> _panelEditParams() async {
    final el = panelElement;
    if (el == null) return;
    widget.lesson?.advance(2, 3);
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ParametersScreen.forElement(repo: repo, element: el, lesson: widget.lesson),
    ));
    // з уроку вийшли - пісочницю вже закривають
    if (!mounted || (widget.lesson?.finished ?? false)) return;
    await _refreshPanel();
  }

  /// Урок «Шаблони»: «Налаштування» (в уроці меню ☰ немає - пасічник
  /// відкриває їх сам, на «Продовжити»).
  bool _settingsOpen = false;
  Future<void> _openSettings() async {
    if (_settingsOpen) return;
    _settingsOpen = true;
    try {
      await SettingsScreen.open(Navigator.of(context), repo, lesson: widget.lesson);
    } finally {
      _settingsOpen = false;
    }
  }

  void _onLessonStep() {
    final l = widget.lesson!;
    if (l.id == 'templates' && l.step == 3 && mounted) unawaited(_openSettings());
  }

  // ---------------------------------------------------------------------
  // урок із «Навчання»
  // ---------------------------------------------------------------------

  /// Вулик, з яким працює урок (його id - у даних уроку).
  MapElement? get _lessonHiveEl {
    final id = widget.lesson?.data['hive'];
    return id == null ? null : elements.where((e) => e.id == id).firstOrNull;
  }

  bool _isLessonHive(MapElement el) {
    final h = _lessonHiveEl;
    return h != null && mergedObjectOf(h, elements).any((e) => e.id == el.id);
  }

  Rect? _lessonHiveRect() {
    final h = _lessonHiveEl;
    if (h == null) return null;
    Rect? r;
    for (final c in mergedObjectOf(h, elements)) {
      final cr = grid.cellRect(c.x, c.y);
      r = r == null ? cr : r.expandToInclude(cr);
    }
    return r;
  }

  /// Крок «натисни на вулик»: медове сяйво навколо вулика уроку.
  List<Widget> _lessonPickGlow() {
    final l = widget.lesson;
    final h = _lessonHiveEl;
    if (l == null || h == null || l.step != 1 || panelOpen || selectMode) return const [];
    return [
      for (final c in mergedObjectOf(h, elements))
        AnimatedBuilder(
          animation: grid,
          builder: (context, _) => Positioned.fromRect(
            key: ValueKey('lesson-pick-glow-${c.id}'),
            rect: grid.cellRect(c.x, c.y).inflate(3),
            child: IgnorePointer(
              child: SpotlightHole(
                radius: 8,
                child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.create, width: 3),
                  boxShadow: [
                    BoxShadow(color: AppColors.create.withValues(alpha: 0.7), blurRadius: 14)
                  ],
                ),
              ),
              ),
            ),
          ),
        ),
    ];
  }

  /// Продовжений урок: відкрити те, на чому зупинились (панель вулика,
  /// «Таблицю параметрів», налаштування).
  Future<void> _resumeLesson() async {
    final l = widget.lesson;
    if (l == null || !mounted) return;
    if (l.id == 'params') {
      final h = _lessonHiveEl;
      if (h == null || l.step < 2) return;
      grid.centerOnGrid(h.x + 0.5, h.y + 0.5);
      await _loadPanel(h);
      if (!mounted) return;
      setState(() => panelOpen = true);
      if (l.step >= 3 && l.step <= 13) await _panelEditParams();
    } else if (l.id == 'templates') {
      if (l.step >= 3) await _openSettings();
    }
  }

  Future<void> _panelFill() async {
    final el = panelElement;
    if (el == null) return;
    _fillSaved = false;
    final panelWasOpen = panelOpen; // з сповіщення панель відкриється лише після «Зберегти»
    final first0 = await _fillPage(el);
    if (first0 == null || !mounted) return;
    if (first0.params.isEmpty) {
      _showWarning(tr.mapLinkParamFirst,
          duration: const Duration(milliseconds: 1200));
      return;
    }
    if (!_guided) await Hints.show(context, repo, Hints.fill);
    if (!mounted) return;
    var cur = el;
    ({Apiary apiary, String elementId})? away; // наступний — на іншій пасіці
    // урок: у формі пасічник і ведмежа ведуть по комірках
    FillLesson? lesson;
    if (widget.tutorial && _lesson == _Lesson.inspect && el.isHive) {
      final date = await repo.baseParameterId(el.type, 'visit_start');
      final mark = await repo.baseParameterId(el.type, 'queen_mark');
      final frames = await repo.baseParameterId(el.type, 'bee_frames');
      if (date != null && mark != null) {
        lesson = FillLesson(dateParamId: date, colorParamId: mark, beeFramesParamId: frames);
      }
      if (!mounted) return;
    }
    // періодичність обходу — налаштування вулика, не показник огляду: у формі
    // її немає (змінюють тапом по значенню на панелі) — і в уроці теж
    final periodId = await repo.baseParameterId(el.type, 'visit_period');
    final leftId = el.isHive ? await repo.baseParameterId('hive', 'visit_left') : null;
    FillPage formPage(FillPage pg) => periodId == null && leftId == null
        ? pg
        : FillPage(
            params: [for (final p in pg.params) if (p.id != periodId && p.id != leftId) p],
            latest: pg.latest,
            stock: pg.stock,
            title: pg.title);
    final first = formPage(first0);
    final skipped = <String>{}; // «Пропустити» в цьому обході — не пропонувати знову
    var done = 0; // скільки вуликів записано в цьому обході
    _FillUndo? last; // останнє збереження - для «Відмінити»
    if (!mounted) return;
    if (lesson != null) setState(() => _lessonFormOpen = true);
    // групи параметрів («Обхід», «Корпус 1»…) - як на панелі «Характеристики»
    final fillGroups = await repo.paramGroups();
    if (!mounted) return;
    final result = await showFillValuesDialog(
      context,
      groups: fillGroups,
      params: first.params,
      latest: first.latest,
      stock: first.stock,
      title: first.title,
      offerNext: el.isHive,
      lesson: lesson,
      withNote: el.isHive && !_guided,
      // «Зберегти» / «Змін немає» / «Пропустити»: записати своє, показати
      // наступний вулик на карті й підставити його дані в ту саму форму
      // (вікно не закривається); далі нікого — огляд закривається
      onNext: (r) async {
        final prev = cur;
        final prevTitle = await _hiveTitle(prev);
        String notice;
        last = null;
        switch (r.action) {
          case FillAction.skip:
            skipped.add(ownerKeyOf(cur));
            notice = tr.roundSkipped(prevTitle);
          case FillAction.noChange:
            last = await _saveFill(cur, FillResult(const {}, note: r.note)); // лише дата огляду
            _fillSaved = true;
            done++;
            notice = tr.roundNoChange(prevTitle, done);
          case FillAction.save:
            last = await _saveFill(cur, r);
            _fillSaved = true;
            done++;
            notice = tr.roundSaved(prevTitle, done);
        }
        final n = await _nextTarget(cur, skipped: skipped);
        if (n == null || !mounted) return null;
        final here = n.here;
        if (here == null) {
          away = n.away;
          return null;
        }
        cur = here;
        await _showOnMap(here, openPanel: panelWasOpen);
        final pg = await _fillPage(here);
        if (pg == null) return null;
        final undo = last;
        final f = formPage(pg);
        return FillPage(
          params: f.params,
          latest: f.latest,
          stock: f.stock,
          title: f.title,
          notice: notice,
          // «Відмінити»: записане для попереднього вулика скасовується, форма
          // повертається до нього
          onUndo: undo == null
              ? null
              : () async {
                  await _undoFill(undo);
                  last = null;
                  done--;
                  if (!mounted) return null;
                  cur = prev;
                  await _showOnMap(prev, openPanel: panelWasOpen);
                  final back = await _fillPage(prev);
                  return back == null ? null : formPage(back);
                },
        );
      },
    );
    if (lesson != null && mounted) setState(() => _lessonFormOpen = false);
    if (result != null) {
      last = await _saveFill(cur, result);
      _fillSaved = true;
      if (el.isHive) done++;
    }
    // обхід закінчився (останній вулик записано): підсумок і «Відмінити»
    // останнє збереження
    final undoLast = last;
    if (undoLast != null && lesson == null && mounted) {
      final title = await _hiveTitle(cur);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
        content: SnackText(done > 1 ? tr.inspectionSavedCount(title, done) : tr.inspectionSaved(title),
            kind: SnackKind.done),
        duration: const Duration(seconds: 5),
        persist: false,
        action: SnackBarAction(
          label: tr.undoDelete,
          onPressed: () {
            if (mounted) unawaited(_undoFill(undoLast));
          },
        ),
      ));
    }
    // урок: огляд зроблено — питання «Продовжимо навчання?»
    if (result != null && lesson != null && mounted) {
      setState(() {
        // огляд зроблено: спершу - як додати свої параметри, далі основа Vulyk
        _lesson = _Lesson.params;
        panelOpen = false;
      });
    }
    final a = away;
    if (a != null && mounted) {
      AppDrawer.openHive(Navigator.of(context), repo, a.apiary, a.elementId,
          fill: true, next: _next);
    }
  }

  /// Дані форми для вулика: параметри, останні значення, склад, назва.
  Future<FillPage?> _fillPage(MapElement el) async {
    final entity = el.entity;
    final params = await repo.attachedParameters(entity, elType: el.type);
    final latest = await repo.latestParameterValues(entity);
    final stock = el.isHive ? await repo.listStockItems() : const <StockItem>[];
    final title = panelElement?.id == el.id ? panelData?.title : null;
    return FillPage(
        params: params, latest: latest, stock: stock, title: title ?? el.label ?? tr.hive);
  }

  /// Назва вулика для повідомлень обходу.
  Future<String> _hiveTitle(MapElement el) async =>
      (panelElement?.id == el.id ? panelData?.title : null) ?? el.label ?? tr.hive;

  /// Записати результат форми для вулика [el]. Повертає, що треба зробити,
  /// щоб це збереження відмінити.
  Future<_FillUndo> _saveFill(MapElement el, FillResult result) async {
    final entity = el.entity;
    final values = result.values;
    final before = await repo.latestParameterValues(entity);
    String? moveId;
    String? noteId;
    for (final e in values.entries) {
      await repo.addParameterRecord(e.key, e.value, entity);
    }
    // підгодівля: списати зі складу з назвою вулика в коментарі
    final feed = result.feed;
    if (feed != null) {
      try {
        await repo.writeOffStock(feed.itemId, feed.amount,
            reason: 'Підгодівля',
            comment: (panelElement?.id == el.id ? panelData?.title : null) ?? el.label ?? tr.hive);
        moveId = await repo.lastStockMoveId(feed.itemId);
      } on StateError catch (e) {
        if (mounted) await showInfo(context, e.message, title: tr.notWrittenOff);
      }
    }
    final note = result.note;
    if (note != null && el.isHive) noteId = await repo.addInspectionNote(entity, note);
    if (el.isHive) {
      // обхід зроблено: дата останнього обходу = сьогодні, якщо її самі
      // не змінювали в цій формі
      final visitId = await repo.baseParameterId(el.type, 'visit_start');
      if (visitId != null && !values.containsKey(visitId)) {
        await repo.markVisited(entity, elType: el.type);
      }
    }
    final after = await repo.latestParameterValues(entity);
    unawaited(ReminderService.instance.reschedule());
    await _refreshPanel();
    await _refreshOverdue();
    return _FillUndo(
      entity: entity,
      restore: {
        for (final k in after.keys)
          if (after[k] != before[k]) k: before[k] ?? '',
      },
      noteId: noteId,
      moveId: moveId,
    );
  }

  /// Відмінити збереження огляду: попередні значення - новими записами
  /// (історія не стирається, як і зі сторнуванням на складі), нотатка
  /// видаляється, підгодівля повертається на склад.
  Future<void> _undoFill(_FillUndo u) async {
    for (final e in u.restore.entries) {
      await repo.addParameterRecord(e.key, e.value, u.entity);
    }
    final note = u.noteId;
    if (note != null) await repo.deleteHiveNote(note);
    final move = u.moveId;
    if (move != null) {
      try {
        await repo.cancelStockMove(move);
      } on StateError catch (e) {
        if (mounted) await showInfo(context, e.message, title: tr.feedNotReturned);
      }
    }
    unawaited(ReminderService.instance.reschedule());
    if (!mounted) return;
    await _refreshPanel();
    await _refreshOverdue();
    _showWarning(tr.inspectionUndone, duration: const Duration(milliseconds: 1500));
  }

  /// «Оглянуто, змін немає»: лише дата огляду = сьогодні, без форми.
  Future<void> _panelVisited() async {
    final el = panelElement;
    if (el == null || !el.isHive) return;
    await repo.markVisited(el.entity, elType: el.type);
    unawaited(ReminderService.instance.reschedule());
    await _refreshPanel();
    await _refreshOverdue();
    _showWarning(tr.mapVisitMarked, duration: const Duration(milliseconds: 1200));
  }

  /// Показати вулик на цій карті: центр, панель поруч (без форми).
  Future<void> _showOnMap(MapElement el, {bool openPanel = true}) async {
    grid.centerOnGrid(el.x + 0.5, el.y + 0.5);
    await _loadPanel(el);
    if (!mounted || !openPanel) return;
    setState(() => panelOpen = true);
  }

  /// «Зберегти й далі»: наступний вулик за [MapScreen.next] — на цій карті
  /// ([here]) чи на іншій пасіці ([away]); null — далі нікого.
  Future<({MapElement? here, ({Apiary apiary, String elementId})? away})?> _nextTarget(
      MapElement cur, {Set<String> skipped = const {}}) async {
    switch (_next) {
      case NextHive.order:
        // один представник на вулик/групу: верхня-ліва клітинка
        final reps = <String, MapElement>{};
        for (final e in elements.where((e) => e.isHive)) {
          final k = ownerKeyOf(e);
          final r = reps[k];
          if (r == null || e.y > r.y || (e.y == r.y && e.x < r.x)) reps[k] = e;
        }
        final list = reps.values.toList()
          ..sort((a, b) => a.y != b.y ? b.y.compareTo(a.y) : a.x.compareTo(b.x));
        // наступний за порядком (по колу), ще не оглянутий сьогодні й не
        // пропущений у цьому обході
        final today = formatDdMmYyyy(DateTime.now());
        final visited = {
          for (final t in await repo.visitTargets())
            if (t.lastVisit == today) t.key
        };
        if (!mounted) return null;
        final i = list.indexWhere((e) => ownerKeyOf(e) == ownerKeyOf(cur));
        for (var k = 1; k < list.length; k++) {
          final e = list.elementAt((i + k) % list.length);
          final key = ownerKeyOf(e);
          if (key == ownerKeyOf(cur) || skipped.contains(key) || visited.contains(key)) continue;
          return (here: e, away: null);
        }
        _showWarning(skipped.isEmpty ? tr.mapAllInspected : tr.mapRoundDone,
            duration: const Duration(milliseconds: 1500));
        return null;
      case NextHive.qr:
        final code = await scanQrCode(context, title: tr.mapNextHive);
        if (code == null || !mounted) return null;
        final found = await repo.findByQr(code);
        if (!mounted) return null;
        if (found == null) {
          final why = await repo.qrProblem(code);
          if (!mounted) return null;
          await showInfo(
              context, tr.qrNotBoundCode(why ?? tr.qrNotBound, code),
              title: tr.qrHiveNotFound);
          return null;
        }
        if (found.apiary.id == widget.apiary.id) {
          final el = elements.where((e) => e.id == found.element.id).firstOrNull ?? found.element;
          return (here: el, away: null);
        }
        return (here: null, away: (apiary: found.apiary, elementId: found.element.id));
      case NextHive.overdue:
        final now = DateTime.now();
        final due = [
          for (final t in await repo.visitTargets())
            if (t.key != ownerKeyOf(cur) && !skipped.contains(t.key))
              if (dueReminder(t, now: now) case final d?) (t: t, at: d.when)
        ]..sort((a, b) => a.at.compareTo(b.at));
        if (!mounted) return null;
        if (due.isEmpty) {
          await showInfo(context, tr.mapNoMoreOverdue, title: tr.done);
          return null;
        }
        final el = await repo.getElement(due.first.t.elementId);
        final aid = el?.apiaryId;
        if (el == null || aid == null || !mounted) return null;
        if (aid == widget.apiary.id) {
          return (here: elements.where((e) => e.id == el.id).firstOrNull ?? el, away: null);
        }
        final a = await repo.getApiary(aid);
        if (a == null) return null;
        return (here: null, away: (apiary: a, elementId: el.id));
    }
  }

  Future<void> _panelHistory(String parameterId) async {
    final el = panelElement;
    if (el == null) return;
    final p = await repo.getParameter(parameterId);
    if (p == null || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HistoryScreen(repo: repo, parameter: p, entity: el.entity),
    ));
    await _refreshPanel();
  }

  /// Швидка правка одного значення (тап по рядку на панелі): маленьке вікно
  /// з одним полем та історією іконкою. Це не огляд — дата обходу не
  /// змінюється.
  Future<void> _panelQuickEdit(String parameterId) async {
    final el = panelElement;
    if (el == null) return;
    // «Кількість днів до обходу»: у вікні і лишок днів (розрахунок), і
    // «Періодичність обходу» цього вулика, яку можна змінити
    var editId = parameterId;
    final info = <(String, String)>[];
    if (el.isHive && parameterId == await repo.baseParameterId('hive', 'visit_left')) {
      final periodId = await repo.baseParameterId('hive', 'visit_period');
      if (periodId != null) editId = periodId;
      final n = await repo.daysToVisit(el.entity);
      info.add((tr.daysToRound, n?.toString() ?? '-'));
    }
    final p = await repo.getParameter(editId);
    final latest = await repo.latestParameterValues(el.entity);
    if (p == null || !mounted) return;
    final result = await showFillValuesDialog(
      context,
      params: [p],
      latest: latest,
      infoRows: info,
      // угорі лише назва вулика; назва параметра - в самій таблиці
      subtitle: panelData?.title ?? el.label ?? tr.hive,
      onHistory: () => _panelHistory(editId),
    );
    if (result == null || result.values.isEmpty || !mounted) return;
    for (final e in result.values.entries) {
      await repo.addParameterRecord(e.key, e.value, el.entity);
    }
    unawaited(ReminderService.instance.reschedule());
    await _refreshPanel();
    await _refreshOverdue();
  }

  bool _qrBusy = false;

  // ---------------------------------------------------------------------
  // «Прив'язати підряд»
  // ---------------------------------------------------------------------

  /// Вибір вуликів на карті: червоний ободок - без коду, зелений - код є.
  bool _bindPick = false;
  int _bindRev = 0;

  /// Вулики (об'єкти) пасіки: ключ - id першого елемента.
  Map<String, List<MapElement>> _bindObj = {};

  /// Ключі вуликів без QR-коду й обрані з них.
  Set<String> _bindNoCode = {};
  Set<String> _bindChosen = {};

  /// Відкриває карту в режимі вибору вуликів для наліпок: пасіка вже та, що була
  /// останньою активною (її й відкрито).
  Future<void> _bindQrInRow() async {
    if (_qrBusy || _busy) return;
    if (selectMode) _exitEdit();
    final objs = {for (final o in hiveObjects(elements)) o.first.id: o};
    final noCode = <String>{};
    for (final o in objs.entries) {
      if (await repo.qrForObject(o.value) == null) noCode.add(o.key);
    }
    if (!mounted) return;
    if (noCode.isEmpty) {
      await showInfo(context, tr.mapAllHaveQr, title: tr.qrCodes);
      return;
    }
    setState(() {
      panelOpen = false;
      _bindObj = objs;
      _bindNoCode = noCode;
      _bindChosen = {};
      _bindPick = true;
      _bindRev++;
    });
  }

  void _bindExit() {
    setState(() {
      _bindPick = false;
      _bindChosen = {};
      _bindRev++;
    });
  }

  void _toggleBind(MapElement hit) {
    final key = hiveObjectOf(hit, elements).first.id;
    if (!_bindNoCode.contains(key)) {
      _showWarning(tr.hiveHasQr, duration: const Duration(seconds: 1));
      return;
    }
    setState(() {
      if (!_bindChosen.remove(key)) _bindChosen.add(key);
      _bindRev++;
    });
  }

  void _bindToggleAll() {
    setState(() {
      _bindChosen = _bindChosen.length == _bindNoCode.length ? {} : {..._bindNoCode};
      _bindRev++;
    });
  }

  String _bindName(String key) {
    final l = (_bindObj[key]?.first.label ?? '').trim();
    return l.isEmpty ? tr.hive : l;
  }

  /// Вулики в порядку обходу: зверху вниз, зліва направо.
  List<QrBindTarget> _bindTargets(Iterable<String> keys) {
    final els = [for (final k in keys) if (_bindObj[k] != null) _bindObj[k]!.first]
      ..sort((a, b) => a.y != b.y ? b.y.compareTo(a.y) : a.x.compareTo(b.x));
    return [for (final e in els) QrBindTarget(e.id, _bindName(e.id))];
  }

  /// Записати відсканований код на вулик; код чужого вулика - лише після підтвердження.
  Future<QrBindResult> _bindOne(QrBindTarget t, String scanned) async {
    final members = _bindObj[t.id];
    if (members == null) return QrBindResult.rejected;
    final code = await repo.resolveTypedQr(scanned);
    final other = await repo.findByQr(code);
    if (!mounted) return QrBindResult.rejected;
    if (other != null) {
      final otherName = await repo.entityLabel(other.element.entity);
      if (!mounted) return QrBindResult.rejected;
      final move = await showConfirm(context,
          title: tr.qrInUse,
          text: tr.qrMoveTo(otherName, other.apiary.name, t.name),
          confirmText: tr.move,
          danger: false);
      if (!move) return QrBindResult.rejected;
    }
    for (final m in members.skip(1)) {
      await repo.unlinkQr(EntityRef.element(m.id));
    }
    await repo.linkQr(code, EntityRef.element(members.first.id));
    _bindNoCode.remove(t.id);
    return QrBindResult.linked;
  }

  /// «Сканувати»: сканер лишається відкритим для всіх обраних вуликів; наприкінці
  /// (чи коли закрили) - підсумок і «Продовжити» для тих, що лишились.
  Future<void> _bindStart() async {
    if (_qrBusy || _bindChosen.isEmpty) return;
    _qrBusy = true;
    var linked = 0;
    try {
      var targets = _bindTargets(_bindChosen);
      while (mounted && targets.isNotEmpty) {
        final sum = await Navigator.of(context).push<QrBindSummary>(MaterialPageRoute(
            builder: (_) => QrScanScreen(
                  title: tr.bindLabels,
                  bind: QrBindConfig(targets: targets, bind: _bindOne),
                )));
        if (!mounted) return;
        linked += sum?.linked.length ?? 0;
        final left = [for (final t in targets) if (!(sum?.linked.contains(t.id) ?? false)) t];
        final again = await _bindSummary(linked, sum?.skipped.length ?? 0, left.length);
        if (!mounted) return;
        if (!again) break;
        targets = left;
      }
    } finally {
      _qrBusy = false;
      if (mounted) _bindExit();
    }
  }

  /// Підсумок; true - «Продовжити» з тими, що лишились.
  Future<bool> _bindSummary(int linked, int skipped, int left) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(left == 0 ? tr.bindAllLinked : tr.bindLinkedCount(linked)),
        content: Text(
          left == 0
              ? tr.bindAllDone(linked)
              : tr.bindPartly(linked, skipped, left),
          style: TextStyle(color: AppColors.text),
        ),
        actions: [
          Row(children: [
            Expanded(
              child: PillButton(
                  text: tr.done,
                  bg: AppColors.neutralBtn,
                  fg: AppColors.text,
                  onPressed: () => Navigator.pop(ctx, false)),
            ),
            if (left > 0) ...[
              const SizedBox(width: 8),
              Expanded(
                child: PillButton(
                    text: tr.continueAction, bg: AppColors.accent, onPressed: () => Navigator.pop(ctx, true)),
              ),
            ],
          ]),
        ],
      ),
    );
    return r ?? false;
  }

  /// Панель вибору внизу: скільки без коду, скільки обрано, «Обрати всі без коду» і «Сканувати».
  Widget _bindBar() {
    final all = _bindChosen.length == _bindNoCode.length;
    final n = _bindChosen.length;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        key: const ValueKey('bind-bar'),
        color: AppColors.panel,
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(
              child: Text(tr.bindBarCount(_bindNoCode.length, n),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.text, fontSize: 14)),
            ),
            IconButton(
              key: const ValueKey('bind-close'),
              tooltip: tr.close,
              visualDensity: VisualDensity.compact,
              icon: Icon(TablerIcons.x, color: AppColors.text),
              onPressed: _bindExit,
            ),
          ]),
          Row(children: [
            Expanded(
              child: PillButton(
                key: const ValueKey('bind-all'),
                text: all ? tr.bindDeselect : tr.bindSelectAll,
                bg: AppColors.neutralBtn,
                fg: AppColors.text,
                height: 50,
                radius: 25,
                onPressed: _bindToggleAll,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PillButton(
                key: const ValueKey('bind-start'),
                text: n == 0 ? tr.scan : tr.scanCount(n),
                bg: AppColors.accent,
                height: 50,
                radius: 25,
                onPressed: n == 0 ? null : _bindStart,
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  Future<void> _panelQr() async {
    final el = panelElement;
    if (el == null || _qrBusy) return;
    _qrBusy = true;
    try {
      // код прив'язується до КОНКРЕТНОГО вулика (навіть у групі); вулик на
      // кілька клітинок — до його першої клітинки
      final members = hiveObjectOf(el, elements);
      final target = EntityRef.element(members.first.id);
      final current = await repo.qrForObject(members);
      if (!mounted) return;
      if (current != null) {
        final action = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(Repository.appQrNumber(current) != null
                ? tr.qrNumber('${Repository.appQrNumber(current)}')
                : tr.qrOfHive),
            content: SizedBox(
              width: 220,
              height: 220,
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(8),
                child: QrImageView(data: current, backgroundColor: Colors.white),
              ),
            ),
            actions: [
              Column(mainAxisSize: MainAxisSize.min, children: [
                PillButton(
                    text: tr.qrOther,
                    bg: AppColors.accent,
                    width: double.infinity,
                    onPressed: () => Navigator.pop(ctx, 'scan')),
                const SizedBox(height: 8),
                PillButton(
                    text: tr.qrUnlink,
                    bg: AppColors.danger,
                    width: double.infinity,
                    onPressed: () => Navigator.pop(ctx, 'unlink')),
                const SizedBox(height: 8),
                PillButton(
                    text: tr.close,
                    bg: AppColors.neutralBtn,
                    fg: AppColors.text,
                    width: double.infinity,
                    onPressed: () => Navigator.pop(ctx)),
              ]),
            ],
          ),
        );
        if (action == null || !mounted) return;
        if (action == 'unlink') {
          for (final m in members) {
            await repo.unlinkQr(EntityRef.element(m.id));
          }
          if (el.groupId != null) await repo.unlinkQr(EntityRef.group(el.groupId!));
          await _refreshPanel();
          return;
        }
      }
      final scanned = await scanQrCode(context, title: tr.qrForHive);
      if (scanned == null || !mounted) return;
      // введений вручну номер -> справжній код наліпки з цим номером
      final code = await repo.resolveTypedQr(scanned);
      final other = await repo.findByQr(code);
      if (!mounted) return;
      // "той самий вулик" — лише клітинки ЦЬОГО вулика, не вся група
      final sameHive = other != null && members.any((m) => m.id == other.element.id);
      if (other != null && !sameHive) {
        final name = await repo.entityLabel(other.element.entity);
        if (!mounted) return;
        final move = await showConfirm(context,
            title: tr.qrInUse,
            text: tr.qrMoveHere(name, other.apiary.name),
            confirmText: tr.move,
            danger: false);
        if (!move) return;
      }
      // старі коди інших клітинок цього вулика вимикаються
      for (final m in members.skip(1)) {
        await repo.unlinkQr(EntityRef.element(m.id));
      }
      await repo.linkQr(code, target);
      await _refreshPanel();
      _showWarning(tr.qrLinked, duration: const Duration(seconds: 1));
    } finally {
      _qrBusy = false;
    }
  }

  // ---------------------------------------------------------------------
  // побудова
  // ---------------------------------------------------------------------

  // Кеш сцени: злиття клітинок (mergeLayout) не залежить від зсувів під час
  // перетягування/"трусіння", тож перераховується лише коли змінився список
  // елементів або вибір — а не на кожному кадрі анімації.
  List<MapElement>? _sceneEls;
  String? _sceneSelId, _sceneSelGid;
  Set<String>? _scenePlaced;
  List<SceneCell>? _sceneBase;
  Set<String> _sceneSel = const {};

  String? _scenePanelKey;
  int? _sceneBindRev;

  /// Урок: вулик, чию панель відкрили, — обведений.
  Set<String>? get _lessonOutlined {
    if (!widget.tutorial) return null;
    // «Натисни на свій вулик» — вулик уже обведено
    if (!selectMode && !panelOpen && _lesson == _Lesson.openHive) {
      return {for (final e in elements) if (e.isHive) e.id};
    }
    final el = panelElement;
    if (!panelOpen || el == null || !el.isHive) return null;
    return {for (final e in mergedObjectOf(el, elements)) e.id};
  }

  String? get _lessonPanelKey => !widget.tutorial
      ? null
      : panelOpen
          ? panelElement?.id
          : (!selectMode && _lesson == _Lesson.openHive ? 'open-hive' : null);

  List<SceneCell> _scene() {
    if (_sceneBase == null ||
        !identical(_sceneEls, elements) ||
        _sceneSelId != selectedId ||
        _sceneSelGid != selectedGroupId ||
        !identical(_scenePlaced, _placedGids) ||
        _sceneBindRev != _bindRev ||
        _scenePanelKey != _lessonPanelKey) {
      _scenePanelKey = _lessonPanelKey;
      _sceneBindRev = _bindRev;
      _sceneSel = _bindPick
          ? {for (final k in _bindChosen) for (final e in _bindObj[k] ?? const <MapElement>[]) e.id}
          : {for (final e in selection) e.id};
      _sceneBase = _buildBaseScene(_sceneSel);
      _sceneEls = elements;
      _sceneSelId = selectedId;
      _sceneSelGid = selectedGroupId;
      _scenePlaced = _placedGids;
    }
    final base = _sceneBase!;
    final sel = _sceneSel;
    final shakeX = _shake.isAnimating ? shakeOffset(_shake.value * 0.32, 0.32) : 0.0;
    final d = _drag;
    if (d == null && shakeX == 0) return base;
    final cs = grid.cellSize;
    final off = (d == null ? Offset.zero : Offset(d.shown.$1 * cs, -d.shown.$2 * cs)) +
        Offset(shakeX, 0);
    return [for (final c in base) sel.contains(c.id) ? c.withShift(off) : c];
  }

  List<SceneCell> _buildBaseScene(Set<String> sel) {
    final items = [
      for (final e in elements)
        MergeItem<String>(
          e.id,
          e.x,
          e.y,
          mergeKeyOf(e), // зливаються лише однакові клітинки ОДНІЄЇ групи
        )
    ];
    final look = {
      for (final e in elements)
        e.id: (type: e.type, variant: e.variant, icon: e.icon, color: e.color)
    };
    if (_bindPick) {
      // «Прив'язати підряд»: червоний ободок - без коду, зелений - код є
      final ring = <String, Color>{};
      for (final o in _bindObj.entries) {
        final c = _bindNoCode.contains(o.key) ? AppColors.danger : AppColors.qrLinked;
        for (final e in o.value) {
          ring[e.id] = c;
        }
      }
      return buildScene<String>(
        items: items,
        look: look,
        selected: sel,
        outlined: ring.keys.toSet(),
        outlineColors: ring,
      );
    }
    return buildScene<String>(
      items: items,
      look: look,
      selected: sel,
      // урок: відкритий вулик обведено медовим; інакше червоний ободок —
      // давно не оглядали (час огляду настав)
      outlined: _lessonOutlined ??
          {for (final e in elements) if (e.isHive && _overdue.contains(ownerKeyOf(e))) e.id},
      outlineColor: _lessonOutlined != null ? AppColors.create : AppColors.danger,
      badges: _lessonOutlined != null ? const {} : _visitBadges,
    );
  }

  /// Скільки вуликів цієї пасіки пора оглянути (обведені червоним).
  int get _dueHere =>
      {for (final e in elements) if (e.isHive && _overdue.contains(ownerKeyOf(e))) ownerKeyOf(e)}.length;

  /// «Сканувати»: пасічник підійшов, сканує наліпку - огляд цього
  /// вулика; після «Зберегти» камера знову, для наступного.
  Future<void> _scanHive() async {
    if (_qrBusy) return;
    final code = await scanQrCode(context, title: tr.scanHive);
    if (code == null || !mounted) return;
    final found = await repo.findByQr(code);
    if (!mounted) return;
    if (found == null) {
      final why = await repo.qrProblem(code);
      if (!mounted) return;
      await showInfo(
          context,
          tr.qrNotBoundHowTo(why ?? tr.qrNotBound, code),
          title: tr.qrHiveNotFound);
      return;
    }
    if (found.apiary.id != widget.apiary.id) {
      AppDrawer.openHive(Navigator.of(context), repo, found.apiary, found.element.id,
          fill: true, next: NextHive.qr);
      return;
    }
    final el = elements.where((e) => e.id == found.element.id).firstOrNull ?? found.element;
    setState(() {
      _next = NextHive.qr;
      panelOpen = false;
    });
    await _fillThenPanel(el);
  }

  /// З сповіщення / QR: спершу лише форма «Заповнити параметри»,
  /// панель вулика з'являється після «Зберегти».
  Future<void> _fillThenPanel(MapElement el) async {
    grid.centerOnGrid(el.x + 0.5, el.y + 0.5);
    await _loadPanel(el);
    if (!mounted || panelElement == null) return;
    await _panelFill();
    if (mounted && _fillSaved && panelElement != null) {
      await _loadPanel(panelElement!);
      if (!mounted) return;
      setState(() => panelOpen = true);
    }
  }

  String? _bindCode;

  late String _apiaryName = widget.apiary.name;

  /// Тап по вулику, коли чекаємо вибору для відсканованого коду.
  Future<void> _bindScannedTo(MapElement el) async {
    final code = _bindCode;
    if (code == null || _qrBusy) return;
    _qrBusy = true;
    try {
      final members = hiveObjectOf(el, elements);
      final current = await repo.qrForObject(members);
      if (!mounted) return;
      if (current != null) {
        final ok = await showConfirm(context,
            title: tr.qrHiveHasCode,
            text: tr.qrReplaceAsk,
            confirmText: tr.replace,
            danger: false);
        if (!ok || !mounted) return;
      }
      for (final m in members.skip(1)) {
        await repo.unlinkQr(EntityRef.element(m.id));
      }
      await repo.linkQr(code, EntityRef.element(members.first.id));
      _bindCode = null;
      _clearWarning();
    } finally {
      _qrBusy = false;
    }
    if (!mounted) return;
    _showWarning(tr.qrLinked, duration: const Duration(seconds: 1));
    await _fillThenPanel(el);
  }

  /// Назва й періодичність обходу пасіки - торкнутися назви на козирьку.
  Future<void> _renameApiary() async {
    final cur = await repo.getApiary(widget.apiary.id) ?? widget.apiary;
    if (!mounted) return;
    final changed = await editApiarySettings(context, repo, cur);
    if (!changed || !mounted) return;
    final fresh = await repo.getApiary(widget.apiary.id);
    if (fresh != null && mounted) setState(() => _apiaryName = fresh.name);
    await _refreshOverdue(); // періодичність пасіки - квадрат і кружечки
  }

  Widget _scanButton() => ScanHiveButton(due: _dueHere > 0, onTap: _scanHive);

  /// Квадрат унизу праворуч: днів до загального обходу пасіки (зелене 7+,
  /// жовте 2-6, червоне 1 і менше); не задано - червоний прочерк. Тап -
  /// налаштування пасіки (періодичність обходу).
  Widget _roundSquare() {
    final d = _apiaryDaysLeft;
    final color = d == null ? AppColors.danger : visitDaysColor(d);
    final label = d == null ? tr.roundNotSet : tr.roundDaysLeft(d);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: AppColors.popupBg,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            key: const ValueKey('map-round-days'),
            borderRadius: BorderRadius.circular(14),
            onTap: _renameApiary,
            child: Container(
              constraints: const BoxConstraints(minWidth: 62, minHeight: 62),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color, width: 2),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(d == null ? '–' : '$d',
                    style: TextStyle(color: color, fontSize: 26, fontWeight: FontWeight.w700, height: 1.1)),
                Text(tr.daysShort, style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.lesson != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _keepHivesAboveBubble());
    }
    if (widget.tutorial) WidgetsBinding.instance.addPostFrameCallback((_) => _trackLessonStep());
    final status = _warning ?? _statusText;
    final isWarn = _warning != null;
    // звичайний режим: плашка «≡ назва ✎ ⌄», як в усіх розділах (урок, огляд і
    // фон головного екрана лишаються зі старим козирьком)
    final pill = widget.lesson == null && !widget.tutorial && !_tourMenu && !widget.backdrop;
    // урок: вийти можна лише кнопкою «назад» угорі ліворуч (системне «назад»
    // і меню ☰ вивели б із пісочниці на справжні екрани)
    return PopScope(
      canPop: !widget.tutorial && !_bindPick,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _bindPick) _bindExit();
      },
      child: Scaffold(
      drawer: widget.lesson != null || (widget.tutorial && !_lessonMenuOpenable)
          ? null
          : AppDrawer(
              tour: widget.tutorial && !_lessonChoosing,
              choose: widget.tutorial && _lessonChoosing,
              onChoose: _startChosenLesson,
              // навчання необов'язкове: завершити можна й посеред огляду меню
              onFinishTutorial: widget.tutorial
                  ? () => Navigator.of(context).popUntil((r) => r.isFirst)
                  : null,
              hint: _menuHint
                  ? [
                      TextSpan(text: tr.mapMenuHintA),
                      GuideBubble.highlight(tr.mapTakeTutorial),
                      const TextSpan(text: '.'),
                    ]
                  : null,
              repo: repo,
              currentApiary: widget.apiary,
              onReturn: _afterExternalChange,
              onBindQrRow: _bindQrInRow),
      // свайп від лівого краю конфліктував би з панорамуванням карти —
      // меню відкривається лише кнопкою
      drawerEnableOpenDragGesture: false,
      onDrawerChanged: (open) {
        if (!open && _menuHint) setState(() => _menuHint = false);
        // урок: огляд меню завершено - наприкінці пасічник вітає
        if (!open && widget.tutorial && _lesson == _Lesson.drawer) {
          setState(() => _lesson = _Lesson.gear);
        }
        // меню закрили, розділу не обравши - знову «Відкрий меню навігації»
        if (!open && widget.tutorial && _lesson == _Lesson.chooseDrawer && !_chosenStarted) {
          setState(() => _lesson = _Lesson.choose);
        }
      },
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          return Stack(children: [
            Positioned.fill(
              child: InfiniteGrid(
                controller: grid,
                cells: _scene(),
                blocked: _blocked,
                onPressDown: _onPressDown,
                onPressMove: _onPressMove,
                onPressUp: _onPressUp,
                onTap: _onTap,
                onLongPress: _onLongPress,
                // поки обрано шаблон, тап ставить новий об'єкт — стрілки біля
                // обраного там лише вводили б в оману
                showMoveHints: pendingTemplate == null,
              ),
            ),
            // над обраним об'єктом у редагуванні — "Повернути"/"Видалити"
            // (як у редакторі шаблону); кнопки внизу теж лишаються
            ..._selectionButtons(box.biggest),
            // «козирьок»: меню навігації - з одного боку, назва пасіки (з олівцем
            // для перейменування) - по центру, помічник - з іншого (його кнопка
            // поверх усіх екранів, [AssistantSlot]; налаштування - у меню ☰)
            if (pill)
              Positioned(
                key: _topKey,
                top: 8,
                left: 12,
                right: 70, // місце під помічника
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Builder(
                    builder: (ctx) => Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      decoration: BoxDecoration(
                          color: AppColors.popupBg,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: AppColors.create, width: 1.5)),
                      // зони дотику на всю висоту плашки (48)
                      child: IntrinsicHeight(child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        // ≡ і назва відкривають меню навігації
                        Flexible(
                          child: InkWell(
                            borderRadius: const BorderRadius.horizontal(left: Radius.circular(24)),
                            onTap: () {
                              if (_menuHint) setState(() => _menuHint = false);
                              Scaffold.of(ctx).openDrawer();
                            },
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Tooltip(
                                    message: tr.menu,
                                    child: Icon(TablerIcons.menu_2,
                                        size: 20, color: AppColors.create)),
                                const SizedBox(width: 8),
                                // довга назва - два рядки, повна - утриманням
                                Flexible(
                                  child: Tooltip(
                                    message: _apiaryName,
                                    excludeFromSemantics: true,
                                    child: Text(_apiaryName,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: AppColors.text,
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            height: 1.15)),
                                  ),
                                ),
                              ]),
                            ),
                          ),
                        ),
                        // олівець - перейменувати пасіку (зона дотику 44×48)
                        InkWell(
                          onTap: _guided ? null : _renameApiary,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                            child: Center(
                              widthFactor: 1,
                              child: Tooltip(
                                  message: tr.apiarySettings,
                                  child: AppIcon('pencil', size: 20, color: AppColors.textMuted)),
                            ),
                          ),
                        ),
                        Semantics(
                          label: tr.menu,
                          button: true,
                          child: InkWell(
                            borderRadius:
                                const BorderRadius.horizontal(right: Radius.circular(24)),
                            onTap: () => Scaffold.of(ctx).openDrawer(),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                              child: Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Center(
                                  widthFactor: 1,
                                  child: Icon(TablerIcons.chevron_down, size: 20, color: AppColors.create),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ])),
                    ),
                  ),
                ),
              )
            // карта-тло під головним екраном - без плашки з назвою пасіки
            else if (!widget.backdrop)
            Positioned(
              key: _topKey,
              top: 0,
              left: 0,
              right: 0,
              height: 64,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.popupBg,
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(22)),
                  border: Border(bottom: BorderSide(color: AppColors.hive, width: 2.5)),
                ),
                padding: const EdgeInsets.fromLTRB(70, 0, 70, 0), // місце під кнопки з боків
                child: Center(
                  child: GestureDetector(
                    onTap: _guided ? null : _renameApiary,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(
                        // повна назва - утриманням
                        child: Tooltip(
                          message: _apiaryName,
                          excludeFromSemantics: true,
                          child: Text(_apiaryName,
                              // великий шрифт - в один рядок (козирьок невисокий)
                              maxLines: MediaQuery.textScalerOf(context).scale(18) > 22 ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: AppColors.text,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18)),
                        ),
                      ),
                      if (!_guided) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                            message: tr.apiarySettings,
                            child: AppIcon('pencil', size: 20, color: AppColors.textMuted)),
                      ],
                    ]),
                  ),
                ),
              ),
            ),
            // статус (підказки режиму редагування, попередження) - під козирьком
            if (status.isNotEmpty)
              Positioned(
                top: 70,
                left: 70,
                right: 70,
                child: IgnorePointer(
                  child: Center(
                    child: CapsuleLabel(status,
                        bg: isWarn ? AppColors.warning : null,
                        fg: isWarn ? Colors.white : null),
                  ),
                ),
              ),
            const Positioned.fill(child: ScreenFrame()),
            // меню навігації (в уроці — «Назад»): більша кнопка ліворуч під
            // назвою пасіки
            // в уроці кнопки зверху немає: вийти можна через «Завершити»
            // у «Базових поняттях» кнопки зверху немає (там меню й «Завершити»);
            // в уроках «Навчання» вона веде з уроку
            if (!pill &&
                (widget.lesson != null ||
                    !widget.tutorial ||
                    _lesson == _Lesson.menu ||
                    _lesson == _Lesson.choose))
            Positioned(
              top: 8,
              left: 10,
              child: Center(child: Builder(
                      builder: (ctx) => widget.lesson != null
                          ? CircleIconButton(
                              key: widget.lesson!.key('exit'),
                              icon: 'back_arrow',
                              bg: AppColors.roundBtn,
                              iconColor: AppColors.text,
                              size: 48,
                              tooltip: tr.back,
                              onPressed: widget.lesson!.exit,
                            )
                          : widget.tutorial && (_lesson == _Lesson.menu || _lesson == _Lesson.choose)
                          ? HoneyRing(
                              key: _menuKey,
                              on: true,
                              child: CircleIconButton(
                                icon: 'menu',
                                bg: AppColors.roundBtn,
                                iconColor: AppColors.text,
                                size: 48,
                                tooltip: tr.menu,
                                onPressed: () {
                                  setState(() => _lesson =
                                      _lesson == _Lesson.choose ? _Lesson.chooseDrawer : _Lesson.drawer);
                                  Scaffold.of(ctx).openDrawer();
                                },
                              ),
                            )
                          : widget.tutorial
                          ? CircleIconButton(
                              key: _backKey,
                              icon: 'back_arrow',
                              bg: AppColors.roundBtn,
                              iconColor: AppColors.text,
                              size: 48,
                              tooltip: tr.back,
                              onPressed: () => Navigator.of(ctx).pop(),
                            )
                          : HoneyRing(
                              on: _tourMenu,
                              child: CircleIconButton(
                                icon: 'menu',
                                bg: AppColors.roundBtn,
                                iconColor: AppColors.text,
                                size: 48,
                                tooltip: tr.menu,
                                onPressed: () {
                                  if (_tourMenu) {
                                    setState(() {
                                      _tourMenu = false;
                                      _menuHint = true; // репліка пасічника в меню
                                    });
                                  }
                                  Scaffold.of(ctx).openDrawer();
                                },
                              ),
                            ),
                    )),
            ),
            // зум і перемикач режимів - не на фоні головного екрана (там лише
            // видно карту, а знизу - пошта й «Вийти»)
            if (!widget.backdrop) ...[
            // зум
            Positioned(
              right: 14,
              top: box.maxHeight / 2 - 46,
              child: ZoomButtons(key: _zoomKey, controller: grid),
            ),
            // днів до загального обходу - унизу праворуч, навпроти перемикача
            if (pill && !_bindPick && !selectMode)
              Positioned(
                right: 14,
                bottom: _toggleBottom + (kToggleH - 62) / 2,
                child: _roundSquare(),
              ),
            // перемикач режимів: унизу ліворуч (у редагуванні — над панеллю дій;
            // в уроці — завжди на одному місці, на ньому спирається пасічник)
            if (!_bindPick)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                left: kToggleLeft,
                bottom: _toggleBottom,
                child: _modeToggle(),
              ),
            if (_bindPick) _bindBar(),
            // обхід: підійшов до вулика - сканує наліпку; угорі праворуч (під
            // помічником, якщо він є), як кнопка QR у картці вулика
            if (!selectMode && !panelOpen && !_guided && !_bindPick && Modules.has(AppModule.qr))
              ValueListenableBuilder<bool>(
                valueListenable: AssistantSlot.shown,
                builder: (context, asst, child) => Positioned(
                  right: ScanHiveButton.right,
                  top: ScanHiveButton.topFor(asst),
                  child: child!,
                ),
                child: _scanButton(),
              ),
            ],
            // редагування: «Додати» — поруч із перемикачем, під пальцем
            if (selectMode)
              Positioned(
                left: kToggleLeft + kToggleW + 8,
                bottom: _toggleBottom + (kToggleH - 52) / 2,
                child: KeyedSubtree(
                  key: _actionBarKey,
                  // шаблон обрано — «+» стає «×»: завершити додавання (лишаємось у
                  // редагуванні — вулики можна торкати й переміщувати)
                  child: pendingTemplate != null
                      ? CircleIconButton(
                          icon: 'close',
                          bg: AppColors.roundBtn,
                          iconColor: AppColors.text,
                          size: 52,
                          tooltip: tr.mapFinishAdding,
                          onPressed: _busy || _drag != null
                              ? null
                              : () => setState(() {
                                    pendingTemplate = null;
                                    _placedGids = const {};
                                  }))
                      : CircleIconButton(
                          icon: 'plus_circle',
                          bg: AppColors.addObject,
                          size: 52,
                          tooltip: tr.mapAddObject,
                          onPressed: _busy || _drag != null ? null : _onAddObject),
                ),
              ),
            // панель "Характеристики"
            ValueListenableBuilder<double>(
              valueListenable: lessonBubbleTop,
              builder: (context, bubbleTop, _) => AnimatedPositioned(
              key: _panelBoxKey,
              duration: const Duration(milliseconds: 220),
              curve: panelOpen ? Curves.easeOutCubic : Curves.easeInCubic,
              // і в уроці на весь екран (хмарка пасічника - поверх, над кнопками)
              top: 0,
              left: panelOpen ? 0 : MediaQuery.sizeOf(context).width,
              bottom: 0,
              right: panelOpen ? 0 : -MediaQuery.sizeOf(context).width,
              child: panelData == null
                  ? const SizedBox.shrink()
                  : MediaQuery.removePadding(
                    context: context,
                    removeTop: false,
                    child: CharacteristicsPanel(
                      data: panelData!,
                      // урок: вміст прокручується з-під хмарки пасічника
                      bottomPad: _guided && bubbleTop > 0
                          ? math.max(0.0,
                              MediaQuery.sizeOf(context).height - bubbleTop - kCardActionsHeight)
                          : 0,
                      // урок: картка на весь екран закриває «Назад» уроку, тож її
                      // «назад» поки картка закріплена - вихід з уроку, як там
                      onClose: !_panelLocked
                          ? () => setState(() => panelOpen = false)
                          : widget.lesson != null
                              ? widget.lesson!.exit
                              : widget.tutorial
                                  ? () => Navigator.of(context).pop()
                                  : () {},
                      // подвійний тап не відкриває два вікна
                      // (у кроці уроку «Оглянути» решта кнопок панелі вимкнена)
                      // назву, значок і колір можна змінити й у робочому режимі
                      editable: selectMode || !_guided,
                      inspect: !selectMode,
                      onRename: _panelLocked ? () {} : () => _panelGuard(_panelRename),
                      onIcon: _panelLocked ? () {} : () => _panelGuard(_panelIcon),
                      onColor: _panelLocked ? () {} : () => _panelGuard(_panelColor),
                      onAppearance: _panelLocked ? () {} : () => _panelGuard(_panelAppearance),
                      // урок із «Навчання»: «Параметри» - лише на своєму кроці
                      onEditParams: _lessonInspect
                          ? () {}
                          : () {
                              if ((widget.lesson?.step ?? 2) != 2) return;
                              _panelGuard(_panelEditParams);
                            },
                      onFill: (_lessonInspect && !_inspectRead) || widget.lesson != null ? () {} : () => _panelGuard(_panelFill),
                      onVisited: (panelElement?.isHive ?? false)
                          ? (_panelLocked ? () {} : () => _panelGuard(_panelVisited))
                          : null,
                      // тап по значенню — швидка правка (історія — іконкою в ній)
                      onValue: selectMode
                          ? null
                          : (id) => _panelLocked ? null : _panelGuard(() => _panelQuickEdit(id)),
                      // QR-коди — лише для вуликів
                      onQr: (panelElement?.isHive ?? false) && !selectMode
                          ? (_panelLocked ? () {} : _panelQr)
                          : null,
                      highlightFill: _lessonInspect && _inspectRead,
                      fillKey: _fillKey,
                      lesson: widget.lesson,
                      notes: _notesOn
                          ? HiveNotesView(repo: repo, entity: panelElement!.entity)
                          : null,
                      notesCount: _notesCount,
                      tab: _notesOn ? _panelTab : 0,
                      onTab: (i) => setState(() => _panelTab = i),
                    ),
                  ),
              ),
            ),
            // урок «Базові поняття»: підсвічена клітинка, «завіса» (поки урок
            // чекає дії, решта не натискається) і пасічник
            ..._lessonTargetCell(),
            ..._lessonHiveGlow(),
            if (widget.tutorial)
              Positioned.fill(child: LessonGate(key: _gateKey, allow: _lessonAllows)),
            ..._lessonOverlay(),
            // урок із «Навчання»: сяйво навколо вулика, «завіса» і пасічник
            ..._lessonPickGlow(),
            if (widget.lesson != null)
              Positioned.fill(
                child: LessonLayer(
                  lesson: widget.lesson!,
                  screen: 'map',
                  regions: {
                    'hive': (ref) => _lessonHiveRect(),
                    'panel': (ref) => rectOfKey(_panelBoxKey, ref),
                  },
                ),
              ),
            // справжня карта після уроку: «Наостанок покажу меню навігації»
            if (_tourMenu && !widget.tutorial && !selectMode && !panelOpen)
              ...lessonScene(pose: LessonPose.onButton, text: [
                TextSpan(text: tr.mapLastMenuA),
                GuideBubble.highlight(tr.mapOpenIt),
              ]),
          ]);
        }),
      ),
    ),
    );
  }

  /// Плаваючі кнопки над обраним об'єктом у режимі редагування. Під час
  /// перетягування та поки триває інша дія — ховаються.
  List<Widget> _selectionButtons(Size area) {
    if (!selectMode || _drag != null || _busy) return const [];
    final cellsSel = [for (final e in selection) (e.x, e.y)];
    if (cellsSel.isEmpty) return const [];
    return [
      AnimatedBuilder(
        animation: grid,
        builder: (context, _) {
          final r = cellsScreenBounds(grid, cellsSel);
          if (r == null) return const SizedBox.shrink();
          const bs = 36.0;
          const gap = kHintGap + kHintSize + 8;
          var top = r.top - gap - bs;
          if (top < 52) top = r.bottom + gap; // згори не вміщається — під об'єктом
          final maxLeft = area.width - 3 * bs - 22;
          final left =
              maxLeft <= 4 ? 4.0 : (r.center.dx - 1.5 * bs - 6).clamp(4.0, maxLeft).toDouble();
          return Positioned(
            left: left,
            top: top,
            child: Row(children: [
              CircleIconButton(
                  icon: 'pencil',
                  bg: AppColors.accent,
                  size: bs,
                  tooltip: tr.properties,
                  onPressed: _openProperties),
              const SizedBox(width: 6),
              CircleIconButton(
                  icon: 'rotate',
                  bg: AppColors.darkBtn,
                  size: bs,
                  tooltip: tr.rotate,
                  onPressed: _onRotate),
              const SizedBox(width: 6),
              CircleIconButton(
                  icon: 'trash',
                  bg: AppColors.danger,
                  size: bs,
                  tooltip: tr.delete,
                  onPressed: _onDelete),
            ]),
          );
        },
      ),
    ];
  }

  /// Перемикач режимів унизу ліворуч: «Робочий» (дивимось інформацію й проводимо
  /// огляд) і «Редагування» (рухаємо, додаємо, видаляємо, міняємо вигляд).
  /// Перехід у редагування одразу пропонує шаблон, щоб додати вулик.
  /// Перемикач стоїть на одному місці в обох режимах.
  double get _toggleBottom => _guided ? kToggleLessonBottom : 24;

  /// Перехід у робочий режим і є збереженням (окремого «Готово» немає).
  Widget _modeToggle() {
    return HoneyRing(
      on: widget.tutorial && ((!selectMode && _lesson == _Lesson.place) || _lessonConfirm),
      radius: 28,
      child: ModeToggle(
        key: _editKey,
        editing: selectMode,
        onWork: selectMode && !_busy && _drag == null ? _exitEdit : null,
        onEdit: !selectMode && !_busy ? _editAndAdd : null,
      ),
    );
  }

  /// «Редагувати»: увійти в редагування; на порожній карті — одразу шаблон.
  /// Якщо шаблон не обрали — лишаємось у редагуванні (перемістити,
  /// повернути, видалити; перемикач — вийти).
  Future<void> _editAndAdd() async {
    _enterEdit();
    if (!_guided) await Hints.show(context, repo, Hints.edit);
    if (!mounted) return;
    // шаблон пропонується одразу лише на порожній карті; інакше — кнопкою «+»
    if (elements.isEmpty) await _onAddObject();
  }

}

/// Що відкотити, щоб відмінити збереження огляду: попередні значення
/// параметрів ('' - значення не було), нотатка огляду, підгодівля зі складу.
class _FillUndo {
  final EntityRef entity;
  final Map<String, String> restore;
  final String? noteId;
  final String? moveId;
  const _FillUndo({required this.entity, required this.restore, this.noteId, this.moveId});
}
