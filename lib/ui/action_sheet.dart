import 'package:flutter/material.dart';

import 'theme.dart';

/// Дія вікна [showActionSheet]; [danger] - видалення (червоним, останнім).
typedef SheetAction = ({String id, IconData icon, String label, bool danger});

/// Вікно знизу з діями словами - одне на весь застосунок («Змінити» під пасікою, шаблоном, товаром):
/// замість ряду значків без підпису. Повертає id дії.
Future<String?> showActionSheet(BuildContext context, {required String title, required List<SheetAction> actions}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.popupBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          key: const ValueKey('action-sheet'),
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Text(title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            for (final a in actions)
              ListTile(
                key: ValueKey('act-${a.id}'),
                minTileHeight: 56,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                leading: Icon(a.icon, color: a.danger ? AppColors.danger : AppColors.create, size: 26),
                title: Text(a.label,
                    style: TextStyle(
                        color: a.danger ? AppColors.danger : AppColors.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
                onTap: () => Navigator.pop(ctx, a.id),
              ),
          ]),
        ),
      ),
    );
