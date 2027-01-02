import 'dart:async';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/app_part.dart';
import '../logic/news.dart';
import '../services/auth.dart';
import '../services/invite_link.dart';
import '../services/reminders.dart';
import '../services/server.dart';
import '../services/sharing.dart';
import '../tutorial/auto_lessons.dart';
import '../ui/app_intro.dart';
import '../ui/common.dart';
import '../ui/first_login_dialog.dart';
import '../ui/part_bar.dart';
import '../ui/pill_choice.dart';
import '../ui/text_scale.dart';
import 'apiary_list_screen.dart';
import 'map_screen.dart';
import 'splash_screen.dart';
import 'tutorial_screen.dart';
import 'whats_new_screen.dart';

/// Перший вхід (після встановлення чи «Скинути навчання»): знайомство, вибір «з навчанням / без», а без
/// навчання - «Що робимо сьогодні?». Показується один раз.
Future<void> startIntro(NavigatorState nav, Repository repo) async {
  // знайомство показується один раз: позначка - одразу на старті; вийшли посеред - уроки лишаються в
  // «Навчанні». Позначку повтору (intro_replay) знімає кінець уроку: за нею пасіка з уроку вдруге не
  // переноситься
  await repo.setMeta('intro_done', '1');
  await AppTextScale.set(repo, AppTextScale.levels.last);
  AppTextScale.startIntro();
  // спершу - що це за застосунок (один екран, «Далі»), потім вибір;
  // «назад» на виборі - знову екран про застосунок, а не вихід зі знайомства
  bool? learn;
  var asked = false;
  while (learn == null) {
    if (!nav.mounted) return;
    await showAppIntro(nav);
    if (!nav.mounted) return;
    if (!asked) await askVoiceIntro(nav); // «назад» з вибору вдруге про голос не питає
    asked = true;
    if (!nav.mounted) return;
    // урок одразу стає на місце сторінки вибору (без проміжних екранів)
    learn = await showPillChoice(nav, onLearn: (_) => TutorialScreen(realRepo: repo, autoStart: true));
    if (!nav.mounted) {
      AppTextScale.endIntro();
      return;
    }
  }
  // вибір пігулки запам'ятовується (синя - on, червона - off; див. migrateBasicsMarks)
  await setTutorialMode(repo, learn);
  if (learn) return; // урок уже відкрито замість сторінки вибору
  AppTextScale.endIntro();
  await repo.setMeta(kIntroReplayKey, null);
  final p = await AppParts.askFirst(nav, repo);
  if (nav.mounted && p != null && p != AppPart.rounds) AppParts.open(nav, repo, p, instant: true);
}

/// Корінь застосунку - частина «Обходи». Окремого головного екрана немає: одна пасіка - одразу її карта,
/// кілька (чи жодної) - «Мої пасіки». Тут же - усе, що робиться раз на запуск: знайомство, остання частина,
/// запрошення за посиланням, перший вхід на сервер, «Що нового».
class HomeScreen extends StatefulWidget {
  final Repository repo;
  final AuthService auth;

  /// Перший вхід: знайомство починається саме; тести вимикають.
  static bool autoIntro = true;

  /// Остання частина за цей запуск уже відкривалась.
  static bool partOpened = false;

  /// Щойно увійшли (пошта): один раз сказати «Вхід виконано».
  static String? signedInMail;
  const HomeScreen({super.key, required this.repo, required this.auth});

  static _HomeScreenState? _live;

  /// Пасік стало більше чи менше: корінь - карта (пасіка одна) чи список - знову за їх кількістю.
  static Future<void> sync() async => _live?._load(force: true);

  static bool get live => _live != null;

  static bool onTopMapOf(String apiaryId) => showsMapOf(apiaryId) && _live!._onTop;

  /// Корінь зараз - карта саме цієї пасіки.
  static bool showsMapOf(String apiaryId) => _live?._only?.id == apiaryId;

  /// Корінь зараз - «Мої пасіки» (а не карта єдиної пасіки).
  static bool get showsList => (_live?._ready ?? false) && _live!._only == null;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Repository get repo => widget.repo;
  AuthService get auth => widget.auth;

  /// Єдина пасіка - її карта; null - список.
  Apiary? _only;
  int _count = 0;
  bool _ready = false;
  int _req = 0;

  /// Чи корінь зараз нагорі (не під іншою сторінкою чи вікном).
  bool _onTop = true;

  @override
  void initState() {
    super.initState();
    HomeScreen._live = this;
    News.attach(repo);
    repo.mapChanges.addListener(_load);
    _load();
    // перший вхід: дані і тут, і на сервері - спитати
    Server.choice.addListener(_onFirstLogin);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onFirstLogin());
    // запрошувальне посилання: відкрили до входу, з месенджера або з фону
    InviteLink.pending.addListener(_joinPending);
    WidgetsBinding.instance.addPostFrameCallback((_) => _joinPending());
    // остання частина - поверх кореня (і лише тоді «Що нового» - інакше воно лягло б під неї)
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _saySignedIn();
      await _openLastPart();
      if (mounted) await WhatsNewScreen.maybeShow(context, repo);
    });
    // перший вхід: знайомство починається одразу
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoIntro());
  }

  void _saySignedIn() {
    final mail = HomeScreen.signedInMail;
    if (mail == null || !mounted) return;
    HomeScreen.signedInMail = null;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: SnackText(tr.accountSignedInMail(mail), kind: SnackKind.done)));
  }

  /// Щойно встановлений застосунок (немає ні пройденого вступу, ні пасік): одразу знайомство.
  Future<void> _autoIntro() async {
    if (!HomeScreen.autoIntro || IntroState.offered) return;
    IntroState.offered = true;
    if (!await introPending(repo) || !mounted) return;
    await startIntro(Navigator.of(context), repo);
  }

  /// Один раз за запуск - частина, де були востаннє. Не заважає першому входу, запрошенню й
  /// нагадуванню - тоді лишаємось в «Обходах».
  Future<void> _openLastPart() async {
    if (HomeScreen.partOpened) return;
    HomeScreen.partOpened = true;
    if (Server.choice.value != null ||
        InviteLink.pending.value != null ||
        ReminderService.instance.openHiveRequest.value != null ||
        ReminderService.instance.openFeedbackRequest.value) {
      return;
    }
    // ще не обирали - вибір (новачок спершу проходить знайомство)
    if (await introPending(repo) || !mounted) return;
    final nav = Navigator.of(context);
    final p = await AppParts.askFirst(nav, repo) ?? await AppParts.last(repo);
    if (!nav.mounted || p == null || p == AppPart.rounds || !AppParts.visible.contains(p)) return;
    AppParts.open(nav, repo, p, instant: true);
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop && !_onTop) _load();
    _onTop = onTop;
  }

  @override
  void dispose() {
    if (HomeScreen._live == this) {
      HomeScreen._live = null;
      News.detach();
    }
    Server.choice.removeListener(_onFirstLogin);
    InviteLink.pending.removeListener(_joinPending);
    repo.mapChanges.removeListener(_load);
    super.dispose();
  }

  /// Скільки пасік - такий і корінь. Список, у якому лишилась одна пасіка, сам на карту не стрибає:
  /// лише коли людина сюди прийшла ([force]) чи пасік досі не було.
  Future<void> _load({bool force = false}) async {
    if (!repo.db.isOpen) return;
    final req = ++_req;
    final List<Apiary> all;
    try {
      all = await repo.listApiaries();
    } catch (_) {
      if (!repo.db.isOpen) return;
      rethrow;
    }
    if (!mounted || req != _req) return;
    final only = all.length == 1 ? all.first : null;
    final toMap = only != null && (force || !_ready || _only != null || _count == 0);
    final next = toMap ? only : null;
    if (_ready && _only?.id == next?.id) {
      _count = all.length;
      return;
    }
    setState(() {
      _only = next;
      _count = all.length;
      _ready = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return Scaffold(
        bottomNavigationBar: PartBar(repo: repo, part: AppPart.rounds),
        body: const SizedBox.expand(),
      );
    }
    final a = _only;
    if (a == null) return ApiaryListScreen(repo: repo, root: true);
    return MapScreen(key: ValueKey('root-${a.id}'), repo: repo, apiary: a);
  }
}
