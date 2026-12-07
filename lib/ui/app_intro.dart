import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import 'guide_bubble.dart';
import 'app_logo.dart';
import 'theme.dart';

/// Короткий вступ перед вибором «синя / червона»: що це за застосунок.
/// Один екран, одна кнопка «Далі»; «назад» нічого не робить (як і на виборі).
Future<void> showAppIntro(NavigatorState nav) {
  return nav.push<void>(MaterialPageRoute<void>(
    builder: (ctx) => PopScope(
      canPop: false,
      child: AppIntroScreen(onNext: () => Navigator.of(ctx).pop()),
    ),
  ));
}

class AppIntroScreen extends StatefulWidget {
  final VoidCallback onNext;
  const AppIntroScreen({super.key, required this.onNext});

  @override
  State<AppIntroScreen> createState() => _AppIntroScreenState();
}

class _AppIntroScreenState extends State<AppIntroScreen> {
  // розгорнута плитка (одна): 0 карта, 1 обходи, 2 модулі; -1 - усі згорнуті
  int _open = 0;
  final Set<int> _chips = {};

  @override
  Widget build(BuildContext context) {
    final tiles = [
      (TablerIcons.map_pin, tr.introTileMap, tr.introTileMapText),
      (TablerIcons.clipboard_check, tr.introTileVisits, tr.introTileVisitsText),
      (TablerIcons.puzzle, tr.introTileModules, tr.introAppModulesLead),
    ];
    final chips = [
      (TablerIcons.box, tr.introChipStock),
      (TablerIcons.coin, tr.introChipFinance),
      (TablerIcons.sparkles, tr.introChipAi),
      (TablerIcons.qrcode, tr.introChipQr),
    ];
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(children: [
            // найбільший шрифт (знайомство): усе вміщується без прокрутки -
            // за браку місця весь вміст рівномірно зменшується
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                return Align(
                  alignment: Alignment.topLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: box.maxWidth,
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const AppLogo(size: 64),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Vulyk',
                                  key: const ValueKey('intro-app-name'),
                                  style: TextStyle(color: AppColors.text, fontSize: 34, fontWeight: FontWeight.w800)),
                              Text(tr.introAppTagline,
                                  style: TextStyle(color: AppColors.create, fontSize: 17, fontWeight: FontWeight.w700)),
                            ]),
                          ),
                        ]),
                        const SizedBox(height: 18),
                        Text(tr.introAppQuestion,
                            key: const ValueKey('intro-app-question'),
                            style: TextStyle(color: AppColors.textMuted, fontSize: 18, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        for (var i = 0; i < tiles.length; i++) ...[
                          _tile(i, tiles[i].$1, tiles[i].$2, tiles[i].$3, i == 2 ? chips : null),
                          const SizedBox(height: 10),
                        ],
                        const SizedBox(height: 4),
                        Text(tr.introAppSlogan,
                            style: TextStyle(color: AppColors.create, fontSize: 17, height: 1.4, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 16),
            LessonPillButton(
                key: const ValueKey('intro-app-next'),
                label: tr.nextAction,
                icon: TablerIcons.chevron_right,
                onPressed: widget.onNext),
          ]),
        ),
      ),
    );
  }

  Widget _tile(int i, IconData icon, String title, String text, List<(IconData, String)>? chips) {
    final open = _open == i;
    return Material(
      color: AppColors.popupBg,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: open ? AppColors.create : Colors.transparent, width: 1.5)),
      child: InkWell(
        key: ValueKey('intro-tile-$i'),
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => _open = open ? -1 : i),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icon, color: AppColors.create, size: 26),
                const SizedBox(width: 12),
                Expanded(child: Text(title, style: TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w800))),
                Icon(open ? TablerIcons.chevron_up : TablerIcons.chevron_down, color: AppColors.textMuted, size: 22),
              ]),
              if (open) ...[
                const SizedBox(height: 8),
                Text(text, style: TextStyle(color: AppColors.text, fontSize: 16, height: 1.4)),
                if (chips != null) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (var c = 0; c < chips.length; c++)
                      _chip(c, chips[c].$1, chips[c].$2),
                  ]),
                ],
              ],
            ]),
          ),
        ),
      ),
    );
  }

  Widget _chip(int c, IconData icon, String label) {
    final on = _chips.contains(c);
    return Material(
      color: on ? AppColors.create : AppColors.typeBtn,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: ValueKey('intro-chip-$c'),
        borderRadius: BorderRadius.circular(20),
        onTap: () => setState(() => on ? _chips.remove(c) : _chips.add(c)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: on ? AppColors.darkBtn : AppColors.create),
            const SizedBox(width: 6),
            Flexible(
              child: Text(label,
                  style: TextStyle(color: on ? AppColors.darkBtn : AppColors.text, fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ),
    );
  }
}
