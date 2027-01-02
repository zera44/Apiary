import 'dart:async';

import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../tutorial/guided.dart' show GuideHostState;
import '../tutorial/lesson_list.dart';
import 'common.dart';
import 'lesson_sheet.dart';
import 'theme.dart';

/// «?» у шапці екрана: уроки саме цього екрана ([showLessonSheet]). В самому уроці кнопки немає ([visibleIn]).
class LessonHelpButton extends StatelessWidget {
  final Repository repo;
  final LessonPlace place;
  const LessonHelpButton({super.key, required this.repo, required this.place});

  /// Ширина кнопки в шапці (зона дотику).
  static const double width = 48;

  /// Урок уже йде - «?» не потрібен.
  static bool visibleIn(BuildContext context) =>
      context.findAncestorStateOfType<GuideHostState>() == null;

  void _open(BuildContext context) => unawaited(showLessonSheet(Navigator.of(context), repo, place));

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tr.lessonHelp,
        child: TapZone(
          label: tr.lessonHelp,
          onTap: () => _open(context),
          child: Material(
            // залита медом: видно, що це підказка, а не ще одна сіра кнопка шапки
            color: AppColors.create,
            shape: const CircleBorder(),
            child: InkWell(
              key: const ValueKey('lesson-help'),
              customBorder: const CircleBorder(),
              onTap: () => _open(context),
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
