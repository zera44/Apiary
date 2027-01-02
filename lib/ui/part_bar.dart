import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../logic/app_part.dart';
import '../logic/modules.dart';
import '../logic/news.dart';
import '../screens/fin_add_screen.dart';
import '../tutorial/guided.dart' show GuideHostState;
import 'common.dart';
import 'menu_pill.dart';
import 'theme.dart';

/// Перемикач частин унизу екрана: «Обходи / Склад / Фінанси» ([Scaffold.bottomNavigationBar]
/// головних екранів). Клавіатура його закриває. Немає в уроці (пісочниця - одна частина) і коли
/// лишилась сама «Обходи».
class PartBar extends StatelessWidget {
  final Repository repo;
  final AppPart part;
  const PartBar({super.key, required this.repo, required this.part});

  @override
  Widget build(BuildContext context) {
    if (context.findAncestorStateOfType<GuideHostState>() != null) return const _NoBar();
    return ValueListenableBuilder<Set<AppModule>>(
      valueListenable: Modules.notifier,
      builder: (context, _, _) {
        final parts = AppParts.visible;
        if (parts.length < 2) return const _NoBar();
        final size = MediaQuery.sizeOf(context);
        // телефон боком: низька смужка - значок поруч із назвою
        final low = size.width > size.height && size.height < 600;
        return Material(
          key: const ValueKey('part-bar'),
          color: AppColors.card,
          child: SafeArea(
            top: false,
            child: DecoratedBox(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.neutralBtn))),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Row(children: [for (final p in parts) Expanded(child: _item(context, p, low))]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Утримання «Фінансів» - одразу нова витрата; після збереження лишаємось у фінансах.
  Future<void> _quickExpense(BuildContext context) async {
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final msg = await nav.push<String>(MaterialPageRoute(builder: (_) => FinAddScreen(repo: repo)));
    if (msg == null || !nav.mounted) return;
    AppParts.open(nav, repo, AppPart.fin, instant: true);
    messenger.showSnackBar(SnackBar(content: SnackText(msg)));
  }

  Widget _item(BuildContext context, AppPart p, bool low) {
    final on = p == part;
    final color = on ? AppColors.create : AppColors.textMuted;
    final plain = Icon(p.icon, color: color, size: 28);
    // «Склад»: час докупити те, про що людина ще не знає
    final icon = p != AppPart.stock || on
        ? plain
        : ValueListenableBuilder<bool>(
            valueListenable: News.stock,
            builder: (_, dot, child) => Stack(clipBehavior: Clip.none, children: [
              child!,
              if (dot) const Positioned(right: -9, top: -5, child: NewsDot(key: ValueKey('stock-dot'))),
            ]),
            child: plain,
          );
    final text = Text(p.label,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.fade,
        style: TextStyle(
            color: color, fontSize: 12, height: 1.15, fontWeight: on ? FontWeight.w800 : FontWeight.w500));
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        key: ValueKey('part-${p.name}'),
        // своя частина - на її головний екран (з «Рахунків» - на «Фінанси», з карти - до пасік)
        onTap: () => on
            ? Navigator.of(context).popUntil(AppParts.isBase)
            : AppParts.open(Navigator.of(context), repo, p, instant: true),
        onLongPress: p == AppPart.fin ? () => _quickExpense(context) : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: low ? 48 : 58),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
            child: low
                ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    icon,
                    const SizedBox(width: 8),
                    Flexible(child: text),
                  ])
                : Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                    icon,
                    const SizedBox(height: 2),
                    text,
                  ]),
          ),
        ),
      ),
    );
  }
}

/// Перемикача немає - лише місце під системну панель телефона ([Scaffold] із нижньою панеллю прибирає цей відступ
/// із вмісту).
class _NoBar extends StatelessWidget {
  const _NoBar();

  @override
  Widget build(BuildContext context) => const SafeArea(top: false, child: SizedBox(width: double.infinity));
}
