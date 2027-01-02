import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/finance.dart';
import '../data/repository.dart';
import '../tutorial/fin_lesson.dart';
import '../tutorial/guided.dart';
import '../ui/common.dart';
import '../ui/fin_style.dart';
import '../ui/theme.dart';
import '../l10n/l10n.dart';

/// Нова (або змінена) категорія довідника: назва, Витрати/Дохід, чи йдуть
/// позиції на склад, значок і колір. Повертає id категорії.
class FinCategoryScreen extends StatefulWidget {
  final Repository repo;

  /// Вид нової категорії (для зміни береться з [category]).
  final String kind;
  final FinCategory? category;

  /// Урок, «Назад» після «Створити»: форма знову відкрита з назвою з репліки.
  final bool lessonFilled;
  const FinCategoryScreen(
      {super.key, required this.repo, this.kind = kFinExpense, this.category, this.lessonFilled = false});

  @override
  State<FinCategoryScreen> createState() => _FinCategoryScreenState();
}

class _FinCategoryScreenState extends State<FinCategoryScreen> {
  late final TextEditingController _name =
      TextEditingController(text: widget.category?.name ?? (widget.lessonFilled ? tr.lessonFinCategory : ''));
  late String _kind = widget.category?.kind ?? widget.kind;
  late bool _toStock = widget.category?.toStock ?? false;
  late String _icon = widget.category?.icon ?? 'other';
  late String _color = widget.category?.color ?? 'honey';
  bool _saving = false;

  bool get _editing => widget.category != null;

  /// Урок «Фінанси» приймає лише назву з репліки: на неї ведуть дальші кроки.
  bool _inLesson = false, _nameWrong = false;
  bool get _nameDone => FinLesson.same(_name.text, tr.lessonFinCategory);

  @override
  void initState() {
    super.initState();
    _inLesson = !_editing && context.findAncestorStateOfType<GuideHostState>() != null;
    if (_inLesson) {
      GuideHost.backHandlers.add(_lessonBack);
      _icon = 'frame';
    }
  }

  /// «Назад» у формі: стерти назву.
  Future<bool> _lessonBack(String key) async {
    if (mounted && key == 'free:fin-cat-name') {
      setState(() {
        _name.clear();
        _nameWrong = false;
      });
    }
    return false;
  }

  void _nameTyped(String v) {
    if (!_inLesson) return;
    setState(() => _nameWrong = !FinLesson.begins(v, tr.lessonFinCategory));
    if (_nameDone) FocusScope.of(context).unfocus(); // далі - «Створити»
  }

  @override
  void dispose() {
    GuideHost.backHandlers.remove(_lessonBack);
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_inLesson) FinLesson.category = await widget.repo.dumpAll();
    if (!mounted || _saving) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      await showInfo(context, tr.enterCategoryName);
      return;
    }
    setState(() => _saving = true);
    try {
      final repo = widget.repo;
      final String id;
      if (_editing) {
        id = widget.category!.id;
        await repo.updateFinCategory(id,
            name: name, toStock: _toStock, icon: _icon, color: _color);
      } else {
        id = await repo.addFinCategory(name, _kind,
            toStock: _toStock, icon: _icon, color: _color);
      }
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        await showInfo(context, tr.saveFailed('$e'), title: tr.error);
      }
    }
  }

  Future<void> _delete() async {
    final ok = await showConfirm(context,
        title: tr.categoryDeleteTitle, text: tr.categoryDeleteText);
    if (!ok) return;
    await widget.repo.deleteFinCategory(widget.category!.id);
    if (mounted) Navigator.pop(context, '');
  }

  @override
  Widget build(BuildContext context) {
    final expense = _kind == kFinExpense;
    // ціль уроку «Фінанси»: форму закрили - урок на крок назад
    return TourTarget('fin-cat-form', child: Scaffold(
      body: SafeArea(
        child: Stack(children: [
          ScreenColumn(children: [
            TopBar(
                title: _editing ? tr.category : tr.categoryNew,
                decorateBack: (w) => TourTarget('lesson-cancel', child: w),
                onBack: () => Navigator.pop(context)),
            Expanded(
              child: LessonCalmScroll(child: ListView(padding: const EdgeInsets.only(bottom: 12), children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(children: [
                    FinBadge(icon: _icon, color: _color, size: 60),
                    const SizedBox(width: 14),
                    Expanded(
                      child: LessonField(
                        name: 'fin-cat-name',
                        label: tr.name,
                        wrong: _nameWrong ? tr.lessonEnterIt(tr.lessonFinCategory) : null,
                        field: (label) => TextField(
                          key: const ValueKey('fin-category-name'),
                          controller: _name,
                          autofocus: _inLesson && !widget.lessonFilled,
                          style: TextStyle(color: AppColors.text, fontSize: 16),
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(labelText: label, hintText: label == null ? tr.lessonTypeHere : null),
                          onChanged: _nameTyped,
                          onSubmitted: (_) {
                            if (_inLesson) setState(() => _nameWrong = !_nameDone);
                          },
                        ),
                      ),
                    ),
                  ]),
                ),
                // позначка для уроку: назву вписано - крок іде далі
                if (_inLesson && _nameDone) const TourTarget('fin-cat-name-done', child: SizedBox.shrink()),
                if (!_editing)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: LessonLock(null, child: FinSegment(
                      labels: [tr.expenses, tr.income],
                      selected: expense ? 0 : 1,
                      onChanged: (i) => setState(() {
                        _kind = i == 0 ? kFinExpense : kFinIncome;
                        _toStock = false;
                      }),
                    )),
                  ),
                LessonLock(null, child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _toStock ? AppColors.addObject : AppColors.darkBtn),
                    ),
                    child: Row(children: [
                      Icon(TablerIcons.package, color: AppColors.addObject),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(expense ? tr.catGoesToStock : tr.catFromStock,
                              style: TextStyle(color: AppColors.text, fontSize: 15)),
                          const SizedBox(height: 2),
                          Text(expense ? tr.catGoesToStockHint : tr.catFromStockHint,
                              style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                        ]),
                      ),
                      Switch(value: _toStock, onChanged: (v) => setState(() => _toStock = v)),
                    ]),
                  )),
                LessonLock(null, child: FinStylePicker(
                    icon: _icon,
                    color: _color,
                    popularIcons: kFinPopularCategoryIcons,
                    onIcon: (k) => setState(() => _icon = k),
                    onColor: (k) => setState(() => _color = k))),
                if (_editing)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                    child: PillButton(
                      text: tr.categoryDelete,
                      bg: AppColors.neutralBtn,
                      fg: AppColors.text,
                      height: 44,
                      width: double.infinity,
                      onPressed: _delete,
                    ),
                  ),
                const LessonSlack(),
              ])),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, _inLesson ? kLessonButtonGap : 4, 16, 16),
              child: LessonLock('fin-cat-save', child: TourRing('fin-cat-save', radius: 14, child: PillButton(
                text: _editing ? tr.save : tr.create,
                bg: AppColors.accent,
                height: 52,
                radius: 26,
                fontSize: 17,
                width: double.infinity,
                onPressed: _saving ? null : _save,
              ))),
            ),
          ]),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    ));
  }
}
