import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/modules.dart';
import 'guide_bubble.dart';
import 'modules_tab.dart';
import 'theme.dart';

/// Чим закінчився огляд модулів у «Базових поняттях».
enum ModulesIntroResult {
  /// Пройшли огляд (модулі обрано чи відкладено) - навчання йде далі.
  done,

  /// «Завершити» - вийти з навчання.
  finish,
}

/// Огляд модулів після основи: кожен модуль окремим екраном, потім вибір
/// галочками. Модулі додаються одразу (дані з них нікуди не качаються);
/// голос докачується пізніше, у самому модулі.
Future<ModulesIntroResult> showModulesIntro(NavigatorState nav, Repository repo,
    {void Function(int percent)? onProgress}) async {
  final r = await nav.push<ModulesIntroResult>(MaterialPageRoute(
    builder: (_) => PopScope(canPop: false, child: ModulesIntroScreen(repo: repo, onProgress: onProgress)),
  ));
  return r ?? ModulesIntroResult.done;
}

class ModulesIntroScreen extends StatefulWidget {
  final Repository repo;

  /// Відсоток проходження (для плитки в «Навчанні»).
  final void Function(int percent)? onProgress;
  const ModulesIntroScreen({super.key, required this.repo, this.onProgress});

  @override
  State<ModulesIntroScreen> createState() => _ModulesIntroScreenState();
}

class _ModulesIntroScreenState extends State<ModulesIntroScreen> {
  int _step = 0;
  bool _picking = false;
  late final Set<AppModule> _chosen = {...Modules.installed};

  static const _mods = AppModule.values;

  @override
  void initState() {
    super.initState();
    widget.onProgress?.call(0);
  }

  void _report() => widget.onProgress?.call(_picking ? 90 : math.min(80, _step * 100 ~/ _mods.length));

  String _moduleText(AppModule m) => switch (m) {
        AppModule.stock => tr.basicsModStock,
        AppModule.fin => tr.basicsModFin,
        AppModule.ai => tr.basicsModAi,
        AppModule.qr => tr.basicsModQr,
      };

  TextSpan _honey(String s) =>
      TextSpan(text: s, style: TextStyle(color: AppColors.create, fontWeight: FontWeight.w800));

  List<InlineSpan> get _say {
    final last = _step == _mods.length - 1;
    if (_picking) return [TextSpan(text: tr.basicsPickHint)];
    if (last) {
      return [
        TextSpan(text: tr.basicsModulesLastA),
        _honey(tr.basicsModulesB),
        TextSpan(text: tr.basicsModulesLastC),
        _honey(tr.basicsModulesSettings),
        const TextSpan(text: '.'),
      ];
    }
    return [
      TextSpan(text: tr.basicsModulesA),
      _honey(tr.basicsModulesB),
      TextSpan(text: tr.basicsModulesC),
      _honey(moduleName(_mods[_step])),
    ];
  }

  void _finish() => Navigator.of(context).pop(ModulesIntroResult.finish);

  Future<void> _apply() async {
    await Modules.setAll(widget.repo, _chosen);
    if (mounted) Navigator.of(context).pop(ModulesIntroResult.done);
  }

  Widget _moduleCard(AppModule m) {
    return Container(
      key: ValueKey('intro-module-${m.id}'),
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: AppColors.popupBg, borderRadius: BorderRadius.circular(26)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 104,
          height: 104,
          decoration: BoxDecoration(color: AppColors.create, borderRadius: BorderRadius.circular(30)),
          child: Center(child: moduleIcon(m, color: AppColors.bg, size: 60)),
        ),
        const SizedBox(height: 16),
        Text(moduleName(m),
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.text, fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Text(_moduleText(m),
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.text, fontSize: 17, height: 1.4)),
      ]),
    );
  }

  Widget _pickRow(AppModule m) {
    final on = _chosen.contains(m);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.popupBg,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          key: ValueKey('intro-pick-${m.id}'),
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(() => on ? _chosen.remove(m) : _chosen.add(m)),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: on ? AppColors.create : AppColors.darkBtn, width: 3),
            ),
            child: Row(children: [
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
                      style: TextStyle(color: AppColors.text, fontSize: 19, fontWeight: FontWeight.w800)),
                  Text(m == AppModule.ai ? tr.basicsSizeVoice : tr.basicsSizeNow,
                      style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
                ]),
              ),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: on ? AppColors.create : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: on ? AppColors.create : AppColors.textMuted, width: 2),
                ),
                child: on ? Icon(TablerIcons.check, size: 22, color: AppColors.bg) : null,
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_picking) {
      return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 8), children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Text(tr.basicsPickTitle,
              style: TextStyle(color: AppColors.text, fontSize: 26, fontWeight: FontWeight.w800)),
        ),
        for (final m in _mods) _pickRow(m),
      ]);
    }
    return Column(children: [
      Expanded(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: _moduleCard(_mods[_step]),
          ),
        ),
      ),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < _mods.length; i++)
          Container(
            width: i == _step ? 28 : 10,
            height: 10,
            margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
            decoration: BoxDecoration(
              color: i == _step ? AppColors.create : AppColors.create.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(5),
            ),
          ),
      ]),
    ]);
  }

  Widget _footer() {
    final last = _step == _mods.length - 1;
    final VoidCallback primary;
    final String label;
    final VoidCallback secondary;
    String? secondaryLabel;
    if (_picking) {
      label = _chosen.isEmpty ? tr.basicsPickNone : tr.basicsPickAdd('${_chosen.length}');
      primary = _apply;
      secondary = () {
        setState(() => _picking = false);
        _report();
      };
      secondaryLabel = tr.back;
    } else if (last) {
      label = tr.basicsPickNow;
      primary = () {
        setState(() => _picking = true);
        _report();
      };
      secondary = () => Navigator.of(context).pop(ModulesIntroResult.done);
      secondaryLabel = tr.modulesLater;
    } else {
      label = tr.nextAction;
      primary = () {
        setState(() => _step++);
        _report();
      };
      secondary = _finish;
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
          color: AppColors.popupBg,
          border: Border(top: BorderSide(color: AppColors.hive.withValues(alpha: 0.5)))),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Image.asset(kLessonBeekeeperProfessor, height: 84, filterQuality: FilterQuality.medium),
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                  bottomLeft: Radius.circular(3),
                  bottomRight: Radius.circular(16),
                ),
                border: Border.all(color: AppColors.create, width: 1.5),
              ),
              // найбільший шрифт: довга репліка гортається, кнопки лишаються видимими
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.28),
                child: SingleChildScrollView(
                  child: Text.rich(
                    TextSpan(children: _say),
                    key: const ValueKey('intro-modules-say'),
                    style: TextStyle(color: AppColors.text, fontSize: 13.5, height: 1.3),
                  ),
                ),
              ),
            ),
          ),
        ]),
        LessonPillButton(
            key: const ValueKey('intro-modules-next'),
            label: label,
            icon: TablerIcons.chevron_right,
            onPressed: primary),
        if (secondaryLabel == null) ...[
          const SizedBox(height: 8),
          Center(child: LessonFinishLink(onPressed: secondary)),
        ] else ...[
          const SizedBox(height: 8),
          TextButton(
              key: const ValueKey('intro-modules-secondary'),
              onPressed: secondary,
              child: Text(secondaryLabel, style: TextStyle(color: AppColors.create, fontSize: 16))),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(child: _body()),
          _footer(),
        ]),
      ),
    );
  }
}
