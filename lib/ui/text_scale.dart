import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/repository.dart';

/// Розмір шрифту в усьому застосунку: завжди найбільший ([levels.last]), вибору
/// розміру немає. Множиться на системний масштаб тексту Android. Менші рівні
/// лишились лише для тестів розкладки.
abstract final class AppTextScale {
  static const key = 'device_text_scale';

  /// Рівні: звичайний, більший, великий, дуже великий, найбільший
  /// (на 15% більший за «дуже великий»).
  static const levels = [1.0, 1.15, 1.3, 1.5, 1.725];

  /// Обраний рівень (одразу перебудовує застосунок).
  /// (Застосунок на старті - [load] - ставить найбільший; звичайний тут лише для тестів.)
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

  /// Під час запуску: завжди найбільший (раніше збережений менший рівень більше не діє).
  static Future<void> load(Repository repo) async {
    _home = repo;
    value.value = levels.last;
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

  /// Найменше місце (без смуг телефона), де найбільший шрифт ще вміщується разом з карткою уроку.
  static const fullHeight = 710.0, fullWidth = 360.0;

  /// Рівень для цього екрана: на низьких і вузьких телефонах (вертикально) - рівно настільки менший
  /// за найбільший, щоб усе вмістилось, але не менший за 1.3. На звичайних - без змін.
  static double fit(MediaQueryData m, double level) {
    final w = m.size.width, h = m.size.height - m.viewPadding.vertical;
    if (w <= 0 || h <= w) return level;
    // 568 заввишки (телефон 640) чи 320 завширшки - 1.3
    final byHeight = levels.last - math.max(0, fullHeight - h) * (levels.last - 1.3) / 142;
    final byWidth = levels.last - math.max(0, fullWidth - w) * (levels.last - 1.3) / 40;
    return math.min(level, math.max(1.3, math.min(byHeight, byWidth)));
  }

  static double _valid(double? v) => levels.contains(v) ? v! : levels.first;

  /// Екран, що лишається на обраному людиною рівні, навіть коли над ним
  /// відкрито знайомство чи урок з найбільшим шрифтом (щоб список під уроком
  /// не перебудовувався під час переходу).
  static Widget pinned(Widget child) => Builder(
    builder: (context) {
      if (!forced) return child;
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(fit(MediaQuery.of(context), value.value))),
        child: child,
      );
    },
  );

  /// Обгортка над усім застосунком (MaterialApp.builder). Розмір шрифту - лише наш: системний
  /// масштаб телефона НЕ домножується (наш і так найбільший; 1,4 × 1,725 ламало всі екрани).
  /// «Жирний текст» телефона теж не діє: ширші літери не вміщались би там, де вміщаються наші.
  static Widget apply(Widget child) => ListenableBuilder(
    listenable: Listenable.merge([value, intro, lessons]),
    // MediaQuery - завжди (і для звичайного рівня): інакше зміна рівня
    // перебудувала б застосунок з нуля й закрила відкриті екрани
    builder: (context, _) {
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(fit(MediaQuery.of(context), effective)), boldText: false),
        child: child,
      );
    },
  );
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
