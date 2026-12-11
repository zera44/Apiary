import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import '../logic/fin_analytics.dart';
import '../logic/fin_series.dart';
import 'fin_style.dart';
import 'theme.dart';
import 'whole_words.dart';

/// Єдина картка-підсумок для статистики (за роками й за місяцями): великий
/// прибуток (збиток) з часткою від доходу, смужка «витрати / залишок» і під нею
/// дохід та витрати дрібніше. Кольори ті самі, що в легенді діаграми.
class FinSummaryCard extends StatelessWidget {
  final double income;
  final double expense;

  /// Показати внизу дохід і витрати (у статистиці вони йдуть окремими рядками).
  final bool showTotals;

  /// Картка натискається: стрілка ⌄/⌃ показує, розкрито чи ні ([expanded] != null).
  final VoidCallback? onTap;
  final bool? expanded;

  /// Вердикт місяця словами замість голого відсотка: «Вище за звичайне ▲» тощо.
  /// Тоді відсоток від доходу йде дрібно під сумою.
  final FinVerdict? verdict;
  const FinSummaryCard(
      {super.key,
      required this.income,
      required this.expense,
      this.showTotals = true,
      this.onTap,
      this.expanded,
      this.verdict});

  @override
  Widget build(BuildContext context) {
    final inc = income, exp = expense;
    final green = finColor('olive'), yellow = finColor('honey');
    final profit = finColor('sky'), loss = finColor('terra');
    final bal = inc - exp;
    final c = finSignColor(bal, profit, loss);
    final share = inc > 0 ? (bal / inc * 100).round() : null;
    Widget col(String label, String value, Color dot, CrossAxisAlignment a) => Column(
          crossAxisAlignment: a,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                  width: 10, height: 10, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
              const SizedBox(width: 7),
              Text(label, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            ]),
            const SizedBox(height: 2),
            Text(value,
                style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.w500)),
          ],
        );
    final v = verdict;
    return Material(
      key: const ValueKey('stat-summary'),
      color: AppColors.card,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // підсумок і плашка оцінки поруч; на великому шрифті, коли разом не
        // вміщуються, - плашка під сумою (сума має всю ширину, а не клаптик)
        LayoutBuilder(builder: (context, box) {
          const balStyle = TextStyle(fontSize: 30, fontWeight: FontWeight.w700, height: 1.15);
          const pillStyle = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700);
          final pillText = v != null ? v.text : (share != null ? tr.finShareOfIncome(share) : null);
          final pillW = pillText == null ? 0.0 : textWidthOf(context, pillText, pillStyle) + 28;
          final arrowW = expanded != null ? 26.0 : 0.0;
          final side = !box.maxWidth.isFinite ||
              textWidthOf(context, netUah(bal), balStyle) + pillW + arrowW <= box.maxWidth;
          final pill = v != null
              ? Container(
                  key: const ValueKey('stat-verdict'),
                  margin: EdgeInsets.only(left: side ? 8 : 0, top: side ? 0 : 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                      color: v.color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
                  child: Text(v.text, style: pillStyle.copyWith(color: v.color)),
                )
              : share != null
                  ? Container(
                      margin: EdgeInsets.only(left: side ? 8 : 0, top: side ? 0 : 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                          color: c.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
                      child: Text(tr.finShareOfIncome(share), style: pillStyle.copyWith(color: c)),
                    )
                  : null;
          final arrow = expanded != null
              ? Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(expanded! ? TablerIcons.chevron_up : TablerIcons.chevron_down,
                      color: AppColors.create, size: 22),
                )
              : null;
          final head = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(bal >= 0 ? tr.finProfit : tr.finLossOne,
                style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            const SizedBox(height: 2),
            // сума не переноситься; ширша за весь рядок (величезна сума на
            // найбільшому шрифті) - лише тоді зменшується
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(netUah(bal),
                  key: const ValueKey('stat-balance'), style: balStyle.copyWith(color: c)),
            ),
            if (!side && pill != null) pill,
            if (v != null && share != null)
              Text(tr.finShareOfIncome(share),
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
          ]);
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: head),
            if (side && pill != null) pill,
            if (arrow != null) arrow,
          ]);
        }),
        if (inc > 0 || exp > 0) ...[
          const SizedBox(height: 14),
          FinSplitBar(income: inc, expense: exp, height: 10),
        ],
        if (showTotals) ...[
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: col(tr.income, uah(inc), green, CrossAxisAlignment.start)),
          const SizedBox(width: 10),
          Expanded(child: col(tr.expenses, uah(exp), yellow, CrossAxisAlignment.end)),
        ]),
        ],
      ]),
        ),
      ),
    );
  }
}

/// Вердикт місяця для картки: текст і колір плашки.
class FinVerdict {
  final String text;
  final Color color;
  const FinVerdict(this.text, this.color);
}

/// Смужка «витрати / залишок»: при прибутку витрати + залишок = дохід, при
/// збитку дохід + перевитрата = витрати.
class FinSplitBar extends StatelessWidget {
  final double income;
  final double expense;
  final double height;
  const FinSplitBar({super.key, required this.income, required this.expense, this.height = 6});

  @override
  Widget build(BuildContext context) {
    final bal = income - expense;
    final c = finSignColor(bal, finColor('sky'), finColor('terra'));
    final first = bal >= 0 ? expense : income;
    final firstColor = bal >= 0 ? finColor('honey') : finColor('olive');
    final second = bal.abs();
    Widget part(double v, Color color) =>
        Expanded(flex: (v * 100).round().clamp(1, 1 << 30), child: Container(color: color));
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: Row(children: [
          if (first > 0) part(first, firstColor),
          if (first > 0 && second > 0) const SizedBox(width: 3),
          if (second > 0) part(second, c),
        ]),
      ),
    );
  }
}

/// Рядок року чи місяця в статистиці: підпис, великий прибуток (збиток) праворуч,
/// під ним дохід і витрати дрібніше, знизу та сама смужка, що в картці-підсумку.
class FinPeriodRow extends StatelessWidget {
  final String label;
  final double income;
  final double expense;
  const FinPeriodRow({super.key, required this.label, required this.income, required this.expense});

  @override
  Widget build(BuildContext context) {
    final bal = income - expense;
    final c = finSignColor(bal, finColor('sky'), finColor('terra'));
    final small = TextStyle(color: AppColors.textMuted, fontSize: 12.5);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(label, style: TextStyle(color: AppColors.text, fontSize: 17))),
          Text(netUah(bal),
              style: TextStyle(color: c, fontSize: 18, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 2),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(uah(income), style: small),
          Text(signedUah(expense, plus: false), style: small),
        ]),
        if (income > 0 || expense > 0) ...[
          const SizedBox(height: 8),
          FinSplitBar(income: income, expense: expense),
        ],
      ]),
    );
  }
}

/// Вердикт місяця словами: де обраний місяць відносно звичайного діапазону.
/// Для витрат кольори навпаки (більше - гірше). Мало даних - без вердикту.
/// Спільний для статистики й журналу операцій.
FinVerdict? finVerdict(FinWindow w, List<double> values, FinControlStats st, FinStatKind k) {
  final filled = values.where((v) => v != 0).length;
  if (values.isEmpty || filled < 3 || st.sd <= 0) return null;
  final i = (w.selected ?? values.length - 1).clamp(0, values.length - 1);
  final v = values[i];
  final good = finColor('olive'), bad = finColor('terra');
  final expense = k == FinStatKind.expense;
  if (v > st.high + 1e-9) {
    return FinVerdict(expense ? tr.finVerdictMoreExp : tr.finVerdictHigh, expense ? bad : good);
  }
  if (v < st.low - 1e-9) {
    return FinVerdict(expense ? tr.finVerdictLessExp : tr.finVerdictLow, expense ? good : bad);
  }
  return FinVerdict(tr.finVerdictNormal, AppColors.textMuted);
}
