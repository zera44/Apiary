import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../screens/tutorial_screen.dart';
import '../tutorial/auto_lessons.dart';
import '../tutorial/lesson_list.dart';
import 'theme.dart';

/// Вікно «?»: уроки цього екрана, пройдені - з галочкою, наступний - у медовій рамці. Обраний одразу починається.
/// [title] - інше питання пасічника (після пройденого уроку - «Що далі?»).
Future<void> showLessonSheet(NavigatorState nav, Repository repo, LessonPlace place, {String? title}) async {
  final ids = place.lessons;
  final done = <String>{};
  for (final id in ids) {
    if (await lessonProgress(repo, id) >= 100) done.add(id);
  }
  if (!nav.mounted || ids.isEmpty) return;
  final next = ids.where((id) => !done.contains(id)).firstOrNull;
  final id = await showModalBottomSheet<String>(
    context: nav.context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.popupBg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        key: const ValueKey('lesson-sheet'),
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ExcludeSemantics(
                child: Image.asset('assets/guide/beekeeper.webp', height: 76, filterQuality: FilterQuality.medium)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title ?? tr.lessonSheetTitle,
                  style: TextStyle(color: AppColors.text, fontSize: 18, height: 1.15, fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: 10),
          for (final (i, id) in ids.indexed)
            _row(ctx, lessonEntry(id), number: i + 1, done: done.contains(id), next: id == next),
        ]),
      ),
    ),
  );
  if (id != null && nav.mounted) await startLesson(nav, repo, id);
}

/// Подвійний дотик не відкриває урок двічі.
bool _opening = false;

/// Тест закрив застосунок посеред уроку.
@visibleForTesting
void resetLessonOpening() => _opening = false;

/// Почати урок: у пісочниці, справжні дані не змінюються.
Future<void> startLesson(NavigatorState nav, Repository repo, String id) async {
  if (_opening) return;
  _opening = true;
  try {
    final guided = guidedLessonById(id);
    if (guided != null) {
      await runGuidedLesson(nav, guided, real: repo);
    } else {
      unawaited(nav.push(MaterialPageRoute<void>(
          builder: (_) => TutorialScreen(realRepo: repo, autoStart: id == 'basics', startLessonId: id))));
    }
  } finally {
    _opening = false;
  }
}

Widget _row(BuildContext context, LessonEntry e, {required int number, required bool done, required bool next}) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: next ? BorderSide(color: AppColors.create, width: 2) : BorderSide.none),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('lesson-${e.id}'),
          onTap: () => Navigator.pop(context, e.id),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(children: [
                Semantics(
                  label: done ? tr.lessonDoneMark : null,
                  child: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: done
                            ? const Color(0xFF2E9E4F)
                            : next
                                ? AppColors.create
                                : AppColors.darkBtn,
                        shape: BoxShape.circle),
                    child: done
                        ? const Icon(TablerIcons.check, size: 22, color: Colors.white)
                        : Text('$number',
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                                color: next ? AppColors.bg : AppColors.text,
                                fontSize: 18,
                                fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(e.title,
                      style: TextStyle(
                          color: AppColors.text, fontSize: 15, height: 1.15, fontWeight: FontWeight.w600)),
                ),
                Icon(TablerIcons.chevron_right, color: AppColors.textMuted, size: 22),
              ]),
            ),
          ),
        ),
      ),
    );
