import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter/scheduler.dart';

import '../icons/app_icons.dart';
import '../tutorial/guided.dart' show LessonCalmScroll;
import 'lesson_help_button.dart';
import 'icons.dart';
import 'menu_pill.dart';
import 'theme.dart';
import 'whole_words.dart';
import '../l10n/l10n.dart';
import 'keyboard_dialog.dart';
import 'lesson_blink.dart';

/// Кругла кнопка з іконкою, намальованою лініями.
class CircleIconButton extends StatelessWidget {
  final String icon;
  final Color bg;
  final Color iconColor;
  final double size;
  final VoidCallback? onPressed;
  final Color? disabledBg;
  final String? tooltip;

  const CircleIconButton({
    super.key,
    required this.icon,
    required this.bg,
    this.iconColor = Colors.white,
    this.size = 46,
    this.onPressed,
    this.disabledBg,
    this.tooltip,
  });

  /// Підпис для голосового диктора, коли [tooltip] не задано.
  static String? defaultLabel(String icon) => switch (icon) {
        'back_arrow' => tr.back,
        'close' => tr.close,
        'menu' => tr.menu,
        'trash' => tr.delete,
        'pencil' => tr.edit,
        'history' => tr.history,
        'qr' => tr.qrCode,
        'plus_circle' => tr.add,
        'rotate' => tr.rotate,
        'move' => tr.move,
        'arrow_left' => tr.earlier,
        'arrow_right' => tr.later,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final color = enabled ? bg : (disabledBg ?? bg.withValues(alpha: 0.45));
    // зона дотику не менша за 48×48, а кружечок - свого розміру (вигляд той самий)
    final box = size < 48 ? 48.0 : size;
    Widget btn = Material(
      type: MaterialType.transparency,
      child: InkResponse(
        onTap: onPressed,
        radius: size / 2 + 4,
        child: SizedBox.square(
          dimension: box,
          child: Center(
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: CustomPaint(
                painter: _IconPainter(icon, enabled ? iconColor : iconColor.withValues(alpha: 0.5)),
              ),
            ),
          ),
        ),
      ),
    );
    if (tooltip != null) {
      btn = Tooltip(message: tooltip!, child: btn);
    } else {
      final label = defaultLabel(icon);
      if (label != null) btn = Semantics(button: true, label: label, child: btn);
    }
    return btn;
  }
}

class _IconPainter extends CustomPainter {
  final String icon;
  final Color color;
  _IconPainter(this.icon, this.color);
  @override
  void paint(Canvas canvas, Size size) =>
      paintAppIcon(canvas, icon, size.center(Offset.zero), size.width, size.height, color);
  @override
  bool shouldRepaint(_IconPainter o) => o.icon != icon || o.color != color;
}

/// Невидима зона дотику навколо дрібної кнопки: не менша за [min]×[min]
/// (норма Android 48), а сама кнопка - свого розміру, вигляд не змінюється.
/// Підпис [label] - для голосового диктора (TalkBack).
class TapZone extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final double min;
  const TapZone({super.key, required this.child, required this.onTap, this.label, this.min = 48});

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: true,
        enabled: onTap != null,
        label: label,
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          excludeFromSemantics: true,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: min, minHeight: min),
            child: Center(widthFactor: 1, heightFactor: 1, child: ExcludeSemantics(child: child)),
          ),
        ),
      );
}

/// Заокруглена кнопка-пігулка з текстом.
/// Вибір одного з кількох (режим, вкладка, категорія, мітка, фільтр): один
/// вигляд у всьому додатку - обране медове, решта темні; висота 44, кут як у кнопок.
class ChoiceButton extends StatelessWidget {
  final String text;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Кружечок кольору чи іконка перед написом (необов'язково).
  final Widget? leading;

  /// Колір напису невибраної кнопки (для «+ …» - медовий).
  final Color? fg;
  const ChoiceButton(
      {super.key,
      required this.text,
      required this.selected,
      this.onTap,
      this.onLongPress,
      this.leading,
      this.fg});

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? AppColors.accent : AppColors.darkBtn,
        borderRadius: BorderRadius.circular(PillButton.kRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          // висота 44 - зона дотику перемикача (була 36)
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (leading != null) ...[leading!, const SizedBox(width: 6)],
                Flexible(
                  child: Text(text,
                      style: TextStyle(
                          color: selected ? Colors.white : (fg ?? AppColors.text),
                          fontSize: 13,
                          fontWeight: FontWeight.w500)),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Кнопка «+ …» (додати) всередині вмісту: рядок таблиці, нотатка, варіант у вікні - темна
/// пігулка з медовим текстом, висота 48, на всю ширину. Додати в сам список екрана - [AddFab].
class AddButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  const AddButton({super.key, required this.text, this.onPressed});

  @override
  Widget build(BuildContext context) => PillButton(
        text: text,
        bg: AppColors.darkBtn,
        fg: AppColors.create,
        height: 48,
        radius: 24,
        fontSize: 15,
        width: double.infinity,
        onPressed: onPressed,
      );
}

/// Жовтий «+» унизу праворуч: головна дія «додати» на екрані зі списком (пасіки, шаблони, склад,
/// фінанси, рахунки, перекази). Один на весь застосунок; дитина [Stack] екрана. Списку під ним -
/// запас [space] у кінці, щоб кнопка не закривала останнього рядка.
class AddFab extends StatelessWidget {
  /// Що додаємо: підказка за довгим дотиком і назва для диктора.
  final String label;
  final VoidCallback? onPressed;

  /// Обгортка самої кнопки (ціль уроку, ободок).
  final Widget Function(Widget button)? wrap;
  const AddFab({super.key, required this.label, required this.onPressed, this.wrap});

  static const double size = 64;
  static const double bottom = 24;

  /// Скільки місця лишити в кінці списку.
  static const double space = 100;

  @override
  Widget build(BuildContext context) => Positioned(
        // на планшеті - біля вмісту (він по центру), а не в кутку екрана
        right: 20 + math.max(0, (MediaQuery.sizeOf(context).width - kContentMaxWidth) / 2),
        bottom: bottom,
        child: (wrap ?? (w) => w)(Material(
          color: const Color(0xFFFBC02D),
          shape: const CircleBorder(),
          elevation: 4,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox.square(
              dimension: size,
              child: Tooltip(
                  message: label, child: const Icon(TablerIcons.plus, size: 36, color: Color(0xFF1D1611))),
            ),
          ),
        )),
      );
}

/// Головна дія екрана: велика кнопка зі значком і словом (60) - влучити в рукавицях і без окулярів.
class BigButton extends StatelessWidget {
  final IconData? icon;
  final String text;
  final Color bg;
  final Color fg;
  final VoidCallback? onPressed;
  const BigButton(
      {super.key, this.icon, required this.text, required this.bg, this.fg = Colors.white, required this.onPressed});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onPressed != null,
        child: Material(
          color: onPressed == null ? bg.withValues(alpha: 0.45) : bg,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60, minWidth: double.infinity),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (icon != null) ...[Icon(icon, size: 28, color: fg), const SizedBox(width: 10)],
                  Flexible(
                    child: Text(text,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: fg, fontSize: 16, height: 1.15, fontWeight: FontWeight.w700)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}

class PillButton extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;
  final VoidCallback? onPressed;
  final double height;
  final double radius;
  final double fontSize;
  final double? width;

  /// Замість напису - зрозуміла іконка (напис стає підказкою).
  final IconData? icon;

  const PillButton({
    super.key,
    this.icon,
    required this.text,
    required this.bg,
    this.fg = Colors.white,
    this.onPressed,
    this.height = 42,
    this.radius = 14,
    this.fontSize = 14,
    this.width,
    this.minHeight,
  });

  /// Не нижча за це (перемикачі-вкладки - 44, зона дотику); інакше - [height].
  final double? minHeight;

  /// Єдиний стиль кнопок: один розмір 48 (зона дотику); один кут для всіх.
  static double snapHeight(double h) => 48;
  static const kRadius = 14.0;

  /// Другорядні кнопки - одного кольору; вимкнений варіант перемикача - теж одного.
  static Color snapColor(Color c) {
    if (c == AppColors.roundBtn) return AppColors.neutralBtn;
    if (c == AppColors.typeBtn) return AppColors.darkBtn;
    return c;
  }

  @override
  Widget build(BuildContext context) {
    final snapped = snapHeight(height);
    final fontSize = snapped >= 48 ? 15.0 : (snapped >= 42 ? 14.0 : 13.0);
    final h = minHeight != null && minHeight! > snapped ? minHeight! : snapped;
    final bg = snapColor(this.bg);
    // висота - не менша за h: підпис у два рядки (великий шрифт) не обрізається
    return SizedBox(
      width: width,
      child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: h),
      child: Material(
        color: onPressed == null ? bg.withValues(alpha: 0.45) : bg,
        borderRadius: BorderRadius.circular(kRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          // heightFactor: 1 - висота за підписом (не розтягується на весь вільний простір)
          child: Center(
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: icon != null
                  ? Tooltip(message: text, child: Icon(icon, color: fg, size: 26))
                  // вузька кнопка: кілька слів - переноситься на другий рядок, одне
                  // слово - стискається (без «…» і без розриву слова навпіл)
                  : (text.trim().contains(RegExp(r'\s'))
                      ? Text(
                          text,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: fg,
                              fontSize: fontSize,
                              fontWeight: FontWeight.w500,
                              height: 1.1),
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            text,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                                color: fg, fontSize: fontSize, fontWeight: FontWeight.w500),
                          ),
                        )),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Кнопки [PillButton] в один ряд порівну; коли підпис якоїсь не вміщується в
/// свою частку (великий шрифт, вузьке вікно) - одна під одною на всю ширину,
/// а не стиснутий текст. Власна розкладка (а не LayoutBuilder): вікна
/// (AlertDialog) міряють ширину кнопок заздалегідь.
class ButtonRow extends MultiChildRenderObjectWidget {
  final double gap;
  ButtonRow({super.key, required List<PillButton> buttons, this.gap = 6, Widget Function(int i, Widget button)? wrap})
      : super(children: [for (var i = 0; i < buttons.length; i++) wrap == null ? buttons[i] : wrap(i, buttons[i])]);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderButtonRow(gap);

  @override
  void updateRenderObject(BuildContext context, _RenderButtonRow renderObject) => renderObject.gap = gap;
}

class _ButtonRowData extends ContainerBoxParentData<RenderBox> {}

class _RenderButtonRow extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _ButtonRowData>, RenderBoxContainerDefaultsMixin<RenderBox, _ButtonRowData> {
  _RenderButtonRow(this._gap);
  double _gap;
  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ButtonRowData) child.parentData = _ButtonRowData();
  }

  List<RenderBox> get _kids {
    final out = <RenderBox>[];
    var c = firstChild;
    while (c != null) {
      out.add(c);
      c = childAfter(c);
    }
    return out;
  }

  double _cell(double w, int n) => (w - _gap * (n - 1)) / n;

  /// Усі підписи вміщуються в рівні частки ширини [w].
  bool _row(double w) {
    final kids = _kids;
    if (kids.isEmpty || !w.isFinite) return true;
    final cell = _cell(w, kids.length);
    return kids.every((k) => k.getMaxIntrinsicWidth(double.infinity) <= cell + 0.5);
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      _kids.fold(0.0, (a, k) => math.max(a, k.getMinIntrinsicWidth(height)));

  @override
  double computeMaxIntrinsicWidth(double height) {
    final kids = _kids;
    if (kids.isEmpty) return 0;
    final widest = kids.fold(0.0, (a, k) => math.max(a, k.getMaxIntrinsicWidth(height)));
    return widest * kids.length + _gap * (kids.length - 1);
  }

  double _height(double w) {
    final kids = _kids;
    if (kids.isEmpty) return 0;
    if (_row(w)) {
      final cell = w.isFinite ? _cell(w, kids.length) : double.infinity;
      return kids.fold(0.0, (a, k) => math.max(a, k.getMaxIntrinsicHeight(cell)));
    }
    return kids.fold(0.0, (a, k) => a + k.getMaxIntrinsicHeight(w)) + _gap * (kids.length - 1);
  }

  @override
  double computeMinIntrinsicHeight(double width) => _height(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _height(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final w = constraints.maxWidth.isFinite ? constraints.maxWidth : computeMaxIntrinsicWidth(double.infinity);
    return constraints.constrain(Size(w, _height(w)));
  }

  @override
  void performLayout() {
    final kids = _kids;
    final w = constraints.maxWidth.isFinite ? constraints.maxWidth : computeMaxIntrinsicWidth(double.infinity);
    if (kids.isEmpty) {
      size = constraints.constrain(Size(w, 0));
      return;
    }
    if (_row(w)) {
      final cell = _cell(w, kids.length);
      var h = 0.0;
      for (final k in kids) {
        k.layout(BoxConstraints.tightFor(width: cell), parentUsesSize: true);
        h = math.max(h, k.size.height);
      }
      // однакова висота в ряду
      var x = 0.0;
      for (final k in kids) {
        if (k.size.height != h) k.layout(BoxConstraints.tightFor(width: cell, height: h), parentUsesSize: true);
        (k.parentData! as _ButtonRowData).offset = Offset(x, 0);
        x += cell + _gap;
      }
      size = constraints.constrain(Size(w, h));
    } else {
      var y = 0.0;
      for (final k in kids) {
        k.layout(BoxConstraints.tightFor(width: w), parentUsesSize: true);
        (k.parentData! as _ButtonRowData).offset = Offset(0, y);
        y += k.size.height + _gap;
      }
      size = constraints.constrain(Size(w, y - _gap));
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// Рядок «назва … значення» (сума, відсоток, стрілка). Поруч, коли найдовше
/// слово назви й значення вміщуються разом; інакше (великий шрифт, вузький
/// екран) - значення під назвою праворуч, щоб назва не рвалась посеред слова.
class NameValueRow extends StatelessWidget {
  final Widget name;
  final String nameText;
  final TextStyle nameStyle;

  /// Тексти під назвою, що не мають переноситись (суми) - теж мають уміститись.
  final List<(String, TextStyle)> nameKeep;
  final List<Widget> trailing;

  /// Тексти праворуч (для обміру) і ширина решти (значки, проміжки).
  final List<(String, TextStyle)> trailingTexts;
  final double trailingExtra;
  final double gap;
  const NameValueRow({
    super.key,
    required this.name,
    required this.nameText,
    required this.nameStyle,
    required this.trailing,
    required this.trailingTexts,
    this.nameKeep = const [],
    this.trailingExtra = 0,
    this.gap = 8,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      var tw = trailingExtra;
      for (final (t, st) in trailingTexts) {
        tw += textWidthOf(context, t, st);
      }
      var nw = widestWordOf(context, nameText, nameStyle);
      for (final (t, st) in nameKeep) {
        nw = math.max(nw, textWidthOf(context, t, st));
      }
      final fits = !box.maxWidth.isFinite || nw + gap + tw <= box.maxWidth;
      if (fits) {
        return Row(children: [Expanded(child: name), SizedBox(width: gap), ...trailing]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        name,
        const SizedBox(height: 4),
        // сума, ширша за весь рядок, - у два рядки, а не за край
        Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, children: trailing),
      ]);
    });
  }
}

/// Напівпрозора капсула з текстом (статус / попередження вгорі).
class CapsuleLabel extends StatelessWidget {
  final String text;
  final Color? bg;
  final Color? fg;
  const CapsuleLabel(this.text, {super.key, this.bg, this.fg});

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: text.isEmpty ? 0 : 1,
      duration: const Duration(milliseconds: 150),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: bg ?? AppColors.capsule,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(text,
            maxLines: 3, // великий шрифт: підказка редагування не обрізається
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: fg ?? AppColors.text, fontSize: 12)),
      ),
    );
  }
}

/// Товста заокруглена рамка навколо екрана (декоративна).
class ScreenFrame extends StatelessWidget {
  const ScreenFrame({super.key});
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(painter: _FramePainter(), size: Size.infinite),
      );
}

class _FramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const w = 6.0;
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(w / 2, w / 2, size.width - w, size.height - w),
      const Radius.circular(24),
    );
    canvas.drawRRect(
      r,
      Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = w,
    );
    // кути поза заокругленням
    final outer = Path()..addRect(Offset.zero & size);
    final inner = Path()..addRRect(r);
    canvas.drawPath(
      Path.combine(PathOperation.difference, outer, inner),
      Paint()..color = Colors.black,
    );
  }

  @override
  bool shouldRepaint(_FramePainter old) => false;
}

/// Місце помічника у верхньому правому куті: кругла кнопка поверх усіх
/// екранів (її ставить `AssistantHost`), там, де колись була шестерня.
/// Шапки екранів лишають під неї місце.
class AssistantSlot {
  static const size = 52.0;
  static const top = 6.0;
  static const right = 8.0;

  /// Висота шапки, у якій кнопка вміщується (як «козирьок» карти).
  static const headerHeight = 64.0;

  /// Кнопка зараз на екрані (крім часу, коли зверху вікно чи аркуш).
  static final shown = ValueNotifier<bool>(false);
}

/// Шапка з місцем під помічника: [builder] отримує, скільки місця (dp від
/// правого краю шапки) лишити під кнопку; 0 - не треба (кнопки немає або
/// шапка по центру широкого екрана й до кута не дістає).
class AssistantSlotSpace extends StatelessWidget {
  final Widget Function(BuildContext context, double reserve) builder;
  const AssistantSlotSpace({super.key, required this.builder});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: AssistantSlot.shown,
        builder: (context, on, _) => LayoutBuilder(builder: (context, box) {
          if (!on) return builder(context, 0);
          // шапка - по центру екрана ([ScreenColumn])
          final margin = (MediaQuery.sizeOf(context).width - box.maxWidth) / 2;
          final need = AssistantSlot.right + AssistantSlot.size + 6 - margin;
          return builder(context, need > 0 ? need : 0);
        }),
      );
}

/// Верхня панель екранів-списків: кнопка "назад", заголовок, дія праворуч
/// (а в самому куті - помічник, [AssistantSlot]).
class TopBar extends StatelessWidget {
  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;

  /// Якщо задано — зліва замість "назад" показується кнопка меню (три смужки).
  final VoidCallback? onMenu;

  /// Обгортка кнопки «назад» (урок: медовий ободок).
  final Widget Function(Widget back)? decorateBack;

  /// Якщо задано - зліва плашка «≡ назва ⌄» відкриває меню (замість стрілки «назад»).
  final VoidCallback? onTitleTap;

  /// Обгортка плашки меню (урок: ціль - сама плашка, а не вся шапка).
  final Widget Function(Widget pill)? decorateTitle;

  /// Ширина [trailing], коли там кілька кнопок: слово назви, що не вміщується між ними й «назад»,
  /// не рветься - назва стає рядком під кнопками.
  final double? trailingWidth;

  /// «?» - урок розділу, ліворуч від [trailing]. Назва не вміщується поруч - рядком нижче, праворуч.
  final LessonHelpButton? help;
  const TopBar(
      {super.key,
      this.help,
      this.trailingWidth,
      required this.title,
      this.onBack,
      this.trailing,
      this.onMenu,
      this.decorateBack,
      this.onTitleTap,
      this.decorateTitle});

  @override
  Widget build(BuildContext context) {
    final h = help != null && LessonHelpButton.visibleIn(context) ? help : null;
    return AssistantSlotSpace(
        builder: (context, reserve) => trailingWidth == null && h == null
            ? _bar(context, reserve, 0, null)
            : LayoutBuilder(builder: (context, box) => _bar(context, reserve, box.maxWidth, h)));
  }

  Widget _bar(BuildContext context, double reserve, double width, Widget? help) {
    // під помічника: шапка вища, праворуч - відступ до кнопки
    var height = reserve > 0 ? AssistantSlot.headerHeight : 52.0;
    // плашка меню вища за 52: без місця під помічника її не можна обрізати
    if (onTitleTap != null && height < AssistantSlot.headerHeight) height = AssistantSlot.headerHeight;
    final right = reserve > 14 ? reserve : 14.0;
    // меню навігації — як на карті: назва скраю, велика кнопка під нею ліворуч
    if (onBack == null && onMenu != null) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          height: height,
          child: Padding(
            padding: EdgeInsets.fromLTRB(22, 0, right, 0),
            child: Row(children: [
              Expanded(
                child: Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: AppColors.text, fontSize: 16, fontWeight: FontWeight.bold)),
              ),
              if (trailing != null) trailing!,
            ]),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 34),
            child: CircleIconButton(
          icon: 'menu',
          bg: AppColors.roundBtn,
          iconColor: AppColors.text,
          size: 48,
          tooltip: tr.menu,
          onPressed: onMenu,
        ),
          ),
        ),
      ]);
    }
    final titleStyle = TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.bold);
    final actions = (trailingWidth ?? 0) + (help == null ? 0 : LessonHelpButton.width);
    final below = actions > 0 &&
        onTitleTap == null &&
        widestWordOf(context, title, titleStyle) > width - 14 - right - 48 - actions;
    if (below) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        _row(height, right, help, titled: false),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Text(title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: titleStyle),
        ),
      ]);
    }
    // плашка меню: поля й ободок (27), «≡» і «⌄» з відступами (28 + 24); тісно - спершу без «⌄»
    final free = width - 14 - right - actions - 55 - widestWordOf(context, title, titleStyle);
    if (help != null && onTitleTap != null && free >= 0 && free < 24) {
      return _row(height, right, help, chevron: false);
    }
    if (help != null && onTitleTap != null && free < 0) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        _row(height, right, null, chevron: free + LessonHelpButton.width >= 24),
        Align(
          alignment: Alignment.centerRight,
          child: Padding(padding: const EdgeInsets.only(right: 14), child: help),
        ),
      ]);
    }
    // дві кнопки праворуч і вузький екран: теж спершу без «⌄»
    return _row(height, right, help, chevron: !(onTitleTap != null && actions > 0 && free < 24));
  }

  Widget _row(double height, double right, Widget? help, {bool titled = true, bool chevron = true}) {
    // висота шапки - мінімум: на великому шрифті плашка вища й росте, а не обрізається
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Padding(
        // плашка меню: запас зверху, щоб її ободок не впирався в край екрана
        padding: EdgeInsets.fromLTRB(14, onTitleTap != null ? 10 : 4, right, onTitleTap != null ? 6 : 4),
        child: Row(children: [
          if (onTitleTap != null)
            const SizedBox.shrink()
          else if (onBack != null)
            (decorateBack ?? (w) => w)(CircleIconButton(
              icon: 'back_arrow',
              bg: AppColors.roundBtn,
              iconColor: AppColors.text,
              size: 34,
              onPressed: onBack,
            ))
          else if (onMenu != null)
            CircleIconButton(
              icon: 'menu',
              bg: AppColors.roundBtn,
              iconColor: AppColors.text,
              size: 34,
              tooltip: tr.menu,
              onPressed: onMenu,
            )
          else
            const SizedBox(width: 34),
          if (onTitleTap != null)
            // замість стрілки «назад»: плашка «≡ назва ⌄» відкриває меню
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: (decorateTitle ?? (w) => w)(MenuPill(title: title, onTap: onTitleTap, chevron: chevron)),
              ),
            )
          else
            Expanded(
              child: !titled
                  ? const SizedBox.shrink()
                  : Text(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
            ),
          // без дії праворуч - назва по центру між «назад» і помічником
          if (help != null) help,
          trailing ?? SizedBox(width: help != null ? 0 : (48 - right).clamp(0, 34).toDouble()),
        ]),
      ),
    );
  }
}

/// Картка списку (шаблон / параметр / запис історії).
/// Найбільша ширина вмісту екранів-списків і форм: на планшеті вони не
/// розтягуються на весь екран, а стоять по центру (карта - на всю ширину).
const double kContentMaxWidth = 720;

/// Скільки рядків може зайняти поле повідомлення внизу розмови, щоб на екрані заввишки [height] (з відкритою
/// клавіатурою він низький) помістились і шапка, і саме поле.
int chatInputLines(BuildContext context, double height, int max) =>
    ((height - 200) / (MediaQuery.textScalerOf(context).scale(16) * 1.45)).floor().clamp(1, max);

/// Вміст екрана (верхня смуга й решта) - колонкою не ширшою за
/// [kContentMaxWidth], по центру. На телефоні - як звичайна колонка.
class ScreenColumn extends StatelessWidget {
  final List<Widget> children;
  const ScreenColumn({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
          child: MinHeight(300, child: Column(children: children)),
        ),
      );
}

/// Телефон боком із відкритою клавіатурою: місця лишається на палець, і шапка вилазила за край. Тоді весь екран
/// заввишки [height] гортається - поле, в яке пишуть, саме виїжджає над клавіатуру.
class MinHeight extends StatefulWidget {
  final double height;
  final Widget child;
  const MinHeight(this.height, {super.key, required this.child});

  @override
  State<MinHeight> createState() => _MinHeightState();
}

class _MinHeightState extends State<MinHeight> {
  /// Вміст той самий в обох виглядах: інакше поле втрачало б курсор, і клавіатура ховалась.
  final _body = GlobalKey();

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final body = KeyedSubtree(key: _body, child: widget.child);
        if (!box.hasBoundedHeight || box.maxHeight >= 240) return body;
        return SingleChildScrollView(child: SizedBox(height: widget.height, child: body));
      });
}

class ListCard extends StatelessWidget {
  final Widget child;
  final double height;
  const ListCard({super.key, required this.child, this.height = 66});
  @override
  Widget build(BuildContext context) => Container(
        // не нижча за [height]; більший шрифт - росте разом із текстом
        constraints: BoxConstraints(minHeight: height),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
        ),
        child: child,
      );
}

/// Власна квадратна позначка вибору (в стилі застосунку).
class CheckToggle extends StatelessWidget {
  final bool checked;
  final ValueChanged<bool>? onChanged;
  const CheckToggle({super.key, required this.checked, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? () => onChanged!(!checked) : null,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Opacity(
          opacity: enabled ? 1 : 0.6,
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: checked ? AppColors.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              border: checked ? null : Border.all(color: const Color(0xFF807061), width: 1.8),
            ),
            child: checked ? const AppIcon('check', color: Colors.white, size: 26) : null,
          ),
        ),
      ),
    );
  }
}

/// "Замочок" замість чекбокса: характеристика обов'язкова й завжди обрана.
class LockMark extends StatelessWidget {
  const LockMark({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(4),
      child: SizedBox(
        width: 26,
        height: 26,
        child: Tooltip(
          message: tr.requiredCharacteristic,
          child: AppIcon('lock', color: AppColors.textMuted, size: 26),
        ),
      ),
    );
  }
}

/// Кругла кнопка-зразок кольору (для типу даних "Колір").
class ColorTagSwatch extends StatelessWidget {
  final Color? fill; // null — "без кольору"
  final bool selected;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;
  const ColorTagSwatch(
      {super.key, this.fill, this.selected = false, this.onTap, this.tooltip, this.size = 38});

  @override
  Widget build(BuildContext context) {
    final swatch = GestureDetector(
      onTap: onTap,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _SwatchPainter(fill, selected)),
      ),
    );
    return tooltip == null ? swatch : Tooltip(message: tooltip!, child: swatch);
  }
}

class _SwatchPainter extends CustomPainter {
  final Color? fill;
  final bool selected;
  _SwatchPainter(this.fill, this.selected);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final muted = Paint()
      ..color = AppColors.textMuted
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    if (fill != null) {
      canvas.drawCircle(c, r * 0.78, Paint()..color = fill!);
      canvas.drawCircle(c, r * 0.78, muted);
    } else {
      canvas.drawCircle(c, r * 0.78, muted..strokeWidth = 2);
      canvas.drawLine(c + Offset(-r * 0.5, r * 0.5), c + Offset(r * 0.5, -r * 0.5), muted);
    }
    if (selected) {
      canvas.drawCircle(
        c,
        r * 0.96,
        Paint()
          ..color = AppColors.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  @override
  bool shouldRepaint(_SwatchPainter o) => o.fill != fill || o.selected != selected;
}

// ---------------------------------------------------------------------------
// Діалоги
// ---------------------------------------------------------------------------

/// Кнопки діалогу в один ряд, порівну: однаково в усіх вікнах додатка. На
/// великому шрифті, коли підпис не вміщується, - одна під одною ([ButtonRow]).
/// Кнопки вікна; з відкритою клавіатурою - або видно цілими, або сховані під нею ([KeyboardTuck]).
Widget dialogButtons(List<Widget> buttons) => KeyboardTuck(
    child: buttons.every((b) => b is PillButton)
        ? ButtonRow(buttons: buttons.cast<PillButton>(), gap: 8)
        : Row(
            children: [
              for (var i = 0; i < buttons.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: buttons[i]),
              ]
            ],
          ));

/// Підтвердження дії з третім станом: null - вікно закрили повз кнопки.
Future<bool?> showConfirmOrDismiss(
  BuildContext context, {
  required String text,
String? title, String? confirmText,
  bool danger = true,
String? cancelText,
}) async {
  final res = await showAppDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title ?? tr.confirmTitle),
      content: Text(text, style: TextStyle(color: AppColors.text)),
      actions: [
        dialogButtons([
          PillButton(
              text: cancelText ?? tr.cancel,
              bg: AppColors.neutralBtn,
              fg: AppColors.text,
              onPressed: () => Navigator.pop(ctx, false)),
          PillButton(
              text: confirmText ?? tr.delete,
              bg: danger ? AppColors.danger : AppColors.accent,
              onPressed: () => Navigator.pop(ctx, true)),
        ]),
      ],
    ),
  );
  return res;
}

/// Підтвердження дії. Повертає true, якщо підтверджено.
Future<bool> showConfirm(
  BuildContext context, {
  required String text,
  String? title,
  String? confirmText,
  bool danger = true,
  String? cancelText,
}) async =>
    await showConfirmOrDismiss(context,
        text: text, title: title, confirmText: confirmText, danger: danger, cancelText: cancelText) ??
    false;

/// Повідомлення з кнопкою "Гаразд".
Future<void> showInfo(BuildContext context, String text, {String title = '', String? okText}) {
  return showAppDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: title.isEmpty ? null : Text(title),
      content: Text(text, textAlign: TextAlign.center, style: TextStyle(color: AppColors.text)),
      actions: [
        dialogButtons([
          PillButton(text: okText ?? tr.ok, bg: AppColors.accent, onPressed: () => Navigator.pop(ctx)),
        ]),
      ],
    ),
  );
}

/// Запит тексту (перейменування). Повертає новий текст або null.
///
/// [validate] - текст помилки (тоді вікно не закривається) або null.
/// [wrap] - обгортка вікна (урок малює під ним пасічника), [decorate] -
/// обгортка кнопок ('save' / 'cancel'), напр. медовий ободок уроку.
Future<String?> showTextPrompt(BuildContext context,
    {required String title,
    required String initial,
    String? Function(String text)? validate,
    Widget Function(Widget dialog)? wrap,
    Widget Function(String which, Widget button)? decorate,
    void Function(String text)? onChanged,
    bool autofocus = true,
    bool dismissible = true}) {
  // початкова назва виділена: перше ж натискання клавіші замінює її
  final ctrl = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  var touched = false;
  String? error;
  return showAppDialog<String>(
    context: context,
    barrierDismissible: dismissible,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
      void save() {
        final v = ctrl.text.trim();
        final e = validate?.call(v);
        if (e != null) {
          setD(() => error = e);
          return;
        }
        Navigator.pop(ctx, v.isEmpty ? initial : v);
      }

      final dec = decorate;
      Widget deco(String which, Widget b) => dec == null ? b : dec(which, b);
      final dialog = AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          // [decorate] 'field' - напр. ободок уроку навколо поля
          deco(
              'field',
              TextField(
                controller: ctrl,
                autofocus: autofocus,
                // без автофокусу: перший дотик виділяє запропоновану назву - нову пишуть одразу
                onTap: autofocus
                    ? null
                    : () {
                        if (ctrl.text != initial || touched) return;
                        touched = true;
                        ctrl.selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
                      },
                style: TextStyle(color: AppColors.text),
                onChanged: (v) {
                  if (error != null) setD(() => error = null);
                  onChanged?.call(v.trim());
                },
                onSubmitted: (_) => save(),
              )),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.danger, fontSize: 12.5)),
            ),
        ]),
        actions: [
          dialogButtons([
            deco(
                'cancel',
                PillButton(
                    text: tr.cancel,
                    bg: AppColors.neutralBtn,
                    fg: AppColors.text,
                    onPressed: () => Navigator.pop(ctx))),
            deco('save', PillButton(text: tr.save, bg: AppColors.accent, onPressed: save)),
          ]),
        ],
      );
      final w = wrap;
      return w == null ? dialog : w(dialog);
    }),
  );
}

/// Діалог-сітка для вибору іконки. [withReset] — кнопка "Типова".
/// [elType] — тип об'єкта: 'hive' — лише іконки вуликів, 'obstacle' — лише
/// перешкод; null (обрано різне) — дві плитки: «Вулики» і «Перешкоди».
/// Повертає ('', null) для скидання, (key, key) для вибору, null — скасовано.
Future<(String?,)?> pickIcon(BuildContext context, {bool withReset = false, String? elType}) {
  Widget grid(BuildContext ctx, List<(String, String)> icons) =>
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final (key, label) in icons)
          CircleIconButton(
            icon: key,
            bg: AppColors.roundBtn,
            iconColor: AppColors.text,
            size: 52,
            tooltip: label,
            onPressed: () => Navigator.pop(ctx, (key,)),
          ),
      ]);
  // плитка-розділ: заголовок і сітка іконок у рамці
  Widget tile(BuildContext ctx, String title, List<(String, String)> icons) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.hive.withValues(alpha: 0.35)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: TextStyle(
                  color: AppColors.textMuted, fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          grid(ctx, icons),
        ]),
      );
  final hives = AppIcons.pickableIn('objects');
  final obstacles = AppIcons.pickableIn('obstacles');
  return showAppDialog<(String?,)>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(switch (elType) {
        'hive' => tr.iconHive,
        'obstacle' => tr.iconObstacle,
        _ => tr.iconChoose,
      }),
      content: SizedBox(
        width: 300,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (withReset) ...[
              PillButton(
                text: tr.iconDefault,
                bg: AppColors.roundBtn,
                fg: AppColors.text,
                height: 36,
                width: double.infinity,
                fontSize: 12,
                onPressed: () => Navigator.pop(ctx, (null,)),
              ),
              const SizedBox(height: 12),
            ],
            if (elType == 'hive')
              grid(ctx, hives)
            else if (elType == 'obstacle')
              grid(ctx, obstacles)
            else ...[
              tile(ctx, tr.hives, hives),
              const SizedBox(height: 10),
              tile(ctx, tr.obstacles, obstacles),
            ],
          ]),
        ),
      ),
    ),
  );
}

/// Діалог вибору кольору об'єкта. Результат як у [pickIcon].
Future<(String?,)?> pickObjectColor(BuildContext context, {bool withReset = false}) {
  return showAppDialog<(String?,)>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr.colorChoose),
      content: SizedBox(
        width: 300,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (withReset) ...[
            PillButton(
              text: tr.colorDefault,
              bg: AppColors.roundBtn,
              fg: AppColors.text,
              height: 36,
              width: double.infinity,
              fontSize: 12,
              onPressed: () => Navigator.pop(ctx, (null,)),
            ),
            const SizedBox(height: 12),
          ],
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (hex, name) in objectColorChoices)
              Tooltip(
                message: name,
                child: Material(
                  color: _hex(hex),
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.pop(ctx, (hex,)),
                    child: const SizedBox.square(dimension: 48),
                  ),
                ),
              ),
          ]),
        ]),
      ),
    ),
  );
}

Color _hex(String hex) => Color(int.parse('FF${hex.substring(1)}', radix: 16));

/// Вид повідомлення знизу: звичайне, помилка (червона смужка), готово (зелена).
enum SnackKind { info, error, done }

/// Текст повідомлення знизу в єдиному вигляді: для помилки й «готово» -
/// кольорова смужка зліва. Сам SnackBar оформлює тема додатка.
class SnackText extends StatelessWidget {
  final String text;
  final SnackKind kind;
  const SnackText(this.text, {super.key, this.kind = SnackKind.info});

  @override
  Widget build(BuildContext context) {
    final mark = switch (kind) {
      SnackKind.error => AppColors.danger,
      SnackKind.done => AppColors.grass,
      SnackKind.info => null,
    };
    final t = Text(text);
    if (mark == null) return t;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
            width: 4,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(color: mark, borderRadius: BorderRadius.circular(2))),
        Expanded(child: Align(alignment: Alignment.centerLeft, child: t)),
      ]),
    );
  }
}

/// Видалення без «Точно видалити?»: [hide] одразу прибирає з екрана, внизу —
/// «[message]» з кнопкою «Відмінити». Відмінили — [restore]; повідомлення
/// зникло (час минув, нове повідомлення, перехід) — [commit], справжнє
/// видалення.
Future<void> deleteWithUndo(
  BuildContext context, {
  required String message,
  required VoidCallback hide,
  required VoidCallback restore,
  required Future<void> Function() commit,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  hide();
  messenger.hideCurrentSnackBar();
  final ctrl = messenger.showSnackBar(SnackBar(
    content: SnackText(message),
    duration: const Duration(seconds: 5),
    // з дією SnackBar інакше висить, доки не натиснуть — а видалення має
    // завершитись само через 5 с
    persist: false,
    action: SnackBarAction(label: tr.undoDelete, onPressed: () {}),
  ));
  final reason = await ctrl.closed;
  if (reason == SnackBarClosedReason.action) {
    restore();
  } else {
    await commit();
  }
}

/// Урок: медовий ободок навколо кнопки, яку треба натиснути. Щойно ободок
/// з'являється, кнопку прокручує в поле зору (якщо вона у списку, що гортається).
class HoneyRing extends StatefulWidget {
  final bool on;
  final Widget child;
  final double radius;

  /// Без медової заливки всередині - лише ободок і сяйво назовні (вміст читається як завжди).
  final bool clear;
  const HoneyRing({super.key, required this.on, required this.child, this.radius = 999, this.clear = false});
  @override
  State<HoneyRing> createState() => _HoneyRingState();
}

class _HoneyRingState extends State<HoneyRing> {
  @override
  void initState() {
    super.initState();
    if (widget.on) _reveal();
  }

  @override
  void didUpdateWidget(HoneyRing old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on) _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
        // у формі уроку список на місце ставить сам урок - одним рухом
        if (mounted && !LessonCalmScroll.of(context)) {
          Scrollable.ensureVisible(context,
              alignment: 0.5, duration: const Duration(milliseconds: 250));
        }
      });

  @override
  Widget build(BuildContext context) {
    // ободок малюється ПОЗА кнопкою й нічого не зсуває (розмір той самий);
    // увімкнений ободок - ще й «вікно» в затемненні уроку (див. LessonScrim)
    return Stack(clipBehavior: Clip.none, children: [
      // без заливки: сяйво - під вмістом (він його закриває), ободок - поверх
      if (widget.clear)
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              boxShadow: [
                if (widget.on)
                  BoxShadow(color: AppColors.create.withValues(alpha: 0.5), blurRadius: 12, spreadRadius: 5)
              ],
            ),
          ),
        ),
      SpotlightHole(on: widget.on, radius: widget.radius, child: widget.child),
      if (widget.on)
        Positioned(
          left: -5,
          top: -5,
          right: -5,
          bottom: -5,
          child: IgnorePointer(
            // ободок блимає - видно, що натискати (чи куди писати)
            child: LessonTargetBlinker(
              builder: (context, light) => DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(widget.radius + 5),
                  border: Border.all(color: AppColors.create.withValues(alpha: 0.2 + 0.8 * light), width: 3),
                  boxShadow: [
                    if (!widget.clear)
                      BoxShadow(color: AppColors.create.withValues(alpha: 0.1 + 0.4 * light), blurRadius: 12)
                  ],
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}


/// Вкладки змінюються ще й свайпом: провели пальцем вліво - наступна,
/// вправо - попередня. Вертикальне гортання списків усередині не заважає.
class TabSwipe extends StatelessWidget {
  final int index;
  final int count;
  final ValueChanged<int> onChanged;
  final Widget child;
  const TabSwipe(
      {super.key,
      required this.index,
      required this.count,
      required this.onChanged,
      required this.child});

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v < -250 && index < count - 1) {
            onChanged(index + 1);
          } else if (v > 250 && index > 0) {
            onChanged(index - 1);
          }
        },
        child: child,
      );
}


/// Ціль уроку, яку не затемнювати: [LessonScrim] на тому ж екрані вирізає
/// навколо неї «вікно».
class SpotlightHole extends StatefulWidget {
  final Widget child;
  final double radius;

  /// false - звичайний віджет (так дерево не перебудовується, коли ціль
  /// вмикається й вимикається).
  final bool on;
  const SpotlightHole({super.key, required this.child, this.radius = 16, this.on = true});

  /// Усі зараз показані цілі.
  static final active = <SpotlightHoleState>{};

  @override
  State<SpotlightHole> createState() => SpotlightHoleState();
}

class SpotlightHoleState extends State<SpotlightHole> {
  ModalRoute<dynamic>? route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    route = ModalRoute.of(context);
  }

  @override
  void initState() {
    super.initState();
    SpotlightHole.active.add(this);
  }

  @override
  void dispose() {
    SpotlightHole.active.remove(this);
    super.dispose();
  }

  /// Рамка в глобальних координатах (або null, поки не викладено).
  Rect? get globalRect {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Урок: притемнює екран, крім цілей ([SpotlightHole] на тому ж екрані й
/// [extra]). Ставиться під пасічником із хмаркою - їх не затемнює.
/// Без цілей - нічого не малює.
class LessonScrim extends StatefulWidget {
  /// Ще цілі (у своїх координатах): клітинки карти тощо.
  final List<Rect> Function(RenderBox self)? extra;
  const LessonScrim({super.key, this.extra});

  @override
  State<LessonScrim> createState() => LessonScrimState();
}

class LessonScrimState extends State<LessonScrim> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  List<RRect> _holes = const [];

  /// «Вікна» в затемненні (у координатах завіси).
  List<RRect> get holes => _holes;

  @override
  void initState() {
    super.initState();
    // цілі рухаються разом із прокруткою й анімаціями - стежимо щокадру
    _ticker = createTicker((_) => _update())..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _update() {
    final self = context.findRenderObject();
    if (self is! RenderBox || !self.hasSize || !self.attached) return;
    final route = ModalRoute.of(context);
    final holes = <RRect>[];
    for (final h in SpotlightHole.active) {
      if (!h.mounted || !h.widget.on || h.route != route) continue;
      final g = h.globalRect;
      if (g == null) continue;
      final r = self.globalToLocal(g.topLeft) & g.size;
      holes.add(RRect.fromRectAndRadius(r.inflate(6), Radius.circular(h.widget.radius + 6)));
    }
    for (final r in widget.extra?.call(self) ?? const <Rect>[]) {
      holes.add(RRect.fromRectAndRadius(r.inflate(6), const Radius.circular(12)));
    }
    if (!_same(holes, _holes)) setState(() => _holes = holes);
  }

  static bool _same(List<RRect> a, List<RRect> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(painter: _ScrimPainter(_holes), child: const SizedBox.expand()),
      );
}

class _ScrimPainter extends CustomPainter {
  final List<RRect> holes;
  _ScrimPainter(this.holes);

  @override
  void paint(Canvas canvas, Size size) {
    if (holes.isEmpty) return;
    // «вікна» об'єднуємо: ціль і її сяйво перекриваються, а з even-odd
    // перекриття знову ставало темним
    Path? cut;
    for (final h in holes) {
      final hp = Path()..addRRect(h);
      cut = cut == null ? hp : Path.combine(PathOperation.union, cut, hp);
    }
    final p = Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), cut!);
    canvas.drawPath(p, Paint()..color = Colors.black.withValues(alpha: 0.55));
  }

  @override
  bool shouldRepaint(_ScrimPainter old) => old.holes != holes;
}
