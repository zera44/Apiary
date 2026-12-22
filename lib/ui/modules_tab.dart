import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/modules.dart';
import '../services/voice_input.dart';
import '../tutorial/auto_lessons.dart';
import 'common.dart';
import 'icons.dart';
import 'theme.dart';
import 'keyboard_dialog.dart';

String moduleDesc(AppModule m) => switch (m) {
      AppModule.stock => tr.moduleDescStock,
      AppModule.fin => tr.moduleDescFin,
      AppModule.ai => tr.moduleDescAi,
      AppModule.qr => tr.moduleDescQr,
    };

/// Іконка модуля - та сама, що в меню.
Widget moduleIcon(AppModule m, {Color color = Colors.white, double size = 28}) => switch (m) {
      AppModule.stock => AppIcon('box', color: color, size: size),
      AppModule.fin => Icon(TablerIcons.wallet, color: color, size: size),
      AppModule.ai => Icon(TablerIcons.robot, color: color, size: size),
      AppModule.qr => AppIcon('qr', color: color, size: size),
    };

/// Урок щойно доданого модуля (у пісочниці).
Future<void> runModuleLesson(NavigatorState nav, Repository repo, AppModule m) async {
  final id = kModuleLesson[m];
  final def = id == null ? null : guidedLessonById(id);
  if (def == null || !nav.mounted) return;
  await runGuidedLesson(nav, def, real: repo);
}

/// «Налаштування → Модулі»: картки модулів з «Додати» / «Прибрати», голос -
/// завантажується один раз і далі працює без інтернету.
class ModulesTab extends StatefulWidget {
  final Repository repo;

  /// Налаштування помічника під карткою модуля «Помічник ШІ» (коли він доданий).
  final Widget Function()? aiExtra;
  const ModulesTab({super.key, required this.repo, this.aiExtra});

  @override
  State<ModulesTab> createState() => _ModulesTabState();
}

class _ModulesTabState extends State<ModulesTab> {
  Repository get repo => widget.repo;

  bool _voiceOnPhone = false;

  /// Модель голосу вкладена в застосунок або вже скачана раніше - про завантаження мовчимо.
  bool _voiceBuiltIn = false;
  bool _voiceLoading = false;
  double _voiceProgress = 0;
  bool _voiceFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_checkVoice());
  }

  Future<void> _checkVoice() async {
    bool on;
    try {
      on = await VoiceInput.instance.modelOnPhone();
    } catch (_) {
      on = false;
    }
    if (mounted) {
      setState(() {
        _voiceOnPhone = on;
        _voiceBuiltIn = on;
      });
    }
  }

  Future<void> _downloadVoice() async {
    setState(() {
      _voiceLoading = true;
      _voiceFailed = false;
      _voiceProgress = 0;
    });
    try {
      await VoiceInput.instance.download(
        onProgress: (p) {
          if (mounted) setState(() => _voiceProgress = p);
        },
        cancelled: () => !mounted,
      );
      if (mounted) setState(() => _voiceOnPhone = true);
    } catch (_) {
      if (mounted) setState(() => _voiceFailed = true);
    } finally {
      if (mounted) setState(() => _voiceLoading = false);
    }
  }

  Future<void> _add(AppModule m) async {
    await Modules.add(repo, m);
    if (!mounted) return;
    final nav = Navigator.of(context);
    final show = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr.modulesAddedTitle(moduleName(m))),
        content: Text(tr.modulesAddedText),
        actions: [
          TextButton(
              key: const ValueKey('module-later'),
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(tr.modulesLater)),
          TextButton(
              key: const ValueKey('module-show-lesson'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(tr.nextAction)),
        ],
      ),
    );
    if (show == true && nav.mounted) await runModuleLesson(nav, repo, m);
  }

  Future<void> _remove(AppModule m) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr.modulesRemoveTitle(moduleName(m))),
        content: Text(tr.modulesRemoveText),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr.modulesCancelBtn)),
          TextButton(
              key: const ValueKey('module-remove-ok'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(tr.modulesRemoveBtn, style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (ok == true) await Modules.remove(repo, m);
  }

  Widget _voiceBox() {
    if (_voiceBuiltIn) return const SizedBox.shrink();
    final mb = (kVoskModelMb * _voiceProgress).round();
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(TablerIcons.microphone, color: AppColors.create, size: 22),
          const SizedBox(width: 10),
          Expanded(
              child: Text(tr.modulesVoiceName,
                  style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w700))),
          Text('$kVoskModelMb ${tr.mbShort}', style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
        ]),
        const SizedBox(height: 4),
        Text(tr.modulesVoiceDesc, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
        const SizedBox(height: 8),
        if (_voiceOnPhone)
          Text('✓ ${tr.modulesDownloaded}',
              key: const ValueKey('voice-downloaded'),
              style: TextStyle(color: AppColors.grass, fontSize: 14, fontWeight: FontWeight.w700))
        else if (_voiceLoading) ...[
          LinearProgressIndicator(value: _voiceProgress > 0 ? _voiceProgress : null),
          const SizedBox(height: 4),
          Text(tr.modulesDownloading('$mb', '$kVoskModelMb'),
              style: TextStyle(color: AppColors.text, fontSize: 13)),
        ] else ...[
          if (_voiceFailed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(tr.modulesDownloadFailed, style: TextStyle(color: AppColors.danger, fontSize: 13)),
            ),
          PillButton(
              key: const ValueKey('voice-download'),
              text: tr.modulesDownloadBtn,
              bg: AppColors.accent,
              onPressed: _downloadVoice),
        ],
      ]),
    );
  }

  Widget _card(AppModule m, bool on) {
    return Container(
      key: ValueKey('module-${m.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.popupBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: on ? AppColors.rename : AppColors.darkBtn, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
                color: on ? AppColors.create : AppColors.darkBtn, borderRadius: BorderRadius.circular(14)),
            child: Center(child: moduleIcon(m, color: on ? AppColors.bg : AppColors.create, size: 28)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(moduleName(m),
                  style: TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(moduleDesc(m), style: TextStyle(color: AppColors.textMuted, fontSize: 14, height: 1.3)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        if (!on)
          PillButton(
              key: ValueKey('module-add-${m.id}'),
              text: tr.modulesAddBtn,
              bg: AppColors.create,
              fg: AppColors.bg,
              height: 48,
              width: double.infinity,
              onPressed: () => _add(m))
        else
          // великий шрифт: «Встановлено» над кнопкою, а не розірване поруч з нею
          Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8,
              children: [
            Text('✓ ${tr.modulesInstalled}',
                style: TextStyle(color: AppColors.grass, fontSize: 15, fontWeight: FontWeight.w800)),
            PillButton(
                key: ValueKey('module-remove-${m.id}'),
                text: tr.modulesRemoveBtn,
                bg: AppColors.roundBtn,
                onPressed: () => _remove(m)),
          ]),
        if (on && m == AppModule.ai) _voiceBox(),
        if (on && m == AppModule.ai && widget.aiExtra != null) ...[
          const SizedBox(height: 12),
          widget.aiExtra!(),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<AppModule>>(
      valueListenable: Modules.notifier,
      builder: (context, set, _) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
                color: AppColors.popupBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.darkBtn, width: 2)),
            child: Text(tr.modulesCoreNote,
                style: TextStyle(color: AppColors.text, fontSize: 14, height: 1.35)),
          ),
          for (final m in AppModule.values) _card(m, set.contains(m)),
        ],
      ),
    );
  }
}
