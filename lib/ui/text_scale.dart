import 'package:flutter/material.dart';

import '../data/repository.dart';

/// Розмір шрифту в усьому застосунку (Налаштування → «Головне»). Найменший
/// рівень - звичайний розмір; далі лише більші (для людей зі слабким зором).
/// Множиться на системний масштаб тексту Android. Налаштування цього
/// телефона: у резервну копію не переходить (ключ `device_`).
abstract final class AppTextScale {
  static const key = 'device_text_scale';

  /// Рівні: звичайний, більший, великий, дуже великий, найбільший
  /// (на 15% більший за «дуже великий»).
  static const levels = [1.0, 1.15, 1.3, 1.5, 1.725];

  /// Обраний рівень (одразу перебудовує застосунок).
  static final ValueNotifier<double> value = ValueNotifier(levels.first);

  /// Знайомство (перший вхід): поки триває, шрифт найбільший - щоб усе було
  /// легко прочитати. Лише в пам'яті й не змінює обраний рівень: після знайомства
  /// (або після перезапуску) діє збережений.
  static final ValueNotifier<bool> intro = ValueNotifier(false);

  static void startIntro() => intro.value = true;
  static void endIntro() => intro.value = false;

  /// Скільки уроків зараз відкрито ([LessonFont]): поки хоч один - шрифт найбільший.
  /// Обраний людиною рівень не змінюється: після уроку діє знову.
  static final ValueNotifier<int> lessons = ValueNotifier(0);

  /// Найбільший шрифт зараз (знайомство чи урок).
  static bool get forced => intro.value || lessons.value > 0;

  /// Рівень, що діє зараз.
  static double get effective => forced ? levels.last : value.value;

  /// Під час запуску: збережений рівень (немає або невідомий - звичайний).
  static Future<void> load(Repository repo) async {
    _home = repo;
    value.value = _valid(double.tryParse(await repo.getMeta(key) ?? ''));
  }

  /// Справжня база застосунку: рівень - налаштування телефона, тож і зі «справжнього»
  /// екрана в уроці (пісочниця) він зберігається сюди, а не в пісочницю.
  static Repository? _home;

  static Future<void> set(Repository repo, double v) async {
    value.value = _valid(v);
    await (_home ?? repo).setMeta(key, '${value.value}');
  }

  /// Повернути рівень (урок, «Назад»): у справжню базу, без пісочниці уроку.
  static Future<void> restore(double v) async {
    value.value = _valid(v);
    await _home?.setMeta(key, '${value.value}');
  }

  static double _valid(double? v) => levels.contains(v) ? v! : levels.first;

  /// Екран, що лишається на обраному людиною рівні, навіть коли над ним
  /// відкрито знайомство чи урок з найбільшим шрифтом (щоб список під уроком
  /// не перебудовувався під час переходу).
  static Widget pinned(Widget child) => Builder(
    builder: (context) {
      final mq = MediaQuery.of(context);
      final t = mq.textScaler;
      if (!forced || t is! _Times) return child;
      final k = value.value;
      return MediaQuery(
        data: mq.copyWith(textScaler: k == 1.0 ? t.base : _Times(t.base, k)),
        child: child,
      );
    },
  );

  /// Обгортка над усім застосунком (MaterialApp.builder).
  static Widget apply(Widget child) => ListenableBuilder(
    listenable: Listenable.merge([value, intro, lessons]),
    // MediaQuery - завжди (і для звичайного рівня): інакше зміна рівня
    // перебудувала б застосунок з нуля й закрила відкриті екрани
    builder: (context, _) {
      final k = effective;
      final mq = MediaQuery.of(context);
      return MediaQuery(
        data: k == 1.0 ? mq : mq.copyWith(textScaler: _Times(mq.textScaler, k)),
        child: child,
      );
    },
  );
}

/// Системний масштаб × обраний рівень.
class _Times extends TextScaler {
  final TextScaler base;
  final double k;
  const _Times(this.base, this.k);

  @override
  double scale(double fontSize) => base.scale(fontSize) * k;

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => base.textScaleFactor * k;

  @override
  bool operator ==(Object other) => other is _Times && other.base == base && other.k == k;

  @override
  int get hashCode => Object.hash(base, k);
}

/// Урок: поки цей віджет на екрані, шрифт застосунку найбільший (усі уроки -
/// на найбільшому). Обраний людиною рівень не змінюється.
class LessonFont extends StatefulWidget {
  final Widget child;
  const LessonFont({super.key, required this.child});

  @override
  State<LessonFont> createState() => _LessonFontState();
}

class _LessonFontState extends State<LessonFont> {
  @override
  void initState() {
    super.initState();
    // не під час побудови: застосунок перебудується на наступному кадрі
    WidgetsBinding.instance.addPostFrameCallback((_) => AppTextScale.lessons.value++);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (AppTextScale.lessons.value > 0) AppTextScale.lessons.value--;
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
