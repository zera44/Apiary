import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../assistant/assistant_chat_screen.dart';
import '../assistant/assistant_queue.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../logic/visit_reminders.dart';
import '../l10n/l10n.dart';
import '../services/app_config.dart';
import '../services/auth.dart';
import '../services/invite_link.dart';
import '../services/reminders.dart';
import '../services/server.dart';
import '../logic/modules.dart';
import '../ui/first_login_dialog.dart';
import '../services/sharing.dart';
import '../ui/app_drawer.dart';
import '../ui/app_logo.dart';
import '../ui/common.dart';
import '../ui/icons.dart';
import '../services/feedback_chat.dart';
import '../ui/hive_postbox.dart';
import '../ui/invitations_sheet.dart';
import '../ui/start_screen.dart';
import '../ui/theme.dart';
import '../ui/whole_words.dart';
import 'apiary_list_screen.dart';
import 'feedback_chat_screen.dart';
import 'map_screen.dart';
import 'settings_screen.dart';
import 'splash_screen.dart';
import 'telegram_login_screen.dart';
import '../logic/app_part.dart';
import '../ui/part_bar.dart';
import '../ui/pill_choice.dart';
import '../ui/qr_actions.dart';
import '../ui/scan_hive_button.dart';
import '../ui/text_scale.dart';
import '../tutorial/auto_lessons.dart';
import '../ui/app_intro.dart';
import 'tutorial_screen.dart';
import 'whats_new_screen.dart';
import '../ui/keyboard_dialog.dart';

/// Головний екран (після «Почати» на заставці): назва застосунку й кнопки
/// «Почати» (мої пасіки), «Сканувати QR-код» (відкрити вулик за наліпкою),
/// «Фінанси», «Пройти навчання», «Зворотний зв'язок». Хто увійшов і «Вийти» -
/// у Налаштуваннях → «Головне» → «Акаунт»; тут лише лист «Вхід виконано».
/// «Почати»: остання відкрита (або єдина) пасіка — одразу її карта («назад» —
/// на головний екран; список пасік — через меню ☰); інакше — список.
Future<void> openStart(NavigatorState nav, Repository repo, {bool instant = false}) async {
  // перший «Почати» на щойно встановленому застосунку: пасічник пропонує вибір
  // (синя - навчання, червона - без нього); показується один раз
  if (await introPending(repo)) {
    if (!nav.mounted) return;
    // знайомство показується один раз (після встановлення чи скидання навчання):
    // позначка - одразу на старті; вийшли посеред - уроки лишаються в «Навчанні».
    // Позначку повтору (intro_replay) знімає кінець уроку: за нею пасіка з уроку
    // вдруге не переноситься
    await repo.setMeta('intro_done', '1');
    // знайомство (після встановлення чи «Скинути навчання») ставить найбільший шрифт
    // насовсім: він лишається й після уроку, менший людина обирає сама в налаштуваннях
    await AppTextScale.set(repo, AppTextScale.levels.last);
    AppTextScale.startIntro();
    // спершу - що це за застосунок (один екран, «Далі»), потім вибір;
    // «назад» на виборі - знову екран про застосунок, а не вихід зі знайомства
    bool? learn;
    while (learn == null) {
      await showAppIntro(nav);
      if (!nav.mounted) return;
      // червона: урок одразу стає на місце сторінки вибору (без проміжних екранів)
      learn = await showPillChoice(nav,
          onLearn: (_) => TutorialScreen(realRepo: repo, autoStart: true));
      if (!nav.mounted) {
        AppTextScale.endIntro();
        return;
      }
    }
    // вибір пігулки запам'ятовується (синя - on, червона - off; див. migrateBasicsMarks)
    await setTutorialMode(repo, learn);
    if (!learn) {
      AppTextScale.endIntro();
      await repo.setMeta(kIntroReplayKey, null);
    }
    if (learn) return; // урок уже відкрито замість сторінки вибору
    final p = await AppParts.askFirst(nav, repo);
    if (!nav.mounted) return;
    if (p != null && p != AppPart.rounds) return AppParts.open(nav, repo, p, instant: true);
  }
  final a = await repo.startApiary();
  if (!nav.mounted) return;
  Widget page(BuildContext _) =>
      a == null ? ApiaryListScreen(repo: repo) : MapScreen(repo: repo, apiary: a);
  // меню лежало поверх цієї ж карти — «зникає» без переходу
  await nav.push(instant
      ? PageRouteBuilder<void>(
          pageBuilder: (c, _, __) => page(c),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero)
      : MaterialPageRoute(builder: page));
}

class HomeScreen extends StatefulWidget {
  final Repository repo;
  final AuthService auth;

  /// Показувати під меню останню карту (неклікабельну); тести вимикають.
  static bool mapBackdrop = true;

  /// Перший вхід: навчання починається одразу, без «Почати»; тести вимикають.
  static bool autoIntro = true;


  /// Щойно увійшли (пошта): у вулику-поштоматі - лист «Вхід виконано»,
  /// доки його не прочитають (дотик).
  static String? signedInMail;
  const HomeScreen({super.key, required this.repo, required this.auth});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Repository get repo => widget.repo;

  /// На головному картка «Не знаєш, з чого почати?» - головна кнопка в ній, а не «Почати».
  final _learnOffer = ValueNotifier(false);
  AuthService get auth => widget.auth;
  Apiary? _backdrop;

  /// Номер запиту фону: відповідь давнішого не перебиває новішу.
  int _backdropReq = 0;

  /// Номер оновлення фону: карта під меню перечитує вулики на місці.
  int _backdropGen = 0;

  /// Пасіці під меню пора огляд - «Сканувати» залита медом.
  bool _scanDue = false;


  /// Чи головний екран зараз нагорі (не під іншою сторінкою чи вікном).
  bool _onTop = true;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // застосунок знову відкрили (з фону, а не з нуля) - під меню остання пасіка
    _lifecycle = AppLifecycleListener(onRestart: () {
      if (_onTop) _loadBackdrop();
    });
    // дані змінились без переходу (відновили копію й «Скасувати») - фон теж
    repo.mapChanges.addListener(_onMapChanged);
    _loadBackdrop();
    // перший вхід: дані і тут, і на сервері - спитати
    Server.choice.addListener(_onFirstLogin);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onFirstLogin());
    // запрошувальне посилання: відкрили до входу, з месенджера або з фону
    InviteLink.pending.addListener(_joinPending);
    WidgetsBinding.instance.addPostFrameCallback((_) => _joinPending());
    // початковий екран з налаштувань - поверх головної («назад» - на неї)
    // (і лише тоді «Що нового» - інакше воно лягло б під неї)
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _openStartScreen();
      if (mounted) await WhatsNewScreen.maybeShow(context, repo);
    });
    // перший вхід: знайомство починається одразу
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoIntro());
  }

  /// Щойно встановлений застосунок (немає ні пройденого вступу, ні пасік):
  /// одразу пасічник із вибором і навчання - не чекаючи «Почати».
  Future<void> _autoIntro() async {
    if (!HomeScreen.autoIntro || IntroState.offered) return;
    IntroState.offered = true;
    if (!await introPending(repo) || !mounted) return;
    await openStart(Navigator.of(context), repo);
  }

  /// Налаштування → «Початковий екран»: один раз за запуск відкрити обраний
  /// екран. Не заважає першому входу, запрошенню й нагадуванню про вулик -
  /// тоді лишаємось на головній.
  Future<void> _openStartScreen() async {
    if (AppStartScreen.opened) return;
    AppStartScreen.opened = true;
    final s = await AppStartScreen.load(repo);
    if (!mounted ||
        Server.choice.value != null ||
        InviteLink.pending.value != null ||
        ReminderService.instance.openHiveRequest.value != null ||
        ReminderService.instance.openFeedbackRequest.value) {
      return;
    }
    final nav = Navigator.of(context);
    switch (s) {
      case StartScreen.home:
        // там, де були востаннє; ще не обирали - вибір (новачок спершу проходить знайомство)
        if (await introPending(repo) || !nav.mounted) return;
        final p = await AppParts.askFirst(nav, repo) ?? await AppParts.last(repo);
        if (!nav.mounted || p == null || p == AppPart.rounds || !AppParts.visible.contains(p)) return;
        AppParts.open(nav, repo, p, instant: true);
      case StartScreen.scanner:
        if (Modules.has(AppModule.qr)) unawaited(AppDrawer.openHiveByQr(nav, repo));
      case StartScreen.apiary:
        unawaited(openStart(nav, repo));
      case StartScreen.stock:
        if (Modules.has(AppModule.stock)) AppParts.open(nav, repo, AppPart.stock);
      case StartScreen.finances:
        if (Modules.has(AppModule.fin)) AppParts.open(nav, repo, AppPart.fin);
    }
  }

  bool _asking = false;
  bool _joining = false;

  /// Відкрили запрошувальне посилання: спитати й одразу додати помічником.
  /// Сервер ще підключається (щойно ввійшли) - трохи чекаємо.
  Future<void> _joinPending() async {
    if (_joining || !mounted || InviteLink.pending.value == null) return;
    _joining = true;
    try {
      for (var i = 0;
          i < 40 && mounted && (!SharingService.current.available || Server.choice.value != null);
          i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      final token = InviteLink.pending.value;
      if (!mounted || token == null) return;
      final messenger = ScaffoldMessenger.of(context);
      if (!SharingService.current.available) {
        InviteLink.pending.value = null;
        messenger.showSnackBar(SnackBar(content: SnackText(tr.joinUnavailable, kind: SnackKind.error)));
        return;
      }
      final ok = await showConfirm(context,
          title: tr.joinConfirmTitle,
          text: tr.joinConfirmText,
          confirmText: tr.joinConfirm,
          cancelText: tr.cancel,
          danger: false);
      InviteLink.pending.value = null;
      if (!ok || !mounted) return;
      final (outcome, joined) = await SharingService.current.join(token);
      messenger.showSnackBar(SnackBar(
        content: SnackText(switch (outcome) {
          JoinOutcome.joined => tr.joinDone(joined?.ownerEmail ?? '', joined?.apiaryNames ?? const []),
          JoinOutcome.invalid => tr.joinInvalid,
          JoinOutcome.own => tr.joinOwn,
          JoinOutcome.unavailable => tr.joinUnavailable,
        }),
        duration: const Duration(seconds: 8),
      ));
    } finally {
      _joining = false;
    }
  }

  Future<void> _onFirstLogin() async {
    final state = Server.choice.value;
    if (state == null || _asking || !mounted) return;
    _asking = true;
    try {
      // не вдалося (обірвався зв'язок) - знову вибір: інакше синхронізація
      // так і чекала б
      while (mounted && Server.choice.value != null) {
        final a = await showFirstLoginDialog(context, state);
        if (a == null || !mounted) return;
        if (a.signOut) {
          await Server.signOut(repo);
          await auth.signOut();
          if (!mounted) return;
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => SplashScreen(repo: repo, auth: auth)),
            (_) => false,
          );
          return;
        }
        final messenger = ScaffoldMessenger.of(context);
        try {
          await Server.choose(repo, a.choice!);
          messenger.showSnackBar(SnackBar(content: SnackText(tr.firstLoginDone, kind: SnackKind.done)));
          return;
        } catch (e) {
          messenger.showSnackBar(SnackBar(content: SnackText(tr.firstLoginFailed('$e'), kind: SnackKind.error)));
        }
      }
    } finally {
      _asking = false;
    }
  }

  void _onMapChanged() {
    if (_onTop) _loadBackdrop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // повернулись на головний (з карти, списку пасік, налаштувань…) - остання
    // відкрита пасіка могла змінитись
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop && !_onTop) _loadBackdrop();
    _onTop = onTop;
  }

  @override
  void dispose() {
    Server.choice.removeListener(_onFirstLogin);
    InviteLink.pending.removeListener(_joinPending);
    repo.mapChanges.removeListener(_onMapChanged);
    _lifecycle.dispose();
    _learnOffer.dispose();
    super.dispose();
  }

  Future<void> _loadBackdrop() async {
    if (!HomeScreen.mapBackdrop) return;
    final req = ++_backdropReq;
    final a = await repo.startApiary();
    // «Сканувати» залита медом, як на карті цієї пасіки, коли є кому пора огляд
    final now = DateTime.now();
    final due = a != null &&
        (await repo.visitTargets()).any((t) => t.apiaryId == a.id && dueReminder(t, now: now) != null);
    if (!mounted || req != _backdropReq) return;
    setState(() {
      _backdrop = a;
      _backdropGen++;
      _scanDue = due;
    });
  }

  /// Плитка «QR-коди»: ті самі дії, що в меню під «QR-кодом».
  Future<void> _qrMenu(BuildContext context) async {
    final actions = qrActions(context, repo);
    final pick = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.popupBg,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (i, a) in actions.indexed)
              ListTile(
                key: ValueKey('home-qr-$i'),
                leading: Icon(a.icon, color: AppColors.create, size: 26),
                title: Text(a.label, style: TextStyle(color: AppColors.text, fontSize: 16)),
                onTap: () => Navigator.pop(ctx, i),
              ),
          ]),
        ),
      ),
    );
    if (pick != null && mounted) actions[pick].onTap();
  }

  /// Гість входить пізніше: дані на пристрої лишаються, на головному
  /// екрані - лист «Вхід виконано».
  Future<void> _signIn(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await auth.signIn();
      HomeScreen.signedInMail = auth.user?.email;
      unawaited(Server.connect(repo, auth)); // і на сервер - одразу
      if (!context.mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => HomeScreen(repo: repo, auth: auth),
      ));
    } on SignInCancelled {
      // передумали
    } on StateError catch (e) {
      messenger.showSnackBar(SnackBar(content: SnackText(e.message, kind: SnackKind.error)));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: SnackText(tr.signInFailed, kind: SnackKind.error)));
    }
  }

  Future<void> _signInTelegram(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      if (!await signInWithTelegram(context, repo, auth)) return;
      HomeScreen.signedInMail = null;
      nav.pushReplacement(MaterialPageRoute(builder: (_) => HomeScreen(repo: repo, auth: auth)));
    } on StateError catch (e) {
      messenger.showSnackBar(SnackBar(content: SnackText(e.message, kind: SnackKind.error)));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: SnackText(tr.tgFailed, kind: SnackKind.error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final nav = Navigator.of(context);
    void push(Widget w) => nav.push(MaterialPageRoute(builder: (_) => w));
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height && size.height < 600;
    // великий шрифт (від 1.3) у портреті: без прокрутки - логотип, «Vulyk» і
    // «Сканувати» в одному рядку, без пасічника, поштомат на низу панелі,
    // плитки нижчі (значок поруч із назвою)
    final compact = !landscape && MediaQuery.textScalerOf(context).scale(10) / 10 >= 1.3;
    // ландшафт: лого маленьке, порадник - нижча бульбашка
    final logo = Column(mainAxisSize: MainAxisSize.min, children: [
      // логотип - теж «Що нового»: на дотик трохи пульсує й відкриває
      _PulseTap(
        key: const ValueKey('logo-whats-new'),
        label: tr.whatsNew,
        onTap: () => WhatsNewScreen.open(nav),
        child: AppLogo(size: landscape ? 64 : 104),
      ),
      SizedBox(height: landscape ? 4 : 10),
      Text('Vulyk',
          style: TextStyle(
              color: AppColors.text, fontSize: landscape ? 22 : 28, fontWeight: FontWeight.w800)),
    ]);
    final start = ValueListenableBuilder<bool>(
      valueListenable: _learnOffer,
      builder: (context, offer, _) => PillButton(
        text: tr.startRound,
        bg: offer ? AppColors.neutralBtn : AppColors.accent,
        fg: offer ? AppColors.text : Colors.white,
        width: double.infinity,
        height: landscape ? 48 : 56,
        radius: 18,
        fontSize: 18,
        onPressed: () => openStart(nav, repo, instant: _backdrop != null),
      ),
    );
    final tiles = ValueListenableBuilder<Set<AppModule>>(
      valueListenable: Modules.notifier,
      builder: (context, mods, _) => _TileRows(compact: compact, tiles: [
      // лише «Обходи»: склад і фінанси - окремі частини (перемикач унизу)
      _Tile(
          row: compact,
          icon: AppIcon('apiaries', size: 28, color: AppColors.text),
          label: tr.myApiaries,
          onTap: () => push(ApiaryListScreen(repo: repo))),
      if (mods.contains(AppModule.qr))
      _Tile(
          row: compact,
          icon: AppIcon('qr', size: 28, color: AppColors.text),
          label: tr.qrTile,
          onTap: () => _qrMenu(context)),
      if (mods.contains(AppModule.ai))
      _Tile(
          row: compact,
          icon: Icon(TablerIcons.robot, size: 30, color: AppColors.text),
          label: tr.aiAssistant,
          onTap: () => unawaited(AssistantChatScreen.open(nav, repo))),
      _Tile(
          row: compact,
          icon: Icon(TablerIcons.school, size: 30, color: AppColors.text),
          label: tr.tutorial,
          onTap: () => push(TutorialScreen(realRepo: repo))),
      // парне число плиток; відгук завжди є в меню
      if (mods.contains(AppModule.qr) != mods.contains(AppModule.ai))
      _Tile(
          row: compact,
          icon: AppIcon('feedback', size: 28, color: AppColors.text),
          label: tr.feedbackShort,
          onTap: () => openFeedback(nav)),
    ]));
    // хто увійшов, «Вийти» і стан синхронізації - у Налаштуваннях → «Головне»
    final guest = <Widget>[
      if (auth.user == null && auth.configured) ...[
        // гість: увійти пізніше, щоб синхронізувати (дані лишаються)
        const SizedBox(height: 14),
        Text(tr.dataOnlyHere,
            style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
        TextButton(
          onPressed: () => _signIn(context),
          child: Text(tr.signInForSync,
              style: TextStyle(color: AppColors.create, fontWeight: FontWeight.w600)),
        ),
        if (AppConfig.current.syncConfigured)
          TextButton(
            onPressed: () => _signInTelegram(context),
            child: Text(tr.signInTelegram,
                style: TextStyle(color: AppColors.create, fontWeight: FontWeight.w600)),
          ),
      ],
    ];
    // панель у стилі вулика: медова рамка, пасічник-порадник, «Почати»
    // (і в портреті - піктограми решти розділів)
    Widget hivePanel(List<Widget> children) => Container(
          padding: EdgeInsets.fromLTRB(14, 0, 14, landscape ? 12 : 16),
          decoration: BoxDecoration(
            color: AppColors.popupBg,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.hive, width: 2.5),
          ),
          child: Column(children: children),
        );
    final panel = Column(mainAxisSize: MainAxisSize.min, children: [
      if (compact)
        // без пасічника й поштомата (пошта - у пораді); плитки нижчі
        hivePanel([
          HomeBanner(text: _greeting(), onSettings: () => SettingsScreen.open(nav, repo)),
          const SizedBox(height: 10),
          _Advisor(repo: repo, offer: _learnOffer, bare: true),
          const SizedBox(height: 12),
          start,
          const SizedBox(height: 12),
          tiles,
        ])
      else
      hivePanel([
        HomeBanner(
            text: _greeting(), onSettings: () => SettingsScreen.open(nav, repo)),
        const SizedBox(height: 10),
        _Advisor(repo: repo, offer: _learnOffer),
        const SizedBox(height: 14),
        start,
        const SizedBox(height: 14),
        tiles,
      ]),
      ...guest,
    ]);
    // ландшафт (телефон боком): ліворуч лого й розділи, праворуч порадник і
    // «Почати» - усе видно без прокрутки навіть при великому шрифті
    final wide = Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        logo,
        const SizedBox(height: 12),
        tiles,
        ...guest,
      ])),
      const SizedBox(width: 20),
      Expanded(
          child: hivePanel([
        HomeBanner(
            text: _greeting(), onSettings: () => SettingsScreen.open(nav, repo)),
        const SizedBox(height: 6),
        _Advisor(repo: repo, offer: _learnOffer, compact: true),
        const SizedBox(height: 8),
        start,
      ])),
    ]);
    return Scaffold(
      bottomNavigationBar: PartBar(repo: repo, part: AppPart.rounds),
      body: SafeArea(
        // на весь екран: усі шари - Positioned (інакше Stack стискається до нуля)
        child: Stack(fit: StackFit.expand, children: [
          if (_backdrop == null)
            const Positioned.fill(child: _HoneycombBackdrop())
          else ...[
            // остання карта під меню: видно, але не реагує на дотики
            Positioned.fill(
                child: IgnorePointer(
                    child: MapScreen(
                        key: ValueKey('backdrop-${_backdrop!.id}'),
                        repo: repo,
                        apiary: _backdrop!,
                        backdrop: true,
                        refresh: _backdropGen))),
            Positioned.fill(child: ColoredBox(color: Colors.black.withValues(alpha: 0.5))),
          ],
          // логотип і меню - поверх шапки пасіки під ними (нічого не ховається під неї)
          ValueListenableBuilder<bool>(
            // помічник з'являється згодом і зсуває рядок логотипа вниз - вміст їде разом із ним
            valueListenable: AssistantSlot.shown,
            builder: (context, asst, child) => Positioned.fill(
              // компактно: рядок логотипа й «Сканувати» - вгорі, вміст - під ним (і коли на малому
              // екрані прокручується: інакше «Vulyk» лягав би на вітання)
              top: compact ? ScanHiveButton.topFor(asst) + 52 + 14 : 0,
              child: child!,
            ),
            child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: landscape
                      // ландшафт (телефон боком): лого ліворуч, меню праворуч -
                      // «Почати» видно без прокрутки
                      ? ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900), child: wide)
                      : ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            if (!compact) ...[
                              logo,
                              const SizedBox(height: 16),
                            ],
                            panel,
                          ])),
                ),
              ),
          ),
          // компактно: логотип (як квадрат «Сканувати», 52) і «Vulyk» - на одній лінії з ним
          if (compact)
            ValueListenableBuilder<bool>(
              valueListenable: AssistantSlot.shown,
              builder: (context, asst, child) => Positioned(
                left: 14,
                top: ScanHiveButton.topFor(asst),
                child: child!,
              ),
              child: Row(key: const ValueKey('home-logo-row'), mainAxisSize: MainAxisSize.min, children: [
                _PulseTap(
                  key: const ValueKey('logo-whats-new'),
                  label: tr.whatsNew,
                  onTap: () => WhatsNewScreen.open(nav),
                  child: const AppLogo(size: 52),
                ),
                const SizedBox(width: 10),
                Text('Vulyk',
                    style: TextStyle(color: AppColors.text, fontSize: 28, fontWeight: FontWeight.w800, height: 1)),
              ]),
            ),
          // «Сканувати» - там само, що й на карті, до пікселя (кружечка QR ліворуч немає)
          if (Modules.has(AppModule.qr))
            ValueListenableBuilder<bool>(
              valueListenable: AssistantSlot.shown,
              builder: (context, asst, child) => Positioned(
                right: ScanHiveButton.right,
                top: ScanHiveButton.topFor(asst),
                child: child!,
              ),
              child: ScanHiveButton(due: _scanDue, onTap: () => AppDrawer.openHiveByQr(nav, repo)),
            ),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    );
  }

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 5) return tr.greetNight;
    if (h < 12) return tr.greetMorning;
    if (h < 18) return tr.greetDay;
    return tr.greetEvening;
  }
}

/// Стрічка-заголовок панелі (як табличка на вулику).
class HomeBanner extends StatelessWidget {
  final String text;
  final VoidCallback onSettings;
  const HomeBanner({super.key, required this.text, required this.onSettings});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        // шестірня 40 із зоною дотику 48 - тому відступ 1 (висота стрічки та сама)
        padding: const EdgeInsets.symmetric(vertical: 1, horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.hive,
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
        ),
        // вітання - по центру, шестірня налаштувань - праворуч. Не вміщується одним рядком -
        // два: «Доброго ранку,» і «пасічнику!» (а не три); тісно - по центру вільного місця
        // до шестірні, а не всієї стрічки
        child: LayoutBuilder(builder: (context, box) {
          const style = TextStyle(color: Color(0xFF3A2410), fontSize: 15, fontWeight: FontWeight.w800);
          final one = textWidthOf(context, text, style) <= box.maxWidth - 2 * 48;
          final lines = one ? text : text.replaceFirst(', ', ',\n');
          final w = lines.split('\n').map((l) => textWidthOf(context, l, style)).reduce(math.max);
          return Row(children: [
            SizedBox(width: box.maxWidth - 2 * 48 - w >= 16 ? 48 : 0),
            Expanded(child: Text(lines, textAlign: TextAlign.center, style: style)),
            GearButton(size: 40, bg: AppColors.darkBtn, onPressed: onSettings),
          ]);
        }),
      );
}

/// Піктограма розділу: значок і підпис, уся плитка натискається.
class _Tile extends StatelessWidget {
  final Widget icon;
  final String label;
  final VoidCallback onTap;

  /// Компактно (головний без прокрутки на великому шрифті): значок поруч із назвою.
  final bool row;
  const _Tile({required this.icon, required this.label, required this.onTap, this.row = false});
  static const labelStyle = TextStyle(fontSize: 12);

  /// Значок поруч із назвою вміщується в половину рядка (інакше - значок над назвою).
  bool _fitsRow(BuildContext context) {
    // значок 30, ободки плитки (1+1) й панелі (2+2)
    final half = (MediaQuery.sizeOf(context).width - 2 * 16 - 2 * 14 - 2 * 2 - 8) / 2 - 8;
    return 1 + 10 + 30 + 8 + textWidthOf(context, label, labelStyle) + 10 + 1 <= half;
  }

  @override
  Widget build(BuildContext context) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Material(
            color: AppColors.darkBtn,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: row && _fitsRow(context)
                  ? Container(
                      constraints: const BoxConstraints(minHeight: 54),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.hive.withValues(alpha: 0.35)),
                      ),
                      child: Row(children: [
                        IconTheme(data: IconThemeData(color: AppColors.text, size: 24), child: icon),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(label,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.fade,
                              style: labelStyle.copyWith(color: AppColors.text)),
                        ),
                      ]),
                    )
                  : Container(
                // не нижча за 78; більший шрифт - росте (сусідні плитки
                // вирівнює IntrinsicHeight)
                constraints: const BoxConstraints(minHeight: 78),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.hive.withValues(alpha: 0.35)),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconTheme(data: IconThemeData(color: AppColors.text), child: icon),
                  const SizedBox(height: 6),
                  // в один рядок; коли на великому шрифті не вміщується - плитки
                  // стають два в ряд (_TileRows), а не стискаються й не рвуть слово
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(label,
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.center,
                        style: labelStyle.copyWith(color: AppColors.text)),
                  ),
                ]),
              ),
            ),
          ),
        );
}

/// Плитки розділів: усі в один ряд; коли підпис якоїсь не вміщується в свою
/// частку (великий шрифт) - по дві в ряд. Висоту в ряду вирівнює IntrinsicHeight.
class _TileRows extends StatelessWidget {
  final List<_Tile> tiles;

  /// Компактно: по два в ряд, значок поруч із назвою.
  final bool compact;
  const _TileRows({required this.tiles, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final n = tiles.length;
      double need = 0;
      for (final t in tiles) {
        need = math.max(need, textWidthOf(context, t.label, _Tile.labelStyle) + 24);
      }
      final per = compact
          ? (n > 1 ? 2 : 1)
          : !box.maxWidth.isFinite || box.maxWidth / n >= need ? n : (n > 2 ? 2 : 1);
      final rows = <Widget>[];
      for (var r = 0; r < n; r += per) {
        if (r > 0) rows.add(const SizedBox(height: 8));
        rows.add(IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var c = r; c < r + per; c++) Expanded(child: c < n ? tiles[c] : const SizedBox()),
          ]),
        ));
      }
      return Column(mainAxisSize: MainAxisSize.min, children: rows);
    });
  }
}

/// Ледь помітні медові соти на тлі.
class _HoneycombBackdrop extends StatelessWidget {
  const _HoneycombBackdrop();
  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: CustomPaint(painter: _HoneycombPainter(AppColors.hive)));
}

class _HoneycombPainter extends CustomPainter {
  final Color color;
  _HoneycombPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    const r = 26.0;
    final w = r * 1.7320508; // √3·r — ширина шестикутника
    final paint = Paint()
      ..color = color.withValues(alpha: 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    var row = 0;
    for (var y = 0.0; y < size.height + r; y += r * 1.5, row++) {
      for (var x = (row.isOdd ? w / 2 : 0.0); x < size.width + w; x += w) {
        final path = Path();
        for (var k = 0; k < 6; k++) {
          final a = (60 * k - 30) * 3.1415926535 / 180;
          final p = Offset(x + r * math.cos(a), y + r * math.sin(a));
          k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(path..close(), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_HoneycombPainter old) => old.color != color;
}

/// Пасічник-порадник і вулик-поштомат: спершу важливе (прострочені огляди, що докупити) —
/// натискання веде туди; далі — поради. Натискання на пораду — наступна.
class _Advisor extends StatefulWidget {
  final Repository repo;

  /// Ландшафт: нижча бульбашка й менший пасічник (усе вміщається по висоті).
  final bool compact;

  /// Без пасічника й поштомата (головний без прокрутки на великому шрифті):
  /// лише порада на всю ширину, висота - за текстом.
  final bool bare;

  /// Чи показано картку «Не знаєш, з чого почати?» (вона тут, а «Почати» - у [HomeScreen]).
  final ValueNotifier<bool> offer;
  const _Advisor({required this.repo, required this.offer, this.compact = false, this.bare = false});
  @override
  State<_Advisor> createState() => _AdvisorState();
}

class _AdvisorState extends State<_Advisor> {

  List<({VisitTarget t, DateTime at})> _due = const [];
  List<String> _low = const [];
  int _i = 0;

  /// Хрестик на картці «Не знаєш, з чого почати?»; «Скинути навчання» повертає (ключ `hint:`).
  static const _offerKey = 'hint:learn_offer';

  /// «Базові поняття» не пройдено (навчання пропустили чи кинули) - пропонуємо, доки не
  /// пройдуть чи не закриють хрестиком.
  bool _learn = false;

  Future<void> _loadLearn() async {
    final real = widget.repo;
    final on = await real.getMeta('intro_done') != null &&
        await real.getMeta(lessonDoneKey('basics')) != '1' &&
        await real.getMeta(_offerKey) == null;
    if (!mounted) return;
    if (on != _learn) setState(() => _learn = on);
    _syncOffer();
  }

  /// Важливе (пора оглянути, запрошення…) - перше: картка чекає.
  bool get _showLearn => _learn && !widget.compact && _messages.first.action == null;

  void _syncOffer() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.offer.value = _showLearn;
      });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // повернулись на головний (з уроку теж) - перевірити ще раз
    if (ModalRoute.of(context)?.isCurrent ?? true) unawaited(_loadLearn());
  }

  void _openLearn() => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => TutorialScreen(realRepo: widget.repo, autoStart: true, askResume: true)));

  Future<void> _closeLearn() async {
    setState(() => _learn = false);
    _syncOffer();
    await widget.repo.setMeta(_offerKey, '1');
  }

  Widget _learnCard() => Container(
        key: const ValueKey('learn-offer'),
        width: double.infinity,
        margin: EdgeInsets.only(bottom: widget.bare ? 0 : 14),
        padding: const EdgeInsets.fromLTRB(10, 4, 4, 10),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.create, width: 1.5),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ExcludeSemantics(
                  child: Image.asset('assets/guide/beekeeper_professor.webp',
                      width: 62, filterQuality: FilterQuality.medium)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(tr.learnOffer, style: TextStyle(color: AppColors.text, fontSize: 14, height: 1.3)),
              ),
            ),
            IconButton(
              key: const ValueKey('learn-offer-close'),
              tooltip: tr.close,
              onPressed: _closeLearn,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: Icon(TablerIcons.x, size: 22, color: AppColors.textMuted),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 8, right: 6),
            child: PillButton(
              key: const ValueKey('learn-offer-show'),
              text: tr.learnOfferShow,
              bg: AppColors.accent,
              width: double.infinity,
              onPressed: _openLearn,
            ),
          ),
        ]),
      );

  /// Вхідні запрошення помічником (чекають відповіді).
  int get _invites => SharingService.current.pending.value;

  /// Нові відповіді розробника на відгук, яких ще не бачили.
  int get _feedback => FeedbackChat.current?.unread.value ?? 0;

  void _openFeedbackChat() => openFeedback(Navigator.of(context));

  /// Нові відповіді й картки пасічника-помічника, яких ще не бачили.
  int get _assistant => AssistantQueue.current?.unread.value ?? 0;

  void _openAssistant() => AssistantChatScreen.open(Navigator.of(context), widget.repo);

  @override
  void initState() {
    super.initState();
    widget.repo.remindersChanged.addListener(_load);
    widget.repo.mapChanges.addListener(_load);
    widget.repo.stockChanges.addListener(_load);
    SharingService.current.pending.addListener(_onInvites);
    AssistantQueue.current?.unread.addListener(_onInvites);
    FeedbackChat.current?.unread.addListener(_onInvites);
    _load();
    // запрошення - із сервера (без зв'язку - з копії на телефоні)
    SharingService.current.incoming().ignore();
  }

  @override
  void dispose() {
    widget.repo.remindersChanged.removeListener(_load);
    widget.repo.mapChanges.removeListener(_load);
    widget.repo.stockChanges.removeListener(_load);
    SharingService.current.pending.removeListener(_onInvites);
    AssistantQueue.current?.unread.removeListener(_onInvites);
    FeedbackChat.current?.unread.removeListener(_onInvites);
    super.dispose();
  }

  void _onInvites() {
    if (mounted) setState(() => _i = 0); // нове запрошення - одразу на видноті
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final due = [
      for (final t in await widget.repo.visitTargets())
        if (dueReminder(t, now: now) case final d?) (t: t, at: d.when)
    ]..sort((a, b) => a.at.compareTo(b.at));
    final low = [for (final it in await widget.repo.listStockItems()) if (it.low) it.name];
    if (mounted) {
      setState(() {
        _due = due;
        _low = low;
      });
    }
  }

  /// Лист «Вхід виконано» прочитано - далі звичайні повідомлення.
  void _readSignedIn() => setState(() {
        HomeScreen.signedInMail = null;
        _i = 0;
      });

  /// «Сьогодні оглянути»: карта пасіки з червоними вуликами (огляд - сканом
  /// наліпки на вулику). Прострочені на кількох пасіках - спершу список.
  Future<void> _showDueList() async {
    final apiaries = {for (final d in _due) d.t.apiaryName};
    if (apiaries.length == 1) return _openRound(_due.first.t);
    final pick = await showAppDialog<VisitTarget?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr.dueToday),
        content: SizedBox(
          width: 320,
          child: ListView(shrinkWrap: true, children: [
            for (final d in _due)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(d.t.name, style: TextStyle(color: AppColors.text)),
                subtitle: Text(d.t.apiaryName.isEmpty ? tr.myApiary : d.t.apiaryName,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                trailing: Icon(TablerIcons.chevron_right, color: AppColors.textMuted),
                onTap: () => Navigator.pop(ctx, d.t),
              ),
          ]),
        ),
        actions: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            PillButton(
                text: tr.showOnMap,
                bg: AppColors.accent,
                width: double.infinity,
                onPressed: () => Navigator.pop(ctx, _due.first.t)),
            const SizedBox(height: 8),
            PillButton(
                text: tr.close,
                bg: AppColors.neutralBtn,
                fg: AppColors.text,
                width: double.infinity,
                onPressed: () => Navigator.pop(ctx)),
          ]),
        ],
      ),
    );
    if (pick != null) await _openRound(pick);
  }

  /// Карта пасіки вулика [t] (обхід).
  Future<void> _openRound(VisitTarget t) async {
    final nav = Navigator.of(context);
    final el = await widget.repo.getElement(t.elementId);
    final aid = el?.apiaryId;
    if (el == null || aid == null) return;
    final a = await widget.repo.getApiary(aid);
    if (a == null || !nav.mounted) return;
    AppDrawer.openRound(nav, widget.repo, a);
  }

  /// Повідомлення по черзі: спершу важливе (з дією) — це «пошта» у
  /// вулику-поштоматі, далі поради пасічника.
  List<({String text, VoidCallback? action})> get _messages => [
        if (_feedback > 0)
          (text: tr.feedbackReplied, action: _openFeedbackChat),
        if (_assistant > 0 && Modules.has(AppModule.ai))
          (text: tr.assistantMail(_assistant), action: _openAssistant),
        if (HomeScreen.signedInMail case final email?)
          (text: tr.accountSignedInMail(email), action: _readSignedIn),
        if (_invites > 0) (text: tr.invitesMail(_invites), action: () => showInvitations(context)),
        if (_due.isNotEmpty) (text: tr.dueTodayCount(_due.length), action: _showDueList),
        if (_low.isNotEmpty && Modules.has(AppModule.stock))
          (
            text: tr.timeToBuy(_low.join(', ')),
            action: () => AppParts.open(Navigator.of(context), widget.repo, AppPart.stock),
          ),
        // телефон боком: на картку місця немає - рядком
        if (_learn && widget.compact) (text: tr.learnOffer, action: _openLearn),
        for (final t in tr.homeTips) (text: t, action: null),
      ];

  // на вулику-поштоматі: запрошення + скільки вуликів прострочено + позицій,
  // що кінчаються
  int get _mail =>
      (HomeScreen.signedInMail == null ? 0 : 1) +
      _invites +
      _assistant +
      _feedback +
      _due.length +
      _low.length;

  void _postboxTap() {
    final list = _messages;
    final action = list[_i % list.length].action;
    if (action != null) {
      action();
    } else {
      setState(() => _i = _mail > 0 ? 0 : _i + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    _syncOffer();
    if (_showLearn) return _learnCard();
    final list = _messages;
    final m = list[_i % list.length];
    final action = m.action;
    final bare = widget.bare;
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      // пасічника біля поради немає: смуга повідомлень - на всю ширину
      Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: action ?? () => setState(() => _i++),
          child: Container(
            margin: EdgeInsets.only(bottom: bare ? 0 : 14),
            // висота за текстом, у межах: найдовші поради (до шести рядків)
            // вміщаються повністю, а коротке «Сьогодні оглянути: 15» не лишає
            // великої порожньої хмарки; більший шрифт - і межі вищі
            constraints: BoxConstraints(
              minHeight: bare ? 0 : (widget.compact ? 72 : 96) * MediaQuery.textScalerOf(context).scale(1),
              maxHeight: (widget.compact ? 96 : 150) * MediaQuery.textScalerOf(context).scale(1),
            ),
            padding: const EdgeInsets.fromLTRB(12, 9, 10, 7),
            decoration: BoxDecoration(
              color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: action != null ? AppColors.danger : AppColors.create, width: 1.5),
            ),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Flexible(
                  child: Align(
                alignment: Alignment.topLeft,
                heightFactor: 1,
                child: Text.rich(
                  // **слово** — медовим напівжирним
                  TextSpan(children: [
                    for (final (i, part) in m.text.split('**').indexed)
                      i.isOdd
                          ? TextSpan(
                              text: part,
                              style: TextStyle(
                                  color: AppColors.create, fontWeight: FontWeight.w600))
                          : TextSpan(text: part),
                  ]),
                  maxLines: 7,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: AppColors.text,
                      fontSize: action != null ? 15 : 13,
                      height: 1.3,
                      fontWeight: action != null ? FontWeight.w700 : FontWeight.w400)),
              )),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(
                  child: Text(action != null ? tr.tapToGo : tr.tapNext,
                      style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                ),
                // наступне повідомлення, навіть коли це — з дією
                if (action != null)
                  InkWell(
                    onTap: () => setState(() => _i++),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(TablerIcons.chevron_right, size: 20, color: AppColors.textMuted),
                    ),
                  ),
              ]),
            ]),
          ),
        ),
      ),
      if (!bare) ...[
      const SizedBox(width: 4),
      // вулик-поштомат: значок — скільки важливих повідомлень; натиснули —
      // пасічник показує першу «пошту» («пошта» - одразу дія)
      Tooltip(
        message: tr.mail,
        child: HivePostbox(count: _mail, height: 104, onTap: _postboxTap),
      ),
      ],
    ]);
  }
}

/// Дотик: [child] коротко стискається й пружно повертається (пульс), потім
/// [onTap]. Повторні дотики під час пульсу ігноруються (не відкриє двічі).
class _PulseTap extends StatefulWidget {
  const _PulseTap({super.key, required this.child, required this.onTap, required this.label});
  final Widget child;
  final VoidCallback onTap;
  final String label;

  @override
  State<_PulseTap> createState() => _PulseTapState();
}

class _PulseTapState extends State<_PulseTap> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.88).chain(CurveTween(curve: Curves.easeOut)), weight: 35),
    TweenSequenceItem(
        tween: Tween(begin: 0.88, end: 1.06).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
    TweenSequenceItem(
        tween: Tween(begin: 1.06, end: 1.0).chain(CurveTween(curve: Curves.easeIn)), weight: 25),
  ]).animate(_c);

  Future<void> _tap() async {
    if (_c.isAnimating) return;
    await _c.forward(from: 0).orCancel.catchError((_) {});
    if (mounted) widget.onTap();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _tap,
          child: ScaleTransition(scale: _scale, child: widget.child),
        ),
      );
}
