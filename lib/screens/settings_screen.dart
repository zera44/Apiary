import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../tutorial/lesson_list.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../ui/modules_tab.dart';
import '../ui/common.dart';
import '../ui/lesson_help_button.dart';
import '../ui/nav_drawer.dart';
import '../ui/settings_part.dart';
import '../ui/guide_bubble.dart' show lessonBubbleTop;
import '../ui/theme.dart';
import '../tutorial/lesson.dart';
import 'settings_main_tab.dart';
import 'templates_screen.dart';
import '../tutorial/guided.dart';

/// Шестерня «Налаштування» (головний екран; на карті - пункт меню ☰).
class GearButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final double size;
  final Color? bg;
  const GearButton({super.key, required this.onPressed, this.size = 48, this.bg});

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: bg ?? AppColors.roundBtn,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox.square(
            dimension: size, child: Icon(TablerIcons.settings, size: size * 0.55, color: AppColors.text)),
      ),
    );
    // менша за 48 - зона дотику 48 навколо (вигляд той самий)
    return Tooltip(
      message: tr.settingsTitle,
      child: size < 48 ? TapZone(label: tr.settingsTitle, onTap: onPressed, child: btn) : btn,
    );
  }
}

/// «Налаштування»: розділи з меню ☰ (Загальне, Модулі, Шаблони, Акаунт).
/// Урок «Шаблони» - одразу справжній розділ «Шаблони» (меню в уроці немає,
/// у шапці стрілка «назад»). Параметри створюються й перейменовуються в
/// «Таблиці параметрів» вулика. Історії тут немає - вона лише по картах.
class SettingsScreen extends StatefulWidget {
  final Repository repo;

  /// Урок «Шаблони».
  final LessonController? lesson;

  /// З якого розділу почати.
  final SettingsPart part;
  const SettingsScreen(
      {super.key, required this.repo, this.lesson, this.part = SettingsPart.look});

  static Future<void> open(NavigatorState nav, Repository repo, {LessonController? lesson}) =>
      nav.push(MaterialPageRoute(builder: (_) => SettingsScreen(repo: repo, lesson: lesson)));

  /// «Модулі» - сторінкою з «назад»: у меню їх немає.
  static Future<void> openModules(NavigatorState nav, Repository repo) =>
      nav.push(MaterialPageRoute(builder: (_) => SettingsScreen(repo: repo, part: SettingsPart.modules)));

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late SettingsPart _part = widget.part;
  final _templates = GlobalKey<TemplatesScreenState>();

  LessonController? get _lesson => widget.lesson;

  @override
  void initState() {
    super.initState();
    final l = _lesson;
    if (l != null) {
      // продовжений урок: шаблон малювали - знову редактор
      if (l.step >= 3 && l.step <= 9) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _templates.currentState?.openNew());
      }
    }
  }

  void _back() {
    if (_lesson != null) {
      _lesson!.exit();
      return;
    }
    Navigator.maybePop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = _lesson;
    return PopScope(
      canPop: l == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        drawer: l == null
            ? NavDrawer(
                repo: widget.repo,
                current: NavSection.settings,
                settingsPart: _part,
                onSettingsPart: (p) => setState(() => _part = p),
              )
            : null,
        body: SafeArea(
          child: Stack(children: [
            ScreenColumn(children: [
              // той самий вигляд, що й без уроку (плашка меню); вийти з уроку - кнопкою виходу в картці
              NavTopBar(
                  title: l == null ? _part.label : SettingsPart.templates.label,
                  // урок є про «Загальне» й «Шаблони»; в уроці - без «?»
                  help: l != null
                      ? null
                      : switch (_part) {
                          SettingsPart.look => LessonHelpButton(repo: widget.repo, place: LessonPlace.settings),
                          SettingsPart.templates => LessonHelpButton(repo: widget.repo, place: LessonPlace.templates),
                          _ => null,
                        },
                  decorateTitle: (w) => TourTarget('settings-menu', child: w)),
              Expanded(
                child: l != null
                    ? TemplatesScreen(
                        key: _templates,
                        repo: widget.repo,
                        embedded: true,
                        lesson: l,
                        // місце під картку пасічника - у кінці прокрутки
                        lessonReserve: ValueListenableBuilder<double>(
                          valueListenable: lessonBubbleTop,
                          builder: (context, top, _) {
                            final mq = MediaQuery.of(context);
                            final bottom = mq.size.height - mq.padding.bottom;
                            final need = top > 0 ? bottom - top + 8 : 0.0;
                            return SizedBox(height: math.max(kLessonReserve, need));
                          },
                        ))
                    : switch (_part) {
                        SettingsPart.look =>
                          MainSettingsTab(key: ValueKey(_part), repo: widget.repo, part: _part),
                        SettingsPart.modules => ModulesTab(
                            key: ValueKey(_part),
                            repo: widget.repo,
                            aiExtra: () => AssistantSettingsBlock(repo: widget.repo)),
                        SettingsPart.templates => TemplatesScreen(
                            key: _templates, repo: widget.repo, embedded: true),
                        SettingsPart.account => AccountHubTab(key: ValueKey(_part), repo: widget.repo),
                      },
              ),
            ]),
            const Positioned.fill(child: ScreenFrame()),
            if (l != null) Positioned.fill(child: LessonLayer(lesson: l, screen: 'settings')),
          ]),
        ),
      ),
    );
  }
}
