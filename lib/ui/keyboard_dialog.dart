import 'dart:ui' show FlutterView;

import 'package:flutter/material.dart';

import 'common.dart' show HoneyRing;
import 'guide_bubble.dart' show lessonBubbleTop;
import 'voice_input_bar.dart' show VoiceInputHost;

/// Урок: пауза в наборі числа, після якої вважаємо, що його дописали (клавіатура ховається).
const kLessonTypingPause = Duration(seconds: 2);

/// Вікно (діалог) з полями: клавіатура його не стискає й не зсуває - вікно лишається
/// того самого розміру й на тому самому місці. Поле, у якому пишуть, - над клавіатурою
/// (лише коли вона його закрила б, вікно піднімається рівно настільки); кнопки внизу
/// ([KeyboardTuck]) клавіатура закриває повністю, не наполовину.
///
/// Усі вікна застосунку відкриваються через [showAppDialog] - з цим правилом.
class KeyboardDialogScope extends StatefulWidget {
  final Widget child;
  const KeyboardDialogScope({super.key, required this.child});

  @override
  State<KeyboardDialogScope> createState() => _KeyboardDialogScopeState();
}

class _KeyboardDialogScopeState extends State<KeyboardDialogScope> with WidgetsBindingObserver {
  /// Підйом, коли його малює вкладене вікно ([KeyboardLiftTarget]): тоді картка уроку,
  /// що лежить поруч із вікном, лишається на місці.
  final lift = ValueNotifier<double>(0);
  bool _hasTarget = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // картка уроку стала над клавіатурою (на кілька кадрів пізніше) - перевірити ще раз
    lessonBubbleTop.addListener(_onCard);
    VoiceInputHost.barOverKeyboard.addListener(_onCard);
  }

  void _onCard() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    lessonBubbleTop.removeListener(_onCard);
    VoiceInputHost.barOverKeyboard.removeListener(_onCard);
    lift.dispose();
    super.dispose();
  }

  // клавіатура з'явилась чи сховалась - перевірити ще раз
  @override
  void didChangeMetrics() {
    if (mounted) setState(() {});
  }

  /// На скільки вікно піднято, щоб поле не опинилося під клавіатурою.
  double _lift = 0;

  void _check() {
    if (!mounted) return;
    final view = View.of(context);
    final kb = keyboardInset(view);
    if (kb <= 0) {
      if (_lift != 0) setState(() => _lift = 0);
      lift.value = 0;
      return;
    }
    final kbTop = coverTop(context) ?? view.physicalSize.height / view.devicePixelRatio - kb;
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null || ctx.findAncestorStateOfType<_KeyboardDialogScopeState>() != this) return;
    // усе поле, а не лише рядок тексту: поле в медовому ободку уроку - разом з ободком
    RenderObject? whole;
    (ctx as Element).visitAncestorElements((e) {
      final w = e.widget;
      if (w is TextField) whole ??= e.renderObject;
      if (w is HoneyRing) {
        whole = e.renderObject;
        return false;
      }
      return e.widget is! Dialog;
    });
    final box = whole ?? ctx.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final need = box.localToGlobal(Offset(0, box.size.height)).dy + 10 - kbTop;
    if (need > 0.5) {
      setState(() => _lift += need);
      lift.value = _lift;
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    return MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: Transform.translate(offset: Offset(0, _hasTarget ? 0 : -_lift), child: widget.child),
    );
  }
}

/// Саме вікно всередині [KeyboardDialogScope], яке піднімається (а не все разом з
/// карткою уроку поруч із ним). Без [KeyboardDialogScope] нічого не робить.
class KeyboardLiftTarget extends StatefulWidget {
  final Widget child;
  const KeyboardLiftTarget({super.key, required this.child});

  @override
  State<KeyboardLiftTarget> createState() => _KeyboardLiftTargetState();
}

class _KeyboardLiftTargetState extends State<KeyboardLiftTarget> {
  _KeyboardDialogScopeState? _scope;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scope = context.findAncestorStateOfType<_KeyboardDialogScopeState>();
    _scope?._hasTarget = true;
  }

  @override
  Widget build(BuildContext context) {
    final s = _scope;
    if (s == null) return widget.child;
    return ValueListenableBuilder<double>(
      valueListenable: s.lift,
      builder: (_, v, c) => Transform.translate(offset: Offset(0, -v), child: c),
      child: widget.child,
    );
  }
}

/// Кнопки вікна з полями: з відкритою клавіатурою їх або видно цілими, або клавіатура
/// закриває їх повністю. Край клавіатури посеред кнопок - кнопки опускаються під неї.
/// Поза [KeyboardDialogScope] нічого не робить.
class KeyboardTuck extends StatefulWidget {
  final Widget child;
  const KeyboardTuck({super.key, required this.child});

  @override
  State<KeyboardTuck> createState() => _KeyboardTuckState();
}

class _KeyboardTuckState extends State<KeyboardTuck> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    VoiceInputHost.barOverKeyboard.addListener(didChangeMetrics);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    VoiceInputHost.barOverKeyboard.removeListener(didChangeMetrics);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    if (mounted) setState(() {});
  }

  double _extra = 0;

  void _check() {
    if (!mounted) return;
    final b = context.findRenderObject();
    if (b is! RenderBox || !b.attached || !b.hasSize) return;
    final view = View.of(context);
    final kb = keyboardInset(view);
    if (kb <= 0) {
      if (_extra != 0) setState(() => _extra = 0);
      return;
    }
    // в уроці картка пасічника стоїть над клавіатурою: кнопки, що зачепили картку,
    // опускаються аж під клавіатуру (у щілину між карткою й клавіатурою не визирають)
    final kbTop = view.physicalSize.height / view.devicePixelRatio - kb;
    final cover = coverTop(context) ?? kbTop;
    // місце кнопок (без зсуву: зсув - лише малюнок, розкладку не міняє)
    final top = b.localToGlobal(Offset.zero).dy;
    final bottom = top + b.size.height;
    // край клавіатури (чи картки над нею) посеред кнопок - опустити їх повністю під клавіатуру
    final extra = top < kbTop && bottom > cover + 0.5 ? kbTop - top + 4 : 0.0;
    if ((extra - _extra).abs() > 0.5) setState(() => _extra = extra);
  }

  @override
  Widget build(BuildContext context) {
    if (context.findAncestorStateOfType<_KeyboardDialogScopeState>() == null) return widget.child;
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    // зсув униз лише малюнком: вікно не росте (і не вилазить за екран)
    return Transform.translate(offset: Offset(0, _extra), child: widget.child);
  }
}

/// Висота клавіатури для застосунку (логічні пікселі): системна клавіатура
/// і наша смужка «Голосовий ввід» над нею (та лежить поверх вмісту, тож
/// картка уроку й поле мають стояти над нею). 0 - клавіатури немає.
double keyboardInset(FlutterView view) {
  final kb = view.viewInsets.bottom / view.devicePixelRatio;
  return kb <= 0 ? 0 : kb + VoiceInputHost.barOverKeyboard.value;
}

/// Верх клавіатури на екрані (null - клавіатури немає); в уроці - верх картки
/// пасічника, якщо вона вища (картка стоїть над клавіатурою).
double? coverTop(BuildContext context) {
  final view = View.of(context);
  final kb = keyboardInset(view);
  if (kb <= 0) return null;
  var top = view.physicalSize.height / view.devicePixelRatio - kb;
  final card = lessonBubbleTop.value;
  if (card > 0 && card < top) top = card;
  return top;
}

/// Картка уроку з відкритою клавіатурою: стоїть одразу над нею (низ картки - над
/// краєм клавіатури); без клавіатури - на своєму місці.
class KeyboardAvoid extends StatefulWidget {
  final Widget child;
  const KeyboardAvoid({super.key, required this.child});

  @override
  State<KeyboardAvoid> createState() => _KeyboardAvoidState();
}

class _KeyboardAvoidState extends State<KeyboardAvoid> with WidgetsBindingObserver {
  double _pad = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    VoiceInputHost.barOverKeyboard.addListener(didChangeMetrics);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    VoiceInputHost.barOverKeyboard.removeListener(didChangeMetrics);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    if (mounted) setState(() {});
  }

  void _check() {
    if (!mounted) return;
    final b = context.findRenderObject();
    if (b is! RenderBox || !b.attached || !b.hasSize) return;
    final view = View.of(context);
    final kb = keyboardInset(view);
    final kbTop = view.physicalSize.height / view.devicePixelRatio - kb;
    // низ місця картки (підйом - відступ усередині знизу, тож низ блоку не змінюється)
    final bottom = b.localToGlobal(Offset(0, b.size.height)).dy;
    final pad = kb <= 0 ? 0.0 : (bottom - (kbTop - 6)).clamp(0.0, double.infinity);
    if ((pad - _pad).abs() > 0.5) setState(() => _pad = pad);
    // поки клавіатура відкрита, місце картки ще може змінитись без перебудови цього віджета
    // (рівень уроку, вікно піднялось, клавіатура доїжджає) - перевіряти на кожному кадрі
    if (kb > 0 || _pad > 0) WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    return Padding(padding: EdgeInsets.only(bottom: _pad), child: widget.child);
  }
}

/// [showDialog] застосунку: вікно в [KeyboardDialogScope] (клавіатура не стискає вікно).
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  bool useSafeArea = true,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
}) =>
    showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor,
      barrierLabel: barrierLabel,
      useSafeArea: useSafeArea,
      useRootNavigator: useRootNavigator,
      routeSettings: routeSettings,
      builder: (c) => KeyboardDialogScope(child: Builder(builder: builder)),
    );
