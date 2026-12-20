import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/notify_schedule.dart';
import '../services/reminders.dart';
import '../tutorial/guided.dart';
import '../ui/common.dart';
import '../ui/date_picker.dart';
import '../ui/theme.dart';
import '../ui/time_picker.dart';

/// Налаштування → «Сповіщення»: час нагадування про обхід і повторного,
/// графік днів (щодня, 5/2, 2/2, довільно) з календарем.
class NotifySettingsScreen extends StatefulWidget {
  final Repository repo;
  const NotifySettingsScreen({super.key, required this.repo});

  @override
  State<NotifySettingsScreen> createState() => _NotifySettingsScreenState();
}

class _NotifySettingsScreenState extends State<NotifySettingsScreen> {
  NotifySchedule? _s;

  /// Стан при відкритті: змінили й не зберегли - перед виходом питаємо.
  String? _initial;

  static String _sig(NotifySchedule s) =>
      '${s.enabled}|${s.morning}|${s.repeat}|${s.mode.name}|${s.start}|${(s.custom.toList()..sort()).join(',')}';

  bool get _dirty => _s != null && _initial != null && _sig(_s!) != _initial;

  /// Урок іде в пісочниці: його «Назад» не питає.
  bool get _inLesson => context.findAncestorStateOfType<GuideHostState>() != null;

  Future<void> _leave() async {
    if (!_dirty || _inLesson) return Navigator.pop(context);
    final stay = await showConfirmOrDismiss(context,
        title: tr.notifUnsavedTitle,
        text: tr.notifUnsavedText,
        cancelText: tr.lessonLeave,
        confirmText: tr.lessonStay,
        danger: false);
    if (stay == false && mounted) Navigator.pop(context);
  }
  late DateTime _month = NotifySchedule.day(DateTime.now());

  /// Урок, «Назад» на крок «Увімкни перемикач»: перемикач знову вимкнений, як був.
  void _lessonStep() {
    final s = _s;
    if (!mounted || s == null || !_inLesson) return;
    if (GuideHost.ringTarget.value == 'notif-enabled' && s.enabled) {
      setState(() => _s = s.copyWith(enabled: false));
    }
  }

  @override
  void dispose() {
    GuideHost.ringTarget.removeListener(_lessonStep);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    GuideHost.ringTarget.addListener(_lessonStep);
    NotifySchedule.load(widget.repo).then((s) {
      if (!mounted) return;
      setState(() {
        _s = s;
        _initial = _sig(s);
        final last = s.custom.isEmpty ? null : (s.custom.toList()..sort()).last;
        if (s.mode == NotifyMode.custom && last != null && last.isAfter(DateTime.now())) {
          _month = DateTime(last.year, last.month);
        }
      });
    });
  }

  String _hhmm(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  Future<void> _pickTime(int current, void Function(int) set) async {
    final t = await showAppTimePicker(context, current);
    if (t != null && mounted) setState(() => set(t));
  }

  Future<void> _pickStart() async {
    final s = _s!;
    final cur = s.start ?? NotifySchedule.day(DateTime.now());
    final res = await showAppDatePicker(context, formatDdMmYyyy(cur));
    final d = parseDdMmYyyy(res);
    if (d != null && mounted) {
      setState(() {
        _s = s.copyWith(start: d);
        _month = DateTime(d.year, d.month);
      });
    }
  }

  void _setMode(NotifyMode m) {
    final s = _s!;
    setState(() {
      _s = s.copyWith(mode: m, start: s.start ?? NotifySchedule.day(DateTime.now()));
    });
  }

  void _toggleDay(DateTime d) {
    final s = _s!;
    final set = {...s.custom};
    if (!set.remove(d)) set.add(d);
    setState(() => _s = s.copyWith(custom: set));
  }

  Future<void> _save() async {
    final s = _s;
    if (s == null) return;
    // урок іде в пісочниці: справжні сповіщення не чіпаємо
    final inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
    await s.save(widget.repo);
    _initial = _sig(s); // збережено - питати про вихід не треба
    if (!inLesson) {
      unawaited(ReminderService.instance.reschedule().catchError((Object _) {}));
    }
    if (mounted) Navigator.pop(context);
  }

  Widget _card(List<Widget> children, {EdgeInsets? margin}) => Container(
        margin: margin ?? const EdgeInsets.fromLTRB(16, 8, 16, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  Widget _timeRow(String name, String hint, int value, void Function(int) set, {Key? key}) {
    return InkWell(
      key: key,
      onTap: () => _pickTime(value, set),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: TextStyle(color: AppColors.text, fontSize: 15)),
              Text(hint, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ]),
          ),
          const SizedBox(width: 10),
          Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.darkBtn)),
            child: Text(_hhmm(value),
                style: TextStyle(
                    color: AppColors.create, fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
    );
  }

  Widget _modeChips(NotifySchedule s) {
    final names = {
      NotifyMode.daily: tr.notifDaily,
      NotifyMode.w52: '5/2',
      NotifyMode.w22: '2/2',
      NotifyMode.custom: tr.notifCustom,
    };
    Widget chip(MapEntry<NotifyMode, String> e) => Expanded(
          child: GestureDetector(
            key: ValueKey('notif-mode-${e.key.name}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _setMode(e.key),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: e.key == s.mode ? AppColors.create : Colors.transparent,
                borderRadius: BorderRadius.circular(22),
                border:
                    Border.all(color: e.key == s.mode ? AppColors.create : AppColors.darkBtn),
              ),
              child: Text(e.value,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: e.key == s.mode ? const Color(0xFF1D1611) : AppColors.text,
                      fontWeight: e.key == s.mode ? FontWeight.w700 : FontWeight.w400)),
            ),
          ),
        );
    final list = names.entries.toList();
    return Column(children: [
      for (var i = 0; i < list.length; i += 2)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
          child: Row(children: [
            chip(list[i]),
            const SizedBox(width: 8),
            chip(list[i + 1]),
          ]),
        ),
    ]);
  }

  Widget _calendar(NotifySchedule s) {
    final editable = s.mode == NotifyMode.custom;
    final first = DateTime(_month.year, _month.month);
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final lead = first.weekday - 1;
    final today = NotifySchedule.day(DateTime.now());
    final cells = <Widget>[
      for (final w in tr.weekdaysShort)
        Center(child: Text(w, style: TextStyle(color: AppColors.textMuted, fontSize: 12))),
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
      for (var n = 1; n <= days; n++)
        Builder(builder: (_) {
          final d = DateTime(_month.year, _month.month, n);
          final on = editable ? s.custom.contains(d) : s.allows(d);
          final isStart = !editable && s.start != null && NotifySchedule.day(s.start!) == d;
          return GestureDetector(
            key: ValueKey('notif-day-$n'),
            behavior: HitTestBehavior.opaque,
            onTap: editable ? () => _toggleDay(d) : null,
            child: Center(
              child: Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? AppColors.create : Colors.transparent,
                  border: isStart
                      ? Border.all(color: AppColors.text, width: 1.5)
                      : d == today
                          ? Border.all(color: AppColors.darkBtn, width: 1.5)
                          : null,
                ),
                child: Text('$n',
                    style: TextStyle(
                        color: on ? const Color(0xFF1D1611) : AppColors.text,
                        fontSize: 13,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w400)),
              ),
            ),
          );
        }),
    ];
    return Column(children: [
      Row(children: [
        IconButton(
            tooltip: tr.earlier,
            onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
            icon: Icon(TablerIcons.chevron_left, color: AppColors.text)),
        Expanded(
          child: Text('${tr.monthNames[_month.month]} ${_month.year}',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w700)),
        ),
        IconButton(
            tooltip: tr.later,
            onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
            icon: Icon(TablerIcons.chevron_right, color: AppColors.text)),
      ]),
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1.15,
        children: cells,
      ),
      if (editable)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('${tr.notifDaysChosen} ${s.custom.length}',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return PopScope(
      canPop: !_dirty || _inLesson,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
      body: SafeArea(
        child: Stack(children: [
          ScreenColumn(children: [
            TopBar(title: tr.notifTitle, onBack: _leave),
            if (s == null)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else ...[
              Expanded(
                child: ListView(padding: const EdgeInsets.only(bottom: 16), children: [
                  _card([
                    Row(children: [
                      Expanded(
                          child: Text(tr.notifEnabled,
                              style: TextStyle(color: AppColors.text, fontSize: 15))),
                      TourTarget(
                        'notif-enabled',
                        child: Semantics(
                          label: tr.notifEnabled,
                          child: Switch(
                              key: const ValueKey('notif-enabled'),
                              value: s.enabled,
                              onChanged: (v) => setState(() => _s = s.copyWith(enabled: v))),
                        ),
                      ),
                    ]),
                    // вимкнено (типово, поки не налаштовували) - лише перемикач;
                    // увімкнув - з'являються час і дні
                    if (!s.enabled)
                      Text(tr.notifOffNote,
                          style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
                    if (s.enabled) ...[
                    const Divider(height: 8),
                    Text(tr.notifWhen, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    TourTarget(
                      'notif-times',
                      child: Column(children: [
                        _timeRow(tr.notifRound, tr.notifRoundHint, s.morning,
                            (m) => _s = s.copyWith(morning: m),
                            key: const ValueKey('notif-morning')),
                        _timeRow(tr.notifRepeatName, tr.notifRepeatHint, s.repeat,
                            (m) => _s = s.copyWith(repeat: m),
                            key: const ValueKey('notif-repeat')),
                      ]),
                    ),
                    ],
                  ]),
                  if (s.enabled) TourTarget('notif-days', child: _card([
                    Text(tr.notifDays, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    const SizedBox(height: 8),
                    _modeChips(s),
                    const SizedBox(height: 8),
                    Text(
                        switch (s.mode) {
                          NotifyMode.daily => tr.notifHintDaily,
                          NotifyMode.w52 => tr.notifHint52,
                          NotifyMode.w22 => tr.notifHint22,
                          NotifyMode.custom => tr.notifHintCustom,
                        },
                        style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
                    if (s.mode == NotifyMode.w52 || s.mode == NotifyMode.w22)
                      InkWell(
                        key: const ValueKey('notif-start'),
                        onTap: _pickStart,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(children: [
                            Expanded(
                                child: Text(tr.notifStartFrom,
                                    style: TextStyle(color: AppColors.text, fontSize: 15))),
                            Text(formatDdMmYyyy(s.start ?? DateTime.now()),
                                style: TextStyle(
                                    color: AppColors.create,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700)),
                          ]),
                        ),
                      ),
                  ])),
                  // «Щодня» - усі дні, календар зайвий; в інших режимах він
                  // показує, у які дні прийдуть сповіщення
                  // урок (крок «календар») - календар і на «Щодня»: видно, що позначено всі дні
                  if (s.enabled)
                    ValueListenableBuilder<String?>(
                      valueListenable: GuideHost.ringTarget,
                      builder: (_, t, __) => s.mode != NotifyMode.daily || t == 'notif-cal'
                          ? TourTarget('notif-cal', child: _card([_calendar(s)]))
                          : const SizedBox.shrink(),
                    ),
                  // урок: запас на висоту картки пасічника - цілі прокручуються вище за неї
                  const LessonSlack(),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                // вільний крок уроку не малює ободка - кнопка обводиться сама
                child: TourRing(
                  'notif-save',
                  radius: 26,
                  child: PillButton(
                    key: const ValueKey('notif-save'),
                    text: tr.notifSave,
                    bg: AppColors.accent,
                    height: 52,
                    radius: 26,
                    fontSize: 17,
                    width: double.infinity,
                    onPressed: _save,
                  ),
                ),
              ),
            ],
          ]),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    ),
    );
  }
}
