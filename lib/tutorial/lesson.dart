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

/// Хід уроку: номер кроку, дані (назва створеного параметра, шаблону…) і
/// ключі віджетів, які урок підсвічує. Один на весь урок - передається
/// кожному екрану, через який іде урок.
class LessonController extends ChangeNotifier {
  final String id;
  final LessonScript script;

  /// Зберегти поступ (щоб наступного разу запропонувати «Продовжити»).
  final void Function(LessonController c) onSave;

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
    Map<String, String>? data,
  })  : _step = step,
        _hintStep = LessonExitHint.take() ? step : null,
        data = data ?? {} {
    LessonLevel.reset(id); // новий урок - картка з першого кроку на своєму рівні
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
    onSave(this);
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
    {double bottomInset = 0, bool drawToggle = true, VoidCallback? onFinish, bool finishHint = false}) {
  final buttons = <Widget>[
    if (cue.onDone != null)
      LessonBubbleButton(label: tr.finish, icon: TablerIcons.check, onPressed: cue.onDone!)
    else if (cue.onContinue != null)
      LessonBubbleButton(label: tr.nextAction, icon: TablerIcons.chevron_right, onPressed: cue.onContinue!),
  ];
  final exit = cue.onDone == null ? onFinish : null;
  return [
    Positioned(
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
            // кнопка виходу «Завершити урок» - у хмарці праворуч угорі
            onFinish: exit,
            finishHint: finishHint && exit != null ? tr.lessonExitHint : null,
          ),
        ),
      ),
    ),
  ];
}

/// Вікно (діалог) під час уроку: вікно вище, щоб пасічник унизу його не
/// закривав, і шар уроку зі своїм кроком [screen].
///
/// [bottomInset] - підняти картку (і вікно над нею), щоб у всьому уроці вона
/// стояла на одному рівні.
Widget lessonDialog(LessonController? lesson, String screen, Widget dialog,
    {bool drawToggle = true, double bottomInset = 0}) {
  if (lesson == null) return dialog;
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

/// Уроки, перевірені вручну на телефоні від початку до кінця (зелена галочка
/// на плитці в «Навчанні»). 'basics' - знайомство «Базові поняття»; решта - id
/// уроків розділів.
const kVerifiedLessons = <String>{'basics'};

/// Що відкрити, коли знайомство скінчиться (напр., 'params' - урок «Групи показників»
/// з кроку 12 знайомства). Читає й очищає [TutorialScreen].
class TutorialRequests {
  static String? afterIntro;
}
