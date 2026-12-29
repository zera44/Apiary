import 'dart:async';

import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../screens/tutorial_screen.dart';
import '../tutorial/auto_lessons.dart';
import '../tutorial/guided.dart' show GuideHostState;
import 'common.dart';
import 'theme.dart';

/// «?» у шапці розділу: урок саме цього розділу, не шукаючи його в «Навчанні».
/// Уроки - у пісочниці, як і з «Навчання». В самому уроці кнопки немає ([visibleIn]).
class LessonHelpButton extends StatelessWidget {
  final Repository repo;

  /// Урок з `kGuidedLessons` («Склад»…) чи `kLessons` («Шаблони»).
  final String lessonId;
  const LessonHelpButton({super.key, required this.repo, required this.lessonId});

  /// Ширина кнопки в шапці (зона дотику).
  static const double width = 48;

  /// Урок уже йде - «?» не потрібен.
  static bool visibleIn(BuildContext context) =>
      context.findAncestorStateOfType<GuideHostState>() == null;

  /// Подвійний дотик не відкриває урок двічі.
  static bool _opening = false;

  Future<void> _open(BuildContext context) async {
    if (_opening) return;
    _opening = true;
    final nav = Navigator.of(context);
    try {
      final def = guidedLessonById(lessonId);
      if (def != null) {
        await runGuidedLesson(nav, def, real: repo);
      } else {
        await nav.push(MaterialPageRoute<void>(
            builder: (_) => TutorialScreen(realRepo: repo, startLessonId: lessonId)));
      }
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tr.lessonHelp,
        child: TapZone(
          label: tr.lessonHelp,
          onTap: () => unawaited(_open(context)),
          child: Material(
            // залита медом: видно, що це підказка, а не ще одна сіра кнопка шапки
            color: AppColors.create,
            shape: const CircleBorder(),
            child: InkWell(
              key: const ValueKey('lesson-help'),
              customBorder: const CircleBorder(),
              onTap: () => unawaited(_open(context)),
              child: SizedBox.square(
                dimension: 44,
                child: Center(
                  // знак у кружечку - як значок: від розміру шрифту не залежить
                  child: Text('?',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(color: AppColors.bg, fontSize: 28, height: 1, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ),
        ),
      );
}
