import 'package:flutter/material.dart';

import 'common.dart';
import 'guide_bubble.dart';
import 'theme.dart';
import 'whole_words.dart';
import '../l10n/l10n.dart';

/// Кнопка-пігулка: капсула з двома півкулями кольору та бликом.
class PillChoice extends StatelessWidget {
  final String text;
  final Color color;
  final VoidCallback? onPressed;
  const PillChoice({required this.text, required this.color, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final light = Color.lerp(color, Colors.white, 0.35)!;
    return Semantics(
      button: true,
      label: text,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          height: 40,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.black.withValues(alpha: 0.55), width: 2),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(alignment: Alignment.center, children: [
              Row(children: [
                Expanded(child: ColoredBox(color: color, child: const SizedBox.expand())),
                Expanded(child: ColoredBox(color: light, child: const SizedBox.expand())),
              ]),
              Positioned(
                top: 4,
                left: 12,
                right: 12,
                height: 5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              // «Червона» на великому шрифті - менша, а не обрізана
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(text,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 3)])),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}


const kPillRed = Color(0xFFD64545);
const kPillBlue = Color(0xFF3B6FD6);

/// Репліка вибору «синя / червона пігулка» (завершити навчання / продовжити).
/// [blue]/[red] — що означає кожна пігулка (у дужках, медовим).
List<InlineSpan> pillChoiceSpans(String lead,
{String? blue, String? red, VoidCallback? onBlue, VoidCallback? onRed}) =>
    [
      TextSpan(text: lead),
      _pillWord(tr.pillBlueLabel, const Color(0xFF6F9BFF), onBlue, 'pill-word-blue'),
      TextSpan(text: tr.pillBlueText),
      GuideBubble.task(blue ?? tr.pillBlueDefault),
      const TextSpan(text: '), '),
      _pillWord(tr.pillRedLabel, const Color(0xFFFF6B6B), onRed, 'pill-word-red'),
      TextSpan(text: tr.pillRedText),
      GuideBubble.task(red ?? tr.pillRedDefault),
      const TextSpan(text: ').'),
    ];

/// Назва пігулки в репліці: кольорова, а з [onTap] - ще й натискна (так само,
/// як кнопка-пігулка під нею).
InlineSpan _pillWord(String label, Color color, VoidCallback? onTap, String keyName) {
  final style = TextStyle(color: color, fontWeight: FontWeight.w800);
  if (onTap == null) return TextSpan(text: label, style: style);
  return WidgetSpan(
    alignment: PlaceholderAlignment.baseline,
    baseline: TextBaseline.alphabetic,
    child: GestureDetector(
      key: ValueKey(keyName),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Text(label,
          style: style.copyWith(
              decoration: TextDecoration.underline, decorationColor: color)),
    ),
  );
}

/// Пасічник «як Нео» при першому «Почати» - на тлі порожнього екрана «Мої
/// пасіки»: true - червона (навчання), false - синя (без навчання), null -
/// передумали («назад»).
/// [onLearn] — екран навчання: червона пігулка ставить його на місце цієї
/// сторінки миттєво (без мигання головного екрана між ними).
Future<bool?> showPillChoice(NavigatorState nav, {WidgetBuilder? onLearn}) {
  return nav.push<bool>(MaterialPageRoute<bool>(
    builder: (ctx) {
      void chooseBlue() => Navigator.of(ctx).pop(false);
      void chooseRed() => onLearn == null
          ? Navigator.of(ctx).pop(true)
          : Navigator.of(ctx).pushReplacement(
              PageRouteBuilder<void>(
                  transitionDuration: Duration.zero,
                  reverseTransitionDuration: Duration.zero,
                  pageBuilder: (c, _, __) => onLearn(c)),
              result: true);
      // системне «назад» - як стрілка вгорі: на попередній екран знайомства
      return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(ctx).pop();
      },
      child: Scaffold(
        body: SafeArea(
          child: Stack(children: [
            Column(children: [
              TopBar(title: tr.myApiaries, onBack: () => Navigator.of(ctx).pop()),
            ]),
            ...lessonScene(
              pose: LessonPose.pills,
              below: PillCards(
                lead: tr.pillLead.trim(),
                blueAction: tr.pillNoTutorial,
                redAction: tr.pillTakeTutorial,
                onBlue: chooseBlue,
                onRed: chooseRed,
              ),
            ),
          ]),
        ),
      ),
    );
    },
  ));
}


/// Вибір пігулок двома картками: у кожній - кнопка-пігулка, назва (натискна)
/// й що вона означає (золотим жирним - сама дія).
class PillCards extends StatelessWidget {
  final String lead;
  final String blueAction;
  final String redAction;
  final VoidCallback? onBlue;
  final VoidCallback? onRed;
  const PillCards(
      {super.key,
      required this.lead,
      required this.blueAction,
      required this.redAction,
      this.onBlue,
      this.onRed});

  @override
  Widget build(BuildContext context) {
    Widget card(String keyName, String button, Color color, Color word, String title,
        String desc, String action, VoidCallback? onTap) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color, width: 1.5),
        ),
        child: Row(children: [
          SizedBox(width: 108, child: PillChoice(text: button, color: color, onPressed: onTap)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              GestureDetector(
                key: ValueKey(keyName),
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                // заголовок завжди в один рядок: за браку місця стискається
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(action.isEmpty ? title : action[0].toUpperCase() + action.substring(1),
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                          color: word,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          decoration: onTap == null ? null : TextDecoration.underline,
                          decorationColor: word)),
                ),
              ),
              const SizedBox(height: 2),
              WholeWordsText(
                  TextSpan(text: desc.replaceFirst(RegExp(r'[\s,\-]+$'), '')),
                  style: TextStyle(color: AppColors.text, fontSize: 14.5, height: 1.3)),
            ]),
          ),
        ]),
      );
    }

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        child: Text(lead, style: TextStyle(color: AppColors.text, fontSize: 17, height: 1.3)),
      ),
      card('pill-word-blue', tr.pillBlue, kPillBlue, const Color(0xFF6F9BFF), tr.pillBlueLabel,
          tr.pillBlueDesc, blueAction, onBlue),
      const SizedBox(height: 10),
      card('pill-word-red', tr.pillRed, kPillRed, const Color(0xFFFF6B6B), tr.pillRedTitle,
          tr.pillRedDesc, redAction, onRed),
    ]);
  }
}
