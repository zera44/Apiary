import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../logic/app_part.dart';
import '../ui/common.dart';
import '../ui/theme.dart';

/// Перший вхід: «Що робимо сьогодні?» - вибір частини. Далі застосунок відкривається там, де були
/// востаннє. null - вийшли «назад» (тоді «Обходи»).
Future<AppPart?> showPartChoice(NavigatorState nav) => nav.push<AppPart>(PageRouteBuilder<AppPart>(
    pageBuilder: (_, _, _) => const PartChoiceScreen(),
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero));

class PartChoiceScreen extends StatelessWidget {
  const PartChoiceScreen({super.key});

  static const _colors = {
    AppPart.rounds: Color(0xFFF2CB67),
    AppPart.stock: Color(0xFF8E9D3D),
    AppPart.fin: Color(0xFF6B9DB8),
  };

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Stack(children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      Image.asset('assets/guide/beekeeper.webp', height: 104, filterQuality: FilterQuality.medium),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(tr.partChoiceTitle,
                            style: TextStyle(
                                color: AppColors.text, fontSize: 19, height: 1.2, fontWeight: FontWeight.w800)),
                      ),
                    ]),
                    const SizedBox(height: 14),
                    for (final p in AppParts.visible) _card(context, p),
                    const SizedBox(height: 2),
                    Text(tr.partChoiceHint,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textMuted, fontSize: 12, height: 1.3)),
                  ]),
                ),
              ),
            ),
            const Positioned.fill(child: ScreenFrame()),
          ]),
        ),
      );

  Widget _card(BuildContext context, AppPart p) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Semantics(
          button: true,
          child: Material(
            color: AppColors.card,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22), side: BorderSide(color: AppColors.neutralBtn)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('part-choice-${p.name}'),
              onTap: () => Navigator.of(context).pop(p),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  CircleAvatar(
                      radius: 32,
                      backgroundColor: _colors[p],
                      child: Icon(p.icon, size: 36, color: const Color(0xFF1D1611))),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.label,
                          style: TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(p.desc, style: TextStyle(color: AppColors.textMuted, fontSize: 12.5, height: 1.25)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}
