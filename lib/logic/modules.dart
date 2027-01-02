import 'package:flutter/foundation.dart';

import '../data/repository.dart';
import '../l10n/l10n.dart';

/// Модулі застосунку. Ядро (карта пасіки, обходи, записи про вулик, шаблони,
/// налаштування, навчання, зворотний зв'язок) є завжди; решта додається за
/// бажанням. Вимкнений модуль не видно ніде: ні в меню, ні в уроках, ні в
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

  /// Запуск застосунку. Немає збереженого набору: хто вже користувався
  /// (пройшов знайомство чи має пасіки) - отримує всі модулі, новий -
  /// склад і фінанси (QR-код і помічника додають у Налаштуваннях).
  static Future<void> load(Repository repo) async {
    final raw = await repo.getMeta(metaKey);
    final parts = {AppModule.stock, AppModule.fin};
    if (raw != null) {
      var set = decode(raw);
      if (await repo.getMeta(partsKey) == null) {
        set = {...set, ...parts};
        await repo.setMeta(metaKey, encode(set));
        await repo.setMeta(partsKey, '1');
      }
      notifier.value = Set.unmodifiable(set);
      return;
    }
    final existing = await repo.getMeta('intro_done') != null ||
        (await repo.listApiaries()).isNotEmpty;
    final set = existing ? AppModule.values.toSet() : parts;
    await repo.setMeta(metaKey, encode(set));
    await repo.setMeta(partsKey, '1');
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
