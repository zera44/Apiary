import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/fin_accounts.dart';
import '../data/finance.dart';
import '../l10n/l10n.dart';
import '../logic/fin_period.dart';
import 'common.dart';
import 'fin_category_row.dart';
import 'fin_style.dart';
import 'theme.dart';
import 'whole_words.dart';

/// Рядок виписки: значок і назва категорії, під нею рахунок і коментар, праворуч сума
/// (не вміщується поруч із назвою - під нею).
class FinEntryTile extends StatelessWidget {
  final FinEntry entry;
  final Map<String, FinCategory> cats;
  final Map<String, FinAccount> accounts;
  final VoidCallback onTap;
  const FinEntryTile(
      {super.key, required this.entry, required this.cats, required this.onTap, this.accounts = const {}});

  /// Назва категорії запису.
  static String nameOf(FinEntry e, Map<String, FinCategory> cats) =>
      e.fromStock ? kFinStockCategoryName : (cats[e.categoryId]?.name ?? tr.noCategory);

  @override
  Widget build(BuildContext context) {
    final c = cats[entry.categoryId];
    final name = nameOf(entry, cats);
    final muted = entry.cancelled;
    final strike = muted ? TextDecoration.lineThrough : null;
    final acc = entry.fromStock ? null : accounts[entry.accountId];
    final note = (entry.comment ?? '').trim();
    final sub = [
      if (acc != null) acc.name,
      if (note.isNotEmpty && note != name) note else if (entry.title.isNotEmpty) entry.title,
      if (muted) tr.cancelledMark,
    ].join(' · ');
    final nameStyle = TextStyle(
        color: muted ? AppColors.textMuted : AppColors.text, fontSize: 13.5, height: 1.15, decoration: strike);
    final sum = '${entry.isExpense ? '−' : '+'}${uah(entry.amount)}';
    final sumStyle =
        TextStyle(color: finAmountColor(entry), fontSize: 13.5, fontWeight: FontWeight.w600, decoration: strike);
    final foreign =
        acc != null && acc.foreign && entry.accountAmount != null ? money(entry.accountAmount!, acc.currency) : null;
    final foreignStyle = TextStyle(color: AppColors.textMuted, fontSize: 11);
    final wide = foreign != null && textWidthOf(context, foreign, foreignStyle) > textWidthOf(context, sum, sumStyle);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
        child: Row(children: [
          Opacity(
            opacity: muted ? 0.4 : 1,
            child: entry.fromStock
                ? const FinBadge(icon: 'home', color: 'olive')
                : FinBadge(icon: c?.icon ?? 'other', color: c?.color ?? 'nut'),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              NameValueRow(
                nameText: name,
                nameStyle: nameStyle,
                name: Tooltip(
                  message: name,
                  excludeFromSemantics: true,
                  child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: nameStyle),
                ),
                trailing: [
                  Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                    Text(sum, maxLines: 1, softWrap: false, style: sumStyle),
                    if (foreign != null) Text(foreign, maxLines: 1, softWrap: false, style: foreignStyle),
                  ]),
                ],
                trailingTexts: [if (foreign != null && wide) (foreign, foreignStyle) else (sum, sumStyle)],
              ),
              // на всю ширину рядка, а не лише під назвою: коментар рідше переноситься
              if (sub.isNotEmpty)
                Text(sub,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11, height: 1.2)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Операції одного дня однією карткою; між рядками - риска.
class FinDayCard extends StatelessWidget {
  final List<Widget> rows;
  const FinDayCard({super.key, required this.rows});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: AppColors.darkBtn),
            rows[i],
          ],
        ]),
      );
}

/// Рядок періоду: «‹ Грудень 2026 ⌄ ›». Дотик по назві - вибір періоду.
class FinPeriodLine extends StatelessWidget {
  final FinPeriodSel sel;
  final ValueChanged<int> onShift;
  final VoidCallback onTap;
  const FinPeriodLine({super.key, required this.sel, required this.onShift, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final custom = sel.period == FinPeriod.custom;
    final off = AppColors.textMuted.withValues(alpha: 0.35);
    return Row(children: [
      if (!custom)
        IconButton(
            onPressed: () => onShift(-1),
            tooltip: tr.earlier,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: Icon(TablerIcons.chevron_left, color: AppColors.create)),
      Expanded(
        child: Semantics(
          button: true,
          child: InkWell(
            key: const ValueKey('ops-period'),
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(
                  child: Text(sel.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 4),
                Icon(TablerIcons.chevron_down, size: 20, color: AppColors.textMuted),
              ]),
            ),
          ),
        ),
      ),
      if (!custom)
        IconButton(
            onPressed: sel.canGoForward ? () => onShift(1) : null,
            tooltip: tr.later,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: Icon(TablerIcons.chevron_right, color: sel.canGoForward ? AppColors.create : off)),
    ]);
  }
}

/// «Витрати» й «Дохід» двома плитками; дотик лишає у списку тільки їх, ще один - знову все.
/// Суми не вміщуються поруч - плитки одна під одною.
class FinTotalsTiles extends StatelessWidget {
  final double expense;
  final double income;

  /// 0 - усі, 1 - витрати, 2 - доходи.
  final int selected;
  final ValueChanged<int> onChanged;
  const FinTotalsTiles(
      {super.key, required this.expense, required this.income, required this.selected, required this.onChanged});

  static const _sum = TextStyle(fontSize: 13, fontWeight: FontWeight.w700);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final e = signedUah(expense, plus: false), i = signedUah(income, plus: true);
        final half = (box.maxWidth - 8) / 2 - 24;
        final two = textWidthOf(context, e, _sum) <= half && textWidthOf(context, i, _sum) <= half;
        Widget tile(int f, String key, String label, String sum, Color color) {
          final on = selected == f;
          final l = Text(label, style: TextStyle(color: AppColors.textMuted, fontSize: 11));
          final s = Text(sum, maxLines: 1, softWrap: false, style: _sum.copyWith(color: color));
          return Semantics(
            button: true,
            selected: on,
            child: Material(
              color: on ? AppColors.darkBtn : AppColors.card,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                key: ValueKey(key),
                borderRadius: BorderRadius.circular(16),
                onTap: () => onChanged(on ? 0 : f),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: on ? AppColors.create : AppColors.darkBtn, width: on ? 2 : 1)),
                  child: two
                      ? Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [l, s])
                      : Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          children: [l, s]),
                ),
              ),
            ),
          );
        }

        final a = tile(1, 'ops-kind-expense', tr.expenses, e, AppColors.text);
        final b = tile(2, 'ops-kind-income', tr.income, i, cents(income) == 0 ? AppColors.text : AppColors.grass);
        return two
            ? Row(children: [Expanded(child: a), const SizedBox(width: 8), Expanded(child: b)])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 8), b]);
      });
}

/// Що обрано у фільтрі: id, назва, значок.
typedef FinFilterItem = ({String id, String name, String icon, String color});

/// Кнопки фільтра «Рахунок ⌄» і «Категорія ⌄». Обране - назвою в медовому ободку з хрестиком, що
/// скидає. Найдовше слово назви не вміщується в половину - кнопки одна під одною.
class FinFilterBar extends StatelessWidget {
  final FinFilterItem? account;
  final FinFilterItem? category;
  final VoidCallback onAccount;
  final VoidCallback onCategory;
  final VoidCallback onClearAccount;
  final VoidCallback onClearCategory;
  const FinFilterBar(
      {super.key,
      required this.account,
      required this.category,
      required this.onAccount,
      required this.onCategory,
      required this.onClearAccount,
      required this.onClearCategory});

  static const _st = TextStyle(fontSize: 11.5, height: 1.15);

  /// Поле ліворуч і місце під стрілку чи хрестик.
  static const _pad = 10.0 + 30.0;
  static const _badge = 26.0 + 6.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final half = (box.maxWidth - 8) / 2;
        final names = [account?.name ?? tr.finAccount, category?.name ?? tr.category];
        final two = names.every((n) => widestWordOf(context, n, _st) + _pad + 4 <= half);
        final w = two ? half : box.maxWidth;
        final a = _button(context, 'account', names[0], account, w, onAccount, onClearAccount);
        final c = _button(context, 'category', names[1], category, w, onCategory, onClearCategory);
        return two
            ? IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: a),
                const SizedBox(width: 8),
                Expanded(child: c),
              ]))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 8), c]);
      });

  Widget _button(BuildContext context, String key, String name, FinFilterItem? item, double width, VoidCallback onTap,
      VoidCallback onClear) {
    final on = item != null;
    // значок - лише коли назва поруч із ним стає одним рядком
    final badge = on && textWidthOf(context, name, _st) + _pad + _badge + 4 <= width;
    final radius = BorderRadius.circular(24);
    return Stack(fit: StackFit.passthrough, children: [
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
              color: on ? AppColors.darkBtn : AppColors.card,
              borderRadius: radius,
              border: Border.all(color: on ? AppColors.create : AppColors.neutralBtn, width: on ? 2 : 1)),
        ),
      ),
      Material(
        type: MaterialType.transparency,
        child: Tooltip(
          message: name,
          excludeFromSemantics: true,
          child: InkWell(
            key: ValueKey('ops-filter-$key'),
            borderRadius: radius,
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.fromLTRB(10, 5, 30, 5),
              alignment: Alignment.center,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (item != null && badge) ...[
                  FinBadge(icon: item.icon, color: item.color, size: 26),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: _st.copyWith(color: AppColors.text)),
                ),
              ]),
            ),
          ),
        ),
      ),
      Positioned(
        right: 0,
        top: 0,
        bottom: 0,
        width: 48,
        child: on
            ? TapZone(
                key: ValueKey('ops-filter-$key-clear'),
                label: tr.finFilterClear(name),
                onTap: onClear,
                child: Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Icon(TablerIcons.x, size: 20, color: AppColors.create),
                ),
              )
            : IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Icon(TablerIcons.chevron_down, size: 20, color: AppColors.textMuted),
                ),
              ),
      ),
    ]);
  }
}

/// Вікно знизу зі списком: рядки групами (підпис групи - коли їх кілька), обране з галочкою.
/// Повертає id рядка; null - закрили.
Future<String?> showFinPickSheet(BuildContext context,
        {required String title,
        required List<(String?, List<FinFilterItem>)> groups,
        required String selected,
        required String keyPrefix,
        bool badges = true}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
        child: SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 12),
            Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(color: AppColors.darkBtn, borderRadius: BorderRadius.circular(3))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
              child: Text(title,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w700)),
            ),
            Flexible(
              child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), children: [
                for (final (caption, items) in groups) ...[
                  if (caption != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
                      child: Text(caption, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    ),
                  for (var i = 0; i < items.length; i++)
                    FinCategoryRow(
                      key: ValueKey('$keyPrefix-${items[i].id}'),
                      category: FinCategory(
                          id: items[i].id,
                          name: items[i].name,
                          kind: '',
                          toStock: false,
                          icon: items[i].icon,
                          color: items[i].color),
                      badge: badges,
                      first: i == 0,
                      last: i == items.length - 1,
                      selected: items[i].id == selected,
                      onTap: () => Navigator.pop(ctx, items[i].id),
                    ),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );

/// Кнопка-кружечок у шапці (лупа, експорт); [on] - увімкнено, залита медом.
class FinHeaderButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback? onTap;
  const FinHeaderButton({super.key, required this.icon, required this.label, required this.onTap, this.on = false});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: TapZone(
          label: label,
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: on ? AppColors.create : AppColors.roundBtn, shape: BoxShape.circle),
            child: Icon(icon, size: 24, color: on ? AppColors.bg : AppColors.text),
          ),
        ),
      );
}
