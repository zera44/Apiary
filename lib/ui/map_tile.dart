import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'common.dart';
import 'grid_view.dart';
import 'theme.dart';

/// Єдина плитка-мініатюра карти: «Мої пасіки» і «Шаблони» (і вибір шаблону).
/// Зверху назва (до двох рядків цілими словами), далі мініатюра з розміром,
/// під нею - «Змінити» й «Видалити» (кнопки не на самій плитці).
class MapTile extends StatelessWidget {
  final String name;
  final List<SceneCell> cells;

  /// Напис на мініатюрі (напр. «2×2»); null - без напису.
  final String? sizeLabel;
  final String? tooltip;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;
  const MapTile({
    super.key,
    required this.name,
    required this.cells,
    this.sizeLabel,
    this.tooltip,
    this.onTap,
    this.onLongPress,
    this.onRename,
    this.onDelete,
  });

  /// Висота рядка кнопок під плиткою (зона дотику 48).
  static const double buttonsHeight = 48;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      // довга назва - два рядки, повна - утриманням
      Tooltip(
        message: name,
        excludeFromSemantics: true,
        child: Text(name,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.text, fontSize: 13, fontWeight: FontWeight.bold)),
      ),
      const SizedBox(height: 5),
      Expanded(
        child: Tooltip(
          message: tooltip ?? name,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.darkBtn, width: 3),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onTap,
                  onLongPress: onLongPress,
                  child: Stack(children: [
                    Positioned.fill(
                        child: IgnorePointer(
                            child: RepaintBoundary(child: SceneThumbnail(cells: cells)))),
                    if (sizeLabel != null)
                      Positioned(
                        left: 6,
                        bottom: 4,
                        child: Text(sizeLabel!,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                shadows: [Shadow(blurRadius: 3)])),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
      if (onRename != null || onDelete != null)
        SizedBox(
          height: buttonsHeight,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (onRename != null)
              CircleIconButton(
                  icon: 'pencil',
                  bg: AppColors.rename,
                  size: 36,
                  tooltip: tr.rename,
                  onPressed: onRename),
            if (onDelete != null)
              CircleIconButton(
                  icon: 'trash',
                  bg: AppColors.danger,
                  size: 36,
                  tooltip: tr.delete,
                  onPressed: onDelete),
          ]),
        ),
    ]);
  }
}

/// Сітка плиток: завжди по 2 в ряд, плитка квадратна; висота рядка росте з
/// шрифтом (назва до двох рядків) і кнопками під плиткою.
class MapTileGrid extends StatelessWidget {
  final int itemCount;
  final Widget Function(BuildContext, int) itemBuilder;
  const MapTileGrid({super.key, required this.itemCount, required this.itemBuilder});

  static const double _pad = 12;
  static const double _gap = 12;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final nameH = scaler.scale(13) * 1.25 * 2;
    return LayoutBuilder(builder: (context, c) {
      final side = (c.maxWidth - _pad * 2 - _gap) / 2;
      return GridView.builder(
        padding: const EdgeInsets.all(_pad),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: _gap,
          crossAxisSpacing: _gap,
          mainAxisExtent: nameH + 5 + side + MapTile.buttonsHeight,
        ),
        itemCount: itemCount,
        itemBuilder: itemBuilder,
      );
    });
  }
}
