import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import 'guide_bubble.dart';
import 'app_logo.dart';
import 'theme.dart';

/// Короткий вступ перед вибором «синя / червона»: що це за застосунок.
/// Один екран, одна кнопка «Далі»; «назад» нічого не робить (як і на виборі).
Future<void> showAppIntro(NavigatorState nav) {
  return nav.push<void>(MaterialPageRoute<void>(
    builder: (ctx) => PopScope(
      canPop: false,
      child: AppIntroScreen(onNext: () => Navigator.of(ctx).pop()),
    ),
  ));
}

TextStyle get _honey => TextStyle(color: AppColors.create, fontWeight: FontWeight.w800);

class AppIntroScreen extends StatelessWidget {
  final VoidCallback onNext;
  const AppIntroScreen({super.key, required this.onNext});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(children: [
            // найбільший шрифт (знайомство): текст гортається, кнопка завжди видна
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const AppLogo(size: 96),
                    const SizedBox(height: 22),
                    Text('Vulyk',
                        key: const ValueKey('intro-app-name'),
                        style: TextStyle(color: AppColors.text, fontSize: 38, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(tr.introAppTagline,
                        style: TextStyle(color: AppColors.create, fontSize: 20, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 20),
                    Text(tr.introAppText, style: TextStyle(color: AppColors.text, fontSize: 17, height: 1.4)),
                    const SizedBox(height: 12),
                    Text.rich(
                        TextSpan(children: [
                          TextSpan(text: tr.introAppModulesLead, style: _honey),
                          TextSpan(text: tr.introAppModulesList),
                        ]),
                        key: const ValueKey('intro-app-modules'),
                        style: TextStyle(color: AppColors.text, fontSize: 17, height: 1.4)),
                    const SizedBox(height: 12),
                    Text(tr.introAppSlogan,
                        style: TextStyle(color: AppColors.create, fontSize: 17, height: 1.4, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 16),
            LessonPillButton(
                key: const ValueKey('intro-app-next'),
                label: tr.nextAction,
                icon: TablerIcons.chevron_right,
                onPressed: onNext),
          ]),
        ),
      ),
    );
  }
}
