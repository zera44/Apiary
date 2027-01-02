import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/app_part.dart';
import '../screens/home_screen.dart';
import '../screens/map_screen.dart';
import '../screens/qr_scan_screen.dart';
import '../screens/voice_round_screen.dart';
import 'common.dart';

/// Переходи до вулика й обходу - звідки завгодно: зі сканера, нагадування, від помічника.
abstract final class AppDrawer {
  static bool _rounding = false;

  /// «Сканувати»: обхід голосом ([VoiceRoundScreen]) поверх поточного екрана. Вулик, який вирішили записати рукою
  /// (чи голосу немає), відкривається звичайною формою огляду, невідома наліпка - пропонує прив'язку. [onDone] - обхід
  /// скінчився, скільки вуликів записано. [openHere] - вулик відкривається на карті, що вже перед очима (true - так і
  /// зроблено), [bindHere] - те саме для прив'язки наліпки. Працює через [NavigatorState]: контекст меню після закриття вже недійсний.
  static Future<void> startRound(NavigatorState nav, Repository repo,
      {Apiary? apiary,
      void Function(int done)? onDone,
      bool Function(Apiary apiary, String elementId)? openHere,
      void Function(String code)? bindHere}) async {
    if (!qrCameraAvailable && VoiceRoundScreen.debugCodes == null) {
      // комп'ютер: камери немає - код вписують
      final code = await scanQrCode(nav.context);
      if (code != null && nav.mounted) await openHiveByCode(nav, repo, code, openHere: openHere, bindHere: bindHere);
      return;
    }
    if (_rounding) return; // віджет торкнули, коли обхід уже відкрито
    _rounding = true;
    final RoundExit? exit;
    try {
      exit = await nav.push<RoundExit>(MaterialPageRoute(
          settings: AppParts.roundsOver, builder: (_) => VoiceRoundScreen(repo: repo, apiary: apiary)));
    } finally {
      _rounding = false;
    }
    if (exit == null || !nav.mounted) return;
    onDone?.call(exit.done);
    final hive = exit.hive, code = exit.code;
    if (hive != null) {
      if (openHere?.call(hive.apiary, hive.elementId) ?? false) return;
      openHive(nav, repo, hive.apiary, hive.elementId, fill: true, next: NextHive.qr);
    } else if (code != null) {
      await openHiveByCode(nav, repo, code, openHere: openHere, bindHere: bindHere);
    }
  }

  /// Код наліпки прочитано: карта пасіки з панеллю цього вулика й одразу формою огляду.
  static Future<void> openHiveByCode(NavigatorState nav, Repository repo, String code,
      {bool Function(Apiary apiary, String elementId)? openHere, void Function(String code)? bindHere}) async {
    final found = await repo.findByQr(code);
    if (!nav.mounted) return;
    if (found == null) {
      final why = await repo.qrProblem(code);
      if (!nav.mounted) return;
      final bind = await showConfirm(
        nav.context,
        title: tr.qrHiveNotFound,
        text: tr.qrBindAsk(why ?? tr.qrNotBound, code),
        confirmText: tr.qrBindToHive,
        cancelText: tr.close,
        danger: false,
      );
      if (!bind || !nav.mounted) return;
      if (bindHere != null) return bindHere(code); // ця карта вже перед очима
      final a = await repo.startApiary();
      if (!nav.mounted) return;
      if (a == null) {
        await showInfo(nav.context, tr.qrCreateApiaryFirst);
        return;
      }
      // карта: торкнутися вулика - код прив'язується й одразу відкривається огляд
      nav.push(MaterialPageRoute(
          settings: AppParts.roundsOver, builder: (_) => MapScreen(repo: repo, apiary: a, bindCode: code)));
      return;
    }
    if (openHere?.call(found.apiary, found.element.id) ?? false) return;
    openHive(nav, repo, found.apiary, found.element.id, fill: true, next: NextHive.qr);
  }

  /// Обхід: карта пасіки поверх поточного екрана («назад» повертає на нього), без форми - вулики, які
  /// пора оглянути, обведені червоним, а «Сканувати» відкриває огляд.
  static void openRound(NavigatorState nav, Repository repo, Apiary apiary) {
    // карта цієї пасіки вже перед очима
    if (HomeScreen.onTopMapOf(apiary.id)) return;
    nav.push(MaterialPageRoute(
        settings: AppParts.roundsOver, builder: (_) => MapScreen(repo: repo, apiary: apiary)));
  }

  /// Відкрити карту пасіки з панеллю вулика поверх поточного екрана;
  /// [fill] — одразу форма «Оглянути».
  static void openHive(NavigatorState nav, Repository repo, Apiary apiary, String elementId,
      {bool fill = false, NextHive next = NextHive.order}) {
    nav.push(MaterialPageRoute(
      settings: AppParts.roundsOver,
      builder: (_) => MapScreen(
          repo: repo, apiary: apiary, focusElementId: elementId, openFill: fill, next: next),
    ));
  }
}
