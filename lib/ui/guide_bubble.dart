import 'dart:async';
import 'dart:math' as math;

import 'whole_words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'common.dart';
import 'lesson_blink.dart';
import 'keyboard_dialog.dart' show KeyboardAvoid, KeyboardLiftTarget, keyboardInset;
import 'mode_toggle.dart';
import 'theme.dart';
import 'voice_input_bar.dart' show VoiceInputHost;
import '../l10n/l10n.dart';

/// Урок: де стоїть пасічник (над «Редагувати») і його малюнок — однакові
/// на всіх кроках.
/// Пасічник спирається руками на кнопку «Редагувати» (вона: ліворуч 16,
/// знизу 18, 150 × 50): руки трохи заходять на її верхній край, сам —
/// посередині кнопки.
const kLessonOnButtonBottom = 58.0;
const kLessonOnButtonLeft = 31.0;
const kLessonBeekeeper = 'assets/guide/beekeeper_on_toggle.webp';

/// Коли кнопки «Редагувати» немає (редагування, вибір шаблону, форма огляду)
/// — пасічник спирається на свою «стійку» (малюнок у тому ж масштабі, вищий).
/// Пасічник по пояс, руки спираються на перемикач режимів унизу ліворуч.
const kLessonBeekeeperLeaning = 'assets/guide/beekeeper_on_toggle.webp';
const kLessonLeaningHeight = 170.0;

/// Пасічник із бджолами-пігулками - вибір «синя / червона пігулка».
const kLessonBeekeeperPills = 'assets/guide/beekeeper_pills.webp';
/// Покусаний пасічник по пояс - спирається на кнопку «Далі» в меню-огляді.
const kLessonBeekeeperStung = 'assets/guide/beekeeper_stung.webp';
/// Пасічник за ноутбуком - «Склад» в огляді меню.
const kLessonBeekeeperLaptop = 'assets/guide/beekeeper_laptop.webp';
/// Пасічник із газетою - «Історія» в огляді меню.
const kLessonBeekeeperNewspaper = 'assets/guide/beekeeper_newspaper.webp';
/// Пасічник із шаблонами - «Налаштування» в огляді меню.
const kLessonBeekeeperTemplates = 'assets/guide/beekeeper_templates.webp';
/// Пасічник-професор - «Навчання» в огляді меню.
const kLessonBeekeeperProfessor = 'assets/guide/beekeeper_professor.webp';
/// Пасічник із поштовою скринькою та бджолою - «Зворотний зв'язок» в огляді меню.
const kLessonBeekeeperMailbox = 'assets/guide/beekeeper_mailbox_bee.webp';
/// Покусаний ведмедик по пояс - лапи на перемикачі режимів (як і пасічник).
const kLessonBear = 'assets/guide/bear_on_toggle.webp';

/// Підказка режиму навчання: пасічник-провідник (малюнок автора,
/// assets/guide) зліва і «хмарка» з текстом справа.
class GuideBubble extends StatelessWidget {
  /// Текст підказки; виділені слова — через [GuideBubble.highlight].
  final List<InlineSpan> text;
  final String? image; // null — лише хмарка (пасічник стоїть окремо)

  /// Під хмаркою (у проміжку між нею й низом пасічника) — наприклад,
  /// «Пропустити».
  final Widget? below;

  /// Над хмаркою, праворуч (напр., «завершити навчання», коли під нею кнопка).
  final Widget? above;

  /// Висота пасічника (компактна підказка — менша).
  final double imageHeight;

  /// Висота проміжку під хмаркою (до низу пасічника); 0 - за висотою [below].
  final double gap;
  const GuideBubble(
      {super.key,
      required this.text,
      this.image = 'assets/guide/beekeeper.webp',
      this.below,
      this.above,
      this.imageHeight = 170,
      this.gap = 70,
      this.imageLeft = 12});

  /// Відступ пасічника від лівого краю.
  final double imageLeft;

  /// Знак (до 2 символів без літер і цифр: «+», «≡», «−») не відривається від
  /// наступного слова: «+ Група» не рветься на «+» і «Група» (нерозривний пробіл).
  static String keepShort(String s) => s.replaceAllMapped(
      RegExp(r'(^|\s)([^\p{L}\p{N}\s]{1,2}) ', unicode: true), (m) => '${m[1]}${m[2]}\u00A0');

  /// Назва кнопки в тексті підказки: іншим кольором і жирним.
  static TextSpan highlight(String s) => TextSpan(
        text: keepShort(s),
        style: TextStyle(color: AppColors.create, fontWeight: FontWeight.w800),
      );

  /// Те саме, але напівжирним — для завдання, а не назви кнопки.
  static TextSpan task(String s) => TextSpan(
        text: keepShort(s),
        style: TextStyle(color: AppColors.create, fontWeight: FontWeight.w600),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: imageLeft, right: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        if (image != null) ...[
          Image.asset(image!, height: imageHeight, filterQuality: FilterQuality.medium),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (above != null) Align(alignment: Alignment.centerRight, child: above),
            CustomPaint(
              painter: _BubblePainter(fill: AppColors.popupBg, border: AppColors.create),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 14, 14),
                // слово не рветься навпіл на великому шрифті - текст трохи менший
                child: WholeWordsText(
                  TextSpan(children: text),
                  style: TextStyle(color: AppColors.text, fontSize: 15, height: 1.35),
                ),
              ),
            ),
            // gap 0 - те, що під хмаркою, займає свою висоту (кнопка-малюнок)
            if (gap <= 0 && below != null)
              below!
            else
              SizedBox(height: gap, child: Center(child: below)),
          ]),
        ),
      ]),
    );
  }
}

/// Хмарка пасічника (як у [GuideBubble]) навколо довільного вмісту - напр.,
/// відповідь у чаті помічника.
class SpeechBubble extends StatelessWidget {
  final Widget child;
  final Color? border;
  const SpeechBubble({super.key, required this.child, this.border});

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _BubblePainter(fill: AppColors.popupBg, border: border ?? AppColors.create),
        child: Padding(padding: const EdgeInsets.fromLTRB(22, 12, 14, 12), child: child),
      );
}

/// Заокруглена хмарка з «хвостиком» ліворуч (до пасічника).
class _BubblePainter extends CustomPainter {
  final Color fill;
  final Color border;
  _BubblePainter({required this.fill, required this.border});

  static const tail = 10.0;

  Path _shape(Size s) {
    final body = RRect.fromRectAndRadius(
        Rect.fromLTWH(tail, 0, s.width - tail, s.height), const Radius.circular(16));
    final y = s.height * 0.62;
    final tip = Path()
      ..moveTo(tail + 1, y - 9)
      ..lineTo(0, y + 6)
      ..lineTo(tail + 1, y + 5)
      ..close();
    return Path.combine(PathOperation.union, Path()..addRRect(body), tip);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = _shape(size);
    canvas.drawPath(p, Paint()..color = fill);
    canvas.drawPath(
        p,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_BubblePainter old) => old.fill != fill || old.border != border;
}

/// Хто стоїть в уроці: пасічник спирається на «Редагувати», на свою «стійку»
/// (кнопки немає) чи замість нього — ведмежа-помічник.
enum LessonPose { onButton, leaning, newspaper, pills, bear }

/// Урок: персонаж на ОДНОМУ місці (не стрибає між кроками й вікнами) і хмарка
/// праворуч від нього. Обидва малюнки пасічника — в одному масштабі, тож
/// голова й руки лишаються там самі; змінюється лише те, на що він спирається.
/// [bottomInset] — нижній системний відступ (у вікнах, що на весь екран).
List<Widget> lessonScene({
  required LessonPose pose,
  List<InlineSpan>? text,
  Widget? below,
  VoidCallback? onTap,
  double bottomInset = 0,
  bool? toggleEditing,
  VoidCallback? onFinish,

  /// «Далі» в хмарці, поруч - менша «Завершити»;
  /// [done] - у кінці уроку: лише жовта «Завершити».
  VoidCallback? onContinue,
  bool done = false,

  /// Хмарка поверх вікна на весь екран (картка вулика, форма огляду): її нижній
  /// край - на цій висоті (над кнопками вікна), копії перемикача немає,
  /// «Завершити» - у хмарці.
  double? overBottom,

  /// «Назад» - стрілочка зліва вгорі в хмарці: крок уроку назад (null - немає).
  VoidCallback? onBack,

  /// Підпис біля кнопки виходу: «завершити урок можна будь-коли».
  bool finishHint = false,
}) {
  final base = kLessonOnButtonBottom + bottomInset;
  final finish = onFinish == null ? null : LessonFinishLink(onPressed: onFinish);
  if (pose == LessonPose.pills) {
    return _pillsScene(text: text, below: below, onTap: onTap, base: base, finish: finish);
  }
  // хмарка завжди на одному місці - унизу на всю ширину, над перемикачем режимів;
  // персонаж - кружечком у хмарці (не закриває кнопок і не рве слів)
  final avatar = pose == LessonPose.bear ? kLessonBear : kLessonBeekeeper;
  final buttons = <Widget>[
    if (onContinue != null && done)
      LessonBubbleButton(label: tr.finish, icon: TablerIcons.check, onPressed: onContinue)
    else if (onContinue != null)
      LessonBubbleButton(label: tr.nextAction, icon: TablerIcons.chevron_right, onPressed: onContinue),
  ];
  // «Завершити» - не в хмарці, а внизу праворуч поруч із перемикачем: хмарка
  // нижча, кнопка завжди на одному місці
  // на всіх кроках уроку (крім фіналу, де вже є жовта «Завершити» з галочкою)
  // «Завершити» - у хмарці праворуч угорі (навпроти «Назад»), на всіх кроках,
  // крім фіналу, де вже є жовта «Завершити» з галочкою
  final cardFinish = !done && finish != null ? onFinish : null;
  final interactive =
      onTap != null || below != null || buttons.isNotEmpty || onBack != null || cardFinish != null;
  return [
    // решта екрана притемнена, крім цілей у медовому ободку
    const Positioned.fill(child: LessonScrim()),
    // у вікнах уроку перемикача карти не видно — малюємо його копію
    if (toggleEditing != null && pose != LessonPose.onButton && overBottom == null)
      Positioned(
        left: kToggleLeft,
        bottom: kToggleLessonBottom + bottomInset,
        child: IgnorePointer(child: ModeToggle(editing: toggleEditing, decorative: true)),
      ),
    if (text != null || buttons.isNotEmpty)
      Builder(
        builder: (context) => ValueListenableBuilder<int>(
          valueListenable: lessonDialogOpen,
          // поверх цього екрана відкрите вікно уроку зі своєю карткою - тут картки немає (одна на екрані)
          builder: (context, _, __) => lessonDialogShowing() && !(ModalRoute.of(context)?.isCurrent ?? true)
              ? const SizedBox.shrink()
              : Positioned(
          left: 8,
          right: 8,
          top: MediaQuery.paddingOf(context).top + 60,
          bottom: overBottom ?? kLessonBubbleBottom + bottomInset,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: MediaQuery.sizeOf(context).width - 16,
                child: Material(
                  type: MaterialType.transparency,
                  child: LessonBubbleTop(
                    // відкрита клавіатура - картка одразу над нею
                    child: KeyboardAvoid(
                      child: LessonCard(
                      avatar: avatar,
                      text: text,
                      below: below,
                      buttons: buttons,
                      onTap: onTap,
                      ignore: !interactive,
                      mascot: true,
                      onBack: onBack,
                      onFinish: cardFinish,
                      finishHint: finishHint ? tr.lessonExitHint : null,
                      steady: false,
                    )),
                  ),
                ),
              ),
            ),
          ),
        ),
        ),
      ),
  ];
}

/// Пасічник у хмарці уроку - цілим малюнком, в одному масштабі для всіх:
/// малюнки намальовані в різних масштабах, тож кожен зводиться так, щоб криси
/// капелюха були однієї ширини (пасічник - одного розміру), без обрізання.
class MascotBust extends StatelessWidget {
  final String asset;
  /// Менший - лише на найнижчих телефонах ([LessonCard]).
  final double scale;
  const MascotBust(this.asset, {super.key, this.scale = 1});

  /// Ширина крис капелюха на екрані.
  static const double _brim = 56;

  /// Найменша висота місця під пасічника (звичайний пасічник «Базових понять»).
  static const double height = 88;

  /// Малюнок: ширина й висота, ширина крис капелюха (px малюнка).
  static const _geo = <String, (double, double, double)>{
    'assets/guide/beekeeper_on_toggle.webp': (500, 709, 452),
    'assets/guide/beekeeper_stung.webp': (500, 709, 452),
    'assets/guide/beekeeper_blueprint.webp': (506, 802, 452),
    'assets/guide/beekeeper_scheming.webp': (480, 802, 452),
    'assets/guide/beekeeper_thinking.webp': (669, 802, 452),
    'assets/guide/beekeeper_surprised.webp': (606, 737, 451),
    'assets/guide/beekeeper_newspaper.webp': (500, 802, 458),
    'assets/guide/beekeeper_templates.webp': (500, 792, 446),
    'assets/guide/beekeeper_professor.webp': (500, 794, 452),
    'assets/guide/beekeeper_laptop.webp': (500, 588, 336),
    'assets/guide/beekeeper_mailbox_bee.webp': (500, 426, 239),
    'assets/guide/beekeeper_honey_frame.webp': (626, 976, 572),
    'assets/guide/robot.webp': (476, 694, 456),
    'assets/guide/bear_on_toggle.webp': (500, 676, 452),
  };

  /// Малюнки, обрізані знизу самим художником (тулуб упирається в край): у картці
  /// вони не вищі за звичайного пасічника, а низ плавно зникає - не «зрізаний» краєм картки.
  static const _cutBottom = {
    'assets/guide/beekeeper_scheming.webp',
    'assets/guide/beekeeper_thinking.webp',
    'assets/guide/beekeeper_surprised.webp',
    'assets/guide/beekeeper_professor.webp',
    'assets/guide/beekeeper_laptop.webp',
    'assets/guide/beekeeper_mailbox_bee.webp',
    'assets/guide/robot.webp',
  };

  @override
  Widget build(BuildContext context) {
    final (w, h, brim) = _geo[asset] ?? (500.0, 709.0, 452.0);
    final k = _brim * scale / brim;
    final image = Image.asset(asset,
        key: const ValueKey('lesson-mascot'),
        width: w * k,
        height: h * k,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium);
    if (!_cutBottom.contains(asset)) return image;
    // висота - як у звичайного пасічника (709 px на криси 452)
    final shown = math.min(h, brim * 709 / 452) * k;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white, Colors.white, Colors.transparent],
        stops: [0, 0.8, 1],
      ).createShader(r),
      child: SizedBox(
        width: w * k,
        height: shown,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: h * k,
            maxHeight: h * k,
            child: image,
          ),
        ),
      ),
    );
  }
}

/// Нижній край хмарки уроку: над перемикачем режимів (і над «+»).
const kLessonBubbleBottom = kToggleLessonBottom + kToggleH + 10;

/// Запам'ятовує найвищу картку уроку ([LessonLevel.cardHeight]) і віддає її
/// висоту як мінімальну - усі кроки уроку мають картку однакової висоти.
class _CardHeightMemo extends StatefulWidget {
  final bool steady;
  final Widget Function(BuildContext context, double memo) builder;
  const _CardHeightMemo({required this.steady, required this.builder});

  @override
  State<_CardHeightMemo> createState() => _CardHeightMemoState();
}

class _CardHeightMemoState extends State<_CardHeightMemo> {
  void _measure() {
    if (!mounted || !widget.steady) return;
    final b = context.findRenderObject();
    if (b is RenderBox && b.attached && b.hasSize) {
      // клавіатура стискає місце, а не картку; міряємо лише справжню висоту
      // запобіжник: поле не вище за пів екрана (інакше - зайва висота, не текст)
      final cap = MediaQuery.sizeOf(context).height / 2;
      if (b.size.height > LessonLevel.cardHeight + 0.5 && b.size.height <= cap) {
        setState(() => LessonLevel.cardHeight = b.size.height);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    return widget.builder(context, widget.steady ? LessonLevel.cardHeight : 0.0);
  }
}

/// Хмарка уроку на всю ширину: персонаж кружечком ліворуч, текст, кнопки знизу праворуч.
class LessonCard extends StatelessWidget {
  final String avatar;
  final List<InlineSpan>? text;
  final Widget? below;
  final List<Widget> buttons;
  final VoidCallback? onTap;
  final bool ignore;

  /// Маскот на зріст усередині хмарки, а не кружечок.
  final bool mascot;

  /// Стрілочка «Назад» зліва вгорі (над маскотом).
  final VoidCallback? onBack;

  /// Хрестик «вийти з навчання» - праворуч угорі хмарки, навпроти «Назад».
  final VoidCallback? onFinish;

  /// Підпис ліворуч від кнопки виходу (пояснення, що ним можна вийти).
  final String? finishHint;

  /// Картка уроку: однакової висоти на всіх кроках ([LessonLevel.cardHeight]).
  final bool steady;
  const LessonCard(
      {required this.avatar,
      this.text,
      this.below,
      this.buttons = const [],
      this.onTap,
      this.ignore = false,
      this.mascot = false,
      this.onBack,
      this.onFinish,
      this.finishHint,
      this.steady = false});

  /// Кнопки «Назад» (ліворуч) і виходу (праворуч) - у кутах хмарки, текст іде
  /// поруч із ними, а не під окремим рядком (хмарка нижча). Лише коли є підпис біля
  /// виходу (перший крок) чи самотня «Назад» - окремий рядок угорі.
  /// На фінальному кроці кнопки виходу немає, «Назад» - у тому ж куті, що й на інших кроках.
  bool get _exitInCorner => finishHint == null || onFinish == null;

  /// Місце під «Назад» над пасічником (кутова «Назад» лежить над ним).
  double _backRoom(bool tight) => !tight && _exitInCorner && onBack != null ? 46.0 : 0.0;

  /// Невисокий телефон з відкритою клавіатурою: між шапкою й карткою не лишилось би місця на поле,
  /// тож картка - низька, без пасічника (клавіатуру сховали - він знову на місці).
  static bool _tight(BuildContext context) {
    final view = View.of(context);
    final kb = keyboardInset(view);
    return kb > 0 && view.physicalSize.height / view.devicePixelRatio - kb < 320;
  }

  /// Мінімальна висота поля тексту: вся висота картки праворуч від пасічника.
  /// [memo] - найвище поле тексту в цьому уроці (поле не нижче за нього: картка не скаче).
  double _fieldMin(double memo, bool tight, double bust) =>
      tight ? 44.0 : math.max(bust + _backRoom(tight), memo);

  /// Висота пасічника: на найнижчих телефонах він на чверть менший - картка нижча, більше видно екрана.
  static double _bust(BuildContext context) {
    final m = MediaQuery.of(context);
    final h = m.size.height - m.viewPadding.vertical;
    return m.size.height > m.size.width && h < 640 ? MascotBust.height * 0.75 : MascotBust.height;
  }

  /// Висота репліки за ширини [width] (для вибору: по центру чи над «Далі»).
  double _textHeight(BuildContext context, double width) {
    final tp = TextPainter(
      text: TextSpan(children: text, style: TextStyle(fontSize: 15, height: 1.35)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    final h = tp.height;
    tp.dispose();
    return h;
  }

  /// Кнопка виходу: спершу «Вийти з уроку?» («Лишитися» - головна). Фінальна
  /// «Завершити ✓» не питає.
  Future<void> _confirmExit(BuildContext context) async {
    final stay = await showConfirmOrDismiss(context,
        title: tr.lessonExitAsk,
        text: tr.lessonExitAskText,
        cancelText: tr.lessonLeave,
        confirmText: tr.lessonStay,
        danger: false);
    if (stay == false) onFinish?.call();
  }

  @override
  Widget build(BuildContext context) {
    MediaQuery.viewInsetsOf(context); // клавіатура з'явилась чи сховалась - перебудувати
    return ValueListenableBuilder<double>(
        valueListenable: VoiceInputHost.barOverKeyboard, builder: (context, _, _) => _card(context, _tight(context)));
  }

  Widget _card(BuildContext context, bool tight) {
    final bust = _bust(context);
    // маскот на зріст - завжди в нижньому лівому куті хмарки: між кроками він
    // не стрибає, текст і кнопки - праворуч від нього
    if (mascot) {
      // хмарка не ловить дотиків (крізь неї - на карту: вулик під нею можна
      // потягнути); натискаються лише кнопки в ній
      final card = Stack(key: const ValueKey('lesson-bubble'), children: [
        Positioned.fill(
          // торкнулись самої картки (а не кнопки в ній) - підказати, що натискати
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => LessonBlink.nudge(),
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.popupBg,
                  borderRadius: BorderRadius.circular(16),
                  // не медовий: медовим обведено лише те, що натискають
                  border: Border.all(color: AppColors.neutralBtn, width: 2),
                ),
              ),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
          constraints: BoxConstraints(minHeight: tight ? 64 : bust + 20 + _backRoom(tight)),
          // угорі: «Назад» ліворуч, «Завершити» праворуч; пасічник завжди внизу
          // хмарки, не стрибає від довжини тексту
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // без «Назад» і підпису кнопка виходу - у куті поруч із текстом, без
          // порожньої смуги над пасічником
          if (!_exitInCorner && (onBack != null || (onFinish != null && finishHint != null))) ...[
            Row(children: [
              if (onBack != null)
                CircleIconButton(
                  key: const ValueKey('lesson-back'),
                  icon: 'back_arrow',
                  bg: AppColors.roundBtn,
                  iconColor: AppColors.text,
                  size: 40,
                  tooltip: tr.back,
                  onPressed: onBack,
                ),
              // підпис біля кнопки виходу - на першому кроці «Базових понять»: уся ширина
              // рядка йому (одним рядком), а не половина
              if (onFinish != null && finishHint != null) ...[
                Expanded(
                  // одним рядком (так просив власник): не вміщується - підпис дрібніший
                  child: LayoutBuilder(builder: (context, box) {
                    final style = TextStyle(color: AppColors.textMuted, fontSize: 13);
                    final w = textWidthOf(context, finishHint!, style);
                    final fit = w <= box.maxWidth ? style : style.copyWith(fontSize: 13 * box.maxWidth / w * 0.98);
                    return Text(finishHint!,
                        key: const ValueKey('lesson-exit-hint'),
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.right,
                        style: fit);
                  }),
                ),
                const SizedBox(width: 6),
              ] else
                const Spacer(),
              if (onFinish != null)
                CircleIconButton(
                  key: const ValueKey('lesson-finish'),
                  icon: 'exit',
                  bg: AppColors.roundBtn,
                  iconColor: AppColors.text,
                  size: 40,
                  tooltip: tr.lessonExit,
                  onPressed: () => _confirmExit(context),
                ),
            ]),
            const SizedBox(height: 6),
          ],
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              // усі пасічники - в одному масштабі й однаковій рамці
              // (низька картка: на його місці - «Назад»)
              if (tight)
                const SizedBox(width: 38)
              else
                IgnorePointer(child: MascotBust(avatar, scale: bust / MascotBust.height)),
            ]),
            const SizedBox(width: 10),
            Expanded(
              child: Stack(children: [
                if (text != null)
                  // поле тексту - на всю висоту картки праворуч від пасічника, текст по
                  // центру; «Далі» лежить у нижньому правому куті цього ж поля
                  _CardHeightMemo(steady: steady, builder: (context, memo) => ConstrainedBox(
                    constraints: BoxConstraints(
                        minHeight: _fieldMin(memo, tight, bust)),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      heightFactor: 1,
                      child: LayoutBuilder(builder: (context, box) {
                        // поле тексту - уся площа праворуч від пасічника, крім двох виїмок:
                        // кнопки виходу (вгорі праворуч) й «Далі» (внизу праворуч). Текст
                        // вміщається в середню смугу між ними - по центру на всю ширину;
                        // забагато - звужується й іде над «Далі», праворуч від виходу вільно
                        final btn = buttons.isNotEmpty ? PillButton.snapHeight(15) + 8 : 0.0;
                        final exit = _exitInCorner && onFinish != null;
                        final top = exit ? 46.0 : 0.0;
                        final band = _fieldMin(memo, tight, bust) - 2 * math.max(top, btn);
                        final fits = below == null && _textHeight(context, box.maxWidth) <= band;
                        return Padding(
                          padding: fits
                              ? EdgeInsets.zero
                              : EdgeInsets.only(right: exit ? 40 : 0, bottom: btn),
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                IgnorePointer(
                                  child: WholeWordsText(TextSpan(children: text),
                                      textAlign: TextAlign.left,
                                      style: TextStyle(color: AppColors.text, fontSize: 15, height: 1.35)),
                                ),
                                if (below != null) ...[const SizedBox(height: 10), below!],
                              ]),
                        );
                      }),
                    ),
                  )),
                if (text == null && below != null) below!,
                if (buttons.isNotEmpty)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
                      for (final b in buttons)
                        // блимає лише те, що веде урок далі («Пізніше» в пропозиції - ні)
                        if (b is LessonBubbleButton && (b.label == tr.nextAction || b.label == tr.finish))
                          LessonNextButton(child: b)
                        else
                          b,
                    ]),
                  ),
              ]),
            ),
          ]),
          ]),
        ),
        if (_exitInCorner && onBack != null)
          Positioned(
            top: 2,
            left: 2,
            child: CircleIconButton(
              key: const ValueKey('lesson-back'),
              icon: 'back_arrow',
              bg: AppColors.roundBtn,
              iconColor: AppColors.text,
              size: 40,
              tooltip: tr.back,
              onPressed: onBack,
            ),
          ),
        if (_exitInCorner && onFinish != null)
          Positioned(
            top: 2,
            right: 2,
            child: CircleIconButton(
              key: const ValueKey('lesson-finish'),
              icon: 'exit',
              bg: AppColors.roundBtn,
              iconColor: AppColors.text,
              size: 40,
              tooltip: tr.lessonExit,
              onPressed: () => _confirmExit(context),
            ),
          ),
      ]);
      return ignore ? IgnorePointer(child: card) : card;
    }
    final card = Container(
      key: const ValueKey('lesson-bubble'),
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.popupBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.neutralBtn, width: 2),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (text != null)
          // текст обтікає персонажа: під кружечком - теж текст, місце не марнується
          WrapAroundText(
            leading: LessonAvatar(image: avatar),
            leadingSize: 44,
            span: TextSpan(children: text),
            style: TextStyle(color: AppColors.text, fontSize: 15, height: 1.35),
          ),
        if (below != null) ...[const SizedBox(height: 10), below!],
        if (buttons.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: buttons),
        ],
      ]),
    );
    if (onTap != null) return GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: card);
    return ignore ? IgnorePointer(child: card) : card;
  }
}

/// Персонаж уроку кружечком (голова з плечима).
class LessonAvatar extends StatelessWidget {
  final String image;
  final double size;
  const LessonAvatar({super.key, required this.image, this.size = 44});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.card,
          border: Border.all(color: AppColors.create, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.asset(image,
            fit: BoxFit.cover, alignment: Alignment.topCenter, filterQuality: FilterQuality.medium),
      );
}

/// Кнопка в хмарці уроку: «Далі ›» (медова), «Завершити» (тихіша), фінальна «Завершити ✓» (жовта).
class LessonBubbleButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onPressed;
  final bool quiet;
  final bool yellow;
  const LessonBubbleButton(
      {super.key, required this.label, this.icon, required this.onPressed, this.quiet = false, this.yellow = false});

  @override
  Widget build(BuildContext context) {
    final bg = quiet ? AppColors.neutralBtn : (yellow ? AppColors.create : AppColors.accent);
    final fg = quiet ? AppColors.create : (yellow ? AppColors.bg : Colors.white);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: bg,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          // однакова висота в усіх кнопок хмарки (значок не робить кнопку вищою)
          child: SizedBox(
            height: 40,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              // розмір кнопок хмарки не залежить від розміру шрифту й однаковий скрізь
              // («Почати», «Пізніше», «Завершити»)
              child: MediaQuery.withNoTextScaling(
                child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(label, style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w800)),
                  if (icon != null) ...[const SizedBox(width: 4), Icon(icon, color: fg, size: 18)],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Вибір пігулки: пасічник із бджолами й кнопки - як були, текст - на всю ширину над ними.
List<Widget> _pillsScene(
    {List<InlineSpan>? text, Widget? below, VoidCallback? onTap, required double base, Widget? finish}) {
  // екран вибору (без хмарки): пасічник більший, по центру і майже при самому низі
  final choice = text == null;
  final imgBottom = choice ? base - kLessonOnButtonBottom + 4 : base - 17.4;
  return [
    Positioned.fill(
      child: LayoutBuilder(builder: (context, box) {
        // на екрані вибору пасічник займає вільну висоту внизу, картки - нагорі
        final imgH = choice ? (box.maxHeight * 0.36).clamp(190.0, 360.0).toDouble() : 150.0;
        return Stack(clipBehavior: Clip.none, children: [
    const Positioned.fill(child: LessonScrim()),
    Positioned(
      left: choice ? 0 : 6,
      right: choice ? 0 : null,
      bottom: imgBottom,
      child: IgnorePointer(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Image.asset(kLessonBeekeeperPills, height: imgH, filterQuality: FilterQuality.medium),
        ),
      ),
    ),
    if (text != null)
      Builder(
        builder: (context) => Positioned(
          left: 8,
          right: 8,
          top: MediaQuery.paddingOf(context).top + 60,
          bottom: imgBottom + imgH + 8,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: MediaQuery.sizeOf(context).width - 16,
                child: Material(
                  type: MaterialType.transparency,
                  child: GestureDetector(
                    behavior: HitTestBehavior.deferToChild,
                    onTap: onTap,
                    child: Container(
                      key: const ValueKey('lesson-bubble'),
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      decoration: BoxDecoration(
                        color: AppColors.popupBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.create, width: 2),
                      ),
                      child: WholeWordsText(TextSpan(children: text),
                          style: TextStyle(color: AppColors.text, fontSize: 15, height: 1.35)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    if (below != null && text == null)
      // картки вибору: над пасічником, на всю ширину (без хмарки)
      Builder(
        builder: (context) => Positioned(
          left: 12,
          right: 12,
          top: MediaQuery.paddingOf(context).top + 60,
          bottom: imgBottom + imgH + 8,
          child: Align(
            alignment: Alignment.topCenter,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: MediaQuery.sizeOf(context).width - 24,
                child: Material(type: MaterialType.transparency, child: below),
              ),
            ),
          ),
        ),
      ),
    if (below != null && text != null)
      Positioned(
        left: 164,
        right: 8,
        bottom: base + 30,
        child: Material(type: MaterialType.transparency, child: below),
      ),
    if (finish != null && below != null)
      Positioned(
        left: 164,
        right: 0,
        bottom: 14,
        child: Material(type: MaterialType.transparency, child: Align(alignment: Alignment.centerRight, child: finish)),
      ),
        ]);
      }),
    ),
  ];
}

/// Місце під хмаркою уроку, коли під нею немає кнопок (хмарка стоїть
/// на тій самій висоті, що й над «Продовжити» / «Завершити»).
const kLessonNoButtonGap = 112.0;

/// «Завершити» навчання (вийти, поступ лишається) - менша жовта кнопка
/// під «Продовжити» чи під кнопками хмарки.
class LessonFinishLink extends StatelessWidget {
  final VoidCallback onPressed;
  const LessonFinishLink({super.key, required this.onPressed});

  static const height = 36.0;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr.finishTutorialLower,
        excludeSemantics: true,
        child: Material(
          color: AppColors.create,
          shape: const StadiumBorder(),
          elevation: 2,
          shadowColor: Colors.black54,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              height: height,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Center(
                  widthFactor: 1,
                  child: Text(tr.finish,
                      style: TextStyle(
                          color: AppColors.bg, fontSize: 14, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Хмарка уроку починається одразу праворуч від пасічника.
const kLessonBubbleLeft = 150.0;

/// Урок: «завіса» на весь екран — поки навчання чекає певної дії, інше
/// натиснути не можна. Пропускає дотик лише там, де [allow] (у своїх
/// координатах) каже «так»: кнопка, яку треба натиснути, вулик тощо.
class LessonGate extends LeafRenderObjectWidget {
  final bool Function(Offset local) allow;
  const LessonGate({super.key, required this.allow});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLessonGate(allow);

  @override
  void updateRenderObject(BuildContext context, _RenderLessonGate renderObject) {
    renderObject.allow = allow;
  }
}

class _RenderLessonGate extends RenderBox {
  bool Function(Offset local) allow;
  _RenderLessonGate(this.allow);

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position) || allow(position)) return false; // пропустити
    result.add(BoxHitTestEntry(this, position)); // поглинути дотик
    return true;
  }

  @override
  void handleEvent(PointerEvent event, BoxHitTestEntry entry) {
    if (event is PointerDownEvent) LessonBlink.nudge(); // повз ціль - вона блимне швидше
  }
}

/// Прямокутник віджета з ключем [key] у координатах [ref] (або null).
Rect? rectOfKey(GlobalKey key, RenderBox ref) {
  final box = key.currentContext?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  final topLeft = ref.globalToLocal(box.localToGlobal(Offset.zero));
  return topLeft & box.size;
}

/// Кнопка-капсула уроку: «Продовжити ›» - кольору «Почати» на головному,
/// «Завершити ✓» у кінці уроку - жовта.
class LessonPillButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final Color? bg, fg;
  const LessonPillButton(
      {super.key, required this.label, required this.icon, required this.onPressed, this.bg, this.fg});

  @override
  Widget build(BuildContext context) {
    final fg = this.fg ?? Colors.white;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: bg ?? AppColors.accent,
        shape: const StadiumBorder(),
        elevation: 3,
        shadowColor: Colors.black54,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            height: 46,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const SizedBox(width: 18),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 6),
              Icon(icon, color: fg, size: 22),
              const SizedBox(width: 14),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Урок: «Продовжити» під хмаркою, під нею - менша жовта «Завершити»
/// (вийти, поступ лишається).
class LessonContinue extends StatelessWidget {
  final VoidCallback onContinue;
  final VoidCallback? onFinish;
  final String? label;
  final EdgeInsets padding;
  const LessonContinue(
      {super.key,
      required this.onContinue,
      this.onFinish,
      this.label,
      this.padding = const EdgeInsets.only(left: 10, top: 10)});

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          LessonPillButton(label: label ?? tr.nextAction, icon: TablerIcons.chevron_right, onPressed: onContinue),
          if (onFinish != null) ...[
            const SizedBox(height: 8),
            Center(child: LessonFinishLink(onPressed: onFinish!)),
          ],
        ]),
      );
}

/// Фінал уроку: жовта кнопка «Завершити» з галочкою.
class LessonDoneButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String? label;
  const LessonDoneButton({super.key, required this.onPressed, this.label});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 10, top: 10, bottom: 8),
        child: LessonPillButton(
            label: label ?? tr.finish,
            icon: TablerIcons.check,
            onPressed: onPressed,
            bg: AppColors.create,
            fg: AppColors.bg),
      );
}


/// Верхній край хмарки уроку на екрані (0 - хмарки немає). Форма уроку
/// піднімається над ним, щоб хмарка не закривала того, що треба зробити.
final lessonBubbleTop = ValueNotifier<double>(0);

/// Рівень картки уроку: у межах уроку картка на всіх кроках стоїть на одній
/// висоті - по найвищому положенню. [floor] - відстань від низу екрана до
/// нижнього краю картки (фізично, разом із системною панеллю); лише зростає,
/// поки йде урок. Початок уроку - [reset]: місце над перемикачем режимів карти
/// (найвище звичайне місце), вище - коли крок цього потребує (над кнопками
/// форми, нижньою панеллю тощо), і так до кінця уроку.
/// Картка уроку в редакторі шаблону - над його нижньою панеллю кнопок.
const kEditorLessonInset = 96.0;

abstract final class LessonLevel {
  static double floor = 0;

  /// Коли востаннє була відкрита клавіатура (її підйом - не рівень уроку).
  static Duration? keyboardAt;

  /// Найвище поле тексту картки уроку (з маскотом): усі кроки уроку - тієї ж висоти,
  /// щоб картка не «скакала» від довжини тексту; лише росте, поки йде урок.
  static double cardHeight = 0;

  /// Новий урок [lesson]: рівень - над перемикачем режимів (з системною
  /// панеллю) або, якщо урок далі піде вище (редактор шаблону з нижньою
  /// панеллю), - одразу там, щоб перші кроки не були нижчими.
  static void reset([String? lesson]) {
    cardHeight = 0;
    keyboardAt = null;
    final views = WidgetsBinding.instance.platformDispatcher.views;
    final pad = views.isEmpty ? 0.0 : views.first.padding.bottom / views.first.devicePixelRatio;
    final seed = switch (lesson) {
      'templates' => kToggleLessonBottom + kEditorLessonInset,
      _ => kLessonBubbleBottom,
    };
    floor = math.max(seed, kLessonBubbleBottom) + pad;
  }
}

class LessonBubbleTop extends StatefulWidget {
  final Widget child;
  const LessonBubbleTop({super.key, required this.child});

  @override
  State<LessonBubbleTop> createState() => _LessonBubbleTopState();
}

class _LessonBubbleTopState extends State<LessonBubbleTop> {
  /// На скільки картку піднято над її власним місцем (до рівня уроку).
  double _lift = 0;

  /// Картки, що зараз є (урок наново з кроку: нова вже стоїть, а стара ще закривається).
  static final _alive = <_LessonBubbleTopState>{};

  @override
  void initState() {
    super.initState();
    _alive.add(this);
  }

  void _report() {
    if (!mounted) return;
    final b = context.findRenderObject();
    if (b is RenderBox && b.attached && b.hasSize) {
      // власне місце картки - низ цього блоку (підйом - відступ усередині знизу)
      // висота всього вікна застосунку (корінь дерева відмальовки)
      RenderObject root = b;
      while (root.parent != null) {
        root = root.parent!;
      }
      final screen = root is RenderView ? root.size.height : MediaQuery.sizeOf(context).height;
      final natural = screen - b.localToGlobal(Offset(0, b.size.height)).dy;
      // клавіатура підіймає картку - це не рівень уроку: інакше на кроках після неї
      // (напр. назва групи) картка так і лишалась би посеред екрана
      final views = WidgetsBinding.instance.platformDispatcher.views;
      // час кадру (у тестах іде разом із pump)
      final now = SchedulerBinding.instance.currentFrameTimeStamp;
      if ((views.isNotEmpty && views.first.viewInsets.bottom > 0) ||
          MediaQuery.viewInsetsOf(context).bottom > 0) {
        LessonLevel.keyboardAt = now;
      }
      // клавіатура щойно сховалась - екран ще не повернувся на місце (кадр-два з
      // піднятим низом): такий підйом теж не рівень уроку
      final since = LessonLevel.keyboardAt == null ? null : now - LessonLevel.keyboardAt!;
      final keyboard = since != null && since >= Duration.zero && since < const Duration(milliseconds: 700);
      if (!keyboard && natural > LessonLevel.floor) LessonLevel.floor = natural;
      final lift = (LessonLevel.floor - natural).clamp(0.0, screen / 2);
      if ((lift - _lift).abs() > 0.5) {
        setState(() => _lift = lift);
        return; // місце зміниться - верх повідомимо після перебудови
      }
      final y = b.localToGlobal(Offset.zero).dy;
      if ((lessonBubbleTop.value - y).abs() > 0.5) lessonBubbleTop.value = y;
    }
  }

  @override
  void dispose() {
    // не під час розбирання дерева - на наступному кадрі (якщо нова хмарка
    // за цей час не повідомила свого місця)
    _alive.remove(this);
    final was = lessonBubbleTop.value;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (lessonBubbleTop.value != was) return;
      // є інша картка, можливо, на тому самому місці - місце її, а не «немає картки»
      if (_alive.isEmpty) {
        lessonBubbleTop.value = 0;
      } else {
        for (final s in [..._alive]) {
          s._report();
        }
      }
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _report());
        return true;
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: _lift),
        child: SizeChangedLayoutNotifier(child: widget.child),
      ),
    );
  }
}

/// Відкриті вікна (форми) уроку, де треба щось вписати: поки таке вікно є,
/// репліка уроку - хмаринкою без пасічника вгорі екрана ([LessonHint]), а вікно -
/// під нею, тож клавіатура знизу нічого з уроку не ховає.
final lessonDialogOpen = ValueNotifier<int>(0);

/// Нижній край хмаринки [LessonHint] на екрані (0 - її немає): вікно уроку - під ним.
final lessonHintBottom = ValueNotifier<double>(0);

/// Чи відкрите зараз вікно уроку з полями (живий стан: вікно, яке вже закривають, -
/// ні, навіть поки його анімація ще йде).
bool lessonDialogShowing() => _LessonDialogScopeState._open
    .any((s) => s.mounted && (s._route?.isActive ?? true));

/// Вікно уроку з полями: поки воно на екрані, репліка - хмаринкою вгорі.
class LessonDialogScope extends StatefulWidget {
  final Widget child;
  const LessonDialogScope({super.key, required this.child});

  @override
  State<LessonDialogScope> createState() => _LessonDialogScopeState();
}

class _LessonDialogScopeState extends State<LessonDialogScope> {
  /// Відкриті зараз вікна уроку з полями (лічильник [lessonDialogOpen] - з них, а не
  /// «+1 / −1»: так він не збивається, коли вікно перебудовується чи закривається).
  static final _open = <_LessonDialogScopeState>{};

  /// Маршрут вікна (запам'ятовується заздалегідь: шукати його в закритого вікна не можна).
  ModalRoute<Object?>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  static void _sync() {
    // вікно, яке вже закривають (маршрут неактивний), - не рахується
    final n = _open.where((s) => s.mounted && (s._route?.isActive ?? true)).length;
    if (lessonDialogOpen.value != n) lessonDialogOpen.value = n;
  }

  @override
  void initState() {
    super.initState();
    _open.add(this);
    // не під час побудови: слухачі перебудуються на наступному кадрі
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    _release?.cancel();
    _open.remove(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
    super.dispose();
  }

  /// Низ цього вікна на екрані (вікно може лежати вище за системну смугу).
  double? _bottom;

  /// Запас знизу під картку пасічника: вікно - над нею. З відкритою клавіатурою
  /// запас не міняється (вікно не стискається; поле - над карткою, кнопки - під нею).
  double _pad = 0;

  /// Верх картки, поки клавіатури не було. Клавіатуру сховали - картка ще мить стоїть угорі:
  /// запас не міняти, поки вона не повернеться на місце (інакше вікно на мить стискалось).
  double _freeTop = 0;
  bool _hold = false;
  Timer? _release;

  void _onTop(double top, bool keyboard, double bottom) {
    if (keyboard) {
      _hold = true;
      _release?.cancel();
      _release = null;
      return;
    }
    if (_hold && top < _freeTop - 1) {
      // картка могла стати вищою (інший текст) - довго не чекати
      _release ??= Timer(const Duration(milliseconds: 450), () {
        _release = null;
        if (mounted) setState(() => _hold = false);
      });
      return;
    }
    _hold = false;
    _release?.cancel();
    _release = null;
    _freeTop = top;
    _pad = math.max(0.0, bottom - top + 8);
  }

  void _measure() {
    if (!mounted) return;
    final b = context.findRenderObject();
    if (b is! RenderBox || !b.attached || !b.hasSize) return;
    final bottom = b.localToGlobal(Offset(0, b.size.height)).dy;
    if (_bottom == null || (bottom - _bottom!).abs() > 0.5) setState(() => _bottom = bottom);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measure();
      _sync();
    });
    return ValueListenableBuilder<double>(
      valueListenable: lessonBubbleTop,
      builder: (context, top, child) {
        final view = View.of(context);
        final keyboard = view.viewInsets.bottom > 0;
        final bottom = _bottom;
        if (top > 0 && bottom != null) _onTop(top, keyboard, bottom);
        return Padding(padding: EdgeInsets.only(bottom: _pad), child: child);
      },
      // з клавіатурою піднімається лише вікно, картка уроку поруч - на своєму місці
      child: KeyboardLiftTarget(child: widget.child),
    );
  }
}

/// Репліка уроку над вікном із полями: хмаринка без пасічника вгорі екрана -
/// «Назад» ліворуч, текст, вихід праворуч, «Далі» під текстом.
class LessonHint extends StatefulWidget {
  final List<InlineSpan>? text;
  final List<Widget> buttons;
  final VoidCallback? onBack;
  final VoidCallback? onFinish;
  const LessonHint({super.key, this.text, this.buttons = const [], this.onBack, this.onFinish});

  @override
  State<LessonHint> createState() => _LessonHintState();
}

class _LessonHintState extends State<LessonHint> {
  void _report() {
    if (!mounted) return;
    final b = context.findRenderObject();
    if (b is! RenderBox || !b.attached || !b.hasSize) return;
    final y = b.localToGlobal(Offset(0, b.size.height)).dy + 8;
    if ((lessonHintBottom.value - y).abs() > 0.5) lessonHintBottom.value = y;
  }

  @override
  void dispose() {
    final was = lessonHintBottom.value;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (lessonHintBottom.value == was) lessonHintBottom.value = 0;
    });
    super.dispose();
  }

  Future<void> _confirmExit() async {
    final stay = await showConfirmOrDismiss(context,
        title: tr.lessonExitAsk,
        text: tr.lessonExitAskText,
        cancelText: tr.lessonLeave,
        confirmText: tr.lessonStay,
        danger: false);
    if (stay == false) widget.onFinish?.call();
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    Widget round(String key, String icon, String tip, VoidCallback onTap) => CircleIconButton(
          key: ValueKey(key),
          icon: icon,
          bg: AppColors.roundBtn,
          iconColor: AppColors.text,
          size: 40,
          tooltip: tip,
          onPressed: onTap,
        );
    return Container(
      key: const ValueKey('lesson-hint'),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      decoration: BoxDecoration(
        color: AppColors.popupBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.neutralBtn, width: 2),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          if (widget.onBack != null) round('lesson-back', 'back_arrow', tr.back, widget.onBack!),
          const SizedBox(width: 8),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Align(
                alignment: Alignment.centerLeft,
                heightFactor: 1,
                child: IgnorePointer(
                  child: WholeWordsText(TextSpan(children: widget.text ?? const []),
                      textAlign: TextAlign.left,
                      style: TextStyle(color: AppColors.text, fontSize: 15, height: 1.35)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (widget.onFinish != null) round('lesson-finish', 'exit', tr.lessonExit, _confirmExit),
        ]),
        if (widget.buttons.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: widget.buttons),
        ],
      ]),
    );
  }
}
