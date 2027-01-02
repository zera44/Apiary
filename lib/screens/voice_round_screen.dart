import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:vulyk_android/vulyk_android.dart';

import '../assistant/assistant_voice.dart' show Dictation, VoiceText;
import '../data/models.dart';
import '../data/repository.dart';
import '../data/visit_save.dart';
import '../l10n/l10n.dart';
import '../logic/round_speech.dart';
import '../logic/visit_reminders.dart';
import '../services/reminders.dart';
import '../services/round_voice.dart';
import '../tutorial/guided.dart';
import '../ui/common.dart';
import '../ui/guide_bubble.dart' show lessonBubbleTop;
import '../ui/icons.dart' show kQueenAbsent, kQueenMarkKey;
import '../ui/theme.dart';
import '../ui/voice_offer.dart';
import 'qr_scan_screen.dart' show qrCameraAvailable;

/// Чим скінчився обхід голосом.
class RoundExit {
  /// Скільки вуликів записано.
  final int done;

  /// Записати цей вулик рукою - звичайна форма огляду.
  final ({Apiary apiary, String elementId})? hive;

  /// Код наліпки, якої ще немає на жодному вулику.
  final String? code;
  const RoundExit({this.done = 0, this.hive, this.code});
}

/// Обхід голосом: камера чекає наліпку (або номер уголос) -> вулик відкрився й уже слухає -> «матка є, сім
/// вуличок, зберегти» чи «без змін» -> застосунок повторює записане вголос -> знову камера. Дотиків немає зовсім,
/// кнопки - запасний шлях. Голос не завантажено чи мікрофон заборонено - після наліпки відкривається звичайна форма.
class VoiceRoundScreen extends StatefulWidget {
  final Repository repo;

  /// Пасіка, з якої почали: її вулики шукаємо за номером і рахуємо «оглянуто». null - остання відкрита.
  final Apiary? apiary;
  final RoundEars? ears;
  final RoundMouth? mouth;

  /// Урок: екран лише показує етап за номером (0 - камера, 1 - слухає, 2 - записано), нічого не вмикаючи.
  final ValueListenable<int>? demo;
  const VoiceRoundScreen({super.key, required this.repo, this.apiary, this.ears, this.mouth, this.demo});

  /// Тести й знімки: коди замість камери.
  static Stream<String>? debugCodes;

  /// Скільки тримати камеру на наліпці.
  static const hold = Duration(milliseconds: 400);

  /// Ніхто не говорить і не сканує - мікрофон і камера вимикаються.
  static const idle = Duration(minutes: 10);

  @override
  State<VoiceRoundScreen> createState() => VoiceRoundScreenState();
}

enum RoundStage { scan, listen, saved }

@visibleForTesting
class VoiceRoundScreenState extends State<VoiceRoundScreen> with WidgetsBindingObserver {
  Repository get repo => widget.repo;
  late final RoundEars _ears = widget.ears ?? debugEars?.call() ?? PhoneEars();
  late final RoundMouth _mouth = widget.mouth ?? debugMouth?.call() ?? PhoneMouth();

  RoundStage stage = RoundStage.scan;

  /// null - ще готується.
  EarsState? voice;

  /// Кожен перехід між етапами: відповідь, на яку чекали на старому етапі, вже не діє.
  int _turn = 0;
  bool _busy = false, _closed = false;

  Apiary? _apiary;
  List<VisitTarget> _hives = const [];
  final Set<String> _done = {};

  // вулик перед нами
  MapElement? _el;
  Apiary? _elApiary;
  String _name = '';
  List<Parameter> _params = const [];
  Map<String, String?> _latest = const {};
  List<String> _was = const [];
  final _dict = Dictation();
  RoundSaid _said = const RoundSaid();
  String? _partial;

  // щойно записаний
  VisitUndo? _undo;
  List<String> _written = const [];
  String _reply = '';

  /// Код щойно записаного вулика: не читати знову, поки наліпка в кадрі.
  String? _lastCode;
  String? _note;
  Timer? _idle;

  bool get _demo => widget.demo != null;

  @override
  void initState() {
    super.initState();
    if (_demo) {
      widget.demo!.addListener(_demoStep);
      unawaited(_loadDemo());
      return;
    }
    WidgetsBinding.instance.addObserver(this);
    unawaited(VulykAndroid.keepScreenOn(true));
    _touch();
    unawaited(_init());
  }

  @override
  void dispose() {
    _closed = true;
    _idle?.cancel();
    if (_demo) {
      widget.demo!.removeListener(_demoStep);
    } else {
      WidgetsBinding.instance.removeObserver(this);
      unawaited(VulykAndroid.keepScreenOn(false));
      unawaited(_mouth.stop());
      _ears.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------------ урок

  Future<void> _loadDemo() async {
    await _loadHives();
    if (!mounted) return;
    _name = _hives.firstOrNull?.name ?? tr.hive;
    _was = [tr.roundQueenHere, tr.roundFrames(6)];
    _written = [tr.roundQueenHere, tr.roundFrames(7)];
    _reply = tr.roundReply(_name, _written.join(', ').toLowerCase());
    voice = EarsState.ready;
    _demoStep();
  }

  void _demoStep() {
    if (mounted) setState(() => stage = RoundStage.values[widget.demo!.value.clamp(0, 2)]);
  }

  // ------------------------------------------------------------------ початок і кінець

  Future<void> _init() async {
    await _loadHives();
    final v = await _ears.prepare();
    if (!mounted) return;
    setState(() => voice = v);
    await _listen();
  }

  Future<void> _loadHives() async {
    final a = widget.apiary ?? await repo.startApiary();
    final all = await repo.visitTargets();
    if (!mounted) return;
    final today = Repository.formatVisitDate(DateTime.now());
    setState(() {
      _apiary = a;
      _hives = [for (final t in all) if (a == null || t.apiaryId == a.id) t];
      _done
        ..clear()
        ..addAll([for (final t in _hives) if (t.lastVisit == today) t.key]);
    });
  }

  int _count = 0;

  void _finish([RoundExit? exit]) {
    if (_closed || !mounted) return;
    _closed = true;
    unawaited(_ears.stop());
    unawaited(_mouth.stop());
    Navigator.of(context).pop(exit ?? RoundExit(done: _count));
  }

  /// Хтось говорить чи сканує - відлік тиші спочатку.
  void _touch() {
    _idle?.cancel();
    _idle = Timer(VoiceRoundScreen.idle, _finish);
  }

  /// Застосунок сховали - мікрофон вимикається; повернулись - слухаємо далі.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_closed) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      unawaited(_ears.stop());
    } else if (state == AppLifecycleState.resumed && stage != RoundStage.saved) {
      unawaited(_listen());
    }
  }

  /// Слухати те, що потрібно на цьому етапі (наново: старе недоказане слово не потрапить у новий вулик).
  Future<void> _listen() async {
    if (voice != EarsState.ready || _closed) return;
    final turn = _turn;
    await _ears.stop();
    if (turn != _turn || _closed || !mounted) return;
    await _ears.start((t) {
      if (turn == _turn && mounted && !_closed) _heard(t);
    });
  }

  /// Сказати вголос: мікрофон на цей час мовчить, інакше застосунок слухав би сам себе.
  Future<void> _say(String text, {bool thenListen = true}) async {
    final turn = _turn;
    await _ears.stop();
    final spoken = await _mouth.say(text);
    if (!spoken) {
      unawaited(SystemSound.play(SystemSoundType.click));
      unawaited(HapticFeedback.heavyImpact());
    }
    if (thenListen && turn == _turn && mounted && !_closed) await _listen();
  }

  // ------------------------------------------------------------------ що почули

  void _heard(VoiceText t) {
    if (t.text.trim().isEmpty && !t.isPhrase) return;
    _touch();
    if (stage == RoundStage.scan) {
      setState(() => _partial = t.text.trim().isEmpty ? null : t.text.trim());
      if (t.isPhrase && t.text.trim().isNotEmpty) unawaited(_scanSaid(t.text));
      return;
    }
    if (stage != RoundStage.listen) return;
    _dict.add(t);
    final said = parseRound(_dict.text, _params, latest: _latest);
    setState(() => _said = said);
    // команда - лише в завершеній фразі: проміжний текст ще міняється
    if (!t.isPhrase || _busy) return;
    switch (said.command) {
      case RoundCommand.save:
        unawaited(_save());
      case RoundCommand.noChange:
        unawaited(_save(noChange: said.isEmpty));
      case RoundCommand.skip:
        unawaited(_scan());
      case RoundCommand.finish:
        _finish();
      case RoundCommand.clear || RoundCommand.fix:
        _clear();
      case null:
        break;
    }
  }

  void _clear() {
    _dict.clear();
    setState(() => _said = const RoundSaid());
  }

  /// На камері: номер вулика вголос, «виправити», «закінчити обхід».
  Future<void> _scanSaid(String text) async {
    if (_busy) return;
    final cmd = parseRound(text, const []).command;
    if (cmd == RoundCommand.finish) return _finish();
    if (cmd == RoundCommand.fix && _undo != null) return _fix();
    final found = matchHive(text, [for (final h in _hives) h.name]);
    if (found.length == 1) {
      final el = await repo.getElement(_hives[found.single].elementId);
      if (el != null && mounted && stage == RoundStage.scan) await _open(el, _apiary);
      return;
    }
    final n = saidHiveNumber(text);
    if (n == null) return;
    final why = found.isEmpty ? tr.roundNoHive(n) : tr.roundManyHives(n);
    setState(() => _note = why);
    await _say(why);
  }

  // ------------------------------------------------------------------ етапи

  Future<void> onCode(String code) async {
    if (_busy || _closed || stage != RoundStage.scan || code == _lastCode) return;
    _busy = true;
    _touch();
    try {
      final found = await repo.findByQr(code);
      if (!mounted || _closed) return;
      if (found == null) return _finish(RoundExit(done: _count, code: code));
      _lastCode = code;
      _busy = false;
      await _open(found.element, found.apiary);
    } finally {
      _busy = false;
    }
  }

  /// Вулик перед нами: показати, як було минулого разу, й одразу слухати.
  Future<void> _open(MapElement el, Apiary? apiary) async {
    if (voice != EarsState.ready) {
      // голосу немає - звичайна форма огляду
      final a = apiary ?? _apiary;
      if (a != null) _finish(RoundExit(done: _count, hive: (apiary: a, elementId: el.id)));
      return;
    }
    final turn = ++_turn;
    unawaited(HapticFeedback.mediumImpact());
    await _ears.stop();
    final params = await repo.attachedParameters(el.entity, elType: el.type);
    final latest = await repo.latestParameterValues(el.entity);
    if (turn != _turn || !mounted || _closed) return;
    _dict.clear();
    setState(() {
      stage = RoundStage.listen;
      _el = el;
      _elApiary = apiary ?? _apiary;
      _name = (el.label ?? '').isEmpty ? tr.hive : el.label!;
      _params = params;
      _latest = latest;
      _was = _lastTime(params, latest);
      _said = const RoundSaid();
      _partial = null;
      _note = null;
    });
    await _listen();
  }

  /// «Минулого разу»: матка й вулички, якщо записували.
  List<String> _lastTime(List<Parameter> params, Map<String, String?> latest) => [
        for (final p in params)
          if ((latest[p.id] ?? '').isNotEmpty)
            if (p.baseKey == kQueenMarkKey)
              latest[p.id] == kQueenAbsent ? tr.queenAbsent : tr.roundQueenHere
            else if (p.baseKey == 'bee_frames' && int.tryParse(latest[p.id]!) != null)
              tr.roundFrames(int.parse(latest[p.id]!)),
      ];

  Future<void> _save({bool noChange = false}) async {
    final el = _el;
    if (_busy || el == null || stage != RoundStage.listen) return;
    final said = _said;
    if (!noChange && said.isEmpty) {
      _clear();
      await _say(tr.roundNotHeard);
      return;
    }
    _busy = true;
    try {
      await _ears.stop();
      final undo = await saveVisit(repo, el.entity, noChange ? const {} : said.values,
          elType: el.type, note: noChange ? null : said.note);
      unawaited(ReminderService.instance.reschedule());
      if (!mounted || _closed) return;
      final turn = ++_turn;
      _count++;
      final key = el.groupId != null ? 'g:${el.groupId}' : 'e:${el.id}';
      if (_hives.any((h) => h.key == key)) _done.add(key);
      setState(() {
        stage = RoundStage.saved;
        _undo = undo;
        _written = noChange ? [tr.noChanges] : said.lines;
        _reply = noChange ? tr.roundReplyNoChange(_name) : tr.roundReply(_name, said.lines.join(', ').toLowerCase());
      });
      _busy = false;
      final t = DateTime.now();
      await _say(_reply, thenListen: false);
      // прочитати очима теж треба встигнути
      final left = const Duration(milliseconds: 1800) - DateTime.now().difference(t);
      if (left > Duration.zero) await Future<void>.delayed(left);
      if (turn == _turn && mounted && !_closed) await _scan();
    } finally {
      _busy = false;
    }
  }

  /// Знову камера.
  Future<void> _scan() async {
    _turn++;
    unawaited(_mouth.stop());
    _dict.clear();
    setState(() {
      stage = RoundStage.scan;
      _said = const RoundSaid();
      _partial = null;
      _note = null;
    });
    await _listen();
  }

  /// «Виправити»: щойно записане скасовано, той самий вулик слухає знову.
  Future<void> _fix() async {
    final el = _el, undo = _undo;
    if (_busy || el == null || undo == null) return;
    _busy = true;
    _turn++;
    unawaited(_mouth.stop());
    try {
      await undoVisit(repo, undo);
      _undo = null;
      if (_count > 0) _count--;
    } finally {
      _busy = false;
    }
    if (mounted && !_closed) await _open(el, _elApiary);
  }

  void _byHand() {
    final el = _el, a = _elApiary;
    if (el != null && a != null) _finish(RoundExit(done: _count, hive: (apiary: a, elementId: el.id)));
  }

  // ------------------------------------------------------------------ вигляд

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _demo,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          stage == RoundStage.scan ? _finish() : unawaited(_scan());
        },
        child: Scaffold(
          backgroundColor: stage == RoundStage.scan ? Colors.black : AppColors.bg,
          body: SafeArea(child: _demo ? _demoView() : _stageView()),
        ),
      );

  Widget _stageView() => switch (stage) {
        RoundStage.scan => _scanView(),
        RoundStage.listen => _listenView(),
        RoundStage.saved => _savedView(),
      };

  /// Урок: екран обходу - над карткою пасічника, без кнопок (вони лише для вигляду).
  Widget _demoView() => LayoutBuilder(
        builder: (context, box) => ValueListenableBuilder<double>(
          valueListenable: lessonBubbleTop,
          builder: (context, top, _) {
            final bottom = MediaQuery.sizeOf(context).height - MediaQuery.paddingOf(context).bottom;
            final card = top > 0 ? bottom - top + 12 : 190.0;
            return Padding(
                padding: EdgeInsets.only(bottom: card.clamp(0, math.max(0, box.maxHeight - 120)).toDouble()), child: _stageView());
          },
        ),
      );

  Widget _scanView() => Stack(key: const ValueKey('round-scan'), children: [
        Positioned.fill(
          child: _demo || !qrCameraAvailable
              ? _DebugCamera(onCode: onCode)
              : _RoundCamera(onCode: onCode, skip: () => _lastCode, gone: () => _lastCode = null),
        ),
        Positioned.fill(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: LayoutBuilder(builder: (context, box) {
                  final count = [
                    if (_hives.isNotEmpty && !_demo) ...[
                      Text(tr.roundProgress(_done.length, _hives.length),
                          key: const ValueKey('round-progress'), style: _onCamera(14, FontWeight.w600)),
                      const SizedBox(height: 6),
                    ],
                    Text(tr.roundPoint, textAlign: TextAlign.center, style: _onCamera(20, FontWeight.w800)),
                  ];
                  final frame = TourTarget('round-frame',
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260, maxHeight: 260),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(26),
                              border: Border.all(color: AppColors.create, width: 4),
                            ),
                            child: _demo ? const Icon(TablerIcons.qrcode, size: 120, color: Colors.white38) : null,
                          ),
                        ),
                      ));
                  final finish = [
                    if (!_demo) ...[
                      const SizedBox(height: 10),
                      BigButton(
                          key: const ValueKey('round-finish'),
                          text: tr.roundFinish,
                          bg: AppColors.neutralBtn,
                          fg: AppColors.text,
                          onPressed: _finish),
                    ],
                  ];
                  // телефон боком: рамка ліворуч, слова й кнопка - праворуч
                  if (!_demo && box.maxWidth > box.maxHeight * 1.3) {
                    return Row(children: [
                      Expanded(child: Center(child: frame)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [...count, const SizedBox(height: 10), _voiceRow(), ...finish]),
                          ),
                        ),
                      ),
                    ]);
                  }
                  return Column(children: [
                    ...count,
                    Expanded(
                        child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10), child: Center(child: frame))),
                    _voiceRow(),
                    ...finish,
                  ]);
                }),
              ),
            ),
          ),
        ),
      ]);

  static TextStyle _onCamera(double size, FontWeight w) => TextStyle(
      color: Colors.white,
      fontSize: size,
      height: 1.15,
      fontWeight: w,
      shadows: const [Shadow(blurRadius: 8, color: Colors.black)]);

  /// Під рамкою: «або скажи номер», почуте - чи чому голосу немає.
  Widget _voiceRow() {
    switch (voice) {
      case null:
        return Text(tr.voicePreparing, textAlign: TextAlign.center, style: _onCamera(14, FontWeight.w600));
      case EarsState.noModel:
        return VoiceOffer(onReady: () async {
          final v = await _ears.prepare();
          if (!mounted) return;
          setState(() => voice = v);
          await _listen();
        });
      case EarsState.noMic:
        return Text(tr.voiceNoMic, textAlign: TextAlign.center, style: _onCamera(13, FontWeight.w600));
      case EarsState.unavailable:
        return const SizedBox.shrink();
      case EarsState.ready:
        return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(TablerIcons.microphone, size: 26, color: AppColors.create),
          const SizedBox(width: 8),
          Flexible(
            child: Text(_note ?? (_partial == null ? tr.roundSayNumber : '«$_partial»'),
                key: const ValueKey('round-say-number'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: _onCamera(15, FontWeight.w600)),
          ),
        ]);
    }
  }

  Widget _frame({Widget? left, Widget? right, required List<Widget> body, required Widget bottom}) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
            child: Column(children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 48, child: left),
                Expanded(
                  child: Text(_name,
                      key: const ValueKey('round-hive'),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.text, fontSize: 24, height: 1.1, fontWeight: FontWeight.w800)),
                ),
                SizedBox(width: 48, child: right),
              ]),
              const SizedBox(height: 8),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    reverse: stage == RoundStage.listen && _said.lines.isNotEmpty,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight, minWidth: box.maxWidth),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: body),
                    ),
                  ),
                ),
              ),
              if (!_demo) ...[const SizedBox(height: 8), bottom],
            ]),
          ),
        ),
      );

  Widget _listenView() {
    final h = MediaQuery.sizeOf(context).height;
    final lines = _said.lines;
    return KeyedSubtree(
      key: const ValueKey('round-listen'),
      child: _frame(
        left: CircleIconButton(
            icon: 'back_arrow', bg: AppColors.roundBtn, tooltip: tr.back, onPressed: _demo ? null : () => unawaited(_scan())),
        right: CircleIconButton(
            key: const ValueKey('round-by-hand'),
            icon: 'pencil',
            bg: AppColors.roundBtn,
            tooltip: tr.roundByHand,
            onPressed: _demo ? null : _byHand),
        body: [
          if (lines.isEmpty && _was.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr.roundLastTime, style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                Text(_was.join(', '),
                    style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w700)),
              ]),
            ),
          _MicCircle(size: math.min(lines.isEmpty ? 120 : 76, h * .2), loud: _dict.text.isNotEmpty),
          const SizedBox(height: 10),
          Text(tr.roundListening,
              style: TextStyle(color: AppColors.text, fontSize: 19, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (lines.isEmpty)
            TourTarget('round-words',
                child: Text(tr.roundSayHint,
                    textAlign: TextAlign.center, style: TextStyle(color: AppColors.text, fontSize: 15, height: 1.3)))
          else ...[
            for (final l in lines) _line(l),
            Text(tr.roundSaySave, style: TextStyle(color: AppColors.create, fontSize: 15, fontWeight: FontWeight.w700)),
          ],
          if (_said.rest.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(tr.roundUnclear(_said.rest),
                  key: const ValueKey('round-rest'),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            ),
        ],
        bottom: _pair(
          BigButton(
              key: const ValueKey('round-no-change'),
              text: tr.noChanges,
              bg: AppColors.neutralBtn,
              fg: AppColors.text,
              onPressed: _demo ? null : () => unawaited(_save(noChange: true))),
          BigButton(
              key: const ValueKey('round-save'),
              text: tr.save,
              bg: AppColors.accent,
              onPressed: _demo ? null : () => unawaited(_save())),
        ),
      ),
    );
  }

  /// Дві кнопки поруч; слово не вміщується - одна під одною.
  Widget _pair(Widget a, Widget b) => LayoutBuilder(
      builder: (context, box) => box.maxWidth < 300
          ? Column(children: [b, const SizedBox(height: 8), a])
          : Row(children: [Expanded(child: a), const SizedBox(width: 8), Expanded(child: b)]));

  Widget _line(String text) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: AppColors.grass, shape: BoxShape.circle),
            child: Icon(TablerIcons.check, size: 22, color: AppColors.bg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text,
                style: TextStyle(color: AppColors.text, fontSize: 18, height: 1.15, fontWeight: FontWeight.w800)),
          ),
        ]),
      );

  Widget _savedView() => KeyedSubtree(
        key: const ValueKey('round-saved'),
        child: _frame(
          body: [
            for (final l in _written) _line(l),
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(vertical: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.create, width: 2)),
              child: Row(children: [
                Icon(TablerIcons.volume, size: 34, color: AppColors.create),
                const SizedBox(width: 12),
                Expanded(
                    child: TourTarget('round-reply',
                        child: Text('«$_reply»', style: TextStyle(color: AppColors.text, fontSize: 14, height: 1.25)))),
              ]),
            ),
            const SizedBox(height: 6),
            Text(tr.roundNextSelf,
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted, fontSize: 15, height: 1.3)),
          ],
          bottom: BigButton(
              key: const ValueKey('round-fix'),
              icon: TablerIcons.pencil,
              text: tr.roundFix,
              bg: AppColors.neutralBtn,
              fg: AppColors.text,
              onPressed: _demo ? null : () => unawaited(_fix())),
        ),
      );
}

/// Мікрофон у медовому колі: чує слова - ободок ширший.
class _MicCircle extends StatelessWidget {
  final double size;
  final bool loud;
  const _MicCircle({required this.size, required this.loud});

  @override
  Widget build(BuildContext context) {
    final ring = loud ? size * .17 : size * .07;
    return SizedBox(
      height: size * 1.36,
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: size + ring * 2,
          height: size + ring * 2,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: AppColors.create.withValues(alpha: .28), shape: BoxShape.circle),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: AppColors.create, shape: BoxShape.circle),
            child: Icon(TablerIcons.microphone, size: size * .56, color: AppColors.bg),
          ),
        ),
      ),
    );
  }
}

/// Камера живе лише на етапі сканування: поки говорять, вона вимкнена (батарея).
class _RoundCamera extends StatefulWidget {
  final Future<void> Function(String code) onCode;

  /// Код, який зараз не читаємо (щойно записаний вулик), і що його прибрали з кадру.
  final String? Function() skip;
  final VoidCallback gone;
  const _RoundCamera({required this.onCode, required this.skip, required this.gone});

  @override
  State<_RoundCamera> createState() => _RoundCameraState();
}

class _RoundCameraState extends State<_RoundCamera> {
  final _ctrl = MobileScannerController(
      formats: const [BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.unrestricted);
  late final Timer _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
  String? _code;
  DateTime? _since;
  DateTime _seen = DateTime.fromMillisecondsSinceEpoch(0), _skipSeen = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer.isActive; // запустити
  }

  @override
  void dispose() {
    _timer.cancel();
    unawaited(_ctrl.dispose());
    super.dispose();
  }

  void _tick() {
    final now = DateTime.now();
    if (_code != null && now.difference(_seen).inMilliseconds > 700) {
      _code = null;
      _since = null;
    }
    if (widget.skip() != null && now.difference(_skipSeen).inMilliseconds > 1500) widget.gone();
  }

  void _detect(BarcodeCapture c) {
    final v = c.barcodes.map((b) => b.rawValue?.trim() ?? '').where((v) => v.isNotEmpty).firstOrNull;
    if (v == null) return;
    final now = DateTime.now();
    if (v == widget.skip()) {
      _skipSeen = now;
      return;
    }
    if (v != _code) {
      _code = v;
      _since = now;
    }
    _seen = now;
    if (now.difference(_since!) >= VoiceRoundScreen.hold) {
      _since = now.add(const Duration(seconds: 2)); // той самий код - не двічі
      unawaited(widget.onCode(v));
    }
  }

  @override
  Widget build(BuildContext context) => MobileScanner(
        controller: _ctrl,
        onDetect: _detect,
        errorBuilder: (context, e) => ColoredBox(
          color: Colors.black,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Text(tr.roundNoCamera,
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 15)),
            ),
          ),
        ),
      );
}

/// Без камери (тести, знімки, урок): коди приходять потоком.
class _DebugCamera extends StatefulWidget {
  final Future<void> Function(String code) onCode;
  const _DebugCamera({required this.onCode});

  @override
  State<_DebugCamera> createState() => _DebugCameraState();
}

class _DebugCameraState extends State<_DebugCamera> {
  StreamSubscription<String>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = VoiceRoundScreen.debugCodes?.listen((c) => unawaited(widget.onCode(c)));
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.black);
}
