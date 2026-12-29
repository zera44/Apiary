import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../ui/common.dart';
import '../ui/fin_stack_row.dart' show finBigFont;
import '../ui/guide_bubble.dart';
import '../ui/mode_toggle.dart';
import '../ui/text_scale.dart';
import '../ui/theme.dart';
import 'auto_lessons.dart';
import 'lesson.dart';
import '../ui/keyboard_dialog.dart';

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

  /// Обрис цілі [name] (глобально): сам видимий елемент усередині цілі - перша
  /// плашка з тлом чи рамкою (картка, кнопка, пункт меню) - і її заокруглення.
  /// Ободок уроку йде по ньому, а не по прямокутнику цілі з відступами навколо.
  static (Rect, double)? shapeOf(String name) {
    final outer = rectOf(name);
    if (outer == null) return null;
    RenderBox? box;
    BuildContext? at;
    for (final t in _all) {
      if (t.widget.name != name || !t.mounted) continue;
      final route = ModalRoute.of(t.context);
      if (route != null && !route.isCurrent) continue;
      final b = t.context.findRenderObject();
      if (b is RenderBox && b.attached && b.hasSize) {
        box = b;
        at = t.context;
      }
    }
    if (box == null || at == null) return (outer, 16);
    final view = _viewOf(at);
    final found = _visual(box, 0);
    if (found == null) return (_visible(outer, view), 16);
    final (b, r) = found;
    final rect = b.localToGlobal(Offset.zero) & b.size;
    // знайшлась дрібниця всередині великої цілі (значок у картці, весь екран) -
    // ободок по самій цілі
    if (rect.width * rect.height < outer.width * outer.height * 0.5) return (_visible(outer, view), 16);
    final seen = _visible(rect, view);
    return (seen, r.clamp(0.0, seen.shortestSide / 2));
  }

  /// Видиме місце вертикальної прокрутки, у якій лежить ціль.
  static Rect? _viewOf(BuildContext context) {
    final sc = _scroller(context);
    if (sc == null || !sc.mounted || sc.position.axis != Axis.vertical) return null;
    final box = sc.context.findRenderObject();
    return box is RenderBox && box.attached && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
  }

  /// Ціль, вища за місце між шапкою й карткою (невисокий екран): ободок - лише по видимій частині,
  /// а не поверх шапки.
  static Rect _visible(Rect r, Rect? view) {
    if (view == null) return r;
    final top = r.top < view.top - 0.5 ? view.top + 6 : r.top;
    final bottom = r.bottom > view.bottom + 0.5 ? view.bottom - 6 : r.bottom;
    return bottom - top < 24 ? r : Rect.fromLTRB(r.left, top, r.right, bottom);
  }

  /// Перша плашка (тло чи рамка) під [o], не глибше за кілька рівнів.
  static (RenderBox, double)? _visual(RenderObject o, int depth) {
    if (depth > 12) return null;
    if (o is RenderBox && o.hasSize && o.size.width > 8 && o.size.height > 8) {
      final r = _radiusOf(o);
      if (r != null) return (o, r);
    }
    (RenderBox, double)? hit;
    o.visitChildren((c) => hit ??= _visual(c, depth + 1));
    return hit;
  }

  static double? _radiusOf(RenderBox o) {
    double fromBorder(BorderRadiusGeometry? b) =>
        b?.resolve(TextDirection.ltr).topLeft.x ?? 0;
    double fromShape(ShapeBorder s, Size size) => switch (s) {
          StadiumBorder() || CircleBorder() => size.shortestSide / 2,
          RoundedRectangleBorder(:final borderRadius) => fromBorder(borderRadius),
          ContinuousRectangleBorder(:final borderRadius) => fromBorder(borderRadius),
          _ => 0,
        };
    if (o is RenderDecoratedBox) {
      final d = o.decoration;
      if (d is BoxDecoration && (d.color != null || d.border != null || d.gradient != null)) {
        return d.shape == BoxShape.circle ? o.size.shortestSide / 2 : fromBorder(d.borderRadius);
      }
      if (d is ShapeDecoration) return fromShape(d.shape, o.size);
    }
    if (o is RenderPhysicalModel) {
      return o.shape == BoxShape.circle ? o.size.shortestSide / 2 : fromBorder(o.borderRadius);
    }
    if (o is RenderPhysicalShape) {
      final c = o.clipper;
      if (c is ShapeBorderClipper) return fromShape(c.shape, o.size);
    }
    return null;
  }

  /// Верх нижньої панелі екрана (глобально): цілі поза прокруткою, що стоять
  /// унизу одна над одною (жовтий «+», «Згенерувати», поле вводу помічника…).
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

  /// Список, який справді гортається: вкладені без своєї прокрутки (напр. рахунки, що
  /// перетягуються, всередині екрана) пропускаються.
  static ScrollableState? _scroller(BuildContext context) {
    var sc = Scrollable.maybeOf(context);
    while (sc != null && !sc.position.physics.shouldAcceptUserOffset(sc.position)) {
      final outer = Scrollable.maybeOf(sc.context);
      if (outer == null) return sc;
      sc = outer;
    }
    return sc;
  }

  /// Ціль [name] у прокрутці й нижча за [limit] (глобально) - прокрутити так,
  /// щоб стала над карткою уроку.
  static void scrollAbove(String name, double limit) {
    for (final t in _all) {
      if (t.widget.name != name || !t.mounted) continue;
      final route = ModalRoute.of(t.context);
      if (route != null && !route.isCurrent) continue;
      final sc = _scroller(t.context);
      final pos = sc?.position;
      final box = t.context.findRenderObject();
      if (pos == null || box is! RenderBox || !box.attached || !box.hasSize) continue;
      final r = box.localToGlobal(Offset.zero) & box.size;
      if (pos.axis != Axis.vertical) continue;
      var by = r.bottom + 12 - limit;
      var up = false;
      // «Назад»: екран лишився прокрученим нижче - ціль вище за верх прокрутки,
      // її не видно; прокрутити вгору, щоб верх цілі став у верху списку
      final view = sc?.context.findRenderObject();
      if (view is RenderBox && view.attached) {
        final viewTop = view.localToGlobal(Offset.zero).dy;
        if (r.bottom < viewTop + 24) {
          by = r.top - viewTop - 12;
          up = true;
        } else if (r.top < viewTop + 5 && by < 0) {
          // прокручено далі, ніж треба: верх цілі - назад на видне місце, низ лишається над карткою
          by = math.max(by, r.top - viewTop - 12);
          up = true;
        }
      }
      if (!up && by <= 0) continue;
      final to = (pos.pixels + by).clamp(pos.minScrollExtent, pos.maxScrollExtent);
      if (to != pos.pixels) pos.jumpTo(to);
    }
  }

  /// Ціль [name] - у формі зі спокійною прокруткою ([LessonCalmScroll]).
  static bool isCalm(String name) => _currentOf(name) != null && LessonCalmScroll.of(_currentOf(name)!);

  static BuildContext? _currentOf(String name) {
    for (final t in _all) {
      if (t.widget.name != name || !t.mounted) continue;
      if (ModalRoute.of(t.context)?.isCurrent ?? true) return t.context;
    }
    return null;
  }

  /// Форма: одним плавним рухом стати так, щоб ціль [name] була цілою між шапкою й карткою
  /// ([limit]), а прокручено було якнайменше (вміщується без прокрутки - форма знову з початку).
  static void settle(String name, double limit) {
    final context = _currentOf(name);
    final sc = context == null ? null : _scroller(context);
    final box = context?.findRenderObject();
    final view = sc?.context.findRenderObject();
    if (sc == null || box is! RenderBox || view is! RenderBox || !box.hasSize || !view.hasSize) return;
    final pos = sc.position;
    final r = box.localToGlobal(Offset.zero) & box.size;
    final viewTop = view.localToGlobal(Offset.zero).dy;
    // над карткою і над нижнім краєм самої форми (там прикріплена кнопка)
    final need = pos.pixels + r.bottom + 8 - math.min(limit, viewTop + view.size.height);
    // ободок не заходить на шапку
    final most = pos.pixels + r.top - viewTop - 8;
    final to = (need < most ? need : most).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if ((to - pos.pixels).abs() < 1) return;
    unawaited(pos.animateTo(to, duration: const Duration(milliseconds: 260), curve: Curves.easeInOutCubic));
  }

  /// Ціль [name] у прокрутці - прокрутити якнайвище: її верх - на [above] під верхом
  /// списку (розкритий розділ меню: пункт розділу й усі його підрозділи видно одразу).
  static void scrollToTop(String name, {double above = 0}) {
    for (final t in _all) {
      if (t.widget.name != name || !t.mounted) continue;
      final route = ModalRoute.of(t.context);
      if (route != null && !route.isCurrent) continue;
      final sc = Scrollable.maybeOf(t.context);
      final pos = sc?.position;
      final box = t.context.findRenderObject();
      final view = sc?.context.findRenderObject();
      if (pos == null || box is! RenderBox || view is! RenderBox || !box.attached || !box.hasSize) continue;
      if (pos.axis != Axis.vertical) continue;
      final by = box.localToGlobal(Offset.zero).dy - view.localToGlobal(Offset.zero).dy - above;
      if (by.abs() < 1) continue;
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
/// ([showLessonDialog]); поки воно відкрите, репліка - хмаринкою без пасічника
/// вгорі екрана ([LessonHint]), вікно - під нею, клавіатура знизу нічого з уроку
/// не ховає. Поза уроком - звичайне вікно.
Future<T?> showLessonDialog<T>({required BuildContext context, required WidgetBuilder builder}) {
  final inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
  return showAppDialog<T>(
    context: context,
    useRootNavigator: !inLesson,
    // в уроці: репліка - хмаринкою вгорі ([LessonHint]), вікно під нею
    builder: (c) => !inLesson ? builder(c) : LessonDialogScope(child: Builder(builder: builder)),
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

/// Форма уроку, що не смикається: поки їде клавіатура чи відкривається екран, список стоїть, а тоді
/// один раз плавно стає на місце ([TourTarget.settle]). Ставити навколо списку форми.
class LessonCalmScroll extends StatelessWidget {
  final Widget child;
  const LessonCalmScroll({super.key, required this.child});

  static bool of(BuildContext context) => context.findAncestorWidgetOfExactType<LessonCalmScroll>() != null;

  @override
  Widget build(BuildContext context) => child;
}

/// Урок-екскурсія, вільний крок (форма): торкатися можна лише [name] - того, про що репліка;
/// решта форми чекає свого кроку. null - на вільних кроках не чіпати зовсім. Поза уроком і на
/// інших кроках (там дотики пускає сам урок) нічого не змінює.
class LessonLock extends StatelessWidget {
  final String? name;
  final Widget child;
  const LessonLock(this.name, {super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final host = context.findAncestorStateOfType<GuideHostState>();
    if (host == null) return child;
    return ValueListenableBuilder<String?>(
      valueListenable: GuideHost.ringTarget,
      builder: (_, t, c) => IgnorePointer(ignoring: host.current.free && t != name, child: c),
      child: child,
    );
  }
}

/// Поле форми, що буває ціллю уроку-екскурсії: в уроці підпис - над полем (ободок закрив би його),
/// вписано не те - на місці підпису червона підказка [wrong]. Поза уроком - звичайне поле.
class LessonField extends StatelessWidget {
  final String name;
  final String label;
  final String? wrong;
  final Widget Function(String? label) field;
  const LessonField({super.key, required this.name, required this.label, this.wrong, required this.field});

  @override
  Widget build(BuildContext context) {
    if (context.findAncestorStateOfType<GuideHostState>() == null) return field(label);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(wrong ?? label,
          style: TextStyle(color: wrong != null ? AppColors.danger : AppColors.textMuted, fontSize: 13)),
      const SizedBox(height: 8),
      LessonLock(name, child: TourRing(name, radius: 12, child: field(null))),
    ]);
  }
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

  /// «Назад»: екрани самі скасовують дію кроку, на який повертаємось. Ключ - ціль
  /// кроку, для вільного - `free:<ціль чи waitFor>`. true - екран сам відкрив те, що
  /// було на тому кроці (форму, список), закривати нічого не треба.
  static final backHandlers = <Future<bool> Function(String key)>[];

  static String backKey(GuideStep s) =>
      s.free ? 'free:${s.target ?? s.waitFor}' : (s.target ?? '');

  /// Ціль поточного кроку (для [TourRing]); без уроку - null.
  static final ringTarget = ValueNotifier<String?>(null);

  @override
  State<GuideHost> createState() => GuideHostState();
}

class GuideHostState extends State<GuideHost>
    with SingleTickerProviderStateMixin {
  final _nav = GlobalKey<NavigatorState>();

  /// Скільки екранів відкрито в уроці (для «Назад»: повернути крок разом з екраном).
  late final _routes = _RouteCount();

  /// Для якого кроку й висоти картки ціль уже виводили; скільки кадрів ще стежити.
  String? _scrollKey;
  int _scrollFrames = 0;

  /// Форма ([LessonCalmScroll]): ще не поставлена на місце; відколи картка й ціль стоять нерухомо.
  bool _calmPending = false;
  String? _calmKey;
  Duration _calmSince = Duration.zero;

  /// Стан на початку кожного кроку: скільки екранів, чи відкрито меню, шрифт.
  final _at = <int, ({int routes, bool drawer, double scale})>{};

  /// Меню (шухляда) екрана уроку, якщо є.
  ScaffoldState? _scaffold() {
    ScaffoldState? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is ScaffoldState) {
        final r = ModalRoute.of(e);
        if (r == null || r.isCurrent) found = e.state as ScaffoldState;
        if (found != null) return;
      }
      e.visitChildElements(visit);
    }
    final ctx = _nav.currentContext;
    if (ctx is Element) ctx.visitChildElements(visit);
    return found;
  }
  final _self = GlobalKey();
  late final Ticker _ticker;
  int _step = 0;

  /// Перший відкритий урок - біля кнопки виходу підпис на першому кроці.
  final bool _exitHint = LessonExitHint.take();
  Rect? _target;

  /// Заокруглення цілі: ободок іде по її обрису ([TourTarget.shapeOf]).
  double _targetRadius = 16;

  /// Висота нижньої панелі екрана (картка уроку - над нею).
  double _bar = 0;
  bool _finished = false;

  /// Форму вільного кроку вже показано (див. [GuideStep.form]).
  bool _formSeen = false;

  /// Коли форма зникла (час тікера): після «Зберегти» нова ціль з'являється
  /// не одразу, тож назад - лише якщо її так і нема.
  Duration? _formGone;

  /// Скільки уроків-екскурсій зараз відкрито.
  static int _active = 0;

  int get step => _step;
  GuideStep get current => _cur;
  GuideStep get _cur => widget.steps[_step];

  @override
  void initState() {
    super.initState();
    _active++;
    _ticker = createTicker(_tick)..start();
    LessonSlack.height.value = kLessonReserve;
    LessonLevel.reset(); // новий урок - картка з першого кроку на своєму рівні
    GuideHost.ringTarget.value = _cur.target;
    // усі уроки - на найбільшому шрифті (обраний людиною рівень лишається)
    WidgetsBinding.instance.addPostFrameCallback((_) => AppTextScale.lessons.value++);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (AppTextScale.lessons.value > 0) AppTextScale.lessons.value--;
    });
    // після кадру: зараз дерево закривається, а на ці значення дивиться й екран, що лишається
    // (новий урок тим часом міг початися - його значень не чіпаємо)
    _active--;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_active > 0) return;
      LessonSlack.height.value = 0;
      GuideHost.ringTarget.value = null;
    });
    _ticker.dispose();
    super.dispose();
  }

  /// Ціль у координатах шару.
  /// Обрис цілі в координатах уроку (для ободка й дотику) і заокруглення.
  (Rect, double)? _localShape(String? name) {
    if (name == null) return null;
    final g = TourTarget.shapeOf(name);
    final self = _self.currentContext?.findRenderObject();
    if (g == null || self is! RenderBox || !self.hasSize) return null;
    return (self.globalToLocal(g.$1.topLeft) & g.$1.size, g.$2);
  }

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
      // ціль виводиться на початку кроку (і коли картка змінила висоту) - кілька кадрів,
      // поки екран розкладається; далі людина гортає вільно, урок її не повертає
      final key = '$_step:${card.round()}';
      if (key != _scrollKey) {
        _scrollKey = key;
        _scrollFrames = 20;
        _calmPending = true;
      }
      if (s.target != null && card > 0 && TourTarget.isCalm(s.target!)) {
        final at = '$key:${TourTarget.rectOf(s.target!)?.top.round()}';
        if (at != _calmKey) {
          _calmKey = at;
          _calmSince = now;
        } else if (_calmPending && now - _calmSince > const Duration(milliseconds: 90)) {
          _calmPending = false;
          TourTarget.settle(s.target!, card);
        }
      } else if (s.target != null && card > 0 && _scrollFrames > 0) {
        _scrollFrames--;
        // підрозділ меню («Загальне»): рядок «Налаштування» - угорі списку, підрозділи під ним
        if (s.target!.startsWith('nav-set-')) {
          TourTarget.scrollToTop('nav-settings-row');
        } else {
          TourTarget.scrollAbove(s.target!, card);
        }
      }
    }
    final sh = _localShape(s.target);
    if (sh?.$1 != _target || (sh?.$2 ?? 16) != _targetRadius) {
      setState(() {
        _target = sh?.$1;
        _targetRadius = sh?.$2 ?? 16;
      });
    }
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
    _remember(i);
  }

  /// Запам'ятати стан на початку кроку [i] (коли екран кроку вже відкрито).
  void _remember(int i) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _step != i) return;
      _at[i] = (routes: _routes.n, drawer: _scaffold()?.isDrawerOpen ?? false, scale: AppTextScale.value.value);
    });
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

  bool _backing = false;

  Future<void> _back() async {
    if (_finished || _backing) return;
    if (_step == 0) return _exit();
    final p = _step - 1;
    _backing = true;
    var reopened = false;
    try {
      final key = GuideHost.backKey(widget.steps[p]);
      for (final h in GuideHost.backHandlers.reversed.toList()) {
        if (await h(key)) {
          reopened = true;
          break;
        }
      }
    } finally {
      _backing = false;
    }
    if (!mounted || _finished || _step != p + 1) return;
    if (reopened) return _go(p);
    final was = _at[p];
    final nav = _nav.currentState;
    // «Назад» повертає попередній крок повністю: ті самі екрани, меню, шрифт
    // (а не «закрити, що відкрито, і шукати крок, чия ціль видна»)
    if (was != null && nav != null && _routes.n >= was.routes) {
      final sc = _scaffold();
      if (sc != null && sc.isDrawerOpen && !was.drawer) sc.closeDrawer();
      while (_routes.n > was.routes && nav.canPop()) {
        nav.pop();
      }
      if (AppTextScale.value.value != was.scale) unawaited(AppTextScale.restore(was.scale));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _finished) return;
        if (was.drawer && !(_scaffold()?.isDrawerOpen ?? true)) _scaffold()?.openDrawer();
        _go(p);
      });
      return;
    }
    // екрана кроку вже немає (напр., його закрило «Зберегти») - як раніше
    final popped = nav != null && nav.canPop();
    if (popped) nav.pop();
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
          onBack: _step > 0 ? _back : null, bottomInset: math.max(0, _bar - pad.bottom - kToggleLessonBottom + 8)),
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
                  observers: [_routes],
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
                    child: CustomPaint(painter: _ScrimPainter(_target, _targetRadius)),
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
  final double radius;
  _ScrimPainter(this.hole, this.radius);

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
    // ободок - по обрису цілі, на 5 від неї (як [HoneyRing])
    final rr = RRect.fromRectAndRadius(
        // ціль на весь екран - ободок усередині екрана, а не за його краями
        h.width >= size.width - 1 ? h.deflate(3) : h.inflate(5), Radius.circular(radius + 5));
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
  bool shouldRepaint(_ScrimPainter old) => old.hole != hole || old.radius != radius;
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

/// Лічильник відкритих екранів навігатора уроку.
class _RouteCount extends NavigatorObserver {
  int n = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => n++;
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => n--;
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => n--;
}
