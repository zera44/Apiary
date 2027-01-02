import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../logic/app_part.dart';
import '../screens/fin_accounts_screen.dart';
import '../screens/fin_categories_screen.dart';
import '../screens/fin_stats_screen.dart';
import '../screens/fin_ops_screen.dart';
import '../screens/fin_transfers_screen.dart';
import '../screens/finance_screen.dart';
import '../tutorial/guided.dart' show GuideHostState;

/// Розділи блоку «Фінанси» (пункти бокового меню).
enum FinSection { home, accounts, stats, transfers, categories, ops }

/// Переходи між підрозділами «Фінансів» (рядки меню [NavDrawer]). Головна лежить під усіма іншими, а вони
/// замінюють один одного, тож «назад» завжди йде на екран назад: з підрозділу - на Головну фінансів.
abstract final class FinDrawer {
  static Widget _page(Repository repo, FinSection s) => switch (s) {
        FinSection.home => FinanceScreen(repo: repo),
        FinSection.accounts => FinAccountsScreen(repo: repo),
        FinSection.stats => FinStatsScreen(repo: repo),
        FinSection.transfers => FinTransfersScreen(repo: repo, section: true),
        FinSection.categories => FinCategoriesScreen(repo: repo),
        FinSection.ops => FinHistoryScreen.thisMonth(repo: repo),
      };

  /// Відкрити розділ Фінансів зі спільного екрана («Навчання», «Налаштування»…): Головна фінансів
  /// лежить під розділом (щоб «назад» ішло на Головну).
  static void openFrom(BuildContext context, Repository repo, FinSection target) {
    final nav = Navigator.of(context);
    nav.pop(); // закрити меню
    if (AppParts.current.value == AppPart.fin) {
      nav.popUntil(AppParts.isBase);
    } else {
      AppParts.open(nav, repo, AppPart.fin, instant: target != FinSection.home);
    }
    if (target == FinSection.home) return;
    nav.push(MaterialPageRoute<void>(builder: (_) => _page(repo, target)));
  }

  /// Перехід між розділами Фінансів (рядок меню на екрані Фінансів).
  static void goSection(
      BuildContext context, Repository repo, FinSection current, FinSection target) {
    final nav = Navigator.of(context);
    // урок: розділ лягає поверх попереднього - «Назад» повертає той самий екран
    final inLesson = context.findAncestorStateOfType<GuideHostState>() != null;
    nav.pop(); // закрити меню
    if (target == current) return;
    if (target == FinSection.home) {
      nav.pop(); // розділ лежить просто над Головною
      return;
    }
    final route = MaterialPageRoute<void>(builder: (_) => _page(repo, target));
    if (current == FinSection.home || inLesson) {
      nav.push(route);
    } else {
      nav.pushReplacement(route);
    }
  }
}
