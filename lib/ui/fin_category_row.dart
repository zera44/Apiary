import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/finance.dart';
import 'fin_style.dart';
import 'theme.dart';

/// Рядок списку категорій: кружечок зі значком і назва (до двох рядків, повна - утриманням).
/// Один на весь застосунок: вибір категорії в операції й розділ «Категорії». Рядки стоять
/// впритул і разом виглядають однією карткою: [first] і [last] - із заокругленням.
class FinCategoryRow extends StatelessWidget {
  final FinCategory category;
  final bool first;
  final bool last;
  final bool selected;
  final VoidCallback onTap;

  /// Ліворуч від значка (ручка, за яку переносять).
  final Widget? leading;

  /// Кружечок зі значком (у списку періодів його немає).
  final bool badge;
  const FinCategoryRow(
      {super.key,
      required this.category,
      required this.first,
      required this.last,
      required this.onTap,
      this.selected = false,
      this.badge = true,
      this.leading});

  @override
  Widget build(BuildContext context) {
    const r = Radius.circular(16);
    final shape = BorderRadius.vertical(top: first ? r : Radius.zero, bottom: last ? r : Radius.zero);
    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? AppColors.darkBtn : AppColors.card,
        borderRadius: shape,
        child: InkWell(
          borderRadius: shape,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: EdgeInsets.fromLTRB(leading == null ? 12 : 2, 8, 12, 8),
            decoration: last ? null : BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.darkBtn))),
            child: Row(children: [
              if (leading != null) leading!,
              if (badge) ...[
                FinBadge(icon: category.icon, color: category.color, size: 42),
                const SizedBox(width: 12),
              ] else
                const SizedBox(width: 8),
              Expanded(
                child: Tooltip(
                  message: category.name,
                  excludeFromSemantics: true,
                  child: Text(category.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: AppColors.text,
                          fontSize: 13.5,
                          height: 1.2,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w400)),
                ),
              ),
              if (selected) Icon(TablerIcons.check, color: AppColors.create, size: 26),
            ]),
          ),
        ),
      ),
    );
  }
}
