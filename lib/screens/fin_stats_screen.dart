import 'package:flutter/material.dart';

import '../tutorial/lesson_list.dart';
import '../logic/app_part.dart';
import '../ui/part_bar.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/fin_period.dart';
import '../ui/common.dart';
import '../ui/fin_drawer.dart';
import '../ui/fin_stats_view.dart';
import '../ui/lesson_help_button.dart';
import '../ui/nav_drawer.dart';
import '../tutorial/guided.dart' show GuideHostState;

/// Статистика фінансів ([FinStatsView]); період спільний із «Фінансами» й «Операціями».
class FinStatsScreen extends StatefulWidget {
  final Repository repo;
  const FinStatsScreen({super.key, required this.repo});

  @override
  State<FinStatsScreen> createState() => _FinStatsScreenState();
}

class _FinStatsScreenState extends State<FinStatsScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  // період спільний з «Фінансами» й «Операціями» на весь сеанс
  // (в уроці - свій, на цьому місяці: справжнього вибору не чіпаємо)
  late final _sel = context.findAncestorStateOfType<GuideHostState>() == null
      ? finSessionSel
      : FinPeriodSel(period: FinPeriod.month);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      drawer: NavDrawer(repo: widget.repo, current: NavSection.finances, finSection: FinSection.stats),
      bottomNavigationBar: PartBar(repo: widget.repo, part: AppPart.fin),
      body: SafeArea(
        child: Stack(children: [
          ScreenColumn(children: [
            TopBar(
                title: tr.finStats,
                help: LessonHelpButton(repo: widget.repo, place: LessonPlace.stats),
                onBack: () => Navigator.pop(context),
                onTitleTap: () => _scaffoldKey.currentState?.openDrawer()),
            Expanded(child: FinStatsView(repo: widget.repo, sel: _sel)),
          ]),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    );
  }
}
