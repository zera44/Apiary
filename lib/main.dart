import 'assistant/assistant_host.dart';
import 'assistant/assistant_context.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'assistant/assistant_model.dart';
import 'assistant/assistant_persona.dart';
import 'assistant/assistant_queue.dart';
import 'assistant/assistant_store.dart';
import 'data/database.dart';
import 'data/repository.dart';
import 'data/sync_service.dart';
import 'icons/app_icons.dart';
import 'l10n/l10n.dart';
import 'screens/feedback_chat_screen.dart';
import 'screens/home_screen.dart';
import 'screens/notify_settings_screen.dart';
import 'screens/splash_screen.dart';
import 'logic/app_part.dart';
import 'logic/modules.dart';
import 'services/app_alive.dart';
import 'services/auth.dart';
import 'services/background.dart';
import 'services/backups.dart';
import 'services/feedback_chat.dart';
import 'services/round_widget.dart';
import 'services/reminders.dart';
import 'services/server.dart';
import 'services/stock_photos.dart';
import 'tutorial/auto_lessons.dart' show LessonExitHint, migrateBasicsMarks;
import 'ui/app_drawer.dart';
import 'ui/common.dart';
import 'ui/theme.dart';
import 'ui/text_scale.dart';
import 'ui/orientation.dart';
import 'package:app_links/app_links.dart';
import 'services/invite_link.dart';
import 'ui/voice_input_bar.dart';

/// "Моя пасіка" — план пасіки. Працює повністю офлайн: усі дані одразу
/// пишуться в локальну SQLite, а фонова синхронізація вивантажує зміни,
/// щойно з'являється інтернет.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppAlive.register(); // фонові завдання не чіпають базу, поки застосунок живий
  await AppIcons.load(); // SVG-іконки з assets/icons
  await _start();
}

/// Відкрити базу й показати застосунок. Якщо база не відкривається
/// (пошкоджений файл, зайнята, закінчилось місце), замість вічного екрана
/// запуску показується пояснення з кнопкою "Спробувати ще раз".
Future<void> _start() async {
  final Repository repo;
  final AuthService auth;
  try {
    // база не відкрилась за пів хвилини - пояснення з «Спробувати ще раз»,
    // а не вічна заставка
    final db = await AppDatabase.openDefault().timeout(const Duration(seconds: 30));
    repo = Repository(db);
    await repo.prepareLikeFreshInstall().timeout(const Duration(seconds: 30));
    auth = await GoogleAuthService.open();
    await StockPhotos.init();
    await AppTextScale.load(repo); // шрифт - завжди найбільший
    AppParts.repo = repo; // остання частина: Обходи, Склад чи Фінанси
    VoiceInputHost.repo = repo; // разова підказка «Можна не друкувати…»
    await LessonExitHint.load(repo); // підпис біля хрестика уроку - раз
    await L10n.load(repo); // мова інтерфейсу з налаштувань
    await AppOrientation.load(repo); // орієнтація екрана з налаштувань
    await Modules.load(repo); // які модулі встановлено
  } catch (e) {
    runApp(StartupErrorApp(error: e, onRetry: _start));
    return;
  }
  final sync = SyncService(repo)..start();
  // помічник «Пасічник»: черга повідомлень без інтернету
  unawaited(AssistantPrefs.load(repo).catchError((Object _) {}));
  unawaited(AssistantQueue(repo, AssistantStore(repo.db),
          AssistantModel.fromConfig(options: () => AssistantPrefs.requestOptions(repo)),
          scheduleBackground: BackgroundTasks.scheduleAssistant)
      .start()
      .catchError((Object e) => debugPrint('Помічник: $e')));
  // відгук: відповіді розробника (значок на поштоматі, сповіщення)
  unawaited(FeedbackChat(repo).start().then((_) async {
    if (await FeedbackChat.current?.hasThread() ?? false) {
      await BackgroundTasks.registerFeedback();
    }
  }).catchError((Object e) => debugPrint('Відгук: $e')));
  // вхід на сервер (збережений або тихо через Google); без мережі - пізніше
  unawaited(Server.start(repo, auth).catchError((Object _) {}));
  // нагадування про обхід; збій не повинен заважати запуску
  unawaited(ReminderService.instance.start(repo).catchError((Object _) {}));
  // позначки уроку «Базові поняття» для тих, хто пройшов його до відсотків
  await migrateBasicsMarks(repo).catchError((Object e) => debugPrint('Навчання: $e'));
  runApp(ApiaryApp(repo: repo, auth: auth, sync: sync));
  unawaited(_startJobs(repo));
}

/// Після запуску, фоном (не заважаючи інтерфейсу): резервна копія, якщо
/// пора (і далі щогодини перевірка); фонові завдання Android; один раз після
/// оновлення - старі фото складу у новий формат і прибирання непотрібних
/// файлів (крім тих, на які посилаються резервні копії).
Future<void> _startJobs(Repository repo) async {
  try {
    final backups = await BackupService.of(repo);
    final jobs = ForegroundJobs(backups);
    await jobs.tick(); // копія - раніше за перетискання фото
    jobs.start();
    unawaited(BackgroundTasks.register().then((_) => _migrateSyncPeriod(repo)).catchError((Object e) {
      debugPrint('Фонові завдання: $e');
    }));
    await StockPhotos.upgradeOld(repo);
    await StockPhotos.sweepOrphans(repo, alsoKeep: await backups.photoRefs());
  } catch (e) {
    debugPrint('Службові завдання: $e');
  }
}

/// Раз після оновлення: фонова синхронізація була раз на 15 хв, а тепер раз
/// на годину; уже записане завдання система сама не змінює.
Future<void> _migrateSyncPeriod(Repository repo) async {
  const key = 'sync_period_hourly';
  if (await repo.getMeta(key) != null) return;
  final mobile = await repo.getMeta(SyncService.mobileKey) != '0';
  await BackgroundTasks.registerSync(mobile: mobile);
  await repo.setMeta(key, '1');
}

/// Чи можна одразу на головний екран: увійшли, обрали «без входу», або вхід
/// у цій збірці не налаштовано.
bool canUseApp(AuthService auth) => auth.user != null || auth.guest || !auth.configured;

class ApiaryApp extends StatefulWidget {
  /// Слухати запрошувальні посилання (плагін системи; тести вимикають).
  static bool listenLinks = true;

  final Repository repo;
  final AuthService auth;
  final SyncService? sync;
  const ApiaryApp({super.key, required this.repo, required this.auth, this.sync});

  @override
  State<ApiaryApp> createState() => _ApiaryAppState();
}

class _ApiaryAppState extends State<ApiaryApp> {
  final _nav = GlobalKey<NavigatorState>();
  final _reminders = ReminderService.instance.openHiveRequest;
  StreamSubscription<Uri>? _links;

  /// У якій частині (Обходи, Склад, Фінанси) людина зараз.
  final _parts = PartObserver();

  @override
  void initState() {
    super.initState();
    _reminders.addListener(_openFromReminder);
    ReminderService.instance.openFeedbackRequest.addListener(_openFeedbackFromNotification);
    ReminderService.instance.openNotifySettingsRequest.addListener(_openNotifyFromNotification);
    // застосунок могли запустити натисканням на нагадування
    WidgetsBinding.instance.addPostFrameCallback((_) => _openFromReminder());
    _listenLinks();
    L10n.language.addListener(_rebuildAll);
  }

  /// Змінили мову: перебудувати всі відкриті екрани (і const-віджети, що
  /// читають [tr]), не закриваючи їх.
  void _rebuildAll() {
    void mark(Element e) {
      e.markNeedsBuild();
      e.visitChildren(mark);
    }

    (context as Element).visitChildren(mark);
    // мова системних текстів Flutter (вибір часу, меню вставки, підказки)
    if (mounted) setState(() {});
  }

  /// Натиснули «Графік дійшов до кінця» - відкрити налаштування сповіщень.
  void _openNotifyFromNotification() {
    final r = ReminderService.instance.openNotifySettingsRequest;
    if (!r.value) return;
    final nav = _nav.currentState;
    if (nav == null || !canUseApp(widget.auth)) return;
    r.value = false;
    nav.push(MaterialPageRoute<void>(builder: (_) => NotifySettingsScreen(repo: widget.repo)));
  }

  /// Натиснули «Розробник відповів» - відкрити розмову.
  void _openFeedbackFromNotification() {
    final r = ReminderService.instance.openFeedbackRequest;
    if (!r.value) return;
    final nav = _nav.currentState;
    if (nav == null || !canUseApp(widget.auth)) return;
    r.value = false;
    unawaited(openFeedback(nav));
  }

  /// Запрошувальні посилання (vulyk://join?t=...): і коли застосунок
  /// запустили ними, і коли він уже був відкритий. Без плагіна (тести,
  /// інші платформи) - тихо без посилань.
  void _listenLinks() {
    if (!ApiaryApp.listenLinks) return;
    try {
      final links = AppLinks();
      links.getInitialLink().then(_onLink).catchError((Object _) {});
      _links = links.uriLinkStream.listen(_onLink, onError: (Object _) {});
    } catch (e) {
      debugPrint('Посилання: $e');
    }
  }

  void _onLink(Uri? uri) {
    if (RoundWidgetText.isRound(uri)) return _openRoundFromWidget();
    final t = uri == null ? null : InviteLink.tokenFrom(uri);
    if (t != null) InviteLink.pending.value = t;
  }

  /// Віджет «Почати обхід»: одразу камера (застосунок щойно запустили - після першого кадру).
  void _openRoundFromWidget() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final nav = _nav.currentState;
      if (nav == null || !mounted || !canUseApp(widget.auth)) return;
      unawaited(AppDrawer.startRound(nav, widget.repo));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _reminders.removeListener(_openFromReminder);
    L10n.language.removeListener(_rebuildAll);
    unawaited(_links?.cancel());
    widget.sync?.stop();
    super.dispose();
  }

  /// Натиснули на нагадування «Ти давно не заглядав у вулик N»: відкрити
  /// карту його пасіки (лише якщо вже увійшли).
  Future<void> _openFromReminder() async {
    final id = _reminders.value;
    if (id == null) return;
    final nav = _nav.currentState;
    if (nav == null) return; // ще не побудовано — спрацює після першого кадру
    _reminders.value = null;
    if (!canUseApp(widget.auth)) return;
    final el = await widget.repo.getElement(id);
    final apiaryId = el?.apiaryId;
    if (el == null || el.deleted || apiaryId == null) return;
    final apiary = await widget.repo.getApiary(apiaryId);
    if (apiary == null || apiary.deleted || !nav.mounted) return;
    // нагадування про обхід: карта з червоними вуликами, огляд - сканом
    // наліпки на вулику
    AppDrawer.openRound(nav, widget.repo, apiary);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _nav,
      title: 'Vulyk',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      // системні тексти Flutter (вибір часу, «Вставити», підказки кнопок) -
      // мовою застосунку, а не англійською
      locale: Locale(L10n.language.value),
      supportedLocales: const [Locale('uk'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // голосовий ввід (Vosk) над клавіатурою для всіх текстових полів
      // розмір шрифту з налаштувань - для всіх екранів
      navigatorObservers: [AssistantContext.observer, _parts],
      builder: (context, child) => AppTextScale.apply(VoiceInputHost(
          child: AssistantHost(
              repo: widget.repo, navigator: _nav, child: child ?? const SizedBox()))),
      // вхід обов'язковий: хто вже увійшов — одразу на головний екран
      // (поки вхід у збірці не налаштовано — одразу головний екран)
      home: !canUseApp(widget.auth)
          ? SplashScreen(repo: widget.repo, auth: widget.auth)
          : HomeScreen(repo: widget.repo, auth: widget.auth),
    );
  }
}

/// Екран "не вдалося відкрити дані" — замість порожнього вікна.
class StartupErrorApp extends StatefulWidget {
  final Object error;
  final Future<void> Function() onRetry;
  const StartupErrorApp({super.key, required this.error, required this.onRetry});

  @override
  State<StartupErrorApp> createState() => _StartupErrorAppState();
}

class _StartupErrorAppState extends State<StartupErrorApp> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    // базу збережено новішою версією: повтор не допоможе - треба оновитись
    final tooNew = widget.error is DatabaseTooNewException;
    return MaterialApp(
      title: 'Vulyk',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: (context, child) => AppTextScale.apply(child!), // шрифт телефона не діє й тут
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(tr.startupErrorTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: AppColors.text, fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Text(
                  tooNew ? '${widget.error}' : tr.startupErrorHint,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 14),
                ),
                if (!tooNew) ...[
                  const SizedBox(height: 12),
                  SelectableText('${widget.error}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                  const SizedBox(height: 20),
                  PillButton(
                    text: _busy ? tr.startupOpening : tr.retry,
                    bg: AppColors.accent,
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            await widget.onRetry();
                            if (mounted) setState(() => _busy = false);
                          },
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
