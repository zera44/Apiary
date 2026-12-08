
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import 'guide_bubble.dart';
import 'whole_words.dart';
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
  // відкритий модуль (опис усередині плашки), -1 - жоден
  int _module = -1;
  // розкрита картка (опис, у «Модулях» - ще й плашки): 0 карта, 1 обходи,
  // 2 модулі, -1 - жодна; дотик по відкритій - згортає
  int _open = -1;

  void _toggle(int i) => setState(() {
        _open = _open == i ? -1 : i;
        _module = -1;
      });

  @override
  Widget build(BuildContext context) {
    final tiles = [
      (TablerIcons.map_pin, tr.introTileMap, tr.introTileMapText),
      (TablerIcons.clipboard_check, tr.introTileVisits, tr.introTileVisitsText),
      (TablerIcons.puzzle, tr.introTileModules, tr.introAppModulesLead),
    ];
    final chips = [
      (TablerIcons.box, tr.introChipStock, tr.introChipStockText),
      (TablerIcons.coin, tr.introChipFinance, tr.introChipFinanceText),
      (TablerIcons.sparkles, tr.introChipAi, tr.introChipAiText),
      (TablerIcons.qrcode, tr.introChipQr, tr.introChipQrText),
    ];
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(children: [
            // найбільший шрифт (знайомство): блок на всю ширину, плашка займає
            // вільну висоту, а її вміст за браку місця зменшується всередині
            Expanded(
              // замало висоти (тісний екран, найбільший шрифт) - екран малюється
              // вищим і рівномірно зменшується, лишаючись на всю ширину; без прокрутки
              child: FitFullWidth(
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
                const SizedBox(height: 12),
                Text(tr.introAppQuestion,
                    key: const ValueKey('intro-app-question'),
                    style: TextStyle(color: AppColors.textMuted, fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                // усе видно одразу: три картки з описом, модулі - плашками 2×2
                _row(0, tiles[0].$1, tiles[0].$2, tiles[0].$3),
                const SizedBox(height: 8),
                _row(1, tiles[1].$1, tiles[1].$2, tiles[1].$3),
                const SizedBox(height: 8),
                _card(
                    2,
                    Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _head(2, tiles[2].$1, tiles[2].$2, tiles[2].$3),
                      if (_open == 2) const SizedBox(height: 10),
                      if (_open == 2)
                      for (var r = 0; r < 2; r++) ...[
                        if (r > 0) const SizedBox(height: 8),
                        SizedBox(
                          height: 92,
                          child: Row(children: [
                            for (var k = 0; k < 2; k++) ...[
                              if (k > 0) const SizedBox(width: 8),
                              Expanded(
                                  child: _chip(r * 2 + k, chips[r * 2 + k].$1, chips[r * 2 + k].$2,
                                      chips[r * 2 + k].$3)),
                            ],
                          ]),
                        ),
                      ],
                    ]),
                ),
                const SizedBox(height: 14),
                Text(tr.introAppSlogan,
                    style: TextStyle(color: AppColors.create, fontSize: 17, height: 1.4, fontWeight: FontWeight.w800)),
                    ]),
              ),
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

  /// Картка розділу: кружечок зі значком, назва й короткий опис.
  Widget _row(int i, IconData icon, String title, String text) => _card(i, _head(i, icon, title, text));

  /// Картка розділу - одна кнопка: дотик розкриває / згортає опис.
  Widget _card(int i, Widget child) => Material(
        color: AppColors.popupBg,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: _open == i ? AppColors.create : Colors.transparent, width: 1.5)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('intro-tile-$i'),
          onTap: () => _toggle(i),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: Padding(padding: const EdgeInsets.all(12), child: child),
          ),
        ),
      );

  Widget _head(int i, IconData icon, String title, String text) => Row(children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: AppColors.typeBtn, shape: BoxShape.circle),
          child: Icon(icon, color: AppColors.create, size: 26),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w800)),
            if (_open == i) ...[
              const SizedBox(height: 2),
              Text(text,
                  key: ValueKey('intro-tile-text-$i'),
                  style: TextStyle(color: AppColors.textMuted, fontSize: 15, height: 1.3)),
            ],
          ]),
        ),
        Icon(_open == i ? TablerIcons.chevron_up : TablerIcons.chevron_down,
            color: AppColors.create, size: 24),
      ]);

  /// Плашка модуля: іконка й назва; дотик - усередині назва й короткий опис.
  /// Висота плашки стала, тож нічого не зсувається.
  Widget _chip(int c, IconData icon, String label, String text) {
    final on = _module == c;
    return SizedBox.expand(
      child: Material(
        color: on ? AppColors.typeBtn.withValues(alpha: 0.9) : AppColors.typeBtn,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: on ? AppColors.create : Colors.transparent, width: 1.5)),
        child: InkWell(
          key: ValueKey('intro-chip-$c'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => _module = on ? -1 : c),
          child: Padding(
            padding: const EdgeInsets.all(8),
            // відкрита плашка - лише опис (без назви), цілими словами на всю плашку
            child: on
                // не влазить по висоті (найбільший шрифт) - рівномірно зменшується
                ? LayoutBuilder(
                    builder: (context, box) => Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: box.maxWidth,
                          child: WholeWordsText(TextSpan(text: text),
                              key: ValueKey('intro-chip-text-$c'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: AppColors.text, fontSize: 16, height: 1.3, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                  )
                : Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: 130,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(icon, size: 30, color: AppColors.create),
                          const SizedBox(height: 6),
                          Text(label,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
                        ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/// Вміст завжди на всю ширину і без прокрутки: не влазить по висоті - малюється
/// ширшим (текст переноситься рідше, вміст стає нижчим) і рівномірно зменшується,
/// доки не вміститься. Угорі, вільне місце - знизу.
class FitFullWidth extends SingleChildRenderObjectWidget {
  const FitFullWidth({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFitFullWidth();
}

class _RenderFitFullWidth extends RenderProxyBox {
  double _k = 1;

  @override
  void performLayout() {
    final w = constraints.maxWidth, h = constraints.maxHeight;
    final c = child!;
    _k = 1;
    for (var k = 1.0; k <= 3.0; k += 0.05) {
      _k = k;
      c.layout(BoxConstraints(minWidth: w * k, maxWidth: w * k), parentUsesSize: true);
      if (!h.isFinite || c.size.height / k <= h) break;
    }
    size = constraints.constrain(Size(w, h.isFinite ? h : c.size.height / _k));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_k == 1) return super.paint(context, offset);
    layer = context.pushTransform(needsCompositing, offset, Matrix4.diagonal3Values(1 / _k, 1 / _k, 1),
        (ctx, o) => ctx.paintChild(child!, o),
        oldLayer: layer is TransformLayer ? layer as TransformLayer : null);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(Matrix4.diagonal3Values(1 / _k, 1 / _k, 1));

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: Matrix4.diagonal3Values(1 / _k, 1 / _k, 1),
        position: position,
        hitTest: (r, p) => child!.hitTest(r, position: p),
      );
}
