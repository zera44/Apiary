import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../logic/app_part.dart';
import '../ui/part_bar.dart';
import '../data/finance.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../tutorial/fin_lesson.dart';
import '../tutorial/guided.dart';
import '../ui/common.dart';
import '../ui/fin_category_row.dart';
import '../ui/fin_drawer.dart';
import '../ui/nav_drawer.dart';
import '../ui/fin_style.dart';
import '../ui/theme.dart';
import 'fin_category_screen.dart';

/// Список категорій фінансів (витрати / дохід): натиснути - змінити,
/// «+» - додати нову, ручка ⋮⋮ (чи довгий дотик) - перенести.
class FinCategoriesScreen extends StatefulWidget {
  final Repository repo;
  const FinCategoriesScreen({super.key, required this.repo});

  @override
  State<FinCategoriesScreen> createState() => _FinCategoriesScreenState();
}

class _FinCategoriesScreenState extends State<FinCategoriesScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  String _kind = kFinExpense;
  List<FinCategory> _cats = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
    if (_inLesson) {
      GuideHost.backHandlers.add(_lessonBack);
      GuideHost.ringTarget.addListener(_lessonStep);
    }
    _reload();
  }

  bool _inLesson = false;

  @override
  void dispose() {
    GuideHost.backHandlers.remove(_lessonBack);
    GuideHost.ringTarget.removeListener(_lessonStep);
    super.dispose();
  }

  /// Урок «Фінанси»: категорія є, далі «+» на головній фінансів - повертаємось туди.
  void _lessonStep() {
    if (mounted && GuideHost.ringTarget.value == 'fin-add') Navigator.of(context).popUntil((r) => r.isFirst);
  }

  /// «Назад» після «Створити»: категорії знову немає, форма відкрита й заповнена.
  Future<bool> _lessonBack(String key) async {
    final before = FinLesson.category;
    if (!mounted || key != 'free:fin-cat-save' || before == null) return false;
    await widget.repo.restoreAll(before);
    await _reload();
    if (!mounted) return false;
    unawaited(_open(lessonFilled: true));
    return true;
  }

  Future<void> _reload() async {
    final list = await widget.repo.listFinCategories(kind: _kind);
    if (!mounted) return;
    setState(() {
      _cats = list;
      _loaded = true;
    });
  }

  Future<void> _open({FinCategory? category, bool lessonFilled = false}) async {
    await Navigator.of(context).push(MaterialPageRoute<String>(
        builder: (_) => FinCategoryScreen(
            repo: widget.repo, kind: _kind, category: category, lessonFilled: lessonFilled)));
    await _reload();
  }

  /// Перенести категорію на нове місце й зберегти порядок (той самий і у виборі категорії).
  Future<void> _reorder(int from, int to) async {
    if (to > from) to--;
    if (from == to) return;
    setState(() => _cats.insert(to, _cats.removeAt(from)));
    await widget.repo.reorderFinCategories([for (final c in _cats) c.id]);
  }

  Widget _row(int i) {
    final c = _cats[i];
    final row = FinCategoryRow(
      category: c,
      first: i == 0,
      last: i == _cats.length - 1,
      onTap: () => _open(category: c),
      // ручка ⋮⋮ - переносить одразу (довгий дотик по рядку - теж)
      leading: ReorderableDragStartListener(
        index: i,
        child: Semantics(
          label: tr.paramDragHandle(c.name),
          child: SizedBox(
              width: 36, height: 48, child: Icon(TablerIcons.grip_vertical, color: AppColors.create, size: 24)),
        ),
      ),
    );
    return ReorderableDelayedDragStartListener(
      key: ValueKey('fin-cat-row-${c.id}'),
      index: i,
      child: _inLesson && FinLesson.same(c.name, tr.lessonFinCategory) ? TourTarget('fin-cat-new', child: row) : row,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        key: _scaffoldKey,
        drawer: NavDrawer(repo: widget.repo, current: NavSection.finances, finSection: FinSection.categories),
        bottomNavigationBar: PartBar(repo: widget.repo, part: AppPart.fin),
        body: SafeArea(
          child: Stack(children: [
            ScreenColumn(children: [
              TopBar(
                title: tr.finCategories,
                onBack: () => Navigator.pop(context),
                onTitleTap: () => _scaffoldKey.currentState?.openDrawer(),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: FinSegment(
                  labels: [tr.expenses, tr.income],
                  selected: _kind == kFinExpense ? 0 : 1,
                  onChanged: (i) {
                    setState(() {
                      _kind = i == 0 ? kFinExpense : kFinIncome;
                      _loaded = false;
                    });
                    _reload();
                  },
                ),
              ),
              Expanded(
                child: !_loaded
                    ? const Center(child: CircularProgressIndicator())
                    // урок: запас унизу - на висоту картки пасічника
                    : ValueListenableBuilder<double>(
                        valueListenable: LessonSlack.height,
                        builder: (context, slack, _) => ReorderableListView.builder(
                          buildDefaultDragHandles: false,
                          padding: EdgeInsets.fromLTRB(16, 4, 16, math.max(AddFab.space, 24 + slack)),
                          onReorder: _reorder,
                          proxyDecorator: (child, _, _) =>
                              Material(color: Colors.transparent, elevation: 6, child: child),
                          itemCount: _cats.length,
                          itemBuilder: (_, i) => _row(i),
                        ),
                      ),
              ),
            ]),
            AddFab(label: tr.categoryNew, onPressed: () => _open(), wrap: (w) => TourTarget('fin-cat-add', child: w)),
            const Positioned.fill(child: ScreenFrame()),
          ]),
        ),
      );
}
