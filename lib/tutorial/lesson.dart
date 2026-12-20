import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import 'auto_lessons.dart';
import '../ui/common.dart';
import '../ui/guide_bubble.dart';
import '../ui/mode_toggle.dart';

/// Малюнки пасічника для уроків (assets/guide). Усі в одному масштабі з
/// beekeeper_on_toggle.webp: голова на тому самому місці, змінюється лише поза.
/// [headX] / [headUp] - де центр голови в пікселях малюнка (від лівого краю /
/// від низу), [toggleOnTop] - тулуб іде нижче перемикача, тож перемикач
/// малюється поверх (у «smile» руки лежать НА перемикачі).
enum LessonPic {
  smile('assets/guide/beekeeper_on_toggle.webp', 500, 709, 250, 446.7, false),
  blueprint('assets/guide/beekeeper_blueprint.webp', 506, 802, 247, 538.7, true),
  scheming('assets/guide/beekeeper_scheming.webp', 480, 802, 240, 538.7, true),
  surprised('assets/guide/beekeeper_surprised.webp', 606, 737, 273, 452.8, true),
  thinking('assets/guide/beekeeper_thinking.webp', 669, 802, 240, 538.7, true),
  // ще пасічники для уроків-екскурсій (у тому ж масштабі, голова - на тому самому місці)
  laptop('assets/guide/beekeeper_laptop.webp', 500, 588, 250, 400, true),
  newspaper('assets/guide/beekeeper_newspaper.webp', 500, 802, 250, 538.7, true),
  professor('assets/guide/beekeeper_professor.webp', 500, 794, 250, 538.7, true),
  templates('assets/guide/beekeeper_templates.webp', 500, 792, 250, 538.7, true),
  stung('assets/guide/beekeeper_stung.webp', 500, 709, 250, 446.7, false),
  honeyFrame('assets/guide/beekeeper_honey_frame.webp', 626, 976, 313, 640, true),
  mailbox('assets/guide/beekeeper_mailbox_bee.webp', 500, 426, 200, 300, true),
  bear('assets/guide/bear_on_toggle.webp', 500, 676, 250, 446.7, false),
  robot('assets/guide/robot.webp', 476, 694, 238, 470, true);

  final String asset;
  final double w, h, headX, headUp;
  final bool toggleOnTop;
  const LessonPic(this.asset, this.w, this.h, this.headX, this.headUp, this.toggleOnTop);
}

/// Що відбувається на кроці уроку: репліка пасічника, що підсвічено і що
/// можна натиснути (решта екрана - під «завісою»).
class LessonCue {
  /// На якому екрані цей крок (кожен екран показує лише свої кроки).
  final String screen;
  final List<InlineSpan> text;
  final LessonPic pic;

  /// Цілі в медовому ободку (їх і можна натиснути).
  final List<String> highlight;

  /// Ще можна натиснути (без ободка).
  final List<String> allow;

  /// Можна натискати все, крім [deny] (форма, яку треба заповнити).
  final bool allowAll;
  final List<String> deny;

  /// «Продовжити» під хмаркою, під нею - менша «Завершити».
  final VoidCallback? onContinue;

  /// Фінал уроку: широка кнопка «Завершити».
  final VoidCallback? onDone;

  const LessonCue({
    required this.screen,
    required this.text,
    this.pic = LessonPic.smile,
    this.highlight = const [],
    this.allow = const [],
    this.allowAll = false,
    this.deny = const [],
    this.onContinue,
    this.onDone,
  });
}

typedef LessonScript = LessonCue? Function(LessonController c);

/// Як «Назад» повертає крок уроку.
enum LessonBackMode {
  /// Той самий екран, нічого не змінено - лише попередній крок.
  inPlace,

  /// Закрити вікно (форму), відкрите кроком; екран під ним - попередній крок.
  popWindow,

  /// Екран сам повертає свій стан ([LessonController.addBackHandler]: редактор
  /// шаблону, вікно вибору плиток).
  screen,

  /// Урок наново з кроку [LessonBackPlan.to]: пісочниця й екрани - як на його
  /// початку (зроблене пізніше в пісочниці зникає).
  relaunch,
}

/// Куди веде «Назад» з кроку: на крок [to] способом [mode]; [fallback] - з
/// якого кроку почати урок наново, якщо екран сам не повернув ([LessonBackMode.screen]).
typedef LessonBackPlan = ({int to, LessonBackMode mode, int? fallback});

LessonBackPlan lessonBack(int to, LessonBackMode mode, {int? fallback}) =>
    (to: to, mode: mode, fallback: fallback);

/// Хід уроку: номер кроку, дані (назва створеного параметра, шаблону…) і
/// ключі віджетів, які урок підсвічує. Один на весь урок - передається
/// кожному екрану, через який іде урок.
class LessonController extends ChangeNotifier {
  final String id;
  final LessonScript script;

  /// Зберегти поступ (щоб наступного разу запропонувати «Продовжити»).
  final void Function(LessonController c) onSave;

  /// «Назад» з кроку (null - на кроці «Назад» немає: перший крок уроку).
  final LessonBackPlan? Function(int step)? backPlan;

  /// Почати урок наново з кроку (з даними уроку на той крок) - для [LessonBackMode.relaunch].
  void Function(int step, Map<String, String> data)? onRelaunch;

  /// «завершити» - вийти з уроку (поступ лишається).
  final VoidCallback onExit;

  /// Урок пройдено до кінця.
  final Future<void> Function(LessonController c) onComplete;

  int _step;
  final Map<String, String> data;

  LessonController({
    required this.id,
    required this.script,
    required int step,
    required this.onSave,
    required this.onExit,
    required this.onComplete,
    this.backPlan,
    this.onRelaunch,
    Map<String, String>? data,
  })  : _step = step,
        _hintStep = LessonExitHint.take() ? step : null,
        data = data ?? {} {
    LessonLevel.reset(id); // новий урок - картка з першого кроку на своєму рівні
    _dataAt[step] = Map.of(this.data);
  }

  /// Дані уроку на початку кожного пройденого кроку (для «Назад» з перезапуском).
  final _dataAt = <int, Map<String, String>>{};

  /// Екрани, що самі повертають свій стан на «Назад» ([LessonBackMode.screen]):
  /// true - повернули на крок `to`.
  final _backHandlers = <bool Function(int to)>[];
  void addBackHandler(bool Function(int to) h) => _backHandlers.add(h);
  void removeBackHandler(bool Function(int to) h) => _backHandlers.remove(h);

  /// Чи є «Назад» на поточному кроці.
  bool get canBack => !_finishing && backPlan?.call(_step) != null;

  /// «Назад»: крок повертається разом із тим, що він відкрив чи змінив.
  /// [context] - шар уроку, з якого натиснули (його вікно й закривається).
  /// Екран сам повертає частину кроку (напр. закриває меню, відкрите на цьому ж кроці) -
  /// тоді урок лишається на кроці. Повертає true, якщо щось повернув.
  bool Function()? backWithinStep;

  void back(BuildContext context) {
    if (!_finishing && (backWithinStep?.call() ?? false)) return;
    final p = backPlan?.call(_step);
    if (p == null || _finishing) return;
    switch (p.mode) {
      case LessonBackMode.inPlace:
        go(p.to);
      case LessonBackMode.popWindow:
        final from = _step;
        Navigator.of(context).pop();
        // вікно закрили - екран під ним зазвичай сам повертає крок; якщо ні - тут
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_finishing && _step == from) go(p.to);
        });
      case LessonBackMode.screen:
        for (final h in _backHandlers.reversed.toList()) {
          if (h(p.to)) {
            go(p.to);
            return;
          }
        }
        _relaunch(p.fallback ?? p.to);
      case LessonBackMode.relaunch:
        _relaunch(p.to);
    }
  }

  void _relaunch(int to) {
    final r = onRelaunch;
    if (r == null) return go(to);
    // цей урок закінчено: екрани, що закриваються, кроків уже не міняють
    _finishing = true;
    r(to, Map.of(_dataAt[to] ?? data));
  }

  /// Крок, на якому біля кнопки виходу підпис «завершити урок можна будь-коли» (перший
  /// крок першого відкритого уроку), або null.
  final int? _hintStep;
  bool get exitHint => _hintStep != null && _hintStep == _step;

  int get step => _step;

  void go(int s) {
    // урок уже закрито (вийшли чи пройшли) - пізні кроки не пишемо
    if (s == _step || _finishing) return;
    _step = s;
    _dataAt[s] = Map.of(data);
    onSave(this);
    notifyListeners();
  }

  /// Скільки разів екрану нагадували, що «Далі» натиснуто, а крок ще не виконано
  /// (форма показує, чого бракує).
  int nudges = 0;
  void nudge() {
    nudges++;
    notifyListeners();
  }

  /// Перейти на [to], лише якщо зараз саме крок [from].
  bool advance(int from, int to) {
    if (_step != from) return false;
    go(to);
    return true;
  }

  void setData(String key, String value) {
    data[key] = value;
    if (_finishing) return;
    onSave(this);
  }

  bool _finishing = false;

  /// Урок закрито (вийшли чи пройшли): пісочницю от-от закриють - екрани
  /// уроку не мають більше звертатися до неї.
  bool get finished => _finishing;

  void exit() {
    if (_finishing) return;
    _finishing = true;
    onExit();
  }

  Future<void> complete() async {
    if (_finishing) return;
    _finishing = true;
    await onComplete(this);
  }

  final _keys = <String, GlobalKey>{};
  GlobalKey key(String name) =>
      _keys.putIfAbsent(name, () => GlobalKey(debugLabel: 'lesson-$name'));

  LessonCue? get cue => script(this);

  /// Підсвічена ціль нижча за верх картки [limit] (картка стала вищою) - прокрутити
  /// список так, щоб ціль стала над карткою.
  void scrollHighlightedAbove(double limit) {
    final c = cue;
    if (c == null || limit <= 0) return;
    for (final n in c.highlight) {
      final ctx = key(n).currentContext;
      final box = ctx?.findRenderObject();
      if (ctx == null || box is! RenderBox || !box.attached || !box.hasSize) continue;
      // ціль у вікні з полями (репліка там - рядком угорі, картки внизу немає) - не чіпаємо
      if (!(ModalRoute.of(ctx)?.isCurrent ?? true) || ctx.findAncestorWidgetOfExactType<LessonDialogScope>() != null) {
        continue;
      }
      // найближчий вертикальний прокручуваний предок (вкладені списки без прокрутки пропускаємо)
      ScrollPosition? pos;
      ctx.visitAncestorElements((e) {
        if (e is StatefulElement && e.state is ScrollableState) {
          final p = (e.state as ScrollableState).position;
          if (p.axis == Axis.vertical && p.maxScrollExtent > p.minScrollExtent) {
            pos = p;
            return false;
          }
        }
        return true;
      });
      final sp = pos;
      if (sp == null) continue;
      final by = box.localToGlobal(Offset.zero).dy + box.size.height + 12 - limit;
      if (by <= 0) continue;
      final to = (sp.pixels + by).clamp(sp.minScrollExtent, sp.maxScrollExtent);
      if (to != sp.pixels) sp.jumpTo(to);
    }
  }

  LessonCue? cueFor(String screen) {
    final c = cue;
    return c != null && c.screen == screen ? c : null;
  }

  bool highlights(String name) => cue?.highlight.contains(name) ?? false;
}

/// Ціль уроку: віджет із ключем [name]; коли урок його підсвічує - медовий
/// ободок (і прокрутка в поле зору). Без уроку - просто [child].
class LessonTarget extends StatelessWidget {
  final LessonController? lesson;
  final String name;
  final double radius;
  final Widget child;
  const LessonTarget(
      {super.key, required this.lesson, required this.name, this.radius = 999, required this.child});

  @override
  Widget build(BuildContext context) {
    final l = lesson;
    if (l == null) return child;
    return ListenableBuilder(
      listenable: l,
      builder: (context, _) => HoneyRing(
        key: l.key(name),
        on: l.highlights(name),
        radius: radius,
        child: child,
      ),
    );
  }
}

/// Шар уроку на екрані [screen]: «завіса» (натиснути можна лише дозволене),
/// пасічник на перемикачі режимів і хмарка з реплікою. На чужих кроках -
/// нічого не показує й нічому не заважає.
class LessonLayer extends StatefulWidget {
  final LessonController lesson;
  final String screen;

  /// Цілі, які екран рахує сам (у координатах шару [ref]): вулик на карті тощо.
  final Map<String, Rect? Function(RenderBox ref)> regions;

  /// Підняти пасічника (над нижньою панеллю кнопок).
  final double bottomInset;

  /// Чи малювати перемикач режимів під пасічником (на карті він справжній).
  final bool drawToggle;

  const LessonLayer({
    super.key,
    required this.lesson,
    required this.screen,
    this.regions = const {},
    this.bottomInset = 0,
    this.drawToggle = true,
  });

  @override
  State<LessonLayer> createState() => _LessonLayerState();
}

class _LessonLayerState extends State<LessonLayer> {
  final _self = GlobalKey();

  Rect? _rect(String name) {
    final ref = _self.currentContext?.findRenderObject();
    if (ref is! RenderBox || !ref.hasSize) return null;
    final r = widget.regions[name];
    if (r != null) return r(ref);
    return rectOfKey(widget.lesson.key(name), ref);
  }

  bool _allows(Offset p) {
    // крок - щойно змінений (ще до перебудови шару)
    final cue = widget.lesson.cueFor(widget.screen);
    if (cue == null) return true;
    if (cue.allowAll) return !cue.deny.any((n) => _rect(n)?.contains(p) ?? false);
    for (final n in [...cue.highlight, ...cue.allow, 'exit']) {
      if (_rect(n)?.contains(p) ?? false) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.lesson,
      builder: (context, _) {
        final cue = widget.lesson.cueFor(widget.screen);
        if (cue == null) return SizedBox.shrink(key: _self);
        return Stack(key: _self, children: [
          Positioned.fill(child: LessonGate(allow: _allows)),
          // решта екрана притемнена; ціль (у медовому ободку), пасічник і
          // хмарка - яскраві. Форму, яку заповнюють, не затемнюємо.
          if (!cue.allowAll)
            Positioned.fill(
              child: LessonScrim(
                extra: (ref) => [
                  for (final n in cue.highlight)
                    if (widget.regions[n]?.call(ref) case final r?) r
                ],
              ),
            ),
          ...lessonPicScene(
            cue,
            bottomInset: widget.bottomInset,
            drawToggle: widget.drawToggle,
            onFinish: widget.lesson.exit,
            finishHint: widget.lesson.exitHint,
            // «Назад» - з другого кроку уроку
            onBack: widget.lesson.canBack ? () => widget.lesson.back(context) : null,
          ),
        ]);
      },
    );
  }
}

/// Репліка кроку - у форматі «Базових понять»: унизу картка з медовим ободком
/// (пасічник ліворуч, текст праворуч, «Далі» внизу картки, золота «Завершити»
/// праворуч угорі). Завжди внизу, не стрибає нагору.
/// [drawToggle] лишено для сумісності: копії перемикача карти в уроках немає.
List<Widget> lessonPicScene(LessonCue cue,
    {double bottomInset = 0,
    bool drawToggle = true,
    VoidCallback? onFinish,
    bool finishHint = false,
    VoidCallback? onBack}) {
  final buttons = <Widget>[
    if (cue.onDone != null)
      LessonBubbleButton(label: tr.finish, icon: TablerIcons.check, onPressed: cue.onDone!)
    else if (cue.onContinue != null)
      LessonBubbleButton(label: tr.nextAction, icon: TablerIcons.chevron_right, onPressed: cue.onContinue!),
  ];
  final exit = cue.onDone == null ? onFinish : null;
  // відкрите вікно з полями - репліка хмаринкою без пасічника вгорі екрана,
  // вікно під нею (клавіатура знизу нічого не ховає)
  return [
    Positioned.fill(
      child: ValueListenableBuilder<int>(
        valueListenable: lessonDialogOpen,
        builder: (context, open, card) => open <= 0 || !lessonDialogShowing()
            ? card!
            : Stack(clipBehavior: Clip.none, children: [
                Positioned(
                  left: 8,
                  right: 8,
                  top: MediaQuery.paddingOf(context).top + 6,
                  child: Material(
                    type: MaterialType.transparency,
                    child: LessonHint(text: cue.text, buttons: buttons, onBack: onBack, onFinish: exit),
                  ),
                ),
              ]),
        child: Stack(clipBehavior: Clip.none, children: [
          _cardAt(cue, buttons, exit, bottomInset: bottomInset, finishHint: finishHint, onBack: onBack),
        ]),
      ),
    ),
  ];
}

Widget _cardAt(LessonCue cue, List<Widget> buttons, VoidCallback? exit,
    {double bottomInset = 0, bool finishHint = false, VoidCallback? onBack}) {
  return Positioned(
      left: 8,
      right: 8,
      bottom: kToggleLessonBottom + bottomInset,
      child: Material(
        type: MaterialType.transparency,
        child: LessonBubbleTop(
          child: LessonCard(
            // своя картинка кроку (в тому ж масштабі - див. [MascotBust])
            avatar: cue.pic.asset,
            text: cue.text,
            buttons: buttons,
            ignore: buttons.isEmpty && exit == null,
            mascot: true,
            steady: false,
            // стрілочка «Назад» зліва вгорі (на першому кроці уроку її немає)
            onBack: onBack,
            // кнопка виходу «Завершити урок» - у хмарці праворуч угорі
            onFinish: exit,
            finishHint: finishHint && exit != null ? tr.lessonExitHint : null,
          ),
        ),
      ),
    );
}

/// Вікно (діалог) під час уроку: вікно вище, щоб пасічник унизу його не
/// закривав, і шар уроку зі своїм кроком [screen].
///
/// [bottomInset] - підняти картку (і вікно над нею), щоб у всьому уроці вона
/// стояла на одному рівні.
Widget lessonDialog(LessonController? lesson, String screen, Widget dialog,
    {bool drawToggle = true, double bottomInset = 0, bool hint = false}) {
  if (lesson == null) return dialog;
  // вікно з полем (назва шаблону, групи): репліка - хмаринкою вгорі, вікно під нею
  if (hint) {
    return Stack(children: [
      Positioned.fill(child: LessonDialogScope(child: dialog)),
      Positioned.fill(
          child: LessonLayer(lesson: lesson, screen: screen, drawToggle: drawToggle, bottomInset: bottomInset)),
    ]);
  }
  return Stack(children: [
    // вікно над пасічником; коли відкрита клавіатура (вона й так закриває
    // пасічника) - не стискаємо вікно ще й відступом
    Positioned.fill(
      child: Builder(builder: (context) {
        final kb = MediaQuery.viewInsetsOf(context).bottom;
        return Padding(
          padding: EdgeInsets.only(
              bottom: (kLessonReserve + bottomInset - kb).clamp(0.0, kLessonReserve + bottomInset)),
          child: dialog,
        );
      }),
    ),
    Positioned.fill(
        child: LessonLayer(lesson: lesson, screen: screen, drawToggle: drawToggle, bottomInset: bottomInset)),
  ]);
}

/// Місце внизу екрана під пасічника з хмаркою (щоб його кнопки не ховались).
const kLessonReserve = 300.0;

/// Що відкрити, коли знайомство скінчиться (напр., 'params' - урок «Групи показників»
/// з кроку 12 знайомства). Читає й очищає [TutorialScreen].
class TutorialRequests {
  static String? afterIntro;
}
