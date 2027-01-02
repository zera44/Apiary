import 'package:flutter/foundation.dart';

import '../data/repository.dart';
import '../l10n/l10n.dart';

/// Модулі застосунку. Ядро (карта пасіки, обходи, записи про вулик, шаблони,
/// налаштування, уроки, зворотний зв'язок) є завжди; решту можна сховати. Вимкнений модуль не видно ніде: ні в меню, ні в уроках, ні в
/// помічника. Дані модуля при вимкненні лишаються.
enum AppModule {
  stock('stock'),
  fin('fin'),
  ai('ai'),
  qr('qr');

  /// Ключ у збереженому наборі.
  final String id;
  const AppModule(this.id);
}

/// Назва модуля - та сама, що в меню.
String moduleName(AppModule m) => switch (m) {
      AppModule.stock => tr.stock,
      AppModule.fin => tr.finances,
      AppModule.ai => tr.aiAssistant,
      AppModule.qr => tr.qrCode,
    };

/// Які модулі встановлено на цьому телефоні. Стан лежить в app_meta (ключ
/// `modules`, лише на телефоні й не потрапляє в резервні копії: моделі теж
/// на телефоні). Поки [load] не викликали (тести), увімкнено все.
class Modules {
  static const metaKey = 'modules';

  /// Склад і фінанси стали частинами застосунку з перемикачем унизу: хто починав, коли вони були модулями
  /// «за бажанням», отримує їх один раз; непотрібне ховають у «Модулях».
  static const partsKey = 'modules_parts';

  /// Те саме для QR-наліпок: зі сканування починається обхід.
  static const scanKey = 'modules_scan';

  static final ValueNotifier<Set<AppModule>> notifier =
      ValueNotifier<Set<AppModule>>(Set.unmodifiable(AppModule.values.toSet()));

  static Set<AppModule> get installed => notifier.value;
  static bool has(AppModule m) => notifier.value.contains(m);

  static String encode(Set<AppModule> s) =>
      (AppModule.values.where(s.contains).map((m) => m.id)).join(',');

  static Set<AppModule> decode(String? raw) {
    final ids = (raw ?? '').split(',').map((e) => e.trim()).toSet();
    return {for (final m in AppModule.values) if (ids.contains(m.id)) m};
  }

  /// Запуск застосунку. Нікому нічого не треба додавати: спершу є всі модулі, непотрібний ховають у «Модулях».
  /// Набір зі старої версії доповнюється один раз: склад і фінанси стали частинами застосунку, а «Сканувати» -
  /// початок обходу.
  static Future<void> load(Repository repo) async {
    final raw = await repo.getMeta(metaKey);
    var set = raw == null ? AppModule.values.toSet() : decode(raw);
    if (raw != null) {
      if (await repo.getMeta(partsKey) == null) set = {...set, AppModule.stock, AppModule.fin};
      if (await repo.getMeta(scanKey) == null) set = {...set, AppModule.qr};
    }
    if (raw == null || encode(set) != raw) await repo.setMeta(metaKey, encode(set));
    for (final k in [partsKey, scanKey]) {
      if (await repo.getMeta(k) == null) await repo.setMeta(k, '1');
    }
    notifier.value = Set.unmodifiable(set);
  }

  /// Задати точний набір (вибір у знайомстві).
  static Future<void> setAll(Repository repo, Set<AppModule> set) async {
    await repo.setMeta(metaKey, encode(set));
    notifier.value = Set.unmodifiable(set);
  }

  static Future<void> add(Repository repo, AppModule m) => setAll(repo, {...installed, m});

  static Future<void> remove(Repository repo, AppModule m) =>
      setAll(repo, installed.difference({m}));
}
