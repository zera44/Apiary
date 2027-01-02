import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show HapticFeedback;

/// Урок: що блимає - те й натискати (чи туди писати). Крок із дією - блимає ободок цілі; крок-розповідь -
/// сама кнопка «Далі» (ободок тоді стоїть: торкатись його не треба).
class LessonBlink {
  /// У тестах вимкнено (нескінченний рух не дав би дочекатися спокою екрана).
  static bool enabled = true;

  /// Скільки кнопок «Далі» / «Завершити» зараз у картках уроку: є кнопка - блимає вона, а не ободок.
  static final nextButtons = ValueNotifier<int>(0);

  /// Торкнулись картки чи повз ціль: те, що треба натиснути, коротко блимає швидше.
  static final nudges = ValueNotifier<int>(0);
  static DateTime _last = DateTime(0);

  static void nudge() {
    final now = DateTime.now();
    if (now.difference(_last) < const Duration(milliseconds: 400)) return;
    _last = now;
    nudges.value++;
    HapticFeedback.mediumImpact();
  }
}

/// Будує [builder] із яскравістю 0..1: 1 - повністю видно. Не [active] чи в телефоні вимкнено
/// анімації - завжди 1.
class LessonBlinker extends StatefulWidget {
  final bool active;
  final Widget Function(BuildContext context, double light) builder;
  const LessonBlinker({super.key, required this.active, required this.builder});

  @override
  State<LessonBlinker> createState() => _LessonBlinkerState();
}

class _LessonBlinkerState extends State<LessonBlinker> with SingleTickerProviderStateMixin {
  static const _period = 1.2; // секунд на одне блимання (повільніше за межу мерехтіння 3 Гц)
  late final Ticker _ticker = createTicker(_tick);
  final _light = ValueNotifier<double>(1);
  Duration _was = Duration.zero;
  double _phase = 0;
  double _fast = 0; // скільки секунд ще блимати швидше

  @override
  void initState() {
    super.initState();
    LessonBlink.nudges.addListener(_nudged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(LessonBlinker old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final on = widget.active && LessonBlink.enabled && !MediaQuery.disableAnimationsOf(context);
    if (on == _ticker.isActive) return;
    if (on) {
      _was = Duration.zero;
      _phase = 0;
      _ticker.start();
    } else {
      _ticker.stop();
      // під час перебудови слухачів не чіпаємо: яскравість береться з [_ticker.isActive]
      _fast = 0;
    }
  }

  void _nudged() => _fast = 1;

  void _tick(Duration now) {
    final dt = (now - _was).inMicroseconds / 1e6;
    _was = now;
    _phase += dt / _period * (_fast > 0 ? 2.2 : 1);
    _fast = math.max(0, _fast - dt);
    _light.value = 0.5 + 0.5 * math.cos(_phase * 2 * math.pi);
  }

  @override
  void dispose() {
    LessonBlink.nudges.removeListener(_nudged);
    _ticker.dispose();
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: ValueListenableBuilder<double>(
            valueListenable: _light,
            builder: (context, v, _) => widget.builder(context, _ticker.isActive ? v : 1)),
      );
}

/// Ободок цілі: блимає, поки в картці уроку немає кнопки «Далі».
class LessonTargetBlinker extends StatelessWidget {
  final Widget Function(BuildContext context, double light) builder;
  const LessonTargetBlinker({super.key, required this.builder});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
      valueListenable: LessonBlink.nextButtons,
      builder: (context, n, _) => LessonBlinker(active: n == 0, builder: builder));
}

/// «Далі» / «Завершити» в картці уроку: навколо кнопки блимає світлий ободок.
class LessonNextButton extends StatefulWidget {
  final Widget child;
  const LessonNextButton({super.key, required this.child});

  @override
  State<LessonNextButton> createState() => _LessonNextButtonState();
}

class _LessonNextButtonState extends State<LessonNextButton> {
  bool _counted = false;

  /// Лічильник міняється після кадру: на нього дивляться ободки, що саме будуються.
  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _counted = true;
      LessonBlink.nextButtons.value++;
    });
  }

  @override
  void dispose() {
    if (_counted) SchedulerBinding.instance.addPostFrameCallback((_) => LessonBlink.nextButtons.value--);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        widget.child,
        Positioned(
          left: -4,
          top: -4,
          right: -4,
          bottom: -4,
          child: IgnorePointer(
            child: LessonBlinker(
              active: true,
              builder: (context, light) => DecoratedBox(
                decoration: ShapeDecoration(
                  shape: StadiumBorder(
                      side: BorderSide(color: const Color(0xFFF4E6D0).withValues(alpha: light * 0.9), width: 2)),
                ),
              ),
            ),
          ),
        ),
      ]);
}
