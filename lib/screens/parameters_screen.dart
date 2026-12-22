import 'dart:async';
import 'dart:math' as math;


import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../ui/common.dart';
import '../ui/guide_bubble.dart' show lessonBubbleTop;
import '../ui/mode_toggle.dart' show kToggleLessonBottom;
import '../ui/type_picker.dart';
import '../ui/theme.dart';
import '../ui/whole_words.dart';
import '../tutorial/lesson.dart';
import '../tutorial/lessons.dart' show kLessonVisitKey, kVisitsGroup;
import 'history_screen.dart';
import '../l10n/l10n.dart';
import '../ui/keyboard_dialog.dart';

/// Кому застосувати набір і порядок параметрів (перемикач угорі).
enum ApplyScope {
  /// Лише цьому вулику.
  hive,

  /// Усім вуликам цієї пасіки того самого класу (з того самого шаблону:
  /// «Вулик 1», «Вулик 2»… - клас «Вулик»).
  kind,

  /// Усім вуликам пасіки.
  apiary,
}

/// Екран «Параметри вулика»: один екран замість колишніх «Списку» й
/// «Конструктора». Угорі - кому застосувати; нижче групи-розділи (як у картці
/// вулика) з параметрами, наприкінці «Без групи» і «＋ Група». Перемикач у
/// рядку - чи є параметр у картці; обов'язкові - із замочком. Тап по рядку -
/// вікно дій (історія, перенести в групу, змінити назву, змінити порядок).
/// «Назад» записує набір автоматично; «＋» угорі - новий параметр.
///
/// Режими: для розміщеного об'єкта ([ParametersScreen.forElement] - набір
/// пишеться в базу), для екземпляра в редакторі шаблону
/// ([ParametersScreen.forTemplate] - обраний список повертається через
/// Navigator.pop) і каталог ([ParametersScreen.catalog]: без перемикачів, у
/// вікні дій - «Видалити»).
/// Закріплена група: обов'язкові параметри (із замочком) завжди в ній, угорі; свої - під ними.
const kGeneralGroupId = 'general';

class ParametersScreen extends StatefulWidget {
  final Repository repo;
  final MapElement? element;
  final List<String> initialIds;
  final String? elType;

  /// Загальний каталог (з «Налаштувань»): без вибору й без «Зберегти» —
  /// лише створення, редагування, видалення, групи та історія параметрів.
  final bool catalog;

  /// Вкладка в «Налаштуваннях»: без власної верхньої панелі й рамки.
  final bool embedded;

  /// Урок «Групи показників».
  final LessonController? lesson;

  const ParametersScreen.forElement(
      {super.key, required this.repo, required MapElement this.element, this.lesson})
      : initialIds = const [],
        elType = null,
        embedded = false,
        catalog = false;

  const ParametersScreen.catalog({super.key, required this.repo, this.embedded = false})
      : element = null,
        initialIds = const [],
        elType = null,
        lesson = null,
        catalog = true;

  const ParametersScreen.forTemplate({
    super.key,
    required this.repo,
    required this.initialIds,
    required this.elType,
  })  : element = null,
        embedded = false,
        lesson = null,
        catalog = false;

  bool get templateMode => element == null && !catalog;

  @override
  State<ParametersScreen> createState() => _ParametersScreenState();
}

/// Дія у вікні дій параметра.
typedef _Act = ({String id, IconData icon, String label});

class _ParametersScreenState extends State<ParametersScreen> {
  Repository get repo => widget.repo;
  List<Parameter>? params;

  /// УПОРЯДКОВАНИЙ список: порядок вибору = порядок показу на панелі.
  List<String> selected = [];
  List<ParamGroup> groups = [];

  /// Згорнуті розділи (id групи, '' - «Без групи»).
  final Set<String> _collapsed = {};

  // ---- перетягування (ручка ⋮⋮) ----
  /// Параметр, який зараз тягнуть (null - не тягнуть).
  String? _dragId;
  int? _dragPointer;

  /// Де палець (глобально).
  Offset _dragAt = Offset.zero;

  /// Папка під пальцем: id групи, '' - «Без групи», '+' - «Нова група…».
  String? _hoverKey;

  /// Розкрита під час тягнення папка (своя - одразу, інша - після утримання).
  String? _openKey;

  /// Перед котрим параметром розкритої папки ляже (довжина - у кінець).
  int _insertAt = 0;
  Timer? _holdTimer;
  final _folderKeys = <String, GlobalKey>{};
  final _rowKeys = <String, GlobalKey>{};
  final _stackKey = GlobalKey();
  final _dragScroll = ScrollController();

  /// Відкрите вікно «Без групи» (папка в куті).
  bool _looseOpen = false;

  /// Скільки тримати над папкою, щоб вона розкрилась.
  static const holdToOpen = Duration(milliseconds: 800);

  String? get targetType => widget.element?.type ?? widget.elType;

  LessonController? get _lesson => widget.lesson;

  /// Урок: характеристика обходу, яку переносять в «Обходи».
  String? _lessonVisit;

  @override
  void initState() {
    super.initState();
    _lesson?.addListener(_onLesson);
    _lesson?.addBackHandler(_lessonBackTo);
    if (_lesson != null) lessonBubbleTop.addListener(_keepTargetAbove);
    final st = _lesson?.step ?? 0;
    _looseOpen = _lesson != null && _lessonLoose(st); // урок продовжили з кроку «Візьми за ручку»
    _init();
  }

  /// Урок, «Назад» після «Зберегти»: те саме вікно знову відкрите й заповнене -
  /// форма параметра (крок 6) чи назва групи (крок 11), а збережене скасоване.
  bool _lessonBackTo(int to) {
    final l = _lesson;
    if (l == null || !mounted || params == null) return false;
    if (to == 6 && l.step == 7) {
      final id = l.data.remove('param_id');
      setState(() {
        if (id != null) {
          selected.remove(id);
          _hiding.add(id);
          params!.removeWhere((p) => p.id == id);
        }
      });
      if (id != null) unawaited(repo.deleteParameter(id));
      final type = l.data['param_type'] ?? DataTypes.int_;
      l.data['ptype'] = type;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openForm(null, l.data['param'], l.data['param_unit'], type));
      });
      return true;
    }
    if (to == 11 && l.step == 13 && _lessonVisit != null) {
      setState(() => groups.removeWhere((g) => g.name.trim().toLowerCase() == kVisitsGroup.toLowerCase()));
      unawaited(repo.setParamGroups(groups));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_addGroup(moveId: _lessonVisit, initial: kVisitsGroup));
      });
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    _lesson?.removeBackHandler(_lessonBackTo);
    _holdTimer?.cancel();
    _dragScroll.dispose();
    _lesson?.removeListener(_onLesson);
    if (_lesson != null) lessonBubbleTop.removeListener(_keepTargetAbove);
    super.dispose();
  }

  // картка уроку стала вищою - ціль кроку не лишається під нею
  void _keepTargetAbove() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _lesson?.scrollHighlightedAbove(lessonBubbleTop.value);
    });
  }

  // перемикач «Застосувати до» з'являється на своєму кроці
  void _onLesson() {
    if (mounted) {
      setState(() {
        // урок: вікно «Без групи» відкрите на кроках «взяти за ручку» й «тягни»
        final st = _lesson?.step ?? 0;
        if (_lesson != null) _looseOpen = _lessonLoose(st);
      });
    }
    // новий крок: його ціль - над карткою (картка бува вища за ту, що була на кроці раніше)
    _keepTargetAbove();
  }

  Future<void> _init() async {
    groups = await repo.paramGroups();
    // «Загальне» - завжди перша
    final gi = groups.indexWhere((g) => g.id == kGeneralGroupId);
    if (gi < 0) {
      groups.insert(0, ParamGroup(id: kGeneralGroupId, name: tr.groupGeneral));
      unawaited(repo.setParamGroups(groups));
    } else {
      if (gi > 0) groups.insert(0, groups.removeAt(gi));
      groups.first.name = tr.groupGeneral;
    }
    final l = _lesson;
    if (l != null) {
      _lessonVisit = await repo.baseParameterId('hive', kLessonVisitKey);
      final v = _lessonVisit == null ? null : await repo.getParameter(_lessonVisit!);
      if (v != null) l.setData('visit', v.name);
    }
    if (widget.element != null) {
      selected = await repo.attachedParameterIds(widget.element!.entity, elType: targetType);
    } else {
      final base = await repo.baseParameterIds(targetType);
      selected = [
        ...base.where((id) => !widget.initialIds.contains(id)),
        ...widget.initialIds,
      ];
    }
    await _reload();
  }

  Future<void> _reload() async {
    var list = await repo.listParameters();
    // базові характеристики ІНШИХ типів об'єктів (напр., вулика в списку
    // перешкоди) прив'язати не можна — у списку об'єкта їх не показуємо
    if (!widget.catalog) list = [for (final p in list) if (!p.isBase || _lockedBase(p)) p];
    // обов'язкові (з замочком) — завжди вгорі, решта в тому ж порядку
    final pinned = [for (final p in list) if (_pinned(p)) p];
    final rest = [for (final p in list) if (!_pinned(p)) p];
    if (mounted) {
      setState(() => params = [
            for (final p in [...pinned, ...rest])
              if (!_hiding.contains(p.id)) p
          ]);
    }
  }

  // параметри, що видаляються (чекають кінця «Відмінити»): _reload їх не повертає
  final Set<String> _hiding = {};

  /// «1 запис», «2 записи», «5 записів».
  static String _recordsWord(int n) => tr.records(n);

  bool _lockedBase(Parameter p) => p.isBase && targetType != null && p.baseType == targetType;

  /// Характеристика з замочком: обов'язкова, закріплена вгорі, без редагування.
  bool _pinned(Parameter p) =>
      (_lockedBase(p) && p.baseKey != kLessonVisitKey) || (widget.catalog && p.isBase);

  bool _saving = false;

  /// Кому застосувати набір і порядок (лише для вулика на карті).
  ApplyScope _scope = ApplyScope.hive;

  bool get _canApplyToAll => widget.element?.isHive == true && widget.element?.apiaryId != null;

  /// Клас вулика - назва без номера: «Вулик 3» → «Вулик».
  static String kindOf(String? label) =>
      (label ?? '').trim().replaceFirst(RegExp(r'\s+\d+$'), '').trim();

  /// «Назад» (стрілка чи системна): у списку вулика/шаблону зміни
  /// зберігаються автоматично — окремої кнопки «Зберегти» немає.
  void _back() {
    final l = _lesson;
    if (l != null) {
      // в уроці «назад» - на кроці «Повернімось до вулика»; раніше - вихід з уроку
      // (а після нього, з панелі на фіналі, - звичайне «назад»)
      if (l.step < 15) {
        l.exit();
        return;
      }
      l.advance(15, 16);
    }
    if (widget.catalog || params == null) {
      Navigator.pop(context); // поки список не завантажено — нічого не знімаємо
      return;
    }
    _save();
  }

  Future<void> _save() async {
    // подвійний тап: другий виклик пізніше закрив би ще й екран під цим
    if (_saving) return;
    _saving = true;
    await repo.setParamGroups(groups);
    if (!mounted) return;
    if (widget.templateMode) {
      Navigator.pop(context, List<String>.from(selected));
      return;
    }
    try {
      if (_scope != ApplyScope.hive && _canApplyToAll) {
        final kind = kindOf(widget.element!.label);
        final owners = <String, EntityRef>{};
        for (final e in await repo.listElements(widget.element!.apiaryId!)) {
          if (!e.isHive) continue;
          if (_scope == ApplyScope.kind && kindOf(e.label) != kind) continue;
          owners[e.groupId != null ? 'g:${e.groupId}' : 'e:${e.id}'] = e.entity;
        }
        // сам вулик - завжди (навіть якщо його перейменували)
        owners[widget.element!.groupId != null
            ? 'g:${widget.element!.groupId}'
            : 'e:${widget.element!.id}'] = widget.element!.entity;
        for (final o in owners.values) {
          await repo.setAttachedParameters(selected, o);
        }
      } else {
        await repo.setAttachedParameters(selected, widget.element!.entity);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      _saving = false;
      rethrow;
    }
  }

  /// Форма «Новий параметр» / «Редагувати параметр» на весь екран. Повертає
  /// id створеного параметра (для нового), інакше null.
  ///
  /// Тип даних змінюється, поки немає записів. Щоб перейти на інший тип
  /// пізніше, створюють новий параметр і переносять у нього історію (кнопка
  /// «Перенести історію…» у формі редагування).
  Future<String?> _openForm([Parameter? param, String? presetName, String? presetUnit, String? presetType]) async {
    final isEdit = param != null;
    final isBase = param?.isBase ?? false;
    // тип можна змінити, поки в параметра немає жодного запису (базовим — ніколи)
    final typeLocked = isEdit && (isBase || await repo.parameterHasRecords(param.id));
    if (!mounted) return null;
    final l = isEdit ? null : _lesson;
    l?.advance(3, 4);

    final res = await showGeneralDialog<ParamFormResult>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      barrierLabel: '',
      transitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (_, _, _) => ParamForm(
        param: param,
        presetName: presetName,
        presetUnit: presetUnit,
        presetType: presetType,
        typeLocked: typeLocked,
        canDelete: !widget.catalog,
        lesson: l,
      ),
    );
    if (!mounted) return null;
    final action = res?.action;
    if (action == 'port' && param != null) {
      await _portFlow(param);
      return null;
    }
    if (action == 'delete' && param != null) {
      await _delete(param);
      return null;
    }
    // урок: форму закрили («Скасувати» чи «назад» системи) - знову крок «Створити параметр»
    if (l != null && action != 'save' && l.step >= 4 && l.step <= 6) l.go(3);
    if (res == null || action != 'save' || res.name.isEmpty) return null;
    final name = res.name, unit = res.unit, type = res.type, options = res.options;

    String? created;
    if (isEdit) {
      // тип даних — лише поки немає записів
      await repo.updateParameter(param.id, {
        if (!isBase) 'name': name,
        if (!typeLocked && type != param.dataType) 'data_type': type,
        'unit': unit.isEmpty ? null : unit,
        if (type == DataTypes.choice) 'options': Parameter.encodeOptions(options),
      });
    } else {
      created = await repo.addParameter(name,
          unit: unit.isEmpty ? null : unit,
          dataType: type,
          options: type == DataTypes.choice ? options : const []);
      // новостворений параметр одразу увімкнено
      if (!widget.catalog) selected.add(created);
      if (l != null) {
        l.setData('param', name);
        l.setData('param_id', created);
        l.setData('param_type', type);
        if (unit.isNotEmpty) l.setData('param_unit', unit);
        l.advance(6, 7);
      }
    }
    await _reload();
    return created;
  }

  /// "Перенести історію": обрати параметр-приймач (або створити новий),
  /// показати, скільки записів перейде, і перенести.
  Future<void> _portFlow(Parameter from) async {
    final all = await repo.listParameters();
    if (!mounted) return;
    final targets = [for (final p in all) if (p.id != from.id && !p.deleted) p];
    final picked = await showAppDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr.paramMoveWhere),
        content: SizedBox(
          width: 340,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(tr.paramFrom(from.nameWithUnit, DataTypes.label(from.dataType)),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
              const SizedBox(height: 12),
              AddButton(
                text: tr.paramNewDots,
                onPressed: () => Navigator.pop(ctx, ''),
              ),
              for (final p in targets) ...[
                const SizedBox(height: 6),
                PillButton(
                  text: '${p.nameWithUnit} · ${DataTypes.label(p.dataType)}',
                  bg: AppColors.neutralBtn,
                  fg: AppColors.text,
                  height: 42,
                  fontSize: 13,
                  width: double.infinity,
                  onPressed: () => Navigator.pop(ctx, p.id),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    var toId = picked;
    if (toId.isEmpty) {
      final created = await _openForm(null, from.name, from.unit);
      if (created == null || !mounted) return;
      toId = created;
    }
    final to = await repo.getParameter(toId);
    final preview = await repo.previewHistoryPort(from.id, toId);
    if (to == null || !mounted) return;
    final typeName = DataTypes.label(to.dataType);
    final text = StringBuffer(
        tr.paramMoveText(from.nameWithUnit, to.nameWithUnit, typeName, _recordsWord(preview.movable)));
    if (preview.skipped > 0) {
      text.write(tr.paramMoveSkipped(_recordsWord(preview.skipped), typeName, from.name));
    }
    text.write(tr.paramMoveReplace(from.name, to.name));
    final choice = await showAppDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr.paramMoveHistory),
        content: Text(text.toString(), style: TextStyle(color: AppColors.text)),
        actions: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            PillButton(
                text: tr.move,
                bg: AppColors.accent,
                width: double.infinity,
                onPressed: () => Navigator.pop(ctx, 'keep')),
            if (!from.isBase) ...[
              const SizedBox(height: 8),
              PillButton(
                  text: tr.paramMoveAndDelete(from.name),
                  bg: AppColors.danger,
                  width: double.infinity,
                  onPressed: () => Navigator.pop(ctx, 'delete')),
            ],
            const SizedBox(height: 8),
            PillButton(
                text: tr.cancel,
                bg: AppColors.neutralBtn,
                fg: AppColors.text,
                width: double.infinity,
                onPressed: () => Navigator.pop(ctx)),
          ]),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final hadFrom = selected.contains(from.id);
    final res =
        await repo.portParameterHistory(from.id, toId, deleteSource: choice == 'delete');
    if (choice == 'delete') selected.remove(from.id);
    if (hadFrom && !to.isBase && !selected.contains(toId)) selected.add(toId);
    await _reload();
    if (!mounted) return;
    await showInfo(
      context,
      tr.paramMoved(res.moved, res.skipped),
      title: tr.done,
    );
  }

  Future<void> _delete(Parameter p) async {
    if (p.isBase) {
      await showInfo(
        context,
        tr.paramBaseNoDelete(p.name),
        title: tr.cannotDelete,
      );
      return;
    }
    // без підтвердження: параметр зникає одразу, внизу «Відмінити»
    await deleteWithUndo(
      context,
      message: tr.paramDeleted(p.name),
      hide: () {
        _hiding.add(p.id);
        setState(() => params = [...?params]..removeWhere((x) => x.id == p.id));
      },
      restore: () {
        _hiding.remove(p.id);
        _reload();
      },
      commit: () async {
        await repo.deleteParameter(p.id);
        _hiding.remove(p.id);
        selected.remove(p.id);
        if (mounted) await _reload();
      },
    );
  }

  Future<void> _history(Parameter p) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HistoryScreen(repo: repo, parameter: p),
    ));
  }


  // ---------------------------------------------------------------------
  // Групи
  // ---------------------------------------------------------------------

  /// Групи пишемо одразу (вони спільні для всіх вуликів і каталогу; урок,
  /// який перервали, продовжиться з ними).
  void _groupsChanged() {
    repo.setParamGroups(groups);
    final l = _lesson;
    if (l == null) return;
    final g = groups.where((x) => x.name.trim().toLowerCase() == kVisitsGroup.toLowerCase()).firstOrNull;
    if (g != null && _lessonVisit != null && g.ids.contains(_lessonVisit) && l.step == 11) {
      l.go(13);
    }
  }

  /// Перенести параметр у групу [groupId] (null - «Без групи»), у кінець.
  void _moveToGroup(String paramId, String? groupId) {
    setState(() {
      for (final g in groups) {
        g.ids.remove(paramId);
      }
      if (groupId != null) groups.firstWhere((x) => x.id == groupId).ids.add(paramId);
      _collapsed.remove(groupId ?? '');
    });
    _groupsChanged();
  }

  /// Нова група; [moveId] - параметр, який одразу перенести в неї.
  Future<void> _addGroup({String? moveId, String initial = ''}) async {
    final l = _lesson;
    l?.data['gname'] = initial;
    final ctrl = TextEditingController();
    bool named() => ctrl.text.trim().toLowerCase() == kVisitsGroup.toLowerCase();
    // урок, «Назад» на «Зберегти»: спершу стирається назва, вікно лишається
    final prevWithin = l?.backWithinStep;
    bool within() {
      if (l!.step != 11 || !named()) return prevWithin?.call() ?? false;
      ctrl.clear();
      l.data['gname'] = '';
      l.refresh();
      return true;
    }

    l?.backWithinStep = within;
    final name = await showTextPrompt(
      context,
      title: tr.groupNew,
      initial: initial,
      controller: ctrl,
      autofocus: initial.isEmpty,
      dismissible: l == null,
      // урок: група має зватися «Обходи»
      validate: l == null
          ? null
          : (v) => v.toLowerCase() == kVisitsGroup.toLowerCase()
              ? null
              : tr.groupNameIt(kVisitsGroup),
      wrap: l == null ? null : (d) => lessonDialog(l, 'group-form', d, bottomInset: _lift(context, safe: false), hint: true),
      decorate: l == null
          ? null
          : (which, b) => LessonTarget(lesson: l, name: 'group-$which', radius: 14, child: b),
      // урок: ободок - на полі, поки назва не «Огляд»; далі - на «Зберегти»
      onChanged: l == null
          ? null
          : (v) {
              l.data['gname'] = v;
              // назву вписано - клавіатура ховається: «Зберегти» видно
              if (named()) FocusManager.instance.primaryFocus?.unfocus();
              l.refresh();
            },
    );
    if (l != null && l.backWithinStep == within) l.backWithinStep = prevWithin;
    if (name == null || name.trim().isEmpty || !mounted) {
      l?.advance(11, 9); // урок: вікно закрили - знову «Візьми за ручку»
      return;
    }
    final g = ParamGroup(id: 'g${DateTime.now().microsecondsSinceEpoch}', name: name.trim());
    setState(() => groups.add(g));
    if (moveId != null) {
      _moveToGroup(moveId, g.id);
    } else {
      _groupsChanged();
    }
  }

  Future<void> _renameGroup(ParamGroup g) async {
    final name = await showTextPrompt(context, title: tr.groupName, initial: g.name);
    if (name == null || !mounted) return;
    setState(() => g.name = name);
    _groupsChanged();
  }

  void _deleteGroup(ParamGroup g) {
    setState(() => groups.remove(g));
    _groupsChanged();
  }

  // ---------------------------------------------------------------------
  // Перетягування: ручка ⋮⋮ - групи згортаються в папки; потримав над папкою -
  // вона розкривається, риска показує, куди ляже; відпустив повз - нічого
  // ---------------------------------------------------------------------

  /// Ключ папки, у якій лежить параметр ('' - «Без групи»).
  String _folderOf(String id) => groups.where((g) => g.ids.contains(id)).firstOrNull?.id ?? '';

  /// Видимі параметри папки [key] у її порядку, без того, що тягнуть.
  List<String> _folderIds(String key, {bool withDragged = false}) {
    final known = {for (final p in params ?? const <Parameter>[]) p.id};
    final inGroups = {for (final g in groups) ...g.ids};
    final pinned = {for (final p in params ?? const <Parameter>[]) if (_pinned(p)) p.id};
    final ids = key.isEmpty
        ? [
            for (final id in selected) if (known.contains(id) && !inGroups.contains(id) && !pinned.contains(id)) id,
            for (final p in params ?? const <Parameter>[])
              if (!inGroups.contains(p.id) && !selected.contains(p.id) && !pinned.contains(p.id)) p.id,
          ]
        : [for (final id in groups.firstWhere((g) => g.id == key).ids) if (known.contains(id)) id];
    return withDragged ? ids : [for (final id in ids) if (id != _dragId) id];
  }

  void _startDrag(Parameter p, PointerDownEvent e) {
    final l = _lesson;
    // урок: тягнуть лише «Періодичність обходу» на своєму кроці
    if (l != null && (l.step != 9 || p.id != _lessonVisit)) return;
    if (_dragId != null) return;
    final from = _folderOf(p.id);
    setState(() {
      _dragId = p.id;
      _dragPointer = e.pointer;
      _dragAt = e.position;
      _openKey = from;
      _hoverKey = from;
      _insertAt = _folderIds(from, withDragged: true).indexOf(p.id).clamp(0, 1 << 20);
    });
    l?.advance(9, 10);
  }

  /// Папка під точкою [g] (глобально).
  String? _folderAt(Offset g) {
    for (final e in _folderKeys.entries) {
      final b = e.value.currentContext?.findRenderObject();
      if (b is! RenderBox || !b.attached || !b.hasSize) continue;
      if ((b.localToGlobal(Offset.zero) & b.size).contains(g)) return e.key;
    }
    return null;
  }

  void _dragMove(PointerMoveEvent e) {
    if (e.pointer != _dragPointer || _dragId == null) return;
    final at = e.position;
    final hit = _folderAt(at);
    var open = _openKey;
    var insert = _insertAt;
    if (open != null && hit != open) {
      open = null; // вивів за край розкритої папки - вона закрилась
    }
    if (hit != null && hit == open) {
      // перед котрим рядком: за серединами рядків
      final ids = _folderIds(hit);
      insert = ids.length;
      for (var i = 0; i < ids.length; i++) {
        final b = _rowKeys[ids[i]]?.currentContext?.findRenderObject();
        if (b is! RenderBox || !b.attached) continue;
        final mid = b.localToGlobal(Offset(0, b.size.height / 2)).dy;
        if (at.dy < mid) {
          insert = i;
          break;
        }
      }
    }
    if (hit != _hoverKey) {
      _holdTimer?.cancel();
      if (hit != null && hit != '+' && hit != open) {
        _holdTimer = Timer(holdToOpen, () {
          if (!mounted || _dragId == null || _hoverKey != hit) return;
          setState(() {
            _openKey = hit;
            _insertAt = _folderIds(hit).length;
          });
        });
      }
    }
    setState(() {
      _dragAt = at;
      _hoverKey = hit;
      _openKey = open;
      _insertAt = insert;
    });
    _autoScroll(at);
  }

  /// Палець біля верху чи низу списку - список їде сам.
  void _autoScroll(Offset at) {
    if (!_dragScroll.hasClients) return;
    final pos = _dragScroll.position;
    final view = pos.context.notificationContext?.findRenderObject();
    if (view is! RenderBox || !view.attached) return;
    final top = view.localToGlobal(Offset.zero).dy;
    var bottom = top + view.size.height;
    final card = lessonBubbleTop.value;
    if (_lesson != null && card > 0) bottom = math.min(bottom, card);
    double by = 0;
    if (at.dy < top + 48) by = -14;
    if (at.dy > bottom - 48) by = 14;
    if (by != 0) {
      final to = (pos.pixels + by).clamp(pos.minScrollExtent, pos.maxScrollExtent);
      if (to != pos.pixels) pos.jumpTo(to);
    }
  }

  void _dragEnd(PointerEvent e, {bool cancel = false}) {
    if (e.pointer != _dragPointer || _dragId == null) return;
    _holdTimer?.cancel();
    final id = _dragId!;
    final target = cancel ? null : _hoverKey;
    final open = _openKey;
    final at = _insertAt;
    setState(() {
      _dragId = null;
      _dragPointer = null;
      _hoverKey = null;
      _openKey = null;
    });
    final l = _lesson;
    if (target == null) {
      // повз папки - нічого не змінилось; урок - знову «Візьми за ⋮⋮»
      if (l != null && l.step == 10) l.go(9);
      return;
    }
    if (l != null && target != '+') {
      // урок: годиться лише «Нова група…»; інакше - знову «Візьми за ручку»
      if (l.step == 10) l.go(9);
      return;
    }
    if (target == '+') {
      l?.advance(10, 11);
      unawaited(_addGroup(moveId: id));
      return;
    }
    _dropInto(id, target, target == open ? at : null);
  }

  /// Покласти [id] у папку [key] перед видимим параметром [index] (null - у кінець).
  void _dropInto(String id, String key, int? index) {
    final before = [for (final g in groups) ParamGroup(id: g.id, name: g.name, ids: [...g.ids])];
    final wasSelected = [...selected];
    final from = _folderOf(id);
    final visible = _folderIds(key); // без того, що тягнуть
    final beforeId = index != null && index < visible.length ? visible[index] : null;
    setState(() {
      for (final g in groups) {
        g.ids.remove(id);
      }
      if (key.isNotEmpty) {
        final g = groups.firstWhere((x) => x.id == key);
        final at = beforeId == null ? -1 : g.ids.indexOf(beforeId);
        at < 0 ? g.ids.add(id) : g.ids.insert(at, id);
      } else if (selected.contains(id)) {
        // «Без групи»: порядок мають лише увімкнені
        selected.remove(id);
        final at = beforeId == null ? -1 : selected.indexOf(beforeId);
        if (at >= 0) {
          selected.insert(at, id);
        } else {
          final loose = [for (final x in visible) if (selected.contains(x)) x];
          final after = loose.isEmpty ? -1 : selected.indexOf(loose.last);
          selected.insert(after + 1, id);
        }
      }
      _collapsed.remove(key);
    });
    _groupsChanged();
    if (_lesson != null || !mounted) return;
    final name = params?.where((p) => p.id == id).firstOrNull?.name ?? '';
    final where = key.isEmpty ? tr.paramNoGroup : groups.firstWhere((g) => g.id == key).name;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: SnackText(from == key ? tr.paramReordered(name) : tr.paramMovedTo(name, where)),
      action: SnackBarAction(
        label: tr.cancel,
        onPressed: () {
          if (!mounted) return;
          setState(() {
            groups = before;
            selected = wasSelected;
          });
          _groupsChanged();
        },
      ),
    ));
  }

  /// Ручка ⋮⋮: забирає дотик одразу (список не гортається, рядок не відкривається).
  Widget _handle(Parameter p) {
    Widget h = RawGestureDetector(
      gestures: {
        _EagerGrab: GestureRecognizerFactoryWithHandlers<_EagerGrab>(_EagerGrab.new, (_) {}),
      },
      child: Listener(
        onPointerDown: (e) => _startDrag(p, e),
        child: Semantics(
          label: tr.paramDragHandle(p.name),
          child: SizedBox(
            width: 40,
            height: 48,
            child: Icon(TablerIcons.grip_vertical, color: AppColors.create, size: 24),
          ),
        ),
      ),
    );
    if (p.id == _lessonVisit) {
      h = LessonTarget(lesson: _lesson, name: 'lesson-visit-grip', radius: 12, child: h);
    }
    return h;
  }

  // ---------------------------------------------------------------------
  // Вікна знизу: дії з параметром і вибір групи
  // ---------------------------------------------------------------------

  /// Вікно знизу з заголовком [title] і рядками [rows]. В уроці - зі своїм
  /// кроком [screen] (пасічник під вікном).
  Future<T?> _sheet<T>(String screen, String title, List<Widget> Function(BuildContext) rows) {
    final l = _lesson;
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: l == null,
      barrierColor: Colors.black54,
      barrierLabel: tr.close,
      transitionDuration: const Duration(milliseconds: 180),
      transitionBuilder: (_, a, _, child) => SlideTransition(
        position: Tween(begin: const Offset(0, 0.25), end: Offset.zero)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: FadeTransition(opacity: a, child: child),
      ),
      pageBuilder: (ctx, _, _) => lessonDialog(
        l,
        screen,
        bottomInset: _lift(ctx, safe: false),
        Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            color: AppColors.popupBg,
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Center(
                      child: Container(
                          width: 44,
                          height: 5,
                          decoration: BoxDecoration(
                              color: AppColors.darkBtn, borderRadius: BorderRadius.circular(3))),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 12, 6, 8),
                      child: Text(title,
                          style: TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w700)),
                    ),
                    ...rows(ctx),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Рядок вікна знизу: значок у кружечку й підпис; [on] - поточний (галочка).
  Widget _sheetRow(BuildContext ctx, String target, IconData icon, String label, Object value,
          {bool on = false}) =>
      LessonTarget(
        lesson: _lesson,
        name: target,
        radius: 14,
        child: InkWell(
          key: ValueKey(target),
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.pop(ctx, value),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Row(children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: AppColors.darkBtn, shape: BoxShape.circle),
                child: Icon(icon, size: 20, color: on ? AppColors.create : AppColors.text),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        color: on ? AppColors.create : AppColors.text,
                        fontSize: 16,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
              ),
              if (on) Icon(TablerIcons.check, color: AppColors.create, size: 22),
            ]),
          ),
        ),
      );

  /// Тап по параметру - вікно дій.
  Future<void> _actions(Parameter p) async {
    // урок: параметр переносять перетягуванням (ручка ⋮⋮), вікно дій не відкривається
    if (_lesson != null) return;
    final hasRecords = p.isBase ? true : await repo.parameterHasRecords(p.id);
    if (!mounted) return;
    final acts = <_Act>[
      (id: 'history', icon: TablerIcons.history, label: tr.paramActHistory),
      if (!_pinned(p)) (id: 'move', icon: TablerIcons.arrows_exchange, label: tr.paramActMove),
      // у каталозі - уся форма; у вулика - лише назва, поки немає записів
      if (!p.isBase && widget.catalog)
        (id: 'edit', icon: TablerIcons.pencil, label: tr.editAction)
      else if (!p.isBase && !hasRecords)
        (id: 'edit', icon: TablerIcons.pencil, label: tr.paramActRename),
      if (widget.catalog && !p.isBase) (id: 'delete', icon: TablerIcons.trash, label: tr.delete),
    ];
    final act = await _sheet<String>(
      'param-actions',
      p.name,
      (ctx) => [for (final a in acts) _sheetRow(ctx, 'act-${a.id}', a.icon, a.label, a.id)],
    );
    if (!mounted) return;
    switch (act) {
      case 'history':
        await _history(p);
      case 'move':
        await _pickGroup(p);
      case 'edit':
        await _openForm(p);
      case 'delete':
        await _delete(p);
    }
  }

  /// «Перенести в групу»: групи (поточна з галочкою), «Без групи», «Нова група…».
  /// Запасний шлях до перетягування (і для диктора).
  Future<void> _pickGroup(Parameter p) async {
    final current = groups.where((g) => g.ids.contains(p.id)).firstOrNull?.id ?? '';
    final pick = await _sheet<String>(
      'param-move',
      tr.paramMoveTitle(p.name),
      (ctx) => [
        for (final g in groups)
          _sheetRow(
              ctx,
              'move-${g.id}',
              TablerIcons.folder,
              g.name,
              g.id,
              on: g.id == current),
        _sheetRow(ctx, 'move-none', TablerIcons.folder_off, tr.paramNoGroup, '', on: current == ''),
        _sheetRow(ctx, 'move-new', TablerIcons.folder_plus, tr.groupNewDots, '+'),
      ],
    );
    if (!mounted || pick == null) return;
    if (pick == '+') {
      await _addGroup(moveId: p.id);
    } else if (pick != current) {
      _moveToGroup(p.id, pick.isEmpty ? null : pick);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = params;
    final l = _lesson;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          // палець після ручки ⋮⋮ ведуть сюди (ручка зникає, щойно список згортається в папки)
          child: Listener(
          onPointerMove: _dragMove,
          onPointerUp: _dragEnd,
          onPointerCancel: (e) => _dragEnd(e, cancel: true),
          child: Stack(key: _stackKey, children: [
            ScreenColumn(children: [
              if (!widget.embedded)
                TopBar(
                  title: widget.catalog
                      ? tr.characteristics
                      : targetType == 'hive'
                          ? tr.paramTable
                          : tr.paramTableOther,
                  onBack: _back,
                  decorateBack: l == null
                      ? null
                      : (b) => LessonTarget(lesson: l, name: 'params-back', child: b),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    // «Без групи» - папка в куті: число параметрів, що ще ніде не лежать
                    LessonTarget(
                      lesson: l,
                      name: 'loose-folder',
                      radius: 14,
                      child: _LooseButton(
                        count: list == null ? 0 : _folderIds('').length,
                        open: _looseOpen,
                        onTap: _toggleLoose,
                      ),
                    ),
                    const SizedBox(width: 6),
                    LessonTarget(
                      lesson: l,
                      name: 'param-create',
                      child: CircleIconButton(
                        icon: 'plus_circle',
                        bg: AppColors.accent,
                        size: 34,
                        tooltip: tr.paramCreate,
                        onPressed: () => _openForm(),
                      ),
                    ),
                  ]),
                ),
              // кому застосувати набір і порядок: вулику, таким самим вуликам, усій пасіці
              if (!widget.catalog && _canApplyToAll && (l == null || l.step >= 13))
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
                  child: LessonTarget(
                    lesson: l,
                    name: 'apply-scope',
                    radius: 16,
                    child: ApplyScopeSwitch(
                      value: _scope,
                      kind: kindOf(widget.element!.label),
                      onChanged: (v) => setState(() => _scope = v),
                    ),
                  ),
                ),
              Expanded(
                child: list == null
                    ? const Center(child: CircularProgressIndicator())
                    : _dragId != null
                        ? _dragList(list)
                        : _list(list),
              ),
              // у «Налаштуваннях» створення - кнопкою знизу
              if (widget.embedded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: PillButton(
                    text: tr.characteristicCreate,
                    bg: AppColors.accent,
                    width: double.infinity,
                    onPressed: () => _openForm(),
                  ),
                ),
              const SizedBox(height: 12),
            ]),
            if (!widget.embedded) const Positioned.fill(child: ScreenFrame()),
            if (_looseOpen && _dragId == null && list != null) _loosePanel(),
            if (l != null)
              Positioned.fill(child: LessonLayer(lesson: l, screen: 'params', bottomInset: _lift(context))),
            if (_dragId != null) _floating(),
          ]),
          ),
        ),
      ),
    );
  }

  /// Кроки уроку, на яких вікно «Без групи» відкрите: «візьми за ручку», «тягни», назва групи, «вимкни зайве».
  static bool _lessonLoose(int st) => (st >= 9 && st <= 11) || st == 14;

  void _toggleLoose() {
    final l = _lesson;
    setState(() => _looseOpen = _lesson != null ? true : !_looseOpen);
    // урок: торкнулись папки - «Візьми за ручку»
    if (l != null && _looseOpen) l.advance(8, 9);
  }

  /// Вікно «Без групи»: параметри, що ніде не лежать. Торкнись - вибір групи, ручка - перетягнути.
  Widget _loosePanel() {
    final byId = {for (final p in params ?? const <Parameter>[]) p.id: p};
    final ids = _folderIds('');
    // урок: параметр кроку - першим (вікно низьке, решта гортається)
    final first = _lesson == null ? null : (_lesson!.step == 14 ? _lesson!.data['param_id'] : _lessonVisit);
    final total = ids.length;
    // урок: у вікні лише параметр кроку (решта не потрібна, а гортання зсунуло б ціль із поля зору)
    if (first != null && ids.contains(first)) {
      ids
        ..clear()
        ..add(first);
    }
    final mq = MediaQuery.of(context);
    return ValueListenableBuilder<double>(
      valueListenable: lessonBubbleTop,
      builder: (context, top, _) {
        // урок: висота картки пасічника від низу
        final real = _lesson != null && top > 0 ? mq.size.height - mq.padding.bottom - top : 0.0;
        // урок: вікно - суцільне до низу екрана, картка пасічника лежить поверх нього
        // (запас знизу на її висоту), список з-під вікна не просвічує
        final under = _lesson == null ? 0.0 : (real > 0 ? real : _lift(context)) + 24;
        return Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Material(
            key: const ValueKey('loose-panel'),
            color: AppColors.popupBg,
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
              side: BorderSide(color: AppColors.create, width: 1.5),
            ),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: mq.size.height * 0.45 + under),
              child: Padding(
                padding: EdgeInsets.fromLTRB(12, 6, 12, 10 + under),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Icon(TablerIcons.folder, color: AppColors.create, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(tr.paramNoGroup,
                          style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                    Text('$total', style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
                    IconButton(
                      key: const ValueKey('loose-close'),
                      tooltip: tr.close,
                      icon: Icon(TablerIcons.x, color: AppColors.textMuted),
                      onPressed: _lesson != null ? null : () => setState(() => _looseOpen = false),
                    ),
                  ]),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      physics: _lesson == null ? null : const NeverScrollableScrollPhysics(),
                      children: [
                        // підказка гортається разом із рядками (вікно низьке); в уроці її немає - підказує картка
                        if (_lesson == null || ids.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(ids.isEmpty ? tr.looseEmpty : tr.looseHint,
                                style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                          ),
                        for (final id in ids)
                          if (byId[id] != null)
                            Padding(
                              key: ValueKey('loose/$id'),
                              padding: const EdgeInsets.only(bottom: 6),
                              child: ParamRow(
                                param: byId[id]!,
                                subtitle: _subtitle(byId[id]!),
                                locked: _lockedBase(byId[id]!),
                                switchable: !widget.catalog,
                                on: selected.contains(id),
                                handle: _handle(byId[id]!),
                                // торкнувся - дії (там і «Перенести в групу»); в уроці - лише ручка
                                onTap: () => _actions(byId[id]!),
                                onSwitch: (v) => _switch(byId[id]!, v),
                                lesson: _lesson,
                                switchTarget: id == _lesson?.data['param_id'] ? 'lesson-param-check' : null,
                              ),
                            ),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Параметр «у пальці» - над усім, трохи вище пальця.
  Widget _floating() {
    final stack = _stackKey.currentContext?.findRenderObject();
    final local = stack is RenderBox && stack.attached ? stack.globalToLocal(_dragAt) : _dragAt;
    final name = params?.where((p) => p.id == _dragId).firstOrNull?.name ?? '';
    final w = MediaQuery.sizeOf(context).width - 48;
    // над пальцем, не закриваючи папку під ним
    return Positioned(
      left: 24,
      top: math.max(0, local.dy - 100),
      width: w,
      child: IgnorePointer(
        child: Transform.rotate(
          angle: -0.03,
          child: Material(
            color: AppColors.create,
            elevation: 8,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(children: [
                const Icon(TablerIcons.grip_vertical, color: Color(0xFF2A1A05), size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFF2A1A05), fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  /// Під час тягнення: групи - папки (усі видно разом), розкрита - зі своїми
  /// параметрами й рискою, куди ляже; унизу «Нова група…».
  Widget _dragList(List<Parameter> all) {
    final byId = {for (final p in all) p.id: p};
    final name = byId[_dragId]?.name ?? '';
    final folders = <(String, String)>[
      for (final g in groups) (g.id, g.name),
      ('', tr.paramNoGroup),
    ];
    _rowKeys.clear();
    return ListView(
      controller: _dragScroll,
      physics: const NeverScrollableScrollPhysics(),
      cacheExtent: 4000,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
          child: Text(tr.paramDragTitle(name),
              style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.bold)),
        ),
        // урок: «Нова група…» - одразу під заголовком, щоб не лишалась під карткою
        if (_lesson != null)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: _folderTile('+', tr.groupNewDots, byId)),
        for (final (key, title) in folders)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: key == _openKey ? _openFolder(key, title, byId) : _folderTile(key, title, byId),
          ),
        if (_lesson == null) _folderTile('+', tr.groupNewDots, byId),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Text(tr.paramDropHint,
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
        ),
        if (_lesson != null) SizedBox(height: kLessonReserve + _lift(context)),
      ],
    );
  }

  GlobalKey _folderKey(String key) => _folderKeys.putIfAbsent(key, GlobalKey.new);

  Widget _lessonDrop(String key, Widget child) => _lesson != null && key == '+'
      ? LessonTarget(lesson: _lesson, name: 'drop-new', radius: 14, child: child)
      : child;

  /// Згорнута папка: значок, назва, скільки в ній; під пальцем - медова, з
  /// кружечком, що заповнюється, поки тримаєш (тоді розкривається).
  Widget _folderTile(String key, String title, Map<String, Parameter> byId) {
    final hot = _hoverKey == key;
    final count = key == '+' ? null : _folderIds(key).length;
    final icon = key == '+'
        ? TablerIcons.folder_plus
        : key.isEmpty
            ? TablerIcons.folder_off
            : TablerIcons.folder;
    return _lessonDrop(
      key,
      KeyedSubtree(
        key: ValueKey('drop-$key'),
        child: Container(
        key: _folderKey(key),
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: hot ? AppColors.create.withValues(alpha: 0.18) : AppColors.popupBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: hot ? AppColors.create : AppColors.darkBtn, width: hot ? 2.5 : 1.5),
        ),
        child: Row(children: [
          Icon(icon, color: hot ? AppColors.create : AppColors.textMuted, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Text(title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: hot ? AppColors.create : AppColors.text, fontSize: 15, fontWeight: FontWeight.bold)),
          ),
          if (hot && key != '+')
            TweenAnimationBuilder<double>(
              key: ValueKey('hold-$key'),
              tween: Tween(begin: 0, end: 1),
              duration: holdToOpen,
              builder: (_, v, _) => SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    value: v, strokeWidth: 3, color: AppColors.create, backgroundColor: AppColors.darkBtn),
              ),
            )
          else if (count != null)
            Text('$count', style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
        ]),
      ),
      ),
    );
  }

  /// Розкрита папка: її параметри й медова риска там, куди ляже.
  Widget _openFolder(String key, String title, Map<String, Parameter> byId) {
    final ids = _folderIds(key);
    Widget line() => Container(
          height: 4,
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(color: AppColors.create, borderRadius: BorderRadius.circular(2)),
        );
    return _lessonDrop(
      key,
      KeyedSubtree(
        key: ValueKey('drop-$key'),
        child: Container(
        key: _folderKey(key),
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        decoration: BoxDecoration(
          color: AppColors.popupBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.create, width: 2.5),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
            child: Row(children: [
              Icon(TablerIcons.folder_open, color: AppColors.create, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.create, fontSize: 15, fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
          for (var i = 0; i < ids.length; i++) ...[
            if (_insertAt == i) line(),
            Container(
              key: _rowKeys.putIfAbsent(ids[i], GlobalKey.new),
              constraints: const BoxConstraints(minHeight: 44),
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(color: AppColors.darkBtn, borderRadius: BorderRadius.circular(10)),
              child: Text(byId[ids[i]]?.name ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.text, fontSize: 14)),
            ),
          ],
          if (_insertAt >= ids.length) line(),
          if (ids.isEmpty)
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text(tr.groupEmpty, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            ),
        ]),
      ),
      ),
    );
  }

  /// Урок: картка на всіх кроках на одному рівні - як у формі параметра, над її
  /// кнопками. [safe] - шар лежить у SafeArea (системний відступ знизу вже є).
  static double _lift(BuildContext context, {bool safe = true}) =>
      ParamForm.lessonLift + (safe ? 0 : MediaQuery.paddingOf(context).bottom);

  /// Розділи-групи, «Без групи» і «＋ Група».
  Widget _list(List<Parameter> all) {
    final byId = {for (final p in all) p.id: p};
    final pinned = [for (final p in all) if (_pinned(p)) p];
    return ListView(
      key: _lesson?.key('list'),
      // урок: усі рядки одразу - ціль уроку існує, навіть коли нижче екрана
      cacheExtent: _lesson != null ? 4000 : null,
      // знизу запас: ободок останньої кнопки не обрізається
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: [
        if (all.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(tr.paramNoneYet,
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted)),
          ),
        // «Без групи» у списку немає - вона в папці в куті екрана
        for (final g in groups)
          _section(g.id, g.id == kGeneralGroupId ? tr.groupGeneral : g.name, g, [
            if (g.id == kGeneralGroupId) ...pinned,
            for (final id in g.ids)
              if (byId[id] != null && !_pinned(byId[id]!)) byId[id]!,
          ]),
        // урок: список іде під картку пасічника (без чорних смуг над і під нею),
        // у кінці - запас на висоту картки, щоб останні рядки виїжджали над неї
        if (_lesson != null)
          ValueListenableBuilder<double>(
            valueListenable: lessonBubbleTop,
            builder: (context, top, _) {
              final mq = MediaQuery.of(context);
              final real = top > 0 ? mq.size.height - mq.padding.bottom - top : 0.0;
              // +40: на малому екрані список ще можна підняти, щоб ціль не лишилась під вищою карткою
              return SizedBox(height: real > 0 ? real + 40 : kLessonReserve + _lift(context));
            },
          ),
      ],
    );
  }

  /// Розділ-гармошка: назва (▾ / ▸), у групи ✎ і 🗑; під нею рядки параметрів.
  Widget _section(String key, String title, ParamGroup? g, List<Parameter> members) {
    final open = !_collapsed.contains(key);
    final muted = TextStyle(color: AppColors.textMuted, fontSize: 13);
    return Container(
      key: ValueKey('param-section-$key'),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.popupBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.hive.withValues(alpha: g == null ? 0.18 : 0.4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: () => setState(() => open ? _collapsed.add(key) : _collapsed.remove(key)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 2, 2, 2),
                child: Row(children: [
                  Icon(open ? TablerIcons.chevron_down : TablerIcons.chevron_right,
                      color: AppColors.textMuted, size: 22),
                  const SizedBox(width: 6),
                  if (g?.id == kGeneralGroupId) ...[
                    Icon(TablerIcons.lock, color: AppColors.create, size: 18),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: g == null ? AppColors.textMuted : AppColors.text,
                            fontSize: 15,
                            fontWeight: FontWeight.bold)),
                  ),
                  if (!open) Padding(padding: const EdgeInsets.only(left: 6, right: 8), child: Text('${members.length}', style: muted)),
                  if (g != null && g.id != kGeneralGroupId) ...[
                    IconButton(
                      tooltip: tr.groupName,
                      icon: Icon(TablerIcons.pencil, color: AppColors.textMuted, size: 20),
                      onPressed: () => _renameGroup(g),
                    ),
                    IconButton(
                      tooltip: tr.groupDelete,
                      icon: Icon(TablerIcons.trash, color: AppColors.textMuted, size: 20),
                      onPressed: () => _deleteGroup(g),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        ),
        if (open && members.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Text(tr.groupEmpty, style: muted),
          ),
        if (open && members.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
            child: Column(children: [
              for (final p in members)
                Padding(
                  key: ValueKey('$key/${p.id}'),
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ParamRow(
                    param: p,
                    subtitle: _subtitle(p),
                    locked: _pinned(p),
                    switchable: !widget.catalog,
                    on: selected.contains(p.id),
                    handle: _handle(p),
                    onTap: () => _actions(p),
                    onSwitch: (v) => _switch(p, v),
                    lesson: _lesson,
                    switchTarget: p.id == _lesson?.data['param_id'] ? 'lesson-param-check' : null,
                  ),
                ),
            ]),
          ),
      ]),
    );
  }

  /// «кг» / «текст»; обов'язкові - « · завжди є».
  String _subtitle(Parameter p) {
    final u = p.unit?.trim() ?? '';
    var s = u.isNotEmpty ? u : DataTypes.label(p.dataType).toLowerCase();
    if (_lockedBase(p) || (widget.catalog && p.isBase)) s += tr.paramAlwaysSuffix;
    return s;
  }

  void _switch(Parameter p, bool v) {
    setState(() {
      // увімкнений стає останнім серед увімкнених
      if (v) {
        if (!selected.contains(p.id)) selected.add(p.id);
      } else {
        selected.remove(p.id);
      }
    });
    // урок: зайвий параметр вимкнено
    if (!v && p.id == _lesson?.data['param_id']) _lesson?.advance(14, 15);
  }
}

/// Рядок параметра: кружечок типу, назва й підпис, праворуч перемикач (є в
/// картці чи ні) або замочок (обов'язковий). Тап - вікно дій.
class ParamRow extends StatelessWidget {
  final Parameter param;
  final String subtitle;
  final bool locked;
  final bool switchable;
  final bool on;

  /// Ручка ⋮⋮ ліворуч (перетягнути в іншу групу чи на інше місце).
  final Widget? handle;
  final VoidCallback onTap;
  final ValueChanged<bool> onSwitch;
  final LessonController? lesson;
  final String? switchTarget;
  final String? rowTarget;
  const ParamRow({
    super.key,
    required this.param,
    required this.subtitle,
    required this.locked,
    required this.switchable,
    required this.on,
    required this.onTap,
    required this.onSwitch,
    this.handle,
    this.lesson,
    this.switchTarget,
    this.rowTarget,
  });

  @override
  Widget build(BuildContext context) {
    Widget row = Material(
      color: AppColors.darkBtn,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: EdgeInsets.fromLTRB(handle != null ? 0 : 10, 6, 6, 6),
          child: Row(children: [
            ?handle,
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.typeBtn, shape: BoxShape.circle),
              child: DataTypePicker.glyph(param.dataType, AppColors.text),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // великий шрифт: стандартна назва («Кількість вуличок з бджолами») - цілком,
                // у три рядки; ще довша своя - повна утриманням
                Tooltip(
                  message: param.name,
                  child: Text(param.name,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.text, fontSize: 14.5, fontWeight: FontWeight.bold, height: 1.15)),
                ),
                Text(subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12, height: 1.15)),
              ]),
            ),
            const SizedBox(width: 6),
            if (locked)
              const LockMark()
            else if (switchable)
              LessonTarget(
                lesson: switchTarget == null ? null : lesson,
                name: switchTarget ?? '',
                radius: 16,
                child: Semantics(
                  label: tr.paramShowInCard(param.name),
                  child: Switch(value: on, onChanged: onSwitch),
                ),
              ),
          ]),
        ),
      ),
    );
    if (rowTarget != null) {
      row = LessonTarget(lesson: lesson, name: rowTarget!, radius: 12, child: row);
    }
    return row;
  }
}

/// Що повернула форма параметра.
typedef ParamFormResult = ({String action, String name, String unit, String type, List<String> options});

/// Форма «Новий параметр» / «Редагувати параметр» на весь екран (як форма
/// огляду): угорі назва й хрестик, посередині назва, тип плитками (без
/// «Кольору» - він лише в мітки матки), одиниця - лише для чисел, варіанти -
/// для «Списку»; «Скасувати / Зберегти» прикріплені до низу, картка уроку
/// над ними.
class ParamForm extends StatefulWidget {
  final Parameter? param;
  final String? presetName;
  final String? presetUnit;
  final String? presetType;
  final bool typeLocked;

  /// «Видалити параметр» у формі (поза каталогом - там видаляють у вікні дій).
  final bool canDelete;
  final LessonController? lesson;
  const ParamForm({
    super.key,
    this.param,
    this.presetName,
    this.presetUnit,
    this.presetType,
    this.typeLocked = false,
    this.canDelete = true,
    this.lesson,
  });

  /// Висота прикріплених кнопок (картка уроку - над ними).
  static const actionsHeight = 64.0;

  /// На скільки підняти картку уроку над звичайним місцем, щоб вона стояла
  /// над кнопками форми (і так само на всіх кроках уроку).
  static const lessonLift = actionsHeight + 8 - kToggleLessonBottom;

  @override
  State<ParamForm> createState() => _ParamFormState();
}

class _ParamFormState extends State<ParamForm> with WidgetsBindingObserver {
  late final _name = TextEditingController(text: widget.param?.name ?? widget.presetName ?? '');

  /// Урок: назву вписано й поле покинули («Готово» на клавіатурі чи дотик деінде) -
  /// етап «тип даних» (кнопки «Далі» в цьому кроці немає).
  late final FocusNode _nameFocus = FocusNode()
    ..addListener(() {
      if (!_nameFocus.hasFocus) _lessonNameDone();
    });

  /// Урок: одиниці вписано й поле покинули - етап «Не забудь зберегти».
  late final FocusNode _unitFocus = FocusNode()
    ..addListener(() {
      if (!_unitFocus.hasFocus) _lessonUnitDone();
    });

  /// Урок: вписано саме те, що каже репліка (без різниці великих і малих літер).
  bool get _nameOk => _lesson == null
      ? _name.text.trim().isNotEmpty
      : _name.text.trim().toLowerCase() == tr.lessonFramesParam.toLowerCase();
  bool get _unitOk => _lesson == null
      ? _unit.text.trim().isNotEmpty
      : _unit.text.trim().toLowerCase() == tr.lp5unitB.toLowerCase();

  /// Урок: вписано не те - підказка червоним над полем, на місці підпису (під полем її закрила б картка).
  String? _nameHint;
  String? _unitHint;

  void _lessonUnitDone() {
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    final l = _lesson;
    if (l == null || l.step != 5) return;
    if (_unit.text.trim().isNotEmpty && !_unitOk) {
      setState(() => _unitHint = tr.lessonEnterIt(tr.lp5unitB));
      return;
    }
    if (_nameOk && _type == DataTypes.int_ && _unitOk) l.go(6);
  }

  void _lessonNameDone() {
    // форму закривають («Скасувати», «Назад») - поле теж втрачає фокус: не крок уперед
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    final l = _lesson;
    if (l == null) return;
    if (_name.text.trim().isNotEmpty && !_nameOk) {
      setState(() => _nameHint = tr.lessonEnterIt(tr.lessonFramesParam));
      return;
    }
    if (_nameOk) l.advance(4, 5);
  }
  late final _unit = TextEditingController(text: widget.param?.unit ?? widget.presetUnit ?? '');
  final _option = TextEditingController();
  /// Урок «Групи показників»: тип нового параметра обирають самі (крок 5 каже,
  /// що назва й тип обов'язкові) - спершу жоден не обрано.
  late String _type = widget.param?.dataType ?? widget.presetType ?? (widget.lesson != null ? '' : DataTypes.text);
  late List<String> _options = [...?widget.param?.options];
  String? _error;
  bool _nameError = false;
  bool _optionsError = false;

  bool get _isEdit => widget.param != null;
  bool get _isBase => widget.param?.isBase ?? false;
  LessonController? get _lesson => widget.lesson;
  int _nudges = 0;

  @override
  void initState() {
    super.initState();
    _nudges = widget.lesson?.nudges ?? 0;
    widget.lesson?.addListener(_onLesson);
    final l = widget.lesson;
    if (l != null) {
      l.addBackHandler(_lessonBackTo);
      _prevWithin = l.backWithinStep;
      l.backWithinStep = _lessonBackWithin;
    }
    WidgetsBinding.instance.addObserver(this);
  }

  bool Function()? _prevWithin;

  /// Урок, «Назад» на кроці 5 після вибору типу: знімається вибір (і одиниця) -
  /// знову «Обери «Ціле число»», крок той самий.
  bool _lessonBackWithin() {
    final l = widget.lesson;
    if (l != null && l.step == 5 && _type.isNotEmpty && mounted) {
      setState(() {
        _type = '';
        _unit.clear();
        _unitHint = null;
      });
      _unitFocus.unfocus();
      l.data['ptype'] = '';
      l.refresh();
      return true;
    }
    return _prevWithin?.call() ?? false;
  }

  /// Урок, «Назад» на крок [to]: скасовується дія цього кроку - назва (4), одиниця (5).
  bool _lessonBackTo(int to) {
    final l = widget.lesson;
    if (l == null || !mounted) return false;
    if (to == 4) {
      setState(() {
        _name.clear();
        _type = '';
        _unit.clear();
        _nameHint = null;
        _unitHint = null;
      });
      l.data['ptype'] = '';
      l.data['pname'] = '';
      return true;
    }
    if (to == 5) {
      setState(() {
        _unit.clear();
        _unitHint = null;
      });
      return true;
    }
    return false;
  }

  /// Урок: клавіатуру закрили (кнопка «назад», «Готово» голосового вводу), а поле
  /// лишилося в фокусі - це теж кінець введення: крок іде далі.
  bool _keyboardSeen = false;

  @override
  void didChangeMetrics() {
    if (_lesson == null || !mounted) return;
    final view = View.maybeOf(context);
    if (view == null) return;
    // клавіатура ще відкривається (перші кадри з нульовим відступом) - це не «закрили»:
    // інакше фокус знімається одразу після дотику, і назву не вписати
    if (view.viewInsets.bottom > 0) {
      _keyboardSeen = true;
      return;
    }
    if (!_keyboardSeen) return;
    _keyboardSeen = false;
    if (_nameFocus.hasFocus) {
      _nameFocus.unfocus();
    } else if (_unitFocus.hasFocus) {
      _unitFocus.unfocus();
    }
  }

  /// «Назад» з «Не забудь зберегти» (6) на «Створи свій параметр» (5) скасовує останню дію -
  /// обраний тип: інакше на кроці 5 уже нічого робити.
  void _onLesson() {
    final l = widget.lesson!;

    // «Далі» на кроці «назва», а назви ще немає - форма каже, чого бракує
    if (l.nudges != _nudges) {
      _nudges = l.nudges;
      if (mounted && _name.text.trim().isEmpty) {
        setState(() {
          _nameError = true;
          _error = tr.paramNeedName;
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final l = widget.lesson;
    if (l != null) {
      l.removeListener(_onLesson);
      l.removeBackHandler(_lessonBackTo);
      if (l.backWithinStep == _lessonBackWithin) l.backWithinStep = _prevWithin;
    }
    _name.dispose();
    _nameFocus.dispose();
    _unitFocus.dispose();
    _unit.dispose();
    _option.dispose();
    super.dispose();
  }

  void _close([String? action]) => Navigator.pop<ParamFormResult>(context, (
        action: action ?? 'cancel',
        name: _name.text.trim(),
        unit: _isNumber || (widget.param?.unit ?? '').isNotEmpty ? _unit.text.trim() : '',
        type: _type,
        options: _options,
      ));

  bool get _isNumber => _type == DataTypes.int_ || _type == DataTypes.float_;

  /// Урок, два етапи: 4 - назва (далі - «Готово» на клавіатурі чи тип даних), 5 - тип даних, 6 - «Не забудь зберегти».
  /// Назву стерли - знову етап назви; тип обрано (і назва є) - етап «зберегти».
  void _lessonFilled() {
    final l = _lesson;
    if (l == null) return;
    // урок: лише точна назва «Кількість рамок з медом», тип «Ціле число» й одиниця «шт»
    final nameOk = _nameOk;
    l.data['pname'] = _name.text.trim();
    // вписано саме назву з репліки (набрано чи надиктовано) - одразу далі
    if (l.step == 4 && nameOk) {
      _nameFocus.unfocus();
      _lessonNameDone();
    }
    // етап 5 - спершу тип («Ціле число»), потім одиниці («шт»); картка читає ptype
    final typeBefore = l.data['ptype'] ?? '';
    l.data['ptype'] = _type;
    final unitOk = _unitOk;
    // вписано саме «шт» - одразу далі (як і з назвою)
    if (l.step == 5 && nameOk && _type == DataTypes.int_ && unitOk && _unitFocus.hasFocus) {
      _unitFocus.unfocus();
      _lessonUnitDone();
      return;
    }
    if (!nameOk) {
      l.advance(5, 4);
      l.advance(6, 4);
    } else if (_type != DataTypes.int_ || !unitOk) {
      l.advance(6, 5);
      if (typeBefore != _type) l.nudge(); // та сама 5: перемалювати картку (тип → одиниці)
    } else if (!_unitFocus.hasFocus) {
      // тип обрали знову, а одиниці вже вписано («Назад» з «зберегти») - одразу далі
      l.advance(5, 6);
    }
    // одиниці вписано - далі «Готово» на клавіатурі чи дотик повз поле ([_lessonUnitDone])
  }

  void _save() {
    if (_name.text.trim().isEmpty) {
      setState(() {
        _nameError = true;
        _error = tr.paramNeedName;
      });
      return;
    }
    if (_type.isEmpty) {
      setState(() => _error = tr.paramNeedType);
      return;
    }
    if (_type == DataTypes.choice) {
      // недописаний варіант у полі — теж додаємо
      final pending = _option.text.trim();
      if (pending.isNotEmpty && !_options.any((o) => o.toLowerCase() == pending.toLowerCase())) {
        _options = [..._options, pending];
        _option.clear();
      }
      if (_options.length < 2) {
        setState(() {
          _optionsError = true;
          _error = tr.paramNeedTwoOptions;
        });
        return;
      }
    }
    _close('save');
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: AppColors.textMuted, fontSize: 13);
    final l = _lesson;
    // «Колір» новим не створюють; наявний параметр-колір лишається своїм типом
    final types = [
      for (final t in DataTypes.keys)
        if (t != DataTypes.color || widget.param?.dataType == DataTypes.color) t
    ];
    final showUnit = _isNumber || (widget.param?.unit ?? '').isNotEmpty;
    final fields = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      // урок, вписано не те: підказка червоним на місці підпису - над полем, тож її видно
      // разом із полем (під полем її закрила б картка пасічника)
      _nameHint != null ? _FieldHint(_nameHint!) : Text(tr.name, style: muted),
      const SizedBox(height: 4),
      LessonTarget(
        lesson: l,
        name: 'form-name',
        radius: 14,
        child: TextField(
        controller: _name,
        focusNode: _nameFocus,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _lessonNameDone(),
        // урок: дотик повз поле ховає клавіатуру - і далі, до типу даних
        onTapOutside: l == null ? null : (_) => _nameFocus.unfocus(),
        // в уроці клавіатура закрила б пасічника - поле відкривають самі
        autofocus: !_isEdit && l == null,
        readOnly: _isBase,
        textCapitalization: TextCapitalization.sentences,
        style: TextStyle(color: _isBase ? AppColors.textMuted : AppColors.text),
        decoration: InputDecoration(
            enabledBorder: _nameError ? redFieldBorder() : null,
            focusedBorder: _nameError ? redFieldBorder() : null),
        onChanged: (v) {
          if (_nameError || _nameHint != null) {
            setState(() {
              _nameError = false;
              _error = null;
              _nameHint = null;
            });
          }
          _lessonFilled();
        },
      )),

      if (_isBase)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(tr.paramBaseNameLocked, style: muted),
        ),
      const SizedBox(height: 14),
      Text(tr.dataType, style: muted),
      const SizedBox(height: 6),
      LessonTarget(
        lesson: l,
        name: 'form-type',
        radius: 14,
        child: DataTypePicker(
        value: _type,
        types: types,
        // урок: обводимо саме «Ціле число» (кількість рамок - ціле число)
        decorate: l == null
            ? null
            : (t, tile) => t == DataTypes.int_
                ? LessonTarget(lesson: l, name: 'form-type-int', radius: 14, child: tile)
                : tile,
        // тип змінюється, поки немає записів
        onChanged: widget.typeLocked
            ? null
            : (t) {
                setState(() {
                  _type = t;
                  _error = null;
                });
                _lessonFilled();
              },
      )),
      // «Список»: які варіанти обиратимуть під час огляду
      if (_type == DataTypes.choice) ...[
        const SizedBox(height: 14),
        Text(tr.listOptions, style: muted),
        const SizedBox(height: 6),
        OptionsEditor(
          options: _options,
          controller: _option,
          error: _optionsError,
          onChanged: (o) => setState(() {
            _options = o;
            _error = null;
            _optionsError = false;
          }),
        ),
      ],
      if (showUnit) ...[
        const SizedBox(height: 14),
        _unitHint != null ? _FieldHint(_unitHint!) : Text(tr.unit, style: muted),
        const SizedBox(height: 4),
        LessonTarget(
          lesson: l,
          name: 'form-unit',
          radius: 14,
          child: TextField(
            controller: _unit,
            focusNode: _unitFocus,
            textInputAction: TextInputAction.done,
            style: TextStyle(color: AppColors.text),
            onChanged: (_) {
              if (_unitHint != null) setState(() => _unitHint = null);
              _lessonFilled();
            },
            onSubmitted: (_) => _lessonUnitDone(),
            onTapOutside: l == null ? null : (_) => _unitFocus.unfocus(),
          ),
        ),

      ],
      const SizedBox(height: 10),
      Text(
        _isBase
            ? tr.paramBaseTypeLocked
            : widget.typeLocked
                ? tr.paramTypeLocked
                : tr.paramTypeFree,
        style: TextStyle(color: AppColors.textMuted, fontSize: 12),
      ),
      if (_isEdit && !_isBase) ...[
        const SizedBox(height: 14),
        PillButton(
          text: tr.paramMoveHistoryDots,
          bg: AppColors.neutralBtn,
          fg: AppColors.text,
          width: double.infinity,
          onPressed: () => _close('port'),
        ),
        if (widget.canDelete) ...[
          const SizedBox(height: 8),
          PillButton(
            text: tr.paramDelete,
            bg: AppColors.danger,
            width: double.infinity,
            onPressed: () => _close('delete'),
          ),
        ],
      ],
    ]);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final form = Material(
      key: const ValueKey('param-form'),
      color: AppColors.panel,
      child: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 6),
            child: Row(children: [
              Expanded(
                child: Text(_isEdit ? tr.paramEdit : tr.paramNew,
                    maxLines: 2,
                    style: TextStyle(color: AppColors.text, fontSize: 20, fontWeight: FontWeight.bold)),
              ),
              CircleIconButton(
                icon: 'close',
                bg: AppColors.roundBtn,
                iconColor: AppColors.text,
                size: 40,
                tooltip: tr.close,
                onPressed: () => _close(),
              ),
            ]),
          ),
          Expanded(
            child: ValueListenableBuilder<double>(
              valueListenable: lessonBubbleTop,
              // урок: вміст прокручується з-під картки пасічника (з клавіатурою - картка
              // над нею, а кнопки форми під клавіатурою: запас не потрібен)
              builder: (context, top, child) => Padding(
                // урок із клавіатурою: прокрутка закінчується над карткою пасічника (вона над
                // клавіатурою) - поле, в яке пишуть, прокручується над неї, а не під неї
                padding: EdgeInsets.only(
                    bottom: l != null && keyboard && top > 0
                        ? math.max(0.0, MediaQuery.sizeOf(context).height - ParamForm.actionsHeight - 16 - top + 8)
                        : 0),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      16 +
                          (l != null && top > 0 && !keyboard
                              ? math.max(0.0, MediaQuery.sizeOf(context).height - top - ParamForm.actionsHeight)
                              : 0)),
                  child: child,
                ),
              ),
              child: fields,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.danger, fontSize: 13)),
                ),
              Row(children: [
                Expanded(
                  child: LessonTarget(
                    lesson: l,
                    name: 'form-cancel',
                    radius: 14,
                    child: PillButton(
                        text: tr.cancel,
                        bg: AppColors.neutralBtn,
                        fg: AppColors.text,
                        onPressed: () => _close()),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: LessonTarget(
                    lesson: l,
                    name: 'form-save',
                    radius: 14,
                    child: PillButton(text: tr.save, bg: AppColors.accent, onPressed: _save),
                  ),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
    if (l == null) return form;
    // урок: картка пасічника внизу, над кнопками форми; з клавіатурою - одразу над нею
    // (поле вгорі форми видно, кнопки - під клавіатурою)
    return Stack(children: [
      Positioned.fill(child: form),
      Positioned.fill(
        child: LessonLayer(
          lesson: l,
          screen: 'param-form',
          bottomInset: ParamForm.lessonLift + MediaQuery.paddingOf(context).bottom,
        ),
      ),
    ]);
  }
}

/// Перемикач на три положення: кому застосувати набір і порядок параметрів -
/// цьому вулику (типово), таким самим вуликам (того самого класу) чи всій пасіці.
/// На великому шрифті, коли написи не вміщуються в третину, - кнопки в два ряди.
class ApplyScopeSwitch extends StatelessWidget {
  final ApplyScope value;

  /// Клас вулика («Вулик», «Лежак»…) - для напису середнього положення.
  final String kind;
  final ValueChanged<ApplyScope> onChanged;
  const ApplyScopeSwitch({super.key, required this.value, required this.kind, required this.onChanged});

  static const _h = 48.0;
  static const _style = TextStyle(fontSize: 13, fontWeight: FontWeight.bold);

  @override
  Widget build(BuildContext context) {
    final labels = {
      ApplyScope.hive: tr.scopeHive,
      ApplyScope.kind: kind.isEmpty ? tr.scopeSame : tr.scopeKind(kind),
      ApplyScope.apiary: tr.scopeApiary,
    };
    final i = ApplyScope.values.indexOf(value);
    Widget label(ApplyScope s) => Text(labels[s]!,
        textAlign: TextAlign.center,
        style: _style.copyWith(
            color: s == value ? Colors.white : AppColors.text,
            fontWeight: s == value ? FontWeight.bold : FontWeight.w500));
    Widget tap(ApplyScope s, Widget child) => Semantics(
          button: true,
          selected: s == value,
          label: labels[s],
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onChanged(s), child: child),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 4),
        child: Text(tr.applyTo, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
      ),
      LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - 8) / 3;
        // напис - в один рядок у своїй третині; ні - кнопки в два ряди
        final fits = labels.values.every((t) => textWidthOf(context, t, _style) + 8 <= w);
        if (!fits) {
          final half = (box.maxWidth - 6) / 2;
          return Wrap(spacing: 6, runSpacing: 6, children: [
            for (final s in ApplyScope.values)
              SizedBox(
                width: textWidthOf(context, labels[s]!, _style) + 24 <= half ? half : box.maxWidth,
                child: tap(
                  s,
                  Container(
                    constraints: const BoxConstraints(minHeight: _h),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: s == value ? AppColors.accent : AppColors.darkBtn,
                      borderRadius: BorderRadius.circular(PillButton.kRadius),
                    ),
                    child: label(s),
                  ),
                ),
              ),
          ]);
        }
        return Container(
          height: _h + 8,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.darkBtn,
            borderRadius: BorderRadius.circular(PillButton.kRadius + 4),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
          child: LayoutBuilder(builder: (context, inner) {
            final sw = inner.maxWidth / 3;
            return Stack(children: [
              // медовий повзунок під обраним положенням
              AnimatedPositioned(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                left: sw * i,
                top: 0,
                width: sw,
                height: _h,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(PillButton.kRadius),
                  ),
                ),
              ),
              Row(children: [
                for (final s in ApplyScope.values)
                  Expanded(
                    child: tap(
                      s,
                      SizedBox(
                        height: _h,
                        child: Center(
                          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: label(s)),
                        ),
                      ),
                    ),
                  ),
              ]),
            ]);
          }),
        );
      }),
    ]);
  }
}


/// Підказка уроку червоним над полем (на місці підпису): вписано не те, що просить пасічник.
class _FieldHint extends StatelessWidget {
  final String text;
  const _FieldHint(this.text);

  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(color: AppColors.danger, fontSize: 13, fontWeight: FontWeight.w600));
}


/// Забирає дотик одразу на ручці ⋮⋮: список не гортається, рядок не
/// відкривається - палець тягне параметр.
class _EagerGrab extends OneSequenceGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    startTrackingPointer(event.pointer, event.transform);
    resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerUpEvent || event is PointerCancelEvent) stopTrackingPointer(event.pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'eager grab';
}


/// Папка «Без групи» в куті екрана: число параметрів без групи; тап - вікно з ними.
class _LooseButton extends StatelessWidget {
  final int count;
  final bool open;
  final VoidCallback onTap;
  const _LooseButton({required this.count, required this.open, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${tr.looseTip}: $count',
      child: InkWell(
        key: const ValueKey('loose-folder'),
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: open ? AppColors.create.withValues(alpha: 0.2) : null,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.create, width: 1.5),
              ),
              child: Icon(open ? TablerIcons.folder_open : TablerIcons.folder, color: AppColors.create, size: 22),
            ),
            if (count > 0)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: AppColors.danger, borderRadius: BorderRadius.circular(10)),
                  child: Text('$count',
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
