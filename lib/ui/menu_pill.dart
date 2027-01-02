import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import '../logic/news.dart';
import 'theme.dart';

/// Червона крапка новини.
class NewsDot extends StatelessWidget {
  const NewsDot({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: AppColors.danger,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.bg, width: 2),
          ),
        ),
      );
}

/// Число новин біля розділу в меню.
class NewsCount extends StatelessWidget {
  final int n;
  const NewsCount(this.n, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: AppColors.danger, borderRadius: BorderRadius.circular(20)),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text('$n',
              style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.2, fontWeight: FontWeight.w800)),
        ),
      );
}

/// Плашка «≡ назва ⌄» - відкриває меню навігації. Одна на весь застосунок: у шапках екранів і на карті.
class MenuPill extends StatelessWidget {
  final String title;

  /// null - лише для вигляду (карта в уроці).
  final VoidCallback? onTap;
  final bool chevron;

  /// Показувати крапку новин (в уроці - ні).
  final bool dot;
  const MenuPill({super.key, required this.title, required this.onTap, this.chevron = true, this.dot = true});

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
          color: AppColors.popupBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.create, width: 1.5)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(TablerIcons.menu_2, size: 20, color: AppColors.create),
        const SizedBox(width: 8),
        // довга назва - у два рядки, повна - утриманням
        Flexible(
          child: Tooltip(
            message: title,
            excludeFromSemantics: true,
            child: Text(title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.text, fontSize: 16, height: 1.15, fontWeight: FontWeight.bold)),
          ),
        ),
        if (chevron) ...[
          const SizedBox(width: 4),
          Icon(TablerIcons.chevron_down, size: 20, color: AppColors.create),
        ],
      ]),
    );
    final tap = onTap == null
        ? pill
        : Semantics(
            button: true,
            label: tr.menu,
            child: InkWell(borderRadius: BorderRadius.circular(22), onTap: onTap, child: pill));
    if (!dot || onTap == null) return tap;
    return ListenableBuilder(
      listenable: News.changes,
      builder: (context, _) => Stack(clipBehavior: Clip.none, children: [
        tap,
        if (News.menu) const Positioned(left: 24, top: -4, child: NewsDot(key: ValueKey('menu-dot'))),
      ]),
    );
  }
}
