import 'dart:async';

import 'package:flutter/foundation.dart';

import '../assistant/assistant_queue.dart';
import '../data/repository.dart';
import '../services/feedback_chat.dart';
import '../services/sharing.dart';
import 'modules.dart';

/// Новини без окремого екрана - червоними крапками: на «≡» (запрошення, відповіді розробника й
/// ШІ-помічника; у меню - число біля розділу) і на «Склад» унизу (час докупити те, чого ще не бачили).
abstract final class News {
  /// Запрошення стати помічником, що чекають відповіді («Мої пасіки»).
  static int get invites => SharingService.current.pending.value;

  /// Відповіді розробника («Зворотний зв'язок»).
  static int get feedback => FeedbackChat.current?.unread.value ?? 0;

  /// Відповіді ШІ-помічника.
  static int get assistant => Modules.has(AppModule.ai) ? AssistantQueue.current?.unread.value ?? 0 : 0;

  static bool get menu => invites + feedback + assistant > 0;

  /// Коли перечитати [menu] і числа в меню.
  static Listenable get changes => Listenable.merge([
        SharingService.current.pending,
        FeedbackChat.current?.unread,
        AssistantQueue.current?.unread,
        Modules.notifier,
      ]);

  /// Крапка на «Склад»: закінчується те, про що людина ще не знає. Зайшла у «Склад» - зникає.
  static final ValueNotifier<bool> stock = ValueNotifier(false);

  static const _seenKey = 'device_stock_low_seen';
  static Repository? _repo;

  static void attach(Repository repo) {
    detach();
    _repo = repo;
    repo.stockChanges.addListener(_load);
    unawaited(_load());
    // запрошення - із сервера (без зв'язку - з копії на телефоні)
    SharingService.current.incoming().ignore();
  }

  static void detach() {
    _repo?.stockChanges.removeListener(_load);
    _repo = null;
    stock.value = false;
  }

  static Future<Set<String>> _low(Repository repo) async =>
      {for (final it in await repo.listStockItems()) if (it.low) it.id};

  static Future<Set<String>> _seen(Repository repo) async =>
      (await repo.getMeta(_seenKey) ?? '').split(',').where((s) => s.isNotEmpty).toSet();

  static Future<void> _load() async {
    final repo = _repo;
    if (repo == null || !repo.db.isOpen) return;
    try {
      final low = await _low(repo);
      final seen = await _seen(repo);
      if (_repo != repo) return;
      // докупили - забуваємо: закінчиться знову - знову крапка
      final keep = seen.intersection(low);
      if (keep.length != seen.length) await repo.setMeta(_seenKey, keep.join(','));
      if (_repo == repo) stock.value = low.difference(keep).isNotEmpty;
    } catch (e) {
      debugPrint('Новини складу: $e');
    }
  }

  /// Людина на «Складі» - бачить, що докупити.
  static Future<void> seeStock(Repository repo) async {
    if (!repo.db.isOpen) return;
    try {
      await repo.setMeta(_seenKey, (await _low(repo)).join(','));
      if (_repo == repo) stock.value = false;
    } catch (e) {
      debugPrint('Новини складу: $e');
    }
  }
}
