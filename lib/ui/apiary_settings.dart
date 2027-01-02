import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/models.dart';
import '../data/repository.dart';
import 'apiary_report.dart';
import 'common.dart';
import 'guide_bubble.dart';
import 'theme.dart';
import '../l10n/l10n.dart';
import 'keyboard_dialog.dart';
import '../services/voice_input.dart';
import 'voice_input_bar.dart';

/// Налаштувати огляд: періодичність обходу всієї пасіки (вулик із
/// власною періодичністю її перекриває). Відкривається з карти - торкнутися
/// назви чи олівця біля неї. Повертає true, якщо щось змінили.
/// [lesson] - у «Базових поняттях»: поле періодичності в медовому ободку, поверх вікна
/// картка пасічника («Вкажи, як часто тобі треба робити обхід»), без звіту в Excel.
Future<bool> editApiarySettings(BuildContext context, Repository repo, Apiary a,
    {bool lesson = false, int? draft}) async {
    final periodCtrl = TextEditingController(text: (draft ?? a.visitPeriod)?.toString() ?? '');
    final focus = FocusNode();
    // урок: дописали число (пауза) - клавіатура ховається, «Зберегти» видно
    Timer? pause;
    var last = periodCtrl.text;
    void typed() {
      if (periodCtrl.text == last) return;
      last = periodCtrl.text;
      pause?.cancel();
      if (!focus.hasFocus || last.trim().isEmpty) return;
      pause = Timer(kLessonTypingPause, focus.unfocus);
    }

    if (lesson) periodCtrl.addListener(typed);
    final res = await showAppDialog<(String, int?)>(
      context: context,
      barrierDismissible: !lesson,
      // урок: вікно перебудовується з полем - є число, далі «Натисни «Зберегти»»
      builder: (_) => ListenableBuilder(listenable: Listenable.merge([periodCtrl, focus, VoiceInputHost.barOverKeyboard]), builder: (ctx, _) {
        final p0 = int.tryParse(periodCtrl.text.trim());
        final typing = lesson && focus.hasFocus && keyboardInset(View.of(ctx)) > 0;
        // «Натисни «Зберегти»» - лише коли клавіатура схована й кнопку видно
        final ready = p0 != null && p0 > 0 && !typing;
        void save() {
          final p = int.tryParse(periodCtrl.text.trim());
          Navigator.pop(ctx, (a.name, (p != null && p > 0) ? p : null));
        }

        final dialog = AlertDialog(
          // мало місця (клавіатура, великий шрифт) - вміст прокручується, а не налазить на кнопки
          scrollable: true,
          // урок: на невисокому екрані вікну над карткою пасічника потрібен кожен піксель
          insetPadding: lesson ? const EdgeInsets.symmetric(horizontal: 40, vertical: 8) : null,
          // урок на низькому телефоні: місце - полю й кнопкам
          title: lesson && MediaQuery.sizeOf(ctx).height < 720 ? null : Text(tr.apiarySettings),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // підпис над полем: на великому шрифті не обрізається
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 6),
              child: Text(tr.roundEveryLabel, style: TextStyle(color: AppColors.textMuted, fontSize: 13.5)),
            ),
            HoneyRing(
              on: lesson && !ready,
              radius: 14,
              child: _daysStepper(periodCtrl, lesson ? focus.unfocus : save, focus),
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
            KeyboardTuck(child: Row(children: [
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
            ])),
          ],
        );
        if (!lesson) return dialog;
        // урок: вікно - над карткою пасічника ([LessonDialogScope]), картка - внизу
        // (з клавіатурою - одразу над нею); картки карти під вікном не видно
        return Stack(children: [
          Positioned.fill(child: LessonDialogScope(child: dialog)),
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
                // клавіатура з мікрофоном відкрита й модель голосу є - про голос каже сама картка
                : [
                    TextSpan(
                        text: typing && VoiceInputHost.barOverKeyboard.value > 0 && VoiceInput.instance.modelHere.value
                            ? tr.basicsRoundFieldVoice
                            : tr.basicsRoundField)
                  ],
            // «Назад» - рівно на крок: число вписано - стерти його; ні - закрити вікно
            // (знову «Торкнись квадрата з днями»)
            onBack: () => periodCtrl.text.trim().isNotEmpty ? periodCtrl.clear() : Navigator.of(ctx).pop(),
            onFinish: () => Navigator.of(ctx).popUntil((r) => r.isFirst),
          ),
        ]);
      }),
    );
    pause?.cancel();
    if (res == null) return false;
    final name = res.$1 == a.name ? null : res.$1;
    final period = res.$2 == a.visitPeriod ? null : (res.$2,);
    // урок: періодичність уже стояла й лишилась та сама - крок однаково пройдено
    if (name == null && period == null) return lesson && res.$2 != null;
    await repo.updateApiary(a.id, name: name, visitPeriod: period);
    return true;
}

/// Дні між обходами: −/+ з числом посередині (число можна й вписати).
Widget _daysStepper(TextEditingController ctrl, VoidCallback onDone, FocusNode focus) {
  void bump(int d) {
    final v = int.tryParse(ctrl.text.trim()) ?? 0;
    final n = (v + d).clamp(0, 999);
    ctrl.text = n == 0 ? '' : '$n';
  }

  Widget btn(IconData icon, int d) => Material(
        color: AppColors.neutralBtn,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => bump(d),
          child: SizedBox(width: 56, height: 56, child: Icon(icon, color: AppColors.text)),
        ),
      );
  return Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(color: AppColors.darkBtn, borderRadius: BorderRadius.circular(14)),
    child: Row(children: [
      btn(TablerIcons.minus, -1),
      Expanded(
        child: TextField(
          key: const ValueKey('round-days-field'),
          controller: ctrl,
          focusNode: focus,
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          style: TextStyle(color: AppColors.text, fontSize: 24, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            hintText: '-',
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            isDense: true,
          ),
          onSubmitted: (_) => onDone(),
        ),
      ),
      btn(TablerIcons.plus, 1),
    ]),
  );
}
