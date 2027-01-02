import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/finance.dart';
import '../ui/common.dart';
import '../ui/fin_category_row.dart';
import '../ui/fin_style.dart';
import '../ui/theme.dart';
import '../ui/whole_words.dart';
import '../l10n/l10n.dart';

/// Знак «створити нову категорію» у відповіді [FinPickCategoryScreen].
const kPickNewCategory = '__new__';

/// Скільки «частих» категорій показати вгорі.
const kOftenCategories = 3;

/// Вибір категорії: пошук, «Часто» (найчастіші плитками) і всі категорії списком у тому порядку,
/// як людина їх розставила. Повертає id обраної або [kPickNewCategory].
class FinPickCategoryScreen extends StatefulWidget {
  final List<FinCategory> categories;
  final String? selected;

  /// id категорій від найчастішої (`Repository.oftenFinCategories`).
  final List<String> often;
  const FinPickCategoryScreen({super.key, required this.categories, this.selected, this.often = const []});

  @override
  State<FinPickCategoryScreen> createState() => _FinPickCategoryScreenState();
}

class _FinPickCategoryScreenState extends State<FinPickCategoryScreen> {
  String _q = '';

  static const _tileStyle = TextStyle(fontSize: 11, height: 1.15);
  static const _gap = 8.0;

  /// «Часто» має сенс, коли список довший за екран; на кожну - хоч один запис.
  late final List<FinCategory> _often = () {
    if (widget.categories.length <= 6) return const <FinCategory>[];
    final byId = {for (final c in widget.categories) c.id: c};
    final list = [for (final id in widget.often) if (byId[id] != null) byId[id]!];
    return list.length < 2 ? const <FinCategory>[] : list.take(kOftenCategories).toList();
  }();

  void _pick(FinCategory c) => Navigator.pop(context, c.id);

  Widget _caption(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
        child: Text(text, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
      );

  /// Плитки в один ряд; ширина - за найдовшим словом назви (слово не рветься). Не вміщуються
  /// три - показуємо дві.
  Widget _oftenTiles() => LayoutBuilder(builder: (context, box) {
        var list = _often;
        List<double> need(List<FinCategory> l) =>
            [for (final c in l) math.max(64, widestWordOf(context, c.name, _tileStyle) + 8)];
        double sum(List<double> l) => l.fold(0.0, (a, b) => a + b) + _gap * (l.length - 1);
        while (list.length > 2 && sum(need(list)) > box.maxWidth) {
          list = list.sublist(0, list.length - 1);
        }
        final w = need(list);
        final extra = math.max(0.0, (box.maxWidth - 0.5 - sum(w)) / list.length);
        return IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < list.length; i++) ...[
              if (i > 0) const SizedBox(width: _gap),
              // дві й вужче не вміщаються - ділять ширину порівну
              Flexible(
                flex: math.max(1, ((w[i] + extra) * 100).round()),
                child: SizedBox(
                  width: w[i] + extra,
                  child: Material(
                    color: AppColors.card,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                            color: list[i].id == widget.selected ? AppColors.create : AppColors.darkBtn,
                            width: list[i].id == widget.selected ? 2 : 1)),
                    child: InkWell(
                      key: ValueKey('fin-cat-often-$i'),
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _pick(list[i]),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 10),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          FinBadge(icon: list[i].icon, color: list[i].color, size: 44),
                          const SizedBox(height: 6),
                          Text(list[i].name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: _tileStyle.copyWith(color: AppColors.text)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ]),
        );
      });

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = [
      for (final c in widget.categories)
        if (q.isEmpty || c.name.toLowerCase().contains(q)) c
    ];
    final often = q.isEmpty && _often.isNotEmpty;
    return Scaffold(
      body: SafeArea(
        child: Stack(children: [
          ScreenColumn(children: [
            TopBar(title: tr.category, onBack: () => Navigator.pop(context)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                key: const ValueKey('fin-cat-search'),
                style: TextStyle(color: AppColors.text),
                decoration: InputDecoration(
                  hintText: tr.searchHint,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  prefixIcon: Icon(TablerIcons.search, color: AppColors.textMuted),
                ),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            Expanded(
              child: ListView.builder(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, AddFab.space),
                itemCount: list.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    if (list.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Text(tr.stockNothingFound,
                            textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
                      );
                    }
                    if (!often) return const SizedBox.shrink();
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _caption(tr.finCatOften),
                      _oftenTiles(),
                      const SizedBox(height: 10),
                      _caption(tr.all),
                    ]);
                  }
                  final c = list[i - 1];
                  return FinCategoryRow(
                    key: ValueKey('fin-cat-row-${c.id}'),
                    category: c,
                    first: i == 1,
                    last: i == list.length,
                    selected: c.id == widget.selected,
                    onTap: () => _pick(c),
                  );
                },
              ),
            ),
          ]),
          AddFab(label: tr.categoryNew, onPressed: () => Navigator.pop(context, kPickNewCategory)),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    );
  }
}
