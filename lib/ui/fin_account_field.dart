import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/fin_accounts.dart';
import '../l10n/l10n.dart';
import 'common.dart';
import 'fin_style.dart';
import 'theme.dart';

/// Вибір рахунку списком у нижньому вікні: назва і залишок. Повертає id.
Future<String?> pickFinAccount(
  BuildContext context, {
  required List<FinAccount> accounts,
  required Map<String, double> balances,
  required String? selected,
  String? title,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
      child: SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 12),
          Container(
              width: 44,
              height: 5,
              decoration:
                  BoxDecoration(color: AppColors.darkBtn, borderRadius: BorderRadius.circular(3))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(title ?? tr.chooseAccount,
                  style: TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              children: [
                for (final a in accounts)
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.pop(ctx, a.id),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 60),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: a.id == selected ? AppColors.create : Colors.transparent, width: 1.5),
                      ),
                      child: Row(children: [
                        FinBadge(icon: a.icon, color: a.color, size: 36),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Text(a.foreign ? '${a.name} · ${a.currency}' : a.name,
                                style: TextStyle(color: AppColors.text, fontSize: 16))),
                        const SizedBox(width: 8),
                        Text(money(balances[a.id] ?? a.startBalance, a.currency),
                            style: TextStyle(
                                color: cents(balances[a.id] ?? 0) < 0 ? AppColors.danger : AppColors.textMuted,
                                fontSize: 15)),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
        ]),
      ),
    ),
  );
}

/// Рахунки переказу однією карткою: «З рахунку» і «На рахунок» рядками, праворуч на межі
/// між ними - кнопка «поміняти місцями» (у колонці стрілок, щоб не лягала на назву).
class FinTransferCard extends StatefulWidget {
  final FinAccount? from;
  final FinAccount? to;
  final double? fromBalance;
  final double? toBalance;
  final VoidCallback onFrom;
  final VoidCallback onTo;
  final VoidCallback onSwap;

  /// Обидва рахунки одним рядком, лише назви (мало місця над клавіатурою).
  final bool line;

  /// Вищі рядки рахунків (клавіатури немає, місця досить).
  final bool big;
  const FinTransferCard(
      {super.key,
      this.line = false,
      this.big = false,
      required this.from,
      required this.to,
      required this.fromBalance,
      required this.toBalance,
      required this.onFrom,
      required this.onTo,
      required this.onSwap});

  @override
  State<FinTransferCard> createState() => _FinTransferCardState();
}

class _FinTransferCardState extends State<FinTransferCard> {
  static const _r = Radius.circular(14);

  /// Кнопка «поміняти місцями» тримається межі рядків, навіть коли вони різної висоти.
  final _link = LayerLink();

  Widget _row(BuildContext context, Key key, String label, FinAccount? a, double? balance, VoidCallback onTap,
      {required bool top}) {
    final big = widget.big;
    final badge = big ? 40.0 : 34.0;
    final name = a?.name ?? tr.finChooseAccount;
    final nameStyle = TextStyle(color: a == null ? AppColors.create : AppColors.text, fontSize: 15, height: 1.15, fontWeight: FontWeight.w600);
    final sum = a == null || balance == null ? null : money(balance, a.currency);
    final sumStyle = TextStyle(
        color: sum != null && cents(balance!) < 0 ? AppColors.danger : AppColors.textMuted, fontSize: 13);
    final shape = top ? const BorderRadius.vertical(top: _r) : const BorderRadius.vertical(bottom: _r);
    return Material(
      color: AppColors.card,
      borderRadius: shape,
      child: InkWell(
        key: key,
        borderRadius: shape,
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: big ? 88 : 66),
          padding: EdgeInsets.fromLTRB(big ? 10 : 12, big ? 14 : 6, 4, big ? 14 : 6),
          child: Row(children: [
            if (a != null)
              FinBadge(icon: a.icon, color: a.color, size: badge)
            else
              Container(
                width: badge,
                height: badge,
                decoration: BoxDecoration(
                    shape: BoxShape.circle, border: Border.all(color: AppColors.neutralBtn, width: 1.5)),
                child: Icon(TablerIcons.wallet, size: 19, color: AppColors.textMuted),
              ),
            SizedBox(width: big ? 8 : 10),
            Expanded(
              child: NameValueRow(
                nameText: name,
                nameStyle: nameStyle,
                gap: 6,
                name: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(label, style: TextStyle(color: AppColors.textMuted, fontSize: 11.5, height: 1.15)),
                  // довга назва рахунку - два рядки
                  Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: nameStyle),
                ]),
                trailing: [if (sum != null) Text(sum, maxLines: 1, softWrap: false, style: sumStyle)],
                trailingTexts: [if (sum != null) (sum, sumStyle)],
              ),
            ),
            SizedBox(width: 42, child: Icon(TablerIcons.chevron_down, color: AppColors.textMuted)),
          ]),
        ),
      ),
    );
  }

  Widget _lineTile(Key key, String label, FinAccount? a, VoidCallback onTap) => Expanded(
        child: Semantics(
          button: true,
          label: label,
          child: Material(
            color: AppColors.card,
            borderRadius: const BorderRadius.all(_r),
            child: InkWell(
              key: key,
              borderRadius: const BorderRadius.all(_r),
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                    borderRadius: const BorderRadius.all(_r), border: Border.all(color: AppColors.darkBtn)),
                child: Text(a?.name ?? tr.finChooseAccount,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: a == null ? AppColors.create : AppColors.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => widget.line ? _asLine() : _asCard(context);

  Widget _asLine() => Row(children: [
        _lineTile(const ValueKey('fin-transfer-from'), tr.transferFromShort, widget.from, widget.onFrom),
        TapZone(
          key: const ValueKey('fin-transfer-swap'),
          label: tr.swapAccounts,
          onTap: widget.onSwap,
          child: Icon(TablerIcons.arrow_right, color: AppColors.create, size: 24),
        ),
        _lineTile(const ValueKey('fin-transfer-to-account'), tr.transferToShort, widget.to, widget.onTo),
      ]);

  Widget _asCard(BuildContext context) => Container(
        foregroundDecoration: BoxDecoration(
            borderRadius: const BorderRadius.all(_r), border: Border.all(color: AppColors.darkBtn)),
        child: Stack(children: [
          Column(mainAxisSize: MainAxisSize.min, children: [
          _row(context, const ValueKey('fin-transfer-from'), tr.transferFromShort, widget.from, widget.fromBalance, widget.onFrom,
              top: true),
          // межа рядків; кнопка - поверх обох
          CompositedTransformTarget(
            link: _link,
            child: SizedBox(
              height: 1,
              width: double.infinity,
              child: ColoredBox(color: AppColors.darkBtn),
            ),
          ),
          _row(context, const ValueKey('fin-transfer-to-account'), tr.transferToShort, widget.to, widget.toBalance, widget.onTo,
              top: false),
          ]),
          Positioned(
            top: 0,
            right: 0,
            child: CompositedTransformFollower(
              link: _link,
              targetAnchor: Alignment.centerRight,
              followerAnchor: Alignment.centerRight,
              child: Tooltip(
                message: tr.swapAccounts,
                excludeFromSemantics: true,
                child: TapZone(
                  key: const ValueKey('fin-transfer-swap'),
                  label: tr.swapAccounts,
                  onTap: widget.onSwap,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                        color: AppColors.darkBtn,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.create, width: 1.5)),
                    child: Icon(TablerIcons.arrows_up_down, color: AppColors.create, size: 22),
                  ),
                ),
              ),
            ),
          ),
        ]),
      );
}
