import 'package:flutter/material.dart';

import 'common.dart';
import 'theme.dart';
import 'whole_words.dart';

/// Великий шрифт (від 1.3).
bool finBigFont(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) / 10 >= 1.3;

/// Рядок списку «Фінансів» - один на всі розділи (головна, рахунки, перекази, статистика): значок, назва, під
/// нею підпис, праворуч сума (не вміщується поруч із назвою - під нею), нижче - смужка частки, якщо вона є.
class FinRow extends StatelessWidget {
  final Widget badge;
  final String name;
  final bool bold;
  final String value;
  final Color? valueColor;

  /// Під назвою (дата, коментар, «+дохід · −витрати»).
  final String? sub;

  /// Під сумою (відсоток, «≈» у гривнях).
  final String? extra;

  /// Праворуч від суми (стрілка, око).
  final Widget? icon;
  final double? share;
  final Color? shareColor;
  const FinRow({
    super.key,
    required this.badge,
    required this.name,
    required this.value,
    this.bold = false,
    this.valueColor,
    this.sub,
    this.extra,
    this.icon,
    this.share,
    this.shareColor,
  });

  @override
  Widget build(BuildContext context) {
    final nameStyle = TextStyle(
        color: AppColors.text, fontSize: 15, height: 1.15, fontWeight: bold ? FontWeight.w700 : FontWeight.w500);
    final valueStyle =
        TextStyle(color: valueColor ?? AppColors.text, fontSize: 15, height: 1.15, fontWeight: FontWeight.w700);
    final small = TextStyle(color: AppColors.textMuted, fontSize: 12, height: 1.2);
    final wide = extra != null && textWidthOf(context, extra!, small) > textWidthOf(context, value, valueStyle);
    return Row(children: [
      badge,
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          NameValueRow(
            nameText: name,
            nameStyle: nameStyle,
            name: Tooltip(
              message: name,
              excludeFromSemantics: true,
              child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: nameStyle),
            ),
            trailingTexts: [if (wide) (extra!, small) else (value, valueStyle)],
            trailingExtra: icon == null ? 0 : 28,
            trailing: [
              Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                Text(value, maxLines: 1, softWrap: false, style: valueStyle),
                if (extra != null) Text(extra!, maxLines: 1, softWrap: false, style: small),
              ]),
              if (icon != null) ...[const SizedBox(width: 4), icon!],
            ],
          ),
          if ((sub ?? '').isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: small),
          ],
          if (share != null) ...[
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: share!.clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: AppColors.darkBtn,
                valueColor: AlwaysStoppedAnimation(shareColor ?? AppColors.create),
              ),
            ),
          ],
        ]),
      ),
    ]);
  }
}

/// Картка рядка: та сама в усіх списках «Фінансів».
class FinRowCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  const FinRowCard({super.key, required this.child, this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), child: Center(child: child)),
            ),
          ),
        ),
      );
}
