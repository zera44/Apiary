import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import 'action_sheet.dart';
import 'common.dart';
import 'grid_view.dart';
import 'theme.dart';

/// Єдина плитка-мініатюра карти: «Мої пасіки» і «Шаблони» (і вибір шаблону).
/// Зверху назва (до двох рядків цілими словами), далі мініатюра з розміром,
/// під нею - кнопка «Змінити»: вікно знизу з діями словами (перейменувати, видалити…).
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

  /// Напис останньої дії, коли це не «Видалити» (чужа пасіка - «Вийти з пасіки»).
  final String? deleteLabel;

  /// Ще дії вікна «Змінити» (між «Перейменувати» й «Видалити»).
  final List<(SheetAction, VoidCallback)> more;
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
    this.deleteLabel,
    this.more = const [],
  });

  /// Висота рядка кнопок під плиткою: відступ 6 + кнопка 48 (зона дотику 48).
  static const double buttonsHeight = 54;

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
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: PillButton(
            text: tr.edit,
            bg: AppColors.neutralBtn,
            fg: AppColors.text,
            height: 48,
            radius: 14,
            fontSize: 13,
            width: double.infinity,
            onPressed: () => _change(context),
          ),
        ),
    ]);
  }

  Future<void> _change(BuildContext context) async {
    final id = await showActionSheet(context, title: name, actions: [
      if (onRename != null) (id: 'rename', icon: TablerIcons.pencil, label: tr.rename, danger: false),
      for (final (a, _) in more) a,
      if (onDelete != null)
        (id: 'delete', icon: deleteLabel == null ? TablerIcons.trash : TablerIcons.logout, label: deleteLabel ?? tr.delete, danger: true),
    ]);
    switch (id) {
      case null:
        break;
      case 'rename':
        onRename!();
      case 'delete':
        onDelete!();
      default:
        more.firstWhere((m) => m.$1.id == id).$2();
    }
  }
}

/// Сітка плиток: завжди по 2 в ряд, плитка квадратна; висота рядка росте з
/// шрифтом (назва до двох рядків) і кнопками під плиткою.
class MapTileGrid extends StatelessWidget {
  final int itemCount;
  final Widget Function(BuildContext, int) itemBuilder;

  /// Під останнім рядом, у прокрутці (урок: запас на висоту картки).
  final Widget? footer;

  /// Відступ під останнім рядом: на екрані з «+» - [AddFab.space], щоб не закривав кнопок плитки.
  final double bottom;
  const MapTileGrid(
      {super.key, required this.itemCount, required this.itemBuilder, this.footer, this.bottom = _pad});

  static const double _pad = 12;
  static const double _gap = 12;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final nameH = scaler.scale(13) * 1.25 * 2;
    return LayoutBuilder(builder: (context, c) {
      final side = (c.maxWidth - _pad * 2 - _gap) / 2;
      final delegate = SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: _gap,
        crossAxisSpacing: _gap,
        mainAxisExtent: nameH + 5 + side + MapTile.buttonsHeight,
      );
      if (footer == null) {
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(_pad, _pad, _pad, bottom),
          gridDelegate: delegate,
          itemCount: itemCount,
          itemBuilder: itemBuilder,
        );
      }
      return CustomScrollView(slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(_pad),
          sliver: SliverGrid(
            gridDelegate: delegate,
            delegate: SliverChildBuilderDelegate(itemBuilder, childCount: itemCount),
          ),
        ),
        SliverToBoxAdapter(child: footer),
      ]);
    });
  }
}
