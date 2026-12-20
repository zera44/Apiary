import 'dart:math' as math;

import '../logic/modules.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../assistant/assistant_host.dart';
import '../logic/notify_schedule.dart';
import '../assistant/assistant_voice.dart';
import '../data/repository.dart';
import '../data/sync_api.dart';
import '../data/sync_service.dart';
import '../l10n/l10n.dart';
import '../services/background.dart';
import '../services/auth.dart';
import '../services/backups.dart';
import '../services/server.dart';
import '../services/receipt_photo_share.dart';
import '../services/reminders.dart';
import '../services/server_backups.dart';
import '../ui/common.dart';
import '../ui/icons.dart';
import '../ui/security_controls.dart';
import '../ui/sync_status.dart';
import '../ui/text_scale.dart';
import '../ui/orientation.dart';
import '../ui/start_screen.dart';
import '../ui/settings_part.dart';
import '../ui/theme.dart';
import '../ui/whole_words.dart';
import 'backups_screen.dart';
import 'notify_settings_screen.dart';
import 'home_screen.dart';
import 'splash_screen.dart';
import 'telegram_login_screen.dart';
import '../tutorial/guided.dart';
import '../ui/keyboard_dialog.dart';

/// Налаштування → «Головне»: мова, розмір шрифту, орієнтація екрана, помічник «Пасічник» (і далі -
/// інше про сам застосунок). Синхронізація, копії й акаунт - на вкладці
/// «Акаунт».
class MainSettingsTab extends StatelessWidget {
  final Repository repo;

  /// Лише розділ «Загальне»; без нього - те саме (помічник тепер у «Модулях»).
  final SettingsPart? part;
  const MainSettingsTab({super.key, required this.repo, this.part});

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          if (part == null || part == SettingsPart.look) ...[
            TourTarget('settings-language', child: _LanguageSection(repo: repo)),
            _TextSizeSection(repo: repo),
            SettingsSection(title: tr.moreSection, children: [
              _OrientationSection(repo: repo),
              const SizedBox(height: 6),
              _StartScreenSection(repo: repo),
            ]),
            // вільний крок уроку («Торкнись «Сповіщення»») - ободок малює сама плитка
            TourRing('settings-notifications', radius: 16, child: _NotificationsSection(repo: repo)),
          ],
          // в уроці - запас знизу: останній рядок прокручується над картку уроку
          const LessonSlack(),
        ],
      );
}

/// Налаштування помічника: показується в «Модулях» під карткою модуля «Помічник ШІ».
class AssistantSettingsBlock extends StatelessWidget {
  final Repository repo;
  const AssistantSettingsBlock({super.key, required this.repo});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AssistantSection(repo: repo),
          if (ReceiptPhotoShare(repo).available) _ReceiptShareSection(repo: repo),
        ],
      );
}

/// «Сповіщення»: кнопка в екран з часом нагадувань і графіком днів.
/// Рядок налаштування: значок/прапор, назва, поточне значення, стрілка.
/// Тап відкриває вибір.
class _SettingRow extends StatelessWidget {
  final Widget leading;
  final String title;
  final String? value;
  final Key? tapKey;
  final Key? valueKey;
  final VoidCallback onTap;
  const _SettingRow({
    required this.leading,
    required this.title,
    required this.onTap,
    this.value,
    this.tapKey,
    this.valueKey,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        key: tapKey,
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 32),
                child: Center(widthFactor: 1, child: leading)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(color: AppColors.text, fontSize: 15)),
                if (value != null)
                  Text(value!,
                      key: valueKey,
                      style: TextStyle(
                          color: AppColors.create, fontSize: 13.5, fontWeight: FontWeight.w600)),
              ]),
            ),
            Icon(TablerIcons.chevron_right, color: AppColors.textMuted),
          ]),
        ),
      );
}

class _NotificationsSection extends StatefulWidget {
  final Repository repo;
  const _NotificationsSection({required this.repo});

  @override
  State<_NotificationsSection> createState() => _NotificationsSectionState();
}

class _NotificationsSectionState extends State<_NotificationsSection> {
  NotifySchedule? _s;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await NotifySchedule.load(widget.repo);
      if (mounted) setState(() => _s = s);
    } catch (_) {}
  }

  String _hhmm(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  /// Поточний режим: «Щодня · 09:00 і 14:00», «5/2 · …», «Вимкнено».
  String? get _mode {
    final s = _s;
    if (s == null) return null;
    if (!s.enabled) return tr.notifOff;
    final name = switch (s.mode) {
      NotifyMode.daily => tr.notifDaily,
      NotifyMode.w52 => '5/2',
      NotifyMode.w22 => '2/2',
      NotifyMode.custom => tr.notifCustom,
    };
    return '$name · ${_hhmm(s.morning)} / ${_hhmm(s.repeat)}';
  }

  @override
  Widget build(BuildContext context) => SettingsSection(
        title: '',
        children: [
          _SettingRow(
            tapKey: const ValueKey('notifications-open'),
            valueKey: const ValueKey('notifications-mode'),
            leading: Icon(TablerIcons.bell, color: AppColors.create),
            title: tr.notifTitle,
            value: _mode ?? tr.notifSummary,
            onTap: () async {
              await Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => NotifySettingsScreen(repo: widget.repo)));
              if (mounted) await _load();
            },
          ),
        ],
      );
}

/// «Мова»: прапор поточної мови й кнопка «Змінити мову» (вибір - у вікні).
class _LanguageSection extends StatelessWidget {
  final Repository repo;
  const _LanguageSection({required this.repo});

  Future<void> _choose(BuildContext context) async {
    final code = await showAppDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(tr.languageChange),
        children: [
          for (final e in L10n.supported.entries)
            SimpleDialogOption(
              key: ValueKey('language-${e.key}'),
              onPressed: () => Navigator.pop(ctx, e.key),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Row(children: [
                Text(e.value.languageFlag, style: const TextStyle(fontSize: 24)),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(e.value.languageName,
                      style: TextStyle(
                          color: AppColors.text,
                          fontSize: 16,
                          fontWeight:
                              e.key == tr.languageCode ? FontWeight.w700 : FontWeight.w400)),
                ),
                if (e.key == tr.languageCode) Icon(TablerIcons.check, color: AppColors.create),
              ]),
            ),
        ],
      ),
    );
    if (code == null || code == tr.languageCode) return;
    await L10n.set(repo, code);
    // заплановані сповіщення - новою мовою
    unawaited(ReminderService.instance.reschedule().catchError((Object _) {}));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: L10n.language,
        builder: (context, _, _) => SettingsSection(
          title: '',
          children: [
            _SettingRow(
              tapKey: const ValueKey('language-change'),
              leading: Semantics(
                label: tr.languageName,
                child: Text(tr.languageFlag,
                    key: const ValueKey('language-flag'), style: const TextStyle(fontSize: 26)),
              ),
              title: tr.languageChange,
              onTap: () => _choose(context),
            ),
          ],
        ),
      );
}

/// «Початковий екран»: що відкривається одразу після запуску (вибір - у вікні).
class _StartScreenSection extends StatefulWidget {
  final Repository repo;
  const _StartScreenSection({required this.repo});

  static const icons = [
    TablerIcons.home,
    TablerIcons.scan,
    TablerIcons.map,
    TablerIcons.package,
    TablerIcons.wallet,
  ];

  @override
  State<_StartScreenSection> createState() => _StartScreenSectionState();
}

class _StartScreenSectionState extends State<_StartScreenSection> {
  @override
  void initState() {
    super.initState();
    AppStartScreen.load(widget.repo);
  }

  Future<void> _choose(BuildContext context) async {
    final current = AppStartScreen.value.value;
    final picked = await showAppDialog<StartScreen>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(tr.startScreenSection),
        children: [
          for (final s in StartScreen.values)
            if (s == StartScreen.home ||
                s == StartScreen.apiary ||
                Modules.has(switch (s) {
                  StartScreen.scanner => AppModule.qr,
                  StartScreen.stock => AppModule.stock,
                  _ => AppModule.fin,
                }))
            SimpleDialogOption(
              key: ValueKey('start-screen-${s.name}'),
              onPressed: () => Navigator.pop(ctx, s),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Row(children: [
                Icon(_StartScreenSection.icons[s.index], color: AppColors.text, size: 24),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(tr.startScreenLevels[s.index],
                      style: TextStyle(
                          color: AppColors.text,
                          fontSize: 16,
                          fontWeight: s == current ? FontWeight.w700 : FontWeight.w400)),
                ),
                if (s == current) Icon(TablerIcons.check, color: AppColors.create),
              ]),
            ),
        ],
      ),
    );
    if (picked == null || picked == current) return;
    await AppStartScreen.set(widget.repo, picked);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<StartScreen>(
        valueListenable: AppStartScreen.value,
        builder: (context, current, _) => Column(
          children: [
            _SettingRow(
              tapKey: const ValueKey('start-screen-change'),
              valueKey: const ValueKey('start-screen-current'),
              leading: Icon(_StartScreenSection.icons[current.index],
                  color: AppColors.create, size: 26),
              title: tr.startScreenSection,
              value: tr.startScreenLevels[current.index],
              onTap: () => _choose(context),
            ),
          ],
        ),
      );
}

/// «Пасічник-помічник»: «Читати відповіді вголос».
class _AssistantSection extends StatefulWidget {
  final Repository repo;
  const _AssistantSection({required this.repo});

  @override
  State<_AssistantSection> createState() => _AssistantSectionState();
}

class _AssistantSectionState extends State<_AssistantSection> {
  bool _speak = false;

  @override
  void initState() {
    super.initState();
    AssistantVoiceSettings.speak(widget.repo).then((v) {
      if (mounted) setState(() => _speak = v);
    });
  }

  @override
  Widget build(BuildContext context) => SettingsSection(
        title: tr.assistantSection,
        children: [
          SwitchListTile(
            key: const ValueKey('assistant-speak'),
            contentPadding: EdgeInsets.zero,
            title: Text(tr.assistantSpeakSetting,
                style: TextStyle(color: AppColors.text, fontSize: 14)),
            value: _speak,
            onChanged: (v) async {
              setState(() => _speak = v);
              await AssistantVoiceSettings.setSpeak(widget.repo, v);
            },
          ),
          ValueListenableBuilder<bool>(
            valueListenable: AssistantHost.showBubble,
            builder: (_, on, _) => SwitchListTile(
              key: const ValueKey('assistant-bubble'),
              contentPadding: EdgeInsets.zero,
              title: Text(tr.assistantBubbleSetting,
                  style: TextStyle(color: AppColors.text, fontSize: 14)),
              subtitle: Text(tr.assistantBubbleHint,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
              value: on,
              onChanged: (v) => AssistantHost.setShowBubble(widget.repo, v),
            ),
          ),
        ],
      );
}

/// «Чеки»: «Надсилати фото чеків розробнику» - згода, яку людина дає на екрані
/// чека, тут її можна вимкнути (і ввімкнути знову).
class _ReceiptShareSection extends StatefulWidget {
  final Repository repo;
  const _ReceiptShareSection({required this.repo});

  @override
  State<_ReceiptShareSection> createState() => _ReceiptShareSectionState();
}

class _ReceiptShareSectionState extends State<_ReceiptShareSection> {
  bool _share = false;

  @override
  void initState() {
    super.initState();
    ReceiptPhotoShare(widget.repo).consent().then((v) {
      if (mounted) setState(() => _share = v ?? false);
    });
  }

  @override
  Widget build(BuildContext context) => SettingsSection(
        title: tr.receiptShareSection,
        children: [
          SwitchListTile(
            key: const ValueKey('receipt-share'),
            contentPadding: EdgeInsets.zero,
            title: Text(tr.receiptShareSetting,
                style: TextStyle(color: AppColors.text, fontSize: 14)),
            subtitle: Text(tr.receiptShareHint,
                style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            value: _share,
            onChanged: (v) async {
              setState(() => _share = v);
              await ReceiptPhotoShare(widget.repo).setConsent(v);
            },
          ),
        ],
      );
}

/// Сторінки розділу «Акаунт і дані».
enum AccountPage { account, sync }

/// Підсторінки «Акаунт і дані»: «Акаунт» (хто увійшов, «Вийти», безпека, «Видалити
/// акаунт») і «Копії й синхронізація» (синхронізація, резервні копії). Без [page] -
/// усе разом, плюс політика конфіденційності.
class AccountSettingsTab extends StatefulWidget {
  final Repository repo;
  final AccountPage? page;
  const AccountSettingsTab({super.key, required this.repo, this.page});

  @override
  State<AccountSettingsTab> createState() => _AccountSettingsTabState();
}

class _AccountSettingsTabState extends State<AccountSettingsTab> {
  String? _backups;
  bool? _mobile;

  bool _busy = false;

  SyncService? get _sync => SyncService.current;

  @override
  void initState() {
    super.initState();
    _loadBackups();
    _loadMobile();
  }

  Future<void> _loadMobile() async {
    final s = _sync;
    if (s == null || !s.configured) return;
    final v = await s.mobileAllowed();
    if (mounted) setState(() => _mobile = v);
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: SnackText(text)));

  Future<void> _syncNow() async {
    final s = _sync;
    if (s == null || _busy) return;
    setState(() => _busy = true);
    try {
      final r = await s.syncNow();
      final i = SyncService.info.value;
      if (!mounted) return;
      if (r != null) {
        _say(tr.syncDone);
      } else if (i.error != null) {
        _say(tr.syncError(i.error!));
      } else if (i.waitingWifi) {
        _say(tr.syncWaitingWifi);
      } else if (i.offline) {
        _say(tr.syncOffline);
      } else {
        _say(tr.syncRunning); // саме синхронізує фонове завдання
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Перемикач мобільного інтернету: перше ввімкнення - з поясненням про
  /// трафік (один раз).
  Future<void> _setMobile(bool on) async {
    final s = _sync;
    if (s == null) return;
    if (on && (await s.repo.getMeta(SyncService.mobileWarnedKey)) != '1') {
      if (!mounted) return;
      final ok = await showConfirm(context,
          title: tr.syncMobileWarnTitle,
          text: tr.syncMobileWarnText,
          confirmText: tr.syncMobile,
          danger: false,
          cancelText: tr.cancel);
      if (!ok) return;
      await s.repo.setMeta(SyncService.mobileWarnedKey, '1');
    }
    await s.setMobileAllowed(on);
    unawaited(BackgroundTasks.registerSync(mobile: on).catchError((Object _) {}));
    if (mounted) setState(() => _mobile = on);
  }

  /// «Завантажити з сервера»: вибір однієї з двох копій, підтвердження,
  /// копія поточного стану на телефоні, потім - дані з сервера.
  Future<void> _serverRestore() async {
    final api = Server.api ?? _sync?.api;
    if (api == null || _busy) return;
    setState(() => _busy = true);
    try {
      final local = await BackupService.of(widget.repo);
      final server = ServerBackups(widget.repo, api, local);
      final List<ServerBackup> list;
      try {
        list = await server.list();
      } catch (e) {
        if (mounted) _say(tr.serverRestoreFailed('$e'));
        return;
      }
      if (!mounted) return;
      if (list.isEmpty) {
        _say(tr.serverBackupsNone);
        return;
      }
      final b = await showModalBottomSheet<ServerBackup>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text(tr.serverRestoreChoose,
                  style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            for (final x in list)
              ListTile(
                leading: Icon(TablerIcons.cloud_download, color: AppColors.text),
                title: Text(tr.serverBackupItem(formatWhen(x.createdAt), tr.fileSize(x.size)),
                    style: TextStyle(color: AppColors.text)),
                onTap: () => Navigator.pop(ctx, x),
              ),
          ]),
        ),
      );
      if (b == null || !mounted) return;
      final ok = await showConfirm(context,
          title: tr.serverRestoreTitle,
          text: tr.serverRestoreText(formatWhen(b.createdAt)),
          confirmText: tr.serverRestore,
          cancelText: tr.cancel);
      if (!ok || !mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final nav = Navigator.of(context);
      messenger.showSnackBar(SnackBar(content: SnackText(tr.serverRestoring)));
      try {
        final before = await server.restore(b);
        // усі відкриті екрани показували старі дані - на головний
        nav.popUntil((r) => r.isFirst);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: SnackText(tr.serverRestored, kind: SnackKind.done),
            duration: const Duration(seconds: 8),
            action: SnackBarAction(
              label: tr.undo,
              onPressed: () async {
                try {
                  await local.restoreFrom(before.path);
                  messenger.showSnackBar(SnackBar(content: SnackText(tr.backupUndone, kind: SnackKind.done)));
                } catch (e) {
                  messenger.showSnackBar(SnackBar(content: SnackText(tr.backupRestoreFailed('$e'), kind: SnackKind.error)));
                }
              },
            ),
          ));
        unawaited(SyncService.now());
      } catch (e) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: SnackText(tr.serverRestoreFailed('$e'), kind: SnackKind.error)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _signInAgain = false;

  Future<void> _loadSignInAgain() async {
    final v = await Server.needsSignInAgain(widget.repo);
    if (mounted && v != _signInAgain) setState(() => _signInAgain = v);
  }

  Future<void> _doSignInAgain() async {
    final auth = Server.auth;
    if (auth == null || _busy) return;
    setState(() => _busy = true);
    try {
      if (auth.user?.viaTelegram == true) {
        // акаунт із Telegram: знову підтвердити в боті (Google тут ні до чого)
        await signInWithTelegram(context, widget.repo, auth);
      } else {
        await auth.signIn();
        await Server.connect(widget.repo, auth);
      }
    } catch (e) {
      if (mounted) _say(tr.syncError('$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
      await _loadSignInAgain();
    }
  }

  List<Widget> _syncControls() {
    final s = _sync;
    if (s == null || !s.configured) return const [];
    unawaited(_loadSignInAgain());
    final on = s.enabled && !_busy;
    return [
      if (_signInAgain && !s.enabled) ...[
        const SizedBox(height: 8),
        Text(tr.syncSignInAgainHint, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
        const SizedBox(height: 8),
        PillButton(
          text: tr.syncSignInAgain,
          bg: AppColors.accent,
          height: 40,
          width: double.infinity,
          onPressed: _busy ? null : _doSignInAgain,
        ),
      ],
      const SizedBox(height: 10),
      PillButton(
        text: tr.syncNow,
        bg: AppColors.accent,
        height: 40,
        width: double.infinity,
        onPressed: on ? _syncNow : null,
      ),
      const SizedBox(height: 8),
      PillButton(
        text: tr.serverRestore,
        bg: AppColors.neutralBtn,
        fg: AppColors.text,
        height: 40,
        width: double.infinity,
        onPressed: on ? _serverRestore : null,
      ),
      if (_mobile != null)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr.syncMobile, style: TextStyle(color: AppColors.text, fontSize: 14)),
          value: _mobile!,
          onChanged: _setMobile,
        ),
    ];
  }

  Future<void> _loadBackups() async {
    try {
      final latest = await (await BackupService.of(widget.repo)).latest();
      if (mounted) setState(() => _backups = backupsSummary(latest));
    } catch (_) {}
  }

  bool _shows(AccountPage p) => widget.page == null || widget.page == p;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          if (_shows(AccountPage.account)) ...[
          SettingsSection(
            title: tr.accountSection,
            children: [
              if (Server.auth?.user case final u?) ...[
                _AccountCard(user: u),
                const SizedBox(height: 12),
                PillButton(
                  text: tr.accountSignOut,
                  bg: AppColors.neutralBtn,
                  fg: AppColors.text,
                  height: 40,
                  width: double.infinity,
                  onPressed: _busy ? null : _signOut,
                ),
              ] else ...[
                Text(tr.accountGuest, style: TextStyle(color: AppColors.textMuted, fontSize: 13.5)),
                if (Server.auth != null) ...[
                  const SizedBox(height: 12),
                  PillButton(
                    key: const ValueKey('account-sign-in'),
                    text: _busy ? tr.signingIn : tr.signInGoogle,
                    bg: AppColors.accent,
                    height: 44,
                    width: double.infinity,
                    onPressed: _busy ? null : _signInHere,
                  ),
                ],
              ],
            ],
          ),
          // Telegram, PIN, «вийти всюди» - лише для того, хто ввійшов на сервер
          if (Server.api != null)
            SettingsSection(
                title: tr.secTitle,
                children: [SecurityControls(afterSignOutEverywhere: _afterSignOutEverywhere)]),
          ],
          if (_shows(AccountPage.sync)) ...[
          SettingsSection(
            title: tr.syncSection,
            children: [
              const SyncStatusLine(textAlign: TextAlign.start, fontSize: 13.5),
              // вхід на сервер міг завершитися вже після відкриття вкладки
              ValueListenableBuilder<SyncInfo>(
                valueListenable: SyncService.info,
                builder: (_, _, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _syncControls(),
                ),
              ),
            ],
          ),
          SettingsSection(
            title: tr.backupsSection,
            children: [
              Text(_backups ?? '',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13.5)),
              const SizedBox(height: 10),
              PillButton(
                text: tr.backupsSection,
                bg: AppColors.neutralBtn,
                fg: AppColors.text,
                height: 40,
                width: double.infinity,
                onPressed: () async {
                  await BackupsScreen.open(context, widget.repo);
                  await _loadBackups();
                },
              ),
            ],
          ),
          ],
          if (_shows(AccountPage.account) && Server.auth?.user != null)
            SettingsSection(
              title: tr.privacySection,
              children: [
                _AccountLink(
                  icon: TablerIcons.trash,
                  text: tr.accountDelete,
                  color: AppColors.danger,
                  onTap: _busy ? null : _deleteAccount,
                ),
              ],
            ),
          if (widget.page == null) const _PrivacyLink(),
        ],
      );

  /// Сервер вивів усі пристрої: виходимо й тут (дані на телефоні лишаються).
  Future<void> _afterSignOutEverywhere() async {
    final auth = Server.auth;
    if (auth == null) return;
    final nav = Navigator.of(context);
    await Server.signOut(widget.repo);
    await auth.signOut();
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => SplashScreen(repo: widget.repo, auth: auth)),
      (_) => false,
    );
  }

  /// «Вийти»: з підтвердженням; дані лишаються на телефоні, далі - екран
  /// входу.
  /// Гість входить через Google просто з налаштувань, без повернення на заставку.
  Future<void> _signInHere() async {
    final auth = Server.auth;
    if (auth == null || _busy) return;
    setState(() => _busy = true);
    try {
      await auth.signIn();
      HomeScreen.signedInMail = auth.user?.email;
      await Server.connect(widget.repo, auth);
    } on SignInCancelled {
      // передумали - лишаємось як є
    } on StateError catch (e) {
      if (mounted) _say(e.message);
    } catch (_) {
      if (mounted) _say(tr.signInFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    final auth = Server.auth;
    if (auth == null) return;
    final ok = await showConfirm(context,
        title: tr.accountSignOutTitle,
        text: tr.accountSignOutText,
        confirmText: tr.accountSignOut,
        cancelText: tr.cancel);
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    await Server.signOut(widget.repo);
    await auth.signOut();
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => SplashScreen(repo: widget.repo, auth: auth)),
      (_) => false,
    );
  }

  /// «Видалити акаунт і всі дані»: два підтвердження (друге - написати
  /// слово), потім сервер, телефон і вихід.
  Future<void> _deleteAccount() async {
    final first = await showConfirm(context,
        title: tr.accountDeleteTitle,
        text: tr.accountDeleteText,
        confirmText: tr.accountDeleteContinue,
        cancelText: tr.cancel);
    if (!first || !mounted) return;
    final second = await showAppDialog<bool>(
      context: context,
      builder: (_) => const _TypeToConfirm(),
    );
    if (second != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    messenger.showSnackBar(SnackBar(content: SnackText(tr.accountDeleting)));
    try {
      await Server.deleteAccount(widget.repo);
      final auth = Server.auth;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: SnackText(tr.accountDeleted, kind: SnackKind.done)));
      if (auth != null) {
        nav.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => SplashScreen(repo: widget.repo, auth: auth)),
          (_) => false,
        );
      }
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: SnackText(tr.accountDeleteFailed('$e'), kind: SnackKind.error)));
      if (mounted) setState(() => _busy = false);
    }
  }
}

/// «Розмір шрифту»: п'ять кнопок «А» зростаючого розміру, назва рівня й
/// зразок тексту (одразу в новому розмірі).
class _TextSizeSection extends StatelessWidget {
  final Repository repo;
  const _TextSizeSection({required this.repo});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
        valueListenable: AppTextScale.value,
        builder: (context, current, _) {
          final levels = AppTextScale.levels;
          final i = levels.indexOf(current);
          return SettingsSection(
            title: tr.textSizeSection,
            children: [
              Text(tr.textSizeHint, style: TextStyle(color: AppColors.textMuted, fontSize: 13.5)),
              const SizedBox(height: 10),
              // ціль уроку - лише вибір рівня й приклад (на найбільшому шрифті весь розділ
              // вищий за місце над карткою: ободок не лізе під шапку)
              TourTarget('settings-textsize', child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Row(children: [
                for (var j = 0; j < levels.length; j++) ...[
                  if (j > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: j == i,
                      label: tr.textSizeLevels[j],
                      child: InkWell(
                        key: ValueKey('text-size-$j'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => AppTextScale.set(repo, levels[j]),
                        child: Container(
                          height: 60,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: j == i ? AppColors.create : AppColors.darkBtn,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          // «А» - завжди однаковий крок, незалежно від обраного
                          child: Text(tr.textSizeLetter,
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(
                                color: j == i ? AppColors.bg : AppColors.text,
                                fontSize: 16 + j * 5.0,
                                fontWeight: FontWeight.w700,
                              )),
                        ),
                      ),
                    ),
                  ),
                ],
              ]),
              const SizedBox(height: 10),
              Text(tr.textSizeLevels[i < 0 ? 0 : i],
                  style: TextStyle(color: AppColors.create, fontSize: 13.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(tr.textSizePreview, style: TextStyle(color: AppColors.text, fontSize: 15)),
                ],
              )),
            ],
          );
        },
      );
}

/// «Орієнтація екрана»: авто, вертикальна, горизонтальна.
class _OrientationSection extends StatelessWidget {
  final Repository repo;
  const _OrientationSection({required this.repo});

  static const _icons = [null, TablerIcons.device_mobile, TablerIcons.device_mobile_rotated];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ScreenOrientation>(
        valueListenable: AppOrientation.value,
        builder: (context, current, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr.orientationSection,
                style: TextStyle(color: AppColors.text, fontSize: 15)),
            const SizedBox(height: 8),
            // три картки в ряд; на великому шрифті, коли підпис не вміщується, -
            // рядками один під одним (значок і підпис поруч), текст не стискається
            LayoutBuilder(builder: (context, box) {
              const label = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
              var need = 0.0;
              for (final t in tr.orientationLevels) {
                need = math.max(need, textWidthOf(context, t, label) + 12);
              }
              final row = !box.maxWidth.isFinite || (box.maxWidth - 16) / 3 >= need;
              Widget option(ScreenOrientation o) {
                final on = o == current;
                final fg = on ? AppColors.bg : AppColors.text;
                final icon = _icons[o.index] == null
                    ? AppIcon('autorotate', color: fg, size: 26)
                    : Icon(_icons[o.index], color: fg, size: 26);
                final text = Text(tr.orientationLevels[o.index],
                    maxLines: 1, softWrap: false, style: label.copyWith(color: fg));
                return Semantics(
                  button: true,
                  selected: on,
                  label: tr.orientationLevels[o.index],
                  child: InkWell(
                    key: ValueKey('orientation-${o.name}'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => AppOrientation.set(repo, o),
                    child: Container(
                      // не нижча за 64; найбільший шрифт - росте
                      constraints: BoxConstraints(minHeight: row ? 64 : 52),
                      alignment: row ? Alignment.center : Alignment.centerLeft,
                      padding: EdgeInsets.symmetric(horizontal: row ? 4 : 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: on ? AppColors.create : AppColors.darkBtn,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: row
                          ? Column(mainAxisSize: MainAxisSize.min, children: [icon, const SizedBox(height: 4), text])
                          : Row(children: [icon, const SizedBox(width: 12), Flexible(child: text)]),
                    ),
                  ),
                );
              }

              if (row) {
                return Row(children: [
                  for (final o in ScreenOrientation.values) ...[
                    if (o.index > 0) const SizedBox(width: 8),
                    Expanded(child: option(o)),
                  ],
                ]);
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final o in ScreenOrientation.values) ...[
                  if (o.index > 0) const SizedBox(height: 8),
                  option(o),
                ],
              ]);
            }),
          ],
        ),
      );
}

/// Хто увійшов: кружечок із першою літерою, ім'я, пошта.
class _AccountCard extends StatelessWidget {
  final AppUser user;
  const _AccountCard({required this.user});

  @override
  Widget build(BuildContext context) {
    final name = user.name.trim().isEmpty
        ? (user.viaTelegram ? 'Telegram' : user.email.split('@').first)
        : user.name.trim();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.darkBtn,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.accent,
            border: Border.all(color: AppColors.hive, width: 2),
          ),
          child: Text(name.characters.first.toUpperCase(),
              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(user.viaTelegram ? 'Telegram' : user.email,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            const SizedBox(height: 4),
            Row(children: [
              Icon(TablerIcons.shield_check, size: 14, color: AppColors.create),
              const SizedBox(width: 4),
              Text(tr.accountSignedInVia, style: TextStyle(color: AppColors.create, fontSize: 12)),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// Рядок-посилання розділу «Акаунт» (політика, видалення).
class _AccountLink extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final VoidCallback? onTap;
  const _AccountLink({required this.icon, required this.text, required this.color, this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 14.5))),
            Icon(TablerIcons.chevron_right, size: 20, color: AppColors.textMuted),
          ]),
        ),
      );
}

/// Друге підтвердження: написати слово [AppStrings.accountDeleteWord].
class _TypeToConfirm extends StatefulWidget {
  const _TypeToConfirm();
  @override
  State<_TypeToConfirm> createState() => _TypeToConfirmState();
}

class _TypeToConfirmState extends State<_TypeToConfirm> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  bool get _ok => _c.text.trim().toUpperCase() == tr.accountDeleteWord;

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: AppColors.popupBg,
        title: Text(tr.accountDeleteFinalTitle, style: TextStyle(color: AppColors.text)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr.accountDeleteFinalText, style: TextStyle(color: AppColors.text)),
          const SizedBox(height: 10),
          TextField(
            controller: _c,
            autofocus: true,
            style: TextStyle(color: AppColors.text),
            decoration: InputDecoration(hintText: tr.accountDeleteWord),
            onChanged: (_) => setState(() {}),
          ),
        ]),
        actions: [
          dialogButtons([
            PillButton(
                text: tr.cancel,
                bg: AppColors.neutralBtn,
                fg: AppColors.text,
                onPressed: () => Navigator.pop(context, false)),
            PillButton(
              text: tr.accountDelete,
              bg: AppColors.danger,
              onPressed: _ok ? () => Navigator.pop(context, true) : null,
            ),
          ]),
        ],
      );
}

/// Розділ налаштувань: заголовок і вміст у рамці.
class SettingsSection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const SettingsSection({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.hive.withValues(alpha: 0.35)),
        ),
        // свій шар Material: перемикачі й кнопки малюють відгук поверх тла
        child: Material(
          type: MaterialType.transparency,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title.isNotEmpty) ...[
              Text(title,
                  style:
                      TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
            ],
            ...children,
          ]),
        ),
      );
}

/// Політика конфіденційності: посилання внизу «Акаунту і даних».
class _PrivacyLink extends StatelessWidget {
  const _PrivacyLink();

  @override
  Widget build(BuildContext context) => _AccountLink(
        icon: TablerIcons.shield_lock,
        text: tr.privacyPolicy,
        color: AppColors.textMuted,
        onTap: () => showInfo(context, tr.privacySoon, title: tr.privacyPolicy, okText: tr.close),
      );
}

/// Налаштування → «Акаунт і дані»: дві картки («Акаунт», «Копії й синхронізація»)
/// й посилання на політику; деталі - на підсторінках.
class AccountHubTab extends StatelessWidget {
  final Repository repo;
  const AccountHubTab({super.key, required this.repo});

  void _open(BuildContext context, AccountPage page, String title) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: SafeArea(
          child: ScreenColumn(children: [
            TopBar(title: title, onBack: () => Navigator.of(context).pop()),
            Expanded(child: AccountSettingsTab(repo: repo, page: page)),
          ]),
        ),
      ),
    ));
  }

  Widget _card(BuildContext context, {Key? key, required IconData icon, required String title,
      required Widget sub, required VoidCallback onTap}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.popupBg,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Icon(icon, color: AppColors.create, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  sub,
                ]),
              ),
              Icon(TablerIcons.chevron_right, color: AppColors.textMuted, size: 20),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = Server.auth?.user;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _card(context,
            key: const ValueKey('account-hub-account'),
            icon: TablerIcons.user,
            title: tr.settingsTabAccount,
            sub: Text(user != null ? breakableEmail(user.email) : tr.accountHubAccountHint,
                style: TextStyle(color: AppColors.textMuted, fontSize: 13.5)),
            onTap: () => _open(context, AccountPage.account, tr.settingsTabAccount)),
        _card(context,
            key: const ValueKey('account-hub-sync'),
            icon: TablerIcons.cloud_check,
            title: tr.accountHubSync,
            sub: const SyncStatusLine(textAlign: TextAlign.start, fontSize: 13.5),
            onTap: () => _open(context, AccountPage.sync, tr.accountHubSync)),
        const SizedBox(height: 6),
        const _PrivacyLink(),
      ],
    );
  }
}
