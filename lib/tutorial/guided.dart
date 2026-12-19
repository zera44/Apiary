import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../ui/common.dart';
import '../ui/fin_stack_row.dart' show finBigFont;
import '../ui/guide_bubble.dart';
import '../ui/mode_toggle.dart';
import '../ui/theme.dart';
import 'auto_lessons.dart';
import 'lesson.dart';

/// Уроки «з екскурсією»: пасічник веде по СПРАВЖНІХ екранах застосунку (у
/// пісочниці), а не по спеціально підготовлених. Екрану досить позначити
/// кнопку [TourTarget] з назвою - урок сам її знайде, підсвітить медовим
/// ободком і пропустить до неї дотик. Решта екрана - під «завісою».
///
/// Урок іде у власному [Navigator] під шаром пасічника: усі екрани, що
/// відкриваються з уроку, лежать під ним (а сам урок - один маршрут, який
/// закривається цілком).
class GuideStep {
  /// Текст хмарки: [виділено] - назва кнопки, {завдання} - що зробити.
  final String text;
  final LessonPic pic;

  /// Ціль у медовому ободку (див. [TourTarget]).
  final String? target;

  /// Натиснути ціль - і далі.
  final bool tap;

  /// Можна натискати все (форму заповнюють); далі - коли з'явиться [waitFor].
  final bool free;
  final String? waitFor;

  /// Вільний крок у формі (вікні) з цією ціллю: форму закрили, не дійшовши
  /// до [waitFor] («Скасувати»), - урок повертається на крок назад.
  final String? form;

  /// Останній крок: «Завершити ✓».
  final bool done;

  /// Текст на великому шрифті (від 1.3, [finBigFont]), коли екран там
  /// малює інше (у «Фінансах» - смуга замість кільця).
  final String? bigFontText;

  /// «Далі» спершу закриває екран, відкритий попереднім кроком (повертає назад).
  final bool popOnNext;

  /// Крок «спробуй»: ціль можна торкатися (змінити шрифт тощо), далі - кнопкою «Далі».
  final bool tryIt;

  /// Останній крок: торкнутися цілі (напр., «Навчання» в меню) - урок пройдено
  /// (100%); сама ціль поза уроком не спрацьовує - з уроку повертаємось у «Навчання».
  final bool tapToFinish;

  const GuideStep.tap(this.target, this.text, {this.pic = LessonPic.smile})
    : tap = true,
      free = false,
      waitFor = null,
      form = null,
      done = false,
      bigFontText = null,
      popOnNext = false,
      tryIt = false,
      tapToFinish = false;

  /// Пасічник розповідає (ціль, якщо є, - лише підсвічена), «Продовжити».
  const GuideStep.look(this.text,
      {this.target, this.pic = LessonPic.smile, this.bigFontText, this.popOnNext = false})
    : tap = false,
      free = false,
      waitFor = null,
      form = null,
      done = false,
      tryIt = false,
      tapToFinish = false;

  /// Крок «спробуй»: пасічник просить щось зробити на цілі (її можна торкатися),
  /// потім «Далі».
  const GuideStep.tryIt(this.text, {required String this.target, this.pic = LessonPic.smile})
    : tap = false,
      free = false,
      waitFor = null,
      form = null,
      done = false,
      bigFontText = null,
      popOnNext = false,
      tryIt = true,
      tapToFinish = false;

  /// Вільний крок: натискати можна все, далі - коли на екрані з'явиться [waitFor].
  const GuideStep.free(
    this.text, {
    required String this.waitFor,
    this.target,
    this.form,
    this.pic = LessonPic.smile,
  }) : tap = false,
       free = true,
       done = false,
       bigFontText = null,
       popOnNext = false,
       tryIt = false,
      tapToFinish = false;

  const GuideStep.done(this.text, {this.target, this.pic = LessonPic.smile, this.tapToFinish = false})
    : tap = false,
      free = false,
      waitFor = null,
      form = null,
      done = true,
      bigFontText = null,
      popOnNext = false,
      tryIt = false;
}

/// Текст хмарки з розміткою: [кнопка] - виділено, {завдання} - напівжирно.
List<InlineSpan> guideSpans(String s) {
  final out = <InlineSpan>[];
  final re = RegExp(r'\[([^\]]+)\]|\{([^}]+)\}');
  var at = 0;
  for (final m in re.allMatches(s)) {
    if (m.start > at) out.add(TextSpan(text: s.substring(at, m.start)));
    out.add(
      m.group(1) != null
          ? GuideBubble.highlight(m.group(1)!)
          : GuideBubble.task(m.group(2)!),
    );
    at = m.end;
  }
  if (at < s.length) out.add(TextSpan(text: s.substring(at)));
  return out;
}

/// Позначка цілі уроку-екскурсії. Без уроку нічого не змінює.
class TourTarget extends StatefulWidget {
  final String name;
  final Widget child;
  const TourTarget(this.name, {super.key, required this.child});

  /// Показані зараз цілі.
  static final _all = <_TourTargetState>{};

  /// Ціль [name] на верхньому екрані (або null).
  static Rect? rectOf(String name) {
    Rect? best;
    for (final t in _all) {
      if (t.widget.name != name || !t.mounted) continue;
      final route = ModalRoute.of(t.context);
      if (route != null && !route.isCurrent) continue;
      final box = t.context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      best = box.localToGlobal(Offset.zero) & box.size;
    }
    return best;
  }

  /// Верх нижньої панелі екрана (глобально): цілі поза прокруткою, що стоять
  /// унизу одна над одною («+ Карта», «Згенерувати», поле вводу помічника…).
  /// Картка уроку стоїть над нею. Немає панелі - [screenBottom].
  /// [inset] - системний відступ знизу (панель навігації телефона): кнопка
  /// над ним усе одно «внизу».
  static double bottomBarTop(double screenBottom, {double inset = 0}) {
    final rects = <Rect>[];
    for (final t in _all) {
      if (!t.mounted) continue;
      final route = ModalRoute.of(t.context);
      if (route != null && !route.isCurrent) continue;
      if (Scrollable.maybeOf(t.context) != null) continue;
      final box = t.context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final r = box.localToGlobal(Offset.zero) & box.size;
      if (r.height < 160) rects.add(r);
    }
    var top = screenBottom;
    for (var changed = true; changed;) {
      changed = false;
      for (final r in rects) {
        if (r.top < top && r.bottom >= top - 40 - (top == screenBottom ? inset : 0)) {
          top = r.top;
          changed = true;
        }
      }
    }
    return top;
  }

  /// Ціль [name] у прокрутці й нижча за [limit] (глобально) - прокрутити так,
  /// щоб стала над карткою уроку.
  static void scrollAbove(String name, double limit) {
    for (final t in _all) {
      if (t.widget.name != name || !t.mounted) continue;
      final route = ModalRoute.of(t.context);
      if (route != null && !route.isCurrent) continue;
      final pos = Scrollable.maybeOf(t.context)?.position;
      final box = t.context.findRenderObject();
      if (pos == null || box is! RenderBox || !box.attached || !box.hasSize) continue;
      final r = box.localToGlobal(Offset.zero) & box.size;
      final by = r.bottom + 12 - limit;
      if (by <= 0 || pos.axis != Axis.vertical) continue;
      final to = (pos.pixels + by).clamp(pos.minScrollExtent, pos.maxScrollExtent);
      if (to != pos.pixels) pos.jumpTo(to);
    }
  }

  @override
  State<TourTarget> createState() => _TourTargetState();
}

class _TourTargetState extends State<TourTarget> {
  @override
  void initState() {
    super.initState();
    TourTarget._all.add(this);
  }

  @override
  void dispose() {
    TourTarget._all.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Вікно (форма) в уроці-екскурсії: відкривається всередині уроку
/// ([showLessonDialog]), тож картка пасічника лежить над ним і не ховається;
/// саме вікно стискається над карткою (вміст прокручується), щоб картка
/// нічого в ньому не закривала. Поза уроком - звичайне вікно.
Future<T?> showLessonDialog<T>({required BuildContext context, required WidgetBuilder builder}) {
  final inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
  return showDialog<T>(
    context: context,
    useRootNavigator: !inLesson,
    builder: (c) => !inLesson
        ? builder(c)
        : ValueListenableBuilder<double>(
            valueListenable: lessonBubbleTop,
            builder: (c, top, child) => LayoutBuilder(builder: (c, box) {
              // вікно уроку - на весь екран: низ області = низ екрана
              final h = box.maxHeight;
              final keyboard = MediaQuery.viewInsetsOf(c).bottom;
              // клавіатура відкрита - вікно над нею (картка під клавіатурою)
              final room = top > 0 && keyboard == 0 ? (h - top + 4).clamp(0.0, h / 2) : 0.0;
              return Padding(padding: EdgeInsets.only(bottom: room), child: child);
            }),
            child: Builder(builder: builder),
          ),
  );
}

/// Ціль уроку-екскурсії у вікні поверх уроку (форма списання тощо): затемнення
/// уроку туди не сягає, тож медовий ободок малює сама ціль - коли поточний
/// крок вказує на неї ([GuideHost.ringTarget]).
class TourRing extends StatelessWidget {
  final String name;
  final Widget child;
  final double radius;
  const TourRing(this.name, {super.key, required this.child, this.radius = 999});

  @override
  Widget build(BuildContext context) => TourTarget(name,
      child: ValueListenableBuilder<String?>(
          valueListenable: GuideHost.ringTarget,
          builder: (_, t, c) => HoneyRing(on: t == name, radius: radius, child: c!),
          child: child));
}

/// Урок-екскурсія з плиток «Навчання».
class GuidedLesson {
  final String id;
  final String Function() title;
  final String image;

  /// Кроки (тексти - з l10n, тож функція).
  final List<GuideStep> Function() steps;

  /// Наповнити пісочницю й повернути перший екран уроку.
  final Future<Widget> Function(Repository sandbox) start;

  const GuidedLesson({
    required this.id,
    required this.title,
    required this.image,
    required this.steps,
    required this.start,
  });
}

/// Запас у кінці списку під час уроку: щоб останній рядок можна було
/// прокрутити вище картки уроку. Ставити останнім елементом прокрутки.
class LessonSlack extends StatelessWidget {
  const LessonSlack({super.key});

  /// Іде урок-екскурсія - висота запасу, інакше 0.
  static final height = ValueNotifier<double>(0);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
      valueListenable: height, builder: (_, h, __) => SizedBox(height: h));
}

/// Маршрут уроку: власний навігатор з першим екраном і шар пасічника над ним.
class GuideHost extends StatefulWidget {
  final List<GuideStep> steps;
  final Widget first;
  final VoidCallback onExit;
  final VoidCallback onDone;

  /// Перейшли на крок [i] із [total] (для відсотка проходження).
  final void Function(int i, int total)? onStep;
  const GuideHost({
    super.key,
    required this.steps,
    required this.first,
    required this.onExit,
    required this.onDone,
    this.onStep,
  });

  /// Ціль поточного кроку (для [TourRing]); без уроку - null.
  static final ringTarget = ValueNotifier<String?>(null);

  @override
  State<GuideHost> createState() => GuideHostState();
}

class GuideHostState extends State<GuideHost>
    with SingleTickerProviderStateMixin {
  final _nav = GlobalKey<NavigatorState>();
  final _self = GlobalKey();
  late final Ticker _ticker;
  int _step = 0;

  /// Перший відкритий урок - біля кнопки виходу підпис на першому кроці.
  final bool _exitHint = LessonExitHint.take();
  Rect? _target;

  /// Висота нижньої панелі екрана (картка уроку - над нею).
  double _bar = 0;
  bool _finished = false;

  /// Форму вільного кроку вже показано (див. [GuideStep.form]).
  bool _formSeen = false;

  /// Коли форма зникла (час тікера): після «Зберегти» нова ціль з'являється
  /// не одразу, тож назад - лише якщо її так і нема.
  Duration? _formGone;

  int get step => _step;
  GuideStep get _cur => widget.steps[_step];

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
    LessonSlack.height.value = kLessonReserve;
    LessonLevel.reset(); // новий урок - картка з першого кроку на своєму рівні
    GuideHost.ringTarget.value = _cur.target;
  }

  @override
  void dispose() {
    LessonSlack.height.value = 0;
    GuideHost.ringTarget.value = null;
    _ticker.dispose();
    super.dispose();
  }

  /// Ціль у координатах шару.
  Rect? _local(String? name) {
    if (name == null) return null;
    final g = TourTarget.rectOf(name);
    final self = _self.currentContext?.findRenderObject();
    if (g == null || self is! RenderBox || !self.hasSize) return null;
    return self.globalToLocal(g.topLeft) & g.size;
  }

  void _tick(Duration now) {
    if (_finished) return;
    final s = _cur;
    if (s.free && s.waitFor != null && _local(s.waitFor) != null) {
      _go(_step + 1);
      return;
    }
    if (s.free && s.form != null) {
      if (_local(s.form) != null) {
        _formSeen = true;
        _formGone = null;
      } else if (_formSeen) {
        _formGone ??= now;
        if (now - _formGone! > const Duration(milliseconds: 1500)) {
          // форму закрили без збереження - крок назад, а не глухий кут
          _go(_prevStep());
          return;
        }
      }
    }
    final self = _self.currentContext?.findRenderObject();
    if (self is RenderBox && self.hasSize) {
      final bottom = self.localToGlobal(Offset(0, self.size.height)).dy;
      final bar = (bottom - TourTarget.bottomBarTop(bottom, inset: MediaQuery.viewPaddingOf(context).bottom))
          .clamp(0.0, self.size.height / 2);
      if ((bar - _bar).abs() > 0.5) setState(() => _bar = bar);
      // ціль у прокрутці під карткою - прокрутити вище
      final card = lessonBubbleTop.value;
      // запас у кінці списків - на висоту картки (на великому шрифті вона вища)
      if (card > 0) {
        final slack = (bottom - card + 12).clamp(kLessonReserve, bottom);
        if ((LessonSlack.height.value - slack).abs() > 1) LessonSlack.height.value = slack;
      }
      if (s.target != null && card > 0) TourTarget.scrollAbove(s.target!, card);
    }
    final r = _local(s.target);
    if (r != _target) setState(() => _target = r);
  }

  void _go(int i) {
    if (_finished) return;
    if (i >= widget.steps.length) return _done();
    setState(() {
      _step = i;
      _target = null;
      _formSeen = false;
      _formGone = null;
    });
    GuideHost.ringTarget.value = _cur.target;
    widget.onStep?.call(i, widget.steps.length);
  }

  void _done() {
    if (_finished) return;
    _finished = true;
    widget.onDone();
  }

  void _exit() {
    if (_finished) return;
    _finished = true;
    widget.onExit();
  }

  /// «Назад» в уроці: закриває відкритий екран і повертає на попередній крок
  /// (той, чия ціль знову на екрані); на першому екрані - крок назад, а з
  /// першого кроку - вихід із уроку.
  void _next() {
    if (!_cur.popOnNext) return _go(_step + 1);
    final from = _step;
    _nav.currentState?.maybePop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _step == from) _go(from + 1);
    });
  }

  void _back() {
    if (_finished) return;
    final nav = _nav.currentState;
    final popped = nav != null && nav.canPop();
    if (popped) {
      nav.pop();
    } else if (_step == 0) {
      _exit();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_finished) _go(_prevStep());
    });
  }

  int _prevStep() {
    for (var j = _step - 1; j >= 0; j--) {
      final s = widget.steps[j];
      if (s.free) continue; // вільні кроки чекають появи цілі й одразу б пішли вперед
      if (s.target == null || _local(s.target) != null) return j;
    }
    return 0;
  }

  bool _allows(Offset p) {
    final s = _cur;
    if (s.free) return true;
    if (s.tapToFinish) return false; // дотик ловить [_onUp]: урок пройдено
    return (s.tap || s.tryIt) && (_target?.contains(p) ?? false);
  }

  void _onUp(PointerUpEvent e) {
    final s = _cur;
    if (s.tapToFinish) {
      if (_target?.contains(e.localPosition) ?? false) _done();
      return;
    }
    if (!s.tap || !(_target?.contains(e.localPosition) ?? false)) return;
    final from = _step;
    // спершу відпрацює сама кнопка, потім - наступний крок
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _step == from) _go(from + 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _cur;
    final cue = LessonCue(
      screen: '',
      text: guideSpans(s.bigFontText != null && finBigFont(context) ? s.bigFontText! : s.text),
      pic: s.pic,
      onContinue: !s.tap && !s.free && !s.done ? _next : null,
      // крок «торкнись, щоб завершити» - без кнопки: завершує дотик по цілі
      onDone: s.done && !s.tapToFinish ? _done : null,
    );
    final pad = MediaQuery.paddingOf(context);
    // на весь екран: картка росте вгору від свого місця й ловить дотики цілком
    final scene = Stack(
      clipBehavior: Clip.none,
      // є нижня панель - картка й «Завершити» одразу над нею
      children: lessonPicScene(cue,
          onFinish: _exit,
          finishHint: _exitHint && _step == 0,
          // «Назад» - з другого кроку: повертає крок разом із тим, що він відкрив
          onBack: _step > 0 ? _back : null, bottomInset: _bar > 0 ? _bar - kToggleLessonBottom + 8 : 0),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _back();
      },
      child: LayoutBuilder(
        builder: (context, box) {
          return Stack(
            key: _self,
            children: [
              Positioned.fill(
                child: Navigator(
                  key: _nav,
                  onGenerateRoute: (_) =>
                      MaterialPageRoute<void>(builder: (_) => widget.first),
                ),
              ),
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerUp: _onUp,
                ),
              ),
              Positioned.fill(child: LessonGate(allow: _allows)),
              // «торкнись, щоб завершити»: ворота дотик не пропускають, тож його ловимо
              // над ними (сама ціль, напр. «Навчання» в меню, не спрацьовує)
              if (s.tapToFinish)
                Positioned.fill(
                  child: Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerUp: _onUp,
                  ),
                ),
              if (!s.free)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _ScrimPainter(_target)),
                  ),
                ),
              // картка уроку - завжди внизу (не стрибає нагору)
              Positioned.fill(
                bottom: pad.bottom,
                child: scene,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Затемнення з «вікном» навколо цілі й медовим ободком.
class _ScrimPainter extends CustomPainter {
  final Rect? hole;
  _ScrimPainter(this.hole);

  @override
  void paint(Canvas canvas, Size size) {
    final all = Path()..addRect(Offset.zero & size);
    final h = hole;
    if (h == null) {
      canvas.drawPath(
        all,
        Paint()..color = Colors.black.withValues(alpha: 0.45),
      );
      return;
    }
    final rr = RRect.fromRectAndRadius(h.inflate(6), const Radius.circular(16));
    canvas.drawPath(
      Path.combine(PathOperation.difference, all, Path()..addRRect(rr)),
      Paint()..color = Colors.black.withValues(alpha: 0.55),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..color = AppColors.create.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..color = AppColors.create
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_ScrimPainter old) => old.hole != hole;
}

/// Пісочниця для уроків-екскурсій: пасіка з вуликами (двоє чекають огляду).
Future<Apiary> seedGuideApiary(Repository repo) async {
  final existing = await repo.listApiaries();
  if (existing.isNotEmpty) return existing.first;
  final aid = await repo.addApiary('Пасіка');
  final ts = await repo.listTemplates();
  final hiveT =
      ts.where((t) => t.name == 'Вулик').firstOrNull ?? ts.firstOrNull;
  if (hiveT != null) {
    for (final x in [0, 2, 4]) {
      await repo.placeTemplate(aid, hiveT.cells, x, 0, name: hiveT.name);
    }
  }
  return (await repo.getApiary(aid))!;
}
