import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import 'theme.dart';

/// Смужка-повідомлення вгорі списку: дотик веде до справи, хрестик ховає.
class NoticeStrip extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  final VoidCallback? onClose;
  final bool urgent;
  const NoticeStrip({super.key, required this.text, required this.onTap, this.onClose, this.urgent = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: Material(
          color: AppColors.card,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: urgent ? AppColors.danger : AppColors.create, width: 1.5)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Row(children: [
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(text,
                        style: TextStyle(
                            color: AppColors.text, fontSize: 15, height: 1.2, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(TablerIcons.chevron_right, color: AppColors.create, size: 24),
                if (onClose == null)
                  const SizedBox(width: 12)
                else
                  IconButton(
                    tooltip: tr.close,
                    onPressed: onClose,
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    icon: Icon(TablerIcons.x, color: AppColors.textMuted, size: 22),
                  ),
              ]),
            ),
          ),
        ),
      );
}
