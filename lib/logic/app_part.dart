import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../screens/part_choice_screen.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../screens/finance_screen.dart';
import '../screens/stock_screen.dart';
import 'modules.dart';

/// Частини застосунку: «Обходи» (карта, огляди, QR), «Склад» і «Фінанси». У кожної свій
/// головний екран, меню й уроки; дані спільні. Перемикач - [PartBar] унизу екрана.
enum AppPart {
  rounds(TablerIcons.hexagons),
  stock(TablerIcons.package),
  fin(TablerIcons.wallet);

  final IconData icon;
  const AppPart(this.icon);

  String get label => switch (this) {
        rounds => tr.partRounds,
        stock => tr.stock,
        fin => tr.finances,
      };

  String get desc => switch (this) {
        rounds => tr.partRoundsDesc,
        stock => tr.partStockDesc,
        fin => tr.partFinDesc,
      };

  /// Модуль, без якого частини немає; null - є завжди.
  AppModule? get module => switch (this) {
        rounds => null,
        stock => AppModule.stock,
        fin => AppModule.fin,
      };
}

abstract final class AppParts {
  /// Остання частина - лише на цьому телефоні (ключ `device_` у резервні копії не йде).
  /// Немає запису - людина ще не обирала (показати вибір).
  static const key = 'device_app_part';

  /// Де людина зараз: за цим меню «Навчання», «Налаштувань» тощо показує розділи саме цієї частини.
  /// Веде [PartObserver].
  static final ValueNotifier<AppPart> current = ValueNotifier(AppPart.rounds);

  /// Питати частину на першому вході (тести вимикають).
  static bool ask = true;

  /// База для запам'ятовування останньої частини (у тестах - немає).
  static Repository? repo;

  static String _name(AppPart p) => 'part:${p.name}';

  /// Частини, які людина не сховала в «Модулях».
  static List<AppPart> get visible => [
        for (final p in AppPart.values)
          if (p.module == null || Modules.has(p.module!)) p
      ];

  /// Головний екран частини: «Обходи» - перший маршрут, решта - поверх нього. Спільні розділи
  /// (навчання, налаштування) лягають на нього, тож «назад» вертає у свою частину.
  static bool isBase(Route<dynamic> r) => r.isFirst || (r.settings.name?.startsWith('part:') ?? false);

  static AppPart partOf(Route<dynamic> r) =>
      AppPart.values.where((p) => r.settings.name == _name(p)).firstOrNull ?? AppPart.rounds;

  /// Маршрут головного екрана «Складу» чи «Фінансів».
  static Route<void> route(Repository repo, AppPart p, {StockOp stockOp = StockOp.receive, bool instant = false}) {
    final settings = RouteSettings(name: _name(p));
    Widget page(BuildContext _) =>
        p == AppPart.stock ? StockScreen(repo: repo, initialTab: stockOp) : FinanceScreen(repo: repo);
    return instant
        ? PageRouteBuilder<void>(
            settings: settings,
            pageBuilder: (c, _, _) => page(c),
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero)
        : MaterialPageRoute<void>(settings: settings, builder: page);
  }

  /// Перейти в частину [p]: на її головний екран.
  static void open(NavigatorState nav, Repository repo, AppPart p,
      {StockOp stockOp = StockOp.receive, bool instant = false}) {
    nav.popUntil((r) => r.isFirst);
    if (p != AppPart.rounds) unawaited(nav.push(route(repo, p, stockOp: stockOp, instant: instant)));
    unawaited(_remember(p));
  }

  static Future<void> _remember(AppPart p) async {
    final r = repo;
    if (r == null || !r.db.isOpen) return;
    try {
      await r.setMeta(key, p.name);
    } catch (e) {
      debugPrint('Частина: $e');
    }
  }

  /// Перший вхід: вибір частини (один раз). null - вже обрано чи обирати нема з чого.
  static Future<AppPart?> askFirst(NavigatorState nav, Repository repo) async {
    if (!ask || visible.length < 2 || await last(repo) != null || !nav.mounted) return null;
    final p = await showPartChoice(nav) ?? AppPart.rounds;
    await repo.setMeta(key, p.name);
    return p;
  }

  /// Остання частина; null - ще не обирали.
  static Future<AppPart?> last(Repository repo) async {
    final s = await repo.getMeta(key);
    return AppPart.values.where((p) => p.name == s).firstOrNull;
  }
}

/// Стежить, на головному екрані якої частини людина зараз ([AppParts.current]), і запам'ятовує її.
class PartObserver extends NavigatorObserver {
  final _stack = <Route<dynamic>>[];

  void _update({bool back = false}) {
    final base = _stack.where(AppParts.isBase).lastOrNull;
    final p = base == null ? AppPart.rounds : AppParts.partOf(base);
    if (p == AppParts.current.value) return;
    AppParts.current.value = p;
    // «назад» зі «Складу» на головний - остання тепер «Обходи»
    if (back) unawaited(AppParts._remember(p));
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.add(route);
    _update();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _update(back: true);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _update();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : _stack.indexOf(oldRoute);
    if (i >= 0) _stack.removeAt(i);
    if (newRoute != null) _stack.insert(i >= 0 ? i : _stack.length, newRoute);
    _update();
  }
}
