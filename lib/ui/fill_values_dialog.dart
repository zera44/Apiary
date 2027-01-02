import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../logic/stock_format.dart';
import 'common.dart';
import 'date_picker.dart';
import 'guide_bubble.dart';
import 'whole_words.dart';
import 'icons.dart';
import 'keyboard_dialog.dart' show kLessonTypingPause;
import 'pick_sheet.dart';
import 'theme.dart';
import 'thousands_input.dart';
import 'type_picker.dart' show DataTypePicker;
import '../l10n/l10n.dart';

/// Форма "Заповнити": поле на кожен прив'язаний параметр. Тип даних
/// обмежує ввід (ціле / дробове), для "Дата" — календар, для "Колір" —
/// фіксовані зразки. Повертає {parameter_id: нове значення} лише для
/// змінених полів (порожній рядок — значення прибрали), або null, якщо
/// скасовано.
///
/// [onNext] — «Зберегти й далі» БЕЗ закриття вікна: викликач зберігає
/// результат і повертає дані наступного вулика (вікно лише міняє вміст)
/// або null — тоді вікно закривається (результат уже збережено).
Future<FillResult?> showFillValuesDialog(
  BuildContext context, {
  required List<Parameter> params,
  required Map<String, String?> latest,
  bool offerNext = false,
  List<StockItem> stock = const [],
  String? title,
  Future<FillPage?> Function(FillResult result)? onNext,
  FillLesson? lesson,
  String? subtitle,
  VoidCallback? onHistory,
  List<(String, String)> infoRows = const [],
  bool withNote = false,
  List<ParamGroup> groups = const [],
}) {
  Widget host() => _FillHost(
        groups: groups,
        first: FillPage(params: params, latest: latest, stock: stock, title: title),
        offerNext: lesson == null && offerNext,
        onNext: onNext,
        lesson: lesson,
        subtitle: subtitle ?? tr.fillParams,
        onHistory: onHistory,
        infoRows: infoRows,
        withNote: withNote && lesson == null,
      );
  // урок: пасічник на карті зникає, а в формі з'являється на тому ж місці -
  // без анімації, щоб він не блимав
  if (lesson != null) {
    return showGeneralDialog<FillResult>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      barrierLabel: '',
      transitionDuration: Duration.zero,
      pageBuilder: (_, __, ___) =>
          Material(type: MaterialType.transparency, child: SafeArea(child: host())),
    );
  }
  // форма огляду - на весь екран, як картка вулика
  return showGeneralDialog<FillResult>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black54,
    barrierLabel: '',
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (_, __, ___) => host(),
  );
}

/// Урок «Базові поняття» у формі огляду: які комірки заповнити і чим.
/// Висота прикріплених кнопок форми огляду (хмарка уроку - над ними).
const kFillActionsHeight = 74.0;

class FillLesson {
  /// «Дата останнього обходу» — обрати сьогоднішню (є і в справжній формі).
  final String dateParamId;
  final String colorParamId;

  /// «Кількість вуличок з бджолами» (обов'язкова характеристика вулика).
  final String? beeFramesParamId;

  /// «Назад» після «Зберегти»: форма знову відкрита з уже заповненим (на кроці «Зберегти»).
  final Map<String, String>? draft;
  const FillLesson({
    required this.dateParamId,
    required this.colorParamId,
    this.beeFramesParamId,
    this.draft,
  });
}

/// Вміст форми для одного вулика (для «Зберегти й далі» — наступного).
class FillPage {
  final String? title;
  final List<Parameter> params;
  final Map<String, String?> latest;
  final List<StockItem> stock;

  /// Обхід: що сталося з попереднім вуликом («… збережено») - рядком над полями.
  final String? notice;

  /// «Відмінити» біля [notice]: скасувати збереження попереднього вулика й
  /// повернутися до нього (дані для форми) або null - лишитись тут.
  final Future<FillPage?> Function()? onUndo;
  const FillPage(
      {required this.params,
      required this.latest,
      this.stock = const [],
      this.title,
      this.notice,
      this.onUndo});
}

/// Тримає поточну сторінку: на «Зберегти й далі» підміняє вміст тієї самої
/// форми даними наступного вулика (нове вікно не відкривається).
class _FillHost extends StatefulWidget {
  final FillPage first;
  final bool offerNext;
  final Future<FillPage?> Function(FillResult result)? onNext;
  final FillLesson? lesson;
  final String? subtitle;
  final VoidCallback? onHistory;
  final List<(String, String)> infoRows;
  final bool withNote;
  final List<ParamGroup> groups;
  const _FillHost(
      {this.groups = const [],
      this.infoRows = const [],
      this.withNote = false,
      required this.first,
      required this.offerNext,
      this.onNext,
      this.lesson,
      this.subtitle,
      this.onHistory});
  @override
  State<_FillHost> createState() => _FillHostState();
}

class _FillHostState extends State<_FillHost> {
  late FillPage _page = widget.first;
  int _n = 0;

  @override
  Widget build(BuildContext context) {
    final onNext = widget.onNext;
    return _FillDialog(
      key: ValueKey(_n), // новий вулик — нові поля
      title: _page.title,
      params: _page.params,
      latest: _page.latest,
      offerNext: widget.offerNext,
      lesson: widget.lesson,
      subtitle: widget.subtitle,
      onHistory: widget.onHistory,
      infoRows: widget.infoRows,
      withNote: widget.withNote,
      groups: widget.groups,
      stock: [for (final it in _page.stock) if ((it.quantity ?? 0) > 0) it],
      notice: _page.notice,
      onUndo: _page.onUndo == null
          ? null
          : () async {
              final back = await _page.onUndo!();
              if (!mounted || back == null) return;
              setState(() {
                _page = back;
                _n++;
              });
            },
      onNext: onNext == null
          ? null
          : (result) async {
              final next = await onNext(result);
              if (!mounted) return;
              if (next == null) {
                Navigator.pop(context);
              } else {
                setState(() {
                  _page = next;
                  _n++;
                });
              }
            },
    );
  }
}

/// Чим закінчили огляд вулика в обході: записати зміни, «змін немає» (лише
/// дата огляду) чи пропустити (нічого не записувати, вулик лишається на потім).
enum FillAction { save, noChange, skip }

/// Результат форми: змінені значення й чи далі наступний вулик (обхід
/// ланцюжком: будь-яка з трьох кнопок відкриває наступний).
class FillResult {
  final Map<String, String> values;
  final bool next;
  final FillAction action;

  /// Підгодівля зі складу: що й скільки списати (або null).
  final ({String itemId, double amount})? feed;

  /// Нотатка до огляду (стане нотаткою вулика з міткою «Огляд») або null.
  final String? note;
  const FillResult(this.values,
      {this.next = false, this.feed, this.action = FillAction.save, this.note});
}

class _FillDialog extends StatefulWidget {
  final String? title;
  final List<Parameter> params;
  final Map<String, String?> latest;
  final bool offerNext;
  final List<StockItem> stock;
  final Future<void> Function(FillResult result)? onNext;
  final FillLesson? lesson;
  final String? subtitle;
  final VoidCallback? onHistory;

  /// Рядки лише для перегляду (назва, значення) - над полями.
  final List<(String, String)> infoRows;

  /// Поле «Нотатка» під таблицею (огляд одного вулика).
  final bool withNote;
  final List<ParamGroup> groups;
  final String? notice;
  final Future<void> Function()? onUndo;
  const _FillDialog(
      {super.key,
      this.notice,
      this.onUndo,
      this.groups = const [],
      this.infoRows = const [],
      this.withNote = false,
      this.lesson,
      this.subtitle,
      this.onHistory,
      this.title,
      required this.params,
      required this.latest,
      this.offerNext = false,
      this.stock = const [],
      this.onNext});
  @override
  State<_FillDialog> createState() => _FillDialogState();
}

class _FillDialogState extends State<_FillDialog> {
  final Map<String, TextEditingController> _text = {};
  final Map<String, String> _picked = {}; // для дати й кольору
  // ВИПРАВЛЕНО: фільтр вводу пропускав "напівготові" значення типу "-"
  // чи "," — без цієї перевірки вони зберігались в історію як нібито
  // числове значення.
  String? _error;

  // цілі параметри — кількості й дні: від'ємними не бувають
  static final _intFilter = WholeValueFormatter(RegExp(r'^\d*$'));
  static final _floatFilter = WholeValueFormatter(RegExp(r'^-?\d*[.,]?\d*$'));

  @override
  void initState() {
    super.initState();
    for (final p in widget.params) {
      final cur = widget.latest[p.id] ?? '';
      if (const {DataTypes.date, DataTypes.color, DataTypes.bool_, DataTypes.choice}
          .contains(p.dataType)) {
        _picked[p.id] = cur;
      } else {
        _text[p.id] = TextEditingController(text: cur);
      }
    }
    // огляд: дата огляду - одразу «Сьогодні» (змінити - тапом)
    if (widget.offerNext || widget.lesson != null) {
      for (final p in widget.params) {
        if (p.dataType == DataTypes.date && p.baseKey == 'visit_start') {
          _picked[p.id] = formatDdMmYyyy(DateTime.now());
        }
      }
    }
    final draft = widget.lesson?.draft;
    if (draft != null) {
      for (final e in draft.entries) {
        final t = _text[e.key];
        if (t != null) {
          t.text = e.value;
        } else {
          _picked[e.key] = e.value;
        }
      }
      final frames = widget.lesson!.beeFramesParamId;
      _passed.addAll([0, if (frames != null && _text[frames] != null) 1]);
      _step = 5;
    }
    if (widget.lesson != null) {
      lessonBubbleTop.addListener(_scrollLitAbove);
      _scrollLitAbove();
    }
  }

  @override
  void dispose() {
    _typed?.cancel();
    lessonBubbleTop.removeListener(_scrollLitAbove);
    for (final c in _text.values) {
      c.dispose();
    }
    _feedAmount.dispose();
    _note.dispose();
    super.dispose();
  }

  String? _feedItem;
  final _feedAmount = TextEditingController();
  final _note = TextEditingController();

  String? get _noteText {
    if (!widget.withNote) return null;
    final t = _note.text.trim();
    return t.isEmpty ? null : t;
  }

  bool _saving = false;

  // ---- урок «Базові поняття»: два кроки в самій формі ----
  // 0 - мітка матки; 1 - вулички «−»/«+»; 5 - «Зберегти огляд» (короткі
  // хмарки: на найбільшому шрифті форма лишається видимою)
  int _step = 0;

  /// Пройдені кроки форми: «Назад» повертає рівно на один.
  final List<int> _passed = [];

  void _formGo(int to) {
    _passed.add(_step);
    setState(() => _step = to);
  }

  /// «Назад» у формі: скасувати дію попереднього кроку (вулички чи мітку матки);
  /// на першому кроці - закрити форму без збереження.
  void _formBack() {
    if (_saving) return;
    _typed?.cancel();
    if (_passed.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final to = _passed.removeLast();
    setState(() {
      if (to == 1) _text[_lesson?.beeFramesParamId]?.clear();
      if (to == 0) _picked[_lesson!.colorParamId] = '';
      _step = to;
    });
    _scrollLitAbove();
  }

  /// Число вписують з клавіатури: крок іде далі, коли дописали («Готово» чи пауза), а не
  /// після першої цифри; клавіатура ховається - «Зберегти» видно.
  Timer? _typed;
  void _lessonTyped() {
    if (_lesson == null) return;
    _typed?.cancel();
    _typed = Timer(kLessonTypingPause, () {
      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
      _lessonCheck();
    });
  }

  FillLesson? get _lesson => widget.lesson;

  bool _ring(int step) => _lesson != null && _step == step;

  /// Кроки 0 і 1 ідуть далі самі: позначили матку - вулички, вказали вулички -
  /// «Зберегти огляд».
  void _lessonCheck() {
    final l = _lesson;
    if (l == null || _step > 1) return;
    final queenDone = (_picked[l.colorParamId] ?? '').isNotEmpty;
    final framesId = l.beeFramesParamId;
    // вулички рахуються, лише якщо поле є у формі (інакше урок не застрягне)
    final framesDone = framesId == null ||
        _text[framesId] == null ||
        (_text[framesId]!.text.trim()).isNotEmpty;
    if (_step == 0 && queenDone) {
      _formGo(framesDone ? 5 : 1);
    } else if (_step == 1 && framesDone) {
      _formGo(5);
    }
    _scrollLitAbove();
  }

  final _queenKey = GlobalKey();

  /// Кнопки внизу форми: їхній верх - низ прокрутки (урок: скільки запасу під карткою).
  final _actionsKey = GlobalKey();
  double? _actionsTop;

  void _measureActions() {
    if (!mounted || _lesson == null) return;
    final b = _actionsKey.currentContext?.findRenderObject();
    if (b is! RenderBox || !b.attached || !b.hasSize) return;
    final y = b.localToGlobal(Offset.zero).dy;
    if (_actionsTop == null || (y - _actionsTop!).abs() > 0.5) setState(() => _actionsTop = y);
  }
  final _framesKey = GlobalKey();
  final _absentKey = GlobalKey();

  /// Урок: блок кроку (матка, вулички) нижчий за картку пасічника - прокрутити
  /// так, щоб став над нею (але не вище за верх прокрутки).
  void _scrollLitAbove() {
    if (_lesson == null) return;
    // двічі: після першого кадру картка й розкладка ще можуть змінитися
    // (картка росте до свого рівня, кнопки внизу - вищі на великому шрифті)
    // кілька кадрів поспіль: картка росте до свого рівня, кнопки внизу й запас прокрутки
    // доходять до розміру не одразу - інакше блок кроку лишається наполовину під карткою
    final first = _scrollTicks == 0;
    _scrollTicks = 20;
    if (first) _scrollTick();
  }

  int _scrollTicks = 0;

  void _scrollTick() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        _scrollTicks = 0;
        return;
      }
      _scrollLitAboveNow();
      if (--_scrollTicks > 0) {
        _scrollTick();
        WidgetsBinding.instance.scheduleFrame();
      }
    });
  }

  void _scrollLitAboveNow() {
    {
      final ctx = (_step == 0 ? _queenKey : _step == 1 ? _framesKey : null)?.currentContext;
      final limit = lessonBubbleTop.value;
      if (ctx == null || limit <= 0) return;
      final pos = Scrollable.maybeOf(ctx)?.position;
      final box = ctx.findRenderObject();
      final view = Scrollable.maybeOf(ctx)?.context.findRenderObject();
      if (pos == null || box is! RenderBox || view is! RenderBox) return;
      final top = box.localToGlobal(Offset.zero).dy;
      final viewTop = view.localToGlobal(Offset.zero).dy;
      final by = math.min(top + box.size.height + 12 - limit, top - viewTop - 14);
      var to = by <= 0 ? pos.pixels : (pos.pixels + by).clamp(pos.minScrollExtent, pos.maxScrollExtent);
      // блок не вміщується над карткою: «Немає матки» не визирає з-під неї
      // наполовину - або видно всю, або картка закриває її повністю (кольори видно)
      final absent = _step == 0 ? _absentKey.currentContext?.findRenderObject() : null;
      if (absent is RenderBox && absent.attached) {
        final aTop = absent.localToGlobal(Offset.zero).dy - (to - pos.pixels);
        if (aTop < limit && aTop + absent.size.height > limit) {
          to = (to - (limit - aTop)).clamp(pos.minScrollExtent, pos.maxScrollExtent);
        }
      }
      if (to != pos.pixels) pos.jumpTo(to);
    }
  }

  ({List<InlineSpan> text, bool bear, bool tapNext}) get _lessonLine {
    if (_step == 0) {
      return (
        text: [
          TextSpan(text: tr.fillLessonIntroA),
          GuideBubble.task(tr.fillLessonIntroB),
          const TextSpan(text: '.'),
        ],
        bear: false,
        tapNext: false
      );
    }
    return _step == 1
        ? (
            text: [
              TextSpan(text: tr.fillLessonIntroC),
              GuideBubble.task(tr.fillLessonIntroD),
              const TextSpan(text: '.'),
            ],
            bear: false,
            tapNext: false
          )
        : (
            text: [
              TextSpan(text: tr.fillLessonSaveA),
              GuideBubble.highlight(tr.quoted(tr.saveInspection)),
              TextSpan(text: tr.fillLessonSaveB),
            ],
            bear: false,
            tapNext: false
          );
  }

  /// «Змін немає» / «Пропустити»: без перевірки полів, одразу наступний вулик.
  Future<void> _quick(FillAction action) async {
    if (_saving) return;
    final onNext = widget.onNext;
    final result = FillResult(const {},
        next: true, action: action, note: action == FillAction.noChange ? _noteText : null);
    if (onNext == null) {
      Navigator.pop(context, result);
      return;
    }
    setState(() => _saving = true);
    try {
      await onNext(result);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save({bool next = false}) async {
    if (_saving) return;
    if (_lesson != null && _step < 5) return; // урок: спершу заповнити комірки
    ({String itemId, double amount})? feed;
    final fid = _feedItem;
    if (fid != null) {
      final it = widget.stock.firstWhere((s) => s.id == fid);
      final a = parseAmount(_feedAmount.text);
      if (a == null || a <= 0) {
        setState(() => _error = tr.feedNeedQty);
        return;
      }
      if (a > (it.quantity ?? 0) + 1e-9) {
        setState(() => _error = tr.feedOnlyInStock('${formatAmount(it.quantity ?? 0)} ${it.unit}'));
        return;
      }
      feed = (itemId: fid, amount: a);
    }
    final out = <String, String>{};
    for (final p in widget.params) {
      final raw = (_text[p.id]?.text ?? _picked[p.id] ?? '').trim();
      final before = (widget.latest[p.id] ?? '').trim();
      // поле не чіпали — не перевіряємо й не записуємо (навіть якщо старе
      // значення не відповідає типу, напр., з давніших версій)
      if (raw == before) continue;
      if (raw.isEmpty) {
        // поле спорожнили (або "Очистити" в календарі): якщо раніше значення
        // було — записуємо порожнє, тож у історії видно, що його прибрали
        if ((widget.latest[p.id] ?? '').isNotEmpty) out[p.id] = '';
        continue;
      }
      var v = raw;
      if (p.dataType == DataTypes.int_) {
        final n = int.tryParse(v);
        if (n == null || n < 0) {
          setState(() => _error = tr.fillWholeFrom0(p.nameWithUnit));
          return;
        }
        v = n.toString();
      } else if (p.dataType == DataTypes.float_) {
        final n = double.tryParse(v.replaceAll(',', '.'));
        if (n == null) {
          setState(() => _error = tr.fillNumber(p.nameWithUnit));
          return;
        }
        v = n.toString();
      }
      if (v != (widget.latest[p.id] ?? '')) out[p.id] = v;
    }
    final result = FillResult(out, next: next, feed: feed, note: _noteText);
    final onNext = widget.onNext;
    if (next && onNext != null) {
      setState(() => _saving = true);
      try {
        await onNext(result); // збереже й підставить наступний вулик
      } finally {
        if (mounted) setState(() => _saving = false);
      }
      return;
    }
    Navigator.pop(context, result);
  }

  /// Значення — таблицею, як на панелі вулика: зліва параметр, справа
  /// поле. Сітка медова; підгодівля зі складу — останніми рядками.
  Widget _table() {
    // огляд - картками: назва над полем, великі кнопки замість таблиці
    // (на великому шрифті нічого не рветься й не тісниться)
    Widget row(String name, Widget value, {bool ring = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: HoneyRing(
            on: ring,
            radius: 14,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                WholeWordsText(TextSpan(text: name),
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13.5, height: 1.25)),
                const SizedBox(height: 6),
                value,
              ]),
            ),
          ),
        );
    final feed = _feedItem == null ? null : widget.stock.firstWhere((s) => s.id == _feedItem);
    Widget table(List<Widget> rows) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
    // урок: медовий ободок - навколо матки й вуличок, поки їх не позначили
    Widget paramRow(Parameter p) => row(p.nameWithUnit, _field(p),
        ring: (_ring(0) && p.id == _lesson!.colorParamId) || (_ring(1) && p.id == _lesson!.beeFramesParamId));
    final feedRows = <Widget>[
        if (widget.stock.isNotEmpty)
          row(
            tr.feedFromStock,
            PickField<String?>(
              title: tr.feedFromStock,
              value: _feedItem,
              hint: tr.dontWriteOff,
              options: [
                (value: null, label: tr.dontWriteOff),
                for (final s in widget.stock)
                  (value: s.id, label: tr.stockItemHas(s.name, '${formatAmount(s.quantity ?? 0)} ${s.unit}')),
              ],
              onChanged: (v) => setState(() {
                _feedItem = v;
                _error = null;
              }),
            ),
          ),
        if (feed != null)
          row(
            tr.howMuch(feed.unit),
            TextField(
              key: const ValueKey('feed-amount'),
              controller: _feedAmount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: thousandsInput,
              style: TextStyle(color: AppColors.text, fontSize: 15),
              decoration: _cellInput,
              onChanged: (_) => setState(() => _error = null),
            ),
          ),
    ];

    // параметри за групами, як на панелі «Характеристики»: спершу без групи,
    // далі кожна група під своєю плашкою (лише обрані для цього вулика)
    final byId = {for (final p in widget.params) p.id: p};
    final used = <String>{};
    // огляд: дата, матка й вулички - плитками вгорі, решта - картками
    Parameter? dateP, queenP, framesP;
    for (final p in widget.params) {
      if (p.dataType == DataTypes.date && p.baseKey == 'visit_start') dateP = p;
      if (p.baseKey == kQueenMarkKey) queenP = p;
      if (p.baseKey == 'bee_frames') framesP = p;
    }
    final tiles = dateP != null && queenP != null;
    if (tiles) {
      used.add(dateP.id);
      used.add(queenP.id);
      if (framesP != null) used.add(framesP.id);
    }
    final sections = <(String, List<Parameter>)>[];
    for (final g in widget.groups) {
      final items = [for (final id in g.ids) if (byId[id] != null && used.add(id)) byId[id]!];
      if (items.isNotEmpty) sections.add((g.name, items));
    }
    final loose = [for (final p in widget.params) if (!used.contains(p.id)) p];
    final head = <Widget>[
      if (tiles) _tilesBlock(dateP, queenP, framesP),
      for (final (name, value) in widget.infoRows)
        row(
            name,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
              child: Text(value,
                  style: TextStyle(
                      color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
            )),
      for (final p in loose) paramRow(p),
      if (sections.isEmpty) ...feedRows,
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (head.isNotEmpty) table(head),
      for (final (name, items) in sections) ...[
        const SizedBox(height: 10),
        Container(
          height: 30,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
              color: AppColors.hive, borderRadius: BorderRadius.circular(10)),
          child: Text(name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Color(0xFF2B1A08), fontSize: 14, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(height: 6),
        table([for (final p in items) paramRow(p)]),
      ],
      if (sections.isNotEmpty && feedRows.isNotEmpty) ...[
        const SizedBox(height: 10),
        table(feedRows),
      ],
    ]);
  }


  // ---- огляд плитками: дата, матка (вибір у формі), вулички зі степпером ----
  Widget _tilesBlock(Parameter d, Parameter q, Parameter? frames) {
    final locked = _lesson != null;
    final now = DateTime.now();
    final today = formatDdMmYyyy(now);
    final yesterday = formatDdMmYyyy(daysAgo(now, 1));
    final dateText = _picked[d.id] ?? '';
    final dateValue = dateText == today
        ? tr.today
        : dateText == yesterday
            ? tr.yesterday
            : dateText.isEmpty
                ? '-'
                : dateText.substring(0, 5);

    final queenVal = _picked[q.id] ?? '';
    final absent = queenVal == kQueenAbsent;
    final markEntry = queenTagChoices.where((e) => e.$1 == queenVal).firstOrNull;
    final present = markEntry != null;
    final markColor = markEntry?.$2;
    final queenValue = absent
        ? tr.queenAbsent
        : present
            ? (markColor == null ? tr.queenNoMark : queenColorShown(markEntry.$1))
            : tr.notChosen;

    Widget circle(Widget icon, Color bg) => Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: icon,
        );

    // корона: колір мітки заливає кружок; без мітки - порожній кружок;
    // немає матки - перекреслена корона
    final Color crownBg = present && markColor != null ? markColor : AppColors.darkBtn;
    final crownFg = present && markColor != null && markColor.computeLuminance() > 0.5
        ? const Color(0xFF241C17)
        : (present && markColor != null ? Colors.white : AppColors.text);
    final crown = Stack(alignment: Alignment.center, children: [
      Icon(TablerIcons.crown, size: 22, color: present || absent ? crownFg : AppColors.create),
      if (absent)
        Transform.rotate(
          angle: -0.785,
          child: Container(width: 30, height: 3, color: AppColors.danger),
        ),
    ]);

    // дата - рядок на всю ширину (значок, назва, значення), дотик - вибір дати
    final dateTile = Material(
      color: AppColors.bgLight,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('tile-date'),
        onTap: locked ? null : () => _pickDate(d, today, yesterday, dateText),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            circle(Icon(TablerIcons.calendar, size: 22, color: AppColors.create), AppColors.darkBtn),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr.fillDateLabel, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                Text(dateValue,
                    style: TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.bold, height: 1.2)),
              ]),
            ),
          ]),
        ),
      ),
    );

    // матка - вибір прямо у формі (без вікна): кольори мітки й «Немає матки»
    // одразу в блоці, один дотик; пасічника в уроці нічого не закриває
    final queenOff = locked && !_ring(0);
    void setQueen(String v) {
      setState(() => _picked[q.id] = v);
      _lessonCheck();
    }

    final queenTile = HoneyRing(
      key: _queenKey,
      on: _ring(0),
      radius: 16,
      child: Container(
        key: const ValueKey('tile-queen'),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(color: AppColors.bgLight, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            circle(crown, crownBg),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr.fillQueenLabel, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                Text(queenValue,
                    style: TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.bold, height: 1.2)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          Text(tr.fillQueenMarkPrompt, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
          const SizedBox(height: 8),
          // 48 - зона дотику; вміщуються в ряд (хоч і впритул) - один ряд, ні - у два
          LayoutBuilder(builder: (context, c) {
            final swatches = [
              for (final (label, fill) in queenTagChoices)
                ColorTagSwatch(
                  key: ValueKey('queen-color-$label'),
                  fill: fill,
                  size: 48,
                  selected: queenVal == label,
                  tooltip: fill == null ? tr.queenNoMark : queenColorShown(label),
                  onTap: queenOff ? null : () => setQueen(label),
                ),
            ];
            final n = swatches.length;
            if (n * 48 + (n - 1) * 2 <= c.maxWidth) {
              return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: swatches);
            }
            return Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: swatches);
          }),
          const SizedBox(height: 12),
          KeyedSubtree(
            key: _absentKey,
            child: PillButton(
              key: const ValueKey('queen-absent'),
            text: tr.queenAbsent,
            bg: absent ? AppColors.accent : AppColors.darkBtn,
            fg: absent ? Colors.white : AppColors.text,
            height: 48,
            radius: 14,
            onPressed: queenOff ? null : () => setQueen(kQueenAbsent),
          )),
        ]),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        dateTile,
        const SizedBox(height: 8),
        queenTile,
        if (frames != null) ...[
          const SizedBox(height: 8),
          HoneyRing(
            key: _framesKey,
            on: _ring(1),
            radius: 16,
            child: Container(
              key: const ValueKey('tile-frames'),
              padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
              decoration:
                  BoxDecoration(color: AppColors.bgLight, borderRadius: BorderRadius.circular(16)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // кружок типу - як у рядку параметра («123» - ціле число)
                Center(child: circle(DataTypePicker.glyph(frames.dataType, AppColors.create), AppColors.darkBtn)),
                const SizedBox(height: 8),
                // у медовому ободку (урок) тло медове - назва світла й жирніша, щоб читалась
                WholeWordsText(TextSpan(text: frames.nameWithUnit),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: _ring(1) ? AppColors.text : AppColors.textMuted,
                        fontWeight: _ring(1) ? FontWeight.w600 : null,
                        fontSize: 13.5,
                        height: 1.25)),
                const SizedBox(height: 6),
                _field(frames),
              ]),
            ),
          ),
        ],
      ]),
    );
  }

  Future<void> _pickDate(Parameter d, String today, String yesterday, String cur) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.card,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              key: const ValueKey('date-today'),
              leading: Icon(TablerIcons.calendar, color: AppColors.text),
              title: Text(tr.today, style: TextStyle(color: AppColors.text)),
              selected: cur == today,
              onTap: () => Navigator.pop(ctx, today)),
          ListTile(
              leading: Icon(TablerIcons.calendar, color: AppColors.text),
              title: Text(tr.yesterday, style: TextStyle(color: AppColors.text)),
              selected: cur == yesterday,
              onTap: () => Navigator.pop(ctx, yesterday)),
          ListTile(
              leading: Icon(TablerIcons.calendar_event, color: AppColors.text),
              title: Text(tr.fillOtherDate, style: TextStyle(color: AppColors.text)),
              onTap: () => Navigator.pop(ctx, '')),
        ])),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice.isEmpty) {
      final r = await showAppDatePicker(context, cur);
      if (r != null && mounted) setState(() => _picked[d.id] = r);
    } else {
      setState(() => _picked[d.id] = choice);
    }
  }

  static const _cellInput = InputDecoration(
    isDense: true,
    filled: false,
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    contentPadding: EdgeInsets.symmetric(vertical: 8, horizontal: 2),
    hintText: '-',
  );

  Widget _field(Parameter p) {
    switch (p.dataType) {
      case DataTypes.date:
        final dateText = _picked[p.id] ?? '';
        final now = DateTime.now();
        final today = formatDdMmYyyy(now);
        final yesterday = formatDdMmYyyy(daysAgo(now, 1));
        final other = dateText.isNotEmpty && dateText != today && dateText != yesterday;
        // урок: дату вже обрано («Сьогодні») - не міняємо
        final locked = _lesson != null;
        Widget chip(String text, bool on, VoidCallback? tap, {IconData? icon}) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Material(
                  color: on ? AppColors.accent : AppColors.darkBtn,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: locked ? null : tap,
                    child: SizedBox(
                      height: 42,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (icon != null) ...[
                                Icon(icon, size: 18, color: on ? Colors.white : AppColors.text),
                                if (text.isNotEmpty) const SizedBox(width: 4),
                              ],
                              if (text.isNotEmpty)
                                Text(text,
                                    style: TextStyle(
                                        color: on ? Colors.white : AppColors.text,
                                        fontSize: 15,
                                        fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
        final row = Row(children: [
          chip(tr.today, dateText == today, () => setState(() => _picked[p.id] = today)),
          chip(tr.yesterday, dateText == yesterday, () => setState(() => _picked[p.id] = yesterday)),
          chip(other ? dateText : '', other, () async {
            final r = await showAppDatePicker(context, dateText);
            if (r != null && mounted) setState(() => _picked[p.id] = r);
          }, icon: TablerIcons.calendar),
        ]);
        // редагування однієї дати (екран порожній) - календар одразу під кнопками
        if (widget.params.length == 1 && !widget.offerNext && _lesson == null) {
          return Column(children: [
            row,
            const SizedBox(height: 14),
            AppCalendar(
              key: const ValueKey('fill-calendar'),
              selected: parseDdMmYyyy(dateText),
              onSelect: (d) => setState(() => _picked[p.id] = formatDdMmYyyy(d)),
            ),
          ]);
        }
        return row;
      case DataTypes.bool_:
        // «Так» / «Ні» — повторний тап знімає вибір
        final cur = _picked[p.id] ?? '';
        Widget opt(String v) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: PillButton(
                  text: v,
                  bg: cur == v ? AppColors.accent : AppColors.darkBtn,
                  fg: cur == v ? Colors.white : AppColors.text,
                  height: 34,
                  radius: 10,
                  fontSize: 14,
                  onPressed: () => setState(() => _picked[p.id] = cur == v ? '' : v),
                ),
              ),
            );
        return Row(children: [opt(DataTypes.yes), opt(DataTypes.no)]);
      case DataTypes.choice:
        final cur = _picked[p.id] ?? '';
        // старе значення, якого вже немає серед варіантів, — теж показуємо
        final items = [...p.options, if (cur.isNotEmpty && !p.options.contains(cur)) cur];
        return PickField<String>(
          title: p.name,
          value: cur.isEmpty ? null : cur,
          hint: tr.choose,
          options: [
            (value: '', label: '-'),
            for (final o in items) (value: o, label: o),
          ],
          onChanged: (v) => setState(() => _picked[p.id] = v ?? ''),
        );
      case DataTypes.color:
        final colorLabel = _picked[p.id] ?? '';
        final queen = p.baseKey == kQueenMarkKey;
        final swatchItems = <Widget>[
          for (final (label, c) in queenTagChoices)
            HoneyRing(
              on: false,
              child: ColorTagSwatch(
              fill: c,
              size: 48, // зона дотику 48
              selected: colorLabel == label,
              tooltip: queen ? queenColorShown(label) : label,
              // повторний тап по обраному кольору — зняти вибір
              // урок: лише той колір, який просять, і лише на цьому кроці
              onTap: _lesson != null && !_ring(0)
                  ? null
                  : () {
                      // мітка матки: повторний тап - назад «Без кольору» (матка лишається)
                      setState(() => _picked[p.id] =
                          colorLabel == label ? (queen ? queenTagChoices.first.$1 : '') : label);
                      _lessonCheck();
                    },
            )),
        ];
        // один ряд кружечків по 48 з видимою смугою прокрутки вбік
        final swatches = _SwatchScroller(children: swatchItems);
        if (!queen) return swatches;
        // каскад: спершу «Є матка» / «Немає матки»; кольори - лише коли матка є
        // (в уроці кольори видно одразу - там просять обрати саме колір)
        final present = queenTagChoices.any((e) => e.$1 == colorLabel);
        final absent = colorLabel == kQueenAbsent;
        Widget queenOpt(String text, bool on, String value) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: PillButton(
                  key: ValueKey('queen-${value == kQueenAbsent ? 'absent' : 'present'}'),
                  text: text,
                  bg: on ? AppColors.accent : AppColors.darkBtn,
                  fg: on ? Colors.white : AppColors.text,
                  height: 42,
                  radius: 12,
                  fontSize: 15,
                  // повторний тап знімає вибір
                  onPressed: _lesson != null && !_ring(0)
                      ? null
                      : () {
                          setState(() => _picked[p.id] = on ? '' : value);
                          _lessonCheck();
                        },
                ),
              ),
            );
        return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            queenOpt(tr.queenPresent, present, queenTagChoices.first.$1),
            queenOpt(tr.queenAbsent, absent, kQueenAbsent),
          ]),
          if (present) ...[const SizedBox(height: 10), swatches],
        ]);
      case DataTypes.int_:
        // ціле (вулички, дні): «-» число «+» - великими кнопками, число можна й вписати
        final c = _text[p.id]!;
        final readOnly = _lesson != null && !(_ring(1) && p.id == _lesson!.beeFramesParamId);
        void bump(int d) {
          final n = (int.tryParse(c.text.trim()) ?? 0) + d;
          c.text = (n < 0 ? 0 : n).toString();
          setState(() => _error = null);
          _lessonCheck();
        }
        // кнопка 44, зона дотику 48; підпис для диктора
        Widget step(IconData icon, int d) => TapZone(
              label: d < 0 ? '−1' : '+1',
              onTap: readOnly ? null : () => bump(d),
              child: Material(
                color: AppColors.darkBtn,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: readOnly ? null : () => bump(d),
                  child: SizedBox.square(dimension: 44, child: Icon(icon, color: AppColors.text, size: 22)),
                ),
              ),
            );
        return Row(children: [
          step(TablerIcons.minus, -1),
          Expanded(
            child: TextField(
              key: ValueKey('fill-int-${p.id}'),
              controller: c,
              readOnly: readOnly,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.text, fontSize: 22, fontWeight: FontWeight.w700),
              decoration: _cellInput,
              keyboardType: TextInputType.number,
              inputFormatters: [_intFilter],
              onChanged: (_) => _lessonTyped(),
              onSubmitted: (_) => _lessonCheck(),
            ),
          ),
          step(TablerIcons.plus, 1),
        ]);
      default:
        return TextField(
          controller: _text[p.id],
          style: TextStyle(color: AppColors.text, fontSize: 15),
          decoration: _cellInput,
          // урок: у комірки нічого не вписують (лише колір і дата)
          readOnly: _lesson != null,
          onChanged: (_) => _lessonCheck(),
          keyboardType: p.dataType == DataTypes.int_
              ? TextInputType.number
              : p.dataType == DataTypes.float_
                  ? const TextInputType.numberWithOptions(signed: true, decimal: true)
                  : TextInputType.text,
          inputFormatters: p.dataType == DataTypes.int_
              ? [_intFilter]
              : p.dataType == DataTypes.float_
                  ? [_floatFilter]
                  : null,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dialog = _dialog();
    if (_lesson == null) return dialog;
    // урок: відкрита клавіатура — уся висота формі (інакше комірки не видно),
    // підказка повернеться, щойно клавіатуру сховають
    // (дерево віджетів те саме, інакше поле втрачає фокус і клавіатура блимає)
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    // урок: форма вище, унизу — пасічник або ведмежа-помічник (на тому ж місці)
    final line = _lessonLine;
    return PopScope(canPop: false, child: Stack(children: [
      // форма на весь екран, як поза уроком; хмарка пасічника - поверх, над кнопками
      Positioned.fill(child: dialog),
      if (!keyboard) ...lessonScene(
        overBottom: kFillActionsHeight + MediaQuery.paddingOf(context).bottom,
        pose: line.bear ? LessonPose.bear : LessonPose.leaning,
        text: line.text,
        onTap: line.tapNext ? () => setState(() => _step = _step == 0 ? 2 : _step + 1) : null,
        onContinue: line.tapNext ? () => setState(() => _step = _step == 0 ? 2 : _step + 1) : null,
        bottomInset: MediaQuery.of(context).padding.bottom,
        // «Назад» - рівно на крок: «Зберегти» → вулички → матка → картка вулика
        onBack: _saving ? null : _formBack,
        // «Завершити» - у хмарці
        onFinish: () => Navigator.of(context).popUntil((r) => r.isFirst),
      ),
    ]));
  }

  /// Обхід: «Вулик 3 збережено · оглянуто 3» і «Відмінити» - видно, що
  /// попередній записано, і помилку можна виправити.
  Widget _noticeRow() => Container(
        key: const ValueKey('fill-notice'),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
        decoration: BoxDecoration(
          color: AppColors.create.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(children: [
          Icon(TablerIcons.check, size: 18, color: AppColors.create),
          const SizedBox(width: 8),
          Expanded(
              child: Text(widget.notice!, style: TextStyle(color: AppColors.text, fontSize: 13))),
          if (widget.onUndo != null)
            TextButton(
              key: const ValueKey('fill-undo'),
              onPressed: _saving
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      try {
                        await widget.onUndo!();
                      } finally {
                        if (mounted) setState(() => _saving = false);
                      }
                    },
              child: Text(tr.undoDelete, style: TextStyle(color: AppColors.create)),
            ),
        ]),
      );

  // поки «Зберегти й далі» працює, форма не реагує на дотики
  Widget _dialog() => AbsorbPointer(absorbing: _saving, child: _dialogBody());

  /// Форма на весь екран (як картка вулика): угорі назва й хрестик, посередині
  /// плитки й поля (прокрутка), кнопки прикріплені до низу.
  Widget _dialogBody() {
    final head = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (widget.title != null)
              Text(widget.title!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.text, fontSize: 20, fontWeight: FontWeight.bold)),
            Text(widget.subtitle ?? tr.fillParams,
                style: widget.title == null
                    ? TextStyle(color: AppColors.text, fontSize: 20, fontWeight: FontWeight.bold)
                    : TextStyle(color: AppColors.textMuted, fontSize: 14, fontWeight: FontWeight.w400)),
          ]),
        ),
        // швидка правка: історія цього параметра — іконкою вгорі праворуч
        if (widget.onHistory != null)
          IconButton(
            tooltip: tr.history,
            icon: Icon(TablerIcons.history, color: AppColors.text),
            onPressed: widget.onHistory,
          ),
        // вийти з форми (в уроці - не можна, поки огляд не завершено)
        if (_lesson == null)
          CircleIconButton(
            icon: 'close',
            bg: AppColors.roundBtn,
            iconColor: AppColors.text,
            size: 40,
            tooltip: tr.close,
            onPressed: _saving ? null : () => Navigator.pop(context),
          ),
      ]);
    if (_lesson != null) WidgetsBinding.instance.addPostFrameCallback((_) => _measureActions());
    final content = ValueListenableBuilder<double>(
        valueListenable: lessonBubbleTop,
        // урок: вміст прокручується з-під хмарки пасічника
        builder: (context, top, child) => SingleChildScrollView(
          // зверху запас: підсвітка плитки не обрізається
          padding: EdgeInsets.fromLTRB(16, 14, 16,
              // урок: запас = від верху картки пасічника до низу прокрутки (верх кнопок) -
              // останній блок прокручується над картку; міряється, а не на око
              12 + (_lesson != null && top > 0
                  ? math.max(0.0, (_actionsTop ?? MediaQuery.sizeOf(context).height - kFillActionsHeight) - top)
                  : 0)),
          child: child),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.notice != null) _noticeRow(),
            _table(),
            if (widget.withNote) ...[
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('fill-note'),
                controller: _note,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: AppColors.text, fontSize: 14.5),
                decoration: InputDecoration(
                  hintText: '${tr.note}...',
                  prefixIcon: Icon(TablerIcons.pencil, size: 20, color: AppColors.textMuted),
                ),
              ),
            ],
          ],
        ));
    final actions = Column(mainAxisSize: MainAxisSize.min, children: [
          // помилка — біля кнопок, щоб її було видно при будь-якій кількості полів
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.danger, fontSize: 12.5)),
            ),
          if (widget.offerNext || _lesson != null)
            // обхід: кожна кнопка записує своє й відкриває наступний вулик;
            // усі на сьогодні оглянуті — огляд закривається.
            // Урок показує ті самі кнопки, що й справжня форма: діє лише дискета.
            // На великому шрифті, коли «Змін немає» не вміщується в третину, -
            // вона зі стрілкою окремим рядком, «Зберегти огляд» на всю ширину під ними.
            LayoutBuilder(builder: (context, box) {
              final noChanges = Expanded(
                  child: PillButton(
                      text: tr.noChanges,
                      bg: AppColors.neutralBtn,
                      fg: AppColors.text,
                      height: 50,
                      onPressed: _saving || _lesson != null ? null : () => _quick(FillAction.noChange)));
              final save = Expanded(
                flex: 2,
                child: HoneyRing(
                  on: _ring(5),
                  radius: 14,
                  child: PillButton(
                    key: const ValueKey('fill-save-inspection'),
                    text: tr.saveInspection,
                    bg: AppColors.accent,
                    height: 50,
                    onPressed: _saving || (_lesson != null && _step < 5)
                        ? null
                        : _lesson != null
                            ? _save
                            : () => _save(next: true),
                  ),
                ),
              );
              final arrow = CircleIconButton(
                  icon: 'arrow_right',
                  bg: AppColors.neutralBtn,
                  iconColor: AppColors.text,
                  size: 50,
                  tooltip: tr.skip,
                  onPressed: _saving || _lesson != null ? null : () => _quick(FillAction.skip));
              final third = (box.maxWidth - 16 - 50) / 3;
              final fits = !box.maxWidth.isFinite ||
                  textWidthOf(context, tr.noChanges, const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)) + 20 <= third;
              if (fits) {
                return Row(children: [noChanges, const SizedBox(width: 8), save, const SizedBox(width: 8), arrow]);
              }
              return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [noChanges, const SizedBox(width: 8), arrow]),
                const SizedBox(height: 8),
                Row(children: [save]),
              ]);
            })
          else
            Row(children: [
              Expanded(
                child: PillButton(
                    text: tr.cancel,
                    bg: AppColors.neutralBtn,
                    fg: AppColors.text,
                    // урок: поки огляд не завершено — не вийти
                    onPressed: _lesson != null ? null : () => Navigator.pop(context)),
              ),
              const SizedBox(width: 8),
              Expanded(
                  child: HoneyRing(
                      on: _ring(5),
                      radius: 14,
                      child: PillButton(
                          text: tr.save,
                          bg: AppColors.accent,
                          // урок: зберегти — лише коли комірки заповнено
                          onPressed: _saving || (_lesson != null && _step < 5) ? null : _save))),
            ]),
        ]);
    return Material(
      key: const ValueKey('fill-form'),
      color: AppColors.panel,
      child: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 10, 12, 12), child: head),
          Expanded(child: content),
          Padding(key: _actionsKey, padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), child: actions),
        ]),
      ),
    );
  }
}

/// Пропускає зміну поля, лише якщо ВЕСЬ новий текст відповідає [pattern];
/// інакше лишає попередній (раніше фільтр вирізав "зайве" й з "1.5" у
/// цілому полі виходило "15", а вставка " 25" очищала поле). Пробіли по
/// краях вставленого тексту прибираються.
class WholeValueFormatter extends TextInputFormatter {
  final RegExp pattern;
  WholeValueFormatter(this.pattern);

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (pattern.hasMatch(newValue.text)) return newValue;
    final trimmed = newValue.text.trim();
    if (trimmed != newValue.text && pattern.hasMatch(trimmed)) {
      return TextEditingValue(
        text: trimmed,
        selection: TextSelection.collapsed(offset: trimmed.length),
      );
    }
    return oldValue;
  }
}


/// Ряд кольорів: один рядок, прокручується вбік, смуга прокрутки завжди видна.
class _SwatchScroller extends StatefulWidget {
  final List<Widget> children;
  const _SwatchScroller({required this.children});

  @override
  State<_SwatchScroller> createState() => _SwatchScrollerState();
}

class _SwatchScrollerState extends State<_SwatchScroller> {
  final _ctl = ScrollController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
        controller: _ctl,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _ctl,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(children: [
            for (var i = 0; i < widget.children.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              widget.children[i],
            ],
          ]),
        ),
      );
}
