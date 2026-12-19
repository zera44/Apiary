import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/models.dart';
import '../data/repository.dart';
import 'apiary_report.dart';
import 'common.dart';
import 'guide_bubble.dart';
import 'theme.dart';
import '../l10n/l10n.dart';

/// Налаштування пасіки: назва й періодичність обходу всієї пасіки (вулик із
/// власною періодичністю її перекриває). Відкривається з карти - торкнутися
/// назви чи олівця біля неї. Повертає true, якщо щось змінили.
/// [lesson] - у «Базових поняттях»: поле періодичності в медовому ободку, поверх вікна
/// картка пасічника («Вкажи, як часто тобі треба робити обхід»), без звіту в Excel.
Future<bool> editApiarySettings(BuildContext context, Repository repo, Apiary a,
    {bool lesson = false}) async {
    final nameCtrl = TextEditingController(text: a.name);
    final periodCtrl = TextEditingController(text: a.visitPeriod?.toString() ?? '');
    final res = await showDialog<(String, int?)>(
      context: context,
      barrierDismissible: !lesson,
      // урок: вікно перебудовується з полем - є число, далі «Натисни «Зберегти»»
      builder: (_) => ListenableBuilder(listenable: periodCtrl, builder: (ctx, _) {
        final p0 = int.tryParse(periodCtrl.text.trim());
        final ready = p0 != null && p0 > 0;
        void save() {
          final n = nameCtrl.text.trim();
          final p = int.tryParse(periodCtrl.text.trim());
          Navigator.pop(ctx, (n.isEmpty ? a.name : n, (p != null && p > 0) ? p : null));
        }

        final dialog = AlertDialog(
          // мало місця (клавіатура, великий шрифт) - вміст прокручується, а не налазить на кнопки
          scrollable: true,
          title: Text(tr.apiarySettings),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              controller: nameCtrl,
              autofocus: !lesson,
              style: TextStyle(color: AppColors.text),
              decoration: InputDecoration(labelText: tr.name),
            ),
            const SizedBox(height: 12),
            HoneyRing(
              on: lesson && !ready,
              radius: 8,
              child: TextField(
                key: const ValueKey('round-days-field'),
                controller: periodCtrl,
                keyboardType: TextInputType.number,
                style: TextStyle(color: AppColors.text),
                decoration: InputDecoration(labelText: tr.roundEvery, hintText: tr.roundEveryHint),
                onSubmitted: (_) => save(),
              ),
            ),
            if (!lesson) ...[
              const SizedBox(height: 8),
              Text(tr.roundEveryNote, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ],
            if (!lesson) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                icon: Icon(TablerIcons.table, color: AppColors.create),
                label: Text(tr.apiaryReportExcel),
                onPressed: () {
                  Navigator.pop(ctx);
                  showApiaryReport(context, repo, a);
                },
              ),
            ],
          ]),
          actions: [
            Row(children: [
              Expanded(
                child: PillButton(
                    text: tr.cancel,
                    bg: AppColors.neutralBtn,
                    fg: AppColors.text,
                    onPressed: () => Navigator.pop(ctx)),
              ),
              const SizedBox(width: 8),
              Expanded(
                  child: HoneyRing(
                      on: lesson && ready,
                      radius: 24,
                      child: PillButton(text: tr.save, bg: AppColors.accent, onPressed: save))),
            ]),
          ],
        );
        if (!lesson) return dialog;
        // урок: картка пасічника поверх вікна, вікно стискається над нею;
        // з відкритою клавіатурою картка ховається (її не видно під нею)
        final keyboard = MediaQuery.viewInsetsOf(ctx).bottom > 0;
        return Stack(children: [
          // з клавіатурою картки немає, а вікно саме підіймається над нею
          Positioned.fill(
              child: Padding(
                  padding: EdgeInsets.only(bottom: keyboard ? 0 : 150), child: Center(child: dialog))),
          if (!keyboard)
            ...lessonScene(
              pose: LessonPose.leaning,
              overBottom: MediaQuery.paddingOf(ctx).bottom + 12,
              bottomInset: MediaQuery.paddingOf(ctx).bottom,
              // етап 3 - вписати дні, етап 4 - «Зберегти»
              text: ready
                  ? [
                      TextSpan(text: tr.fillLessonSaveA),
                      GuideBubble.highlight(tr.quoted(tr.save)),
                      const TextSpan(text: '.'),
                    ]
                  : [TextSpan(text: tr.basicsRoundField)],
              // «Назад» - закрити вікно: знову крок «Торкнись квадрата з днями»
              onBack: () => Navigator.of(ctx).pop(),
              onFinish: () => Navigator.of(ctx).popUntil((r) => r.isFirst),
            ),
        ]);
      }),
    );
    if (res == null) return false;
    final name = res.$1 == a.name ? null : res.$1;
    final period = res.$2 == a.visitPeriod ? null : (res.$2,);
    // урок: періодичність уже стояла й лишилась та сама - крок однаково пройдено
    if (name == null && period == null) return lesson && res.$2 != null;
    await repo.updateApiary(a.id, name: name, visitPeriod: period);
    return true;
}
