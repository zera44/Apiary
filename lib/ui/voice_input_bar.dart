import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter/services.dart';
import 'package:vosk_flutter/vosk_flutter.dart';

import '../data/repository.dart';
import '../logic/spoken_numbers.dart';
import '../services/voice_input.dart';
import '../tutorial/auto_lessons.dart' show lessonDoneKey;
import 'common.dart' show TapZone;
import 'text_scale.dart';
import 'theme.dart';
import 'whole_words.dart' show textWidthOf;
import '../l10n/l10n.dart';

/// Висота смужки з мікрофоном над клавіатурою: уся смужка - одна медова кнопка
/// «Натисни й скажи» (не промахнешся).
const double kVoiceBarHeight = 56;

/// Вставити сказане [spoken] у поле на місце курсора (виділене - замінюється).
/// Між словами - пробіл; на початку речення - велика літера, якщо [capitalize].
TextEditingValue insertSpoken(TextEditingValue v, String spoken, {bool capitalize = false}) {
  var add = spoken.trim();
  if (add.isEmpty) return v;
  final text = v.text;
  final sel = v.selection.isValid
      ? v.selection
      : TextSelection.collapsed(offset: text.length);
  final before = text.substring(0, sel.start);
  final after = text.substring(sel.end);
  final trimmed = before.trimRight();
  final sentenceStart = trimmed.isEmpty || RegExp(r'[.!?]$').hasMatch(trimmed);
  if (capitalize && sentenceStart) add = add[0].toUpperCase() + add.substring(1);
  final lead = before.isEmpty || RegExp(r'\s$').hasMatch(before) ? '' : ' ';
  final trail = after.isEmpty || RegExp(r'^[\s.,!?;:]').hasMatch(after) ? '' : ' ';
  final ins = '$lead$add$trail';
  final caret = before.length + lead.length + add.length;
  return TextEditingValue(
    text: '$before$ins$after',
    selection: TextSelection.collapsed(offset: caret),
  );
}

bool _isNumeric(EditableText w) => w.keyboardType.index == TextInputType.number.index;

/// Голосовий ввід для ВСІХ текстових полів застосунку: коли відкрита
/// клавіатура для поля, над нею - смужка з мікрофоном. Сказане вставляється
/// в поле з фокусом (у числові - цифрами: «два кома п'ять» -> 2,5).
/// Обгортає весь застосунок (MaterialApp.builder). Без моделі або не на
/// Android - нічого не додає.
class VoiceInputHost extends StatefulWidget {
  final Widget child;
  const VoiceInputHost({super.key, required this.child});

  /// Висота смужки над клавіатурою зараз (0 - її немає). Для застосунку
  /// клавіатура вища на неї: картку уроку й поля треба ставити над смужкою
  /// (`keyboardInset` у keyboard_dialog.dart).
  static final ValueNotifier<double> barOverKeyboard = ValueNotifier(0);

  /// База застосунку: чи вже бачили разову підказку «Можна не друкувати…».
  static Repository? repo;

  /// Ключ разової підказки (телефонний, «Скинути навчання» повертає її).
  static const hintKey = 'hint:voice';

  /// Лише для знімків: null - як є; '' - «слухає», нічого не сказано; текст - слухає й розпізнав його.
  static final ValueNotifier<String?> debugSpeech = ValueNotifier(null);

  /// Де показувати разову підказку: лише поза навчанням і лише якщо «Базові поняття»
  /// не проходили. В уроці про мікрофон каже картка пасічника (дві картки одна над
  /// одною закривали б поле й кнопки).
  static bool hintAllowed({required bool inLesson, required bool basicsDone}) => !inLesson && !basicsDone;

  /// Поля зі своїм мікрофоном (чат помічника): смужку над клавіатурою для
  /// них не показувати - інакше два мікрофони поруч.
  static final Expando<bool> _ownMic = Expando<bool>();

  static void ownMicrophone(TextEditingController c) => _ownMic[c] = true;

  static bool hasOwnMicrophone(TextEditingController? c) => c != null && _ownMic[c] == true;

  @override
  State<VoiceInputHost> createState() => _VoiceInputHostState();
}

class _VoiceInputHostState extends State<VoiceInputHost> with WidgetsBindingObserver {
  bool _available = false;
  EditableTextState? _focused;

  /// Поле, у яке зараз диктуємо (null - не слухаємо).
  EditableTextState? _target;
  bool _busy = false; // готуємо модель / запускаємо
  String _partial = '';
  String? _message;
  StreamSubscription<VoskEvent>? _sub;
  Timer? _limit;

  /// Моделі ще немає на телефоні - на смужці кнопка «Завантажити».
  bool _offer = false;

  /// Скачування моделі: частка 0..1 (null - не скачуємо).
  double? _downloading;
  bool _cancelDownload = false;

  /// Разова підказка над смужкою: null - ще не знаємо, true - показати.
  bool? _hint;

  /// «Базові поняття» вже пройдено - поза навчанням підказку не показуємо.
  bool _basicsDone = false;

  /// Підказка - лише поза навчанням, якщо «Базові поняття» не проходили.
  bool get _hintAllowed => VoiceInputHost.hintAllowed(
      inLesson: AppTextScale.lessons.value > 0, basicsDone: _basicsDone);
  final _hintKey = GlobalKey();
  double _hintH = 0;

  void _debugRebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _loadHint() async {
    final r = VoiceInputHost.repo;
    if (r == null) return;
    final seen = await r.getMeta(VoiceInputHost.hintKey);
    final done = await r.getMeta(lessonDoneKey('basics')) != null;
    if (mounted) {
      setState(() {
        _hint = seen == null;
        _basicsDone = done;
      });
    }
  }

  void _hintSeen() {
    if (_hint != true) return;
    setState(() => _hint = false);
    unawaited(VoiceInputHost.repo?.setMeta(VoiceInputHost.hintKey, '1'));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadHint();
    VoiceInputHost.debugSpeech.addListener(_debugRebuild);
    AppTextScale.lessons.addListener(_loadHint); // урок почався чи скінчився - «Базові» могли стати пройденими
    VoiceInput.instance.modelHere.addListener(_debugRebuild);
    VoiceInput.instance.available().then((ok) {
      if (!mounted || !ok) return;
      setState(() => _available = true);
      FocusManager.instance.addListener(_onFocus);
      _onFocus();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    VoiceInputHost.debugSpeech.removeListener(_debugRebuild);
    VoiceInput.instance.modelHere.removeListener(_debugRebuild);
    AppTextScale.lessons.removeListener(_loadHint);
    FocusManager.instance.removeListener(_onFocus);
    _sub?.cancel();
    _limit?.cancel();
    if (_target != null) Vosk.cancel();
    super.dispose();
  }

  /// Застосунок пішов у фон - мікрофон вимикається одразу (без вставки).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused || _target == null) return;
    _limit?.cancel();
    Vosk.cancel();
    setState(() {
      _target = null;
      _partial = '';
    });
  }

  EditableTextState? _editable() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null || !ctx.mounted) return null;
    final s = ctx is StatefulElement && ctx.state is EditableTextState
        ? ctx.state as EditableTextState
        : ctx.findAncestorStateOfType<EditableTextState>();
    if (s == null || s.widget.readOnly) return null;
    if (VoiceInputHost.hasOwnMicrophone(s.widget.controller)) return null;
    return s;
  }

  void _onFocus() {
    final f = _editable();
    if (f == _focused) return;
    // фокус перейшов на інше поле - диктування в старе завершується
    if (_target != null && f != _target) _stop();
    setState(() {
      _focused = f;
      _message = null;
    });
  }

  Future<void> _start() async {
    if (_downloading != null) {
      _cancelDownload = true; // мікрофон під час скачування - «зупинити»
      return;
    }
    final t = _focused;
    if (t == null || _busy || _target != null) return;
    // одразу «зайнято»: подвійний дотик не запускає все вдруге
    setState(() => _busy = true);
    try {
      if (!await VoiceInput.instance.modelOnPhone()) {
        if (!mounted) return;
        setState(() {
          _offer = true;
          _message = null;
        });
        return;
      }
      _say(tr.voicePreparing);
      await VoiceInput.instance.ensureReady();
      if (!await Vosk.permission()) {
        _say(tr.voiceNoMic);
        return;
      }
      if (!mounted || !t.mounted) return;
      // поки готувались, застосунок пішов у фон - мікрофон не вмикаємо
      // (inactive - це й системне вікно дозволу, тоді вмикаємо)
      final life = WidgetsBinding.instance.lifecycleState;
      if (life == AppLifecycleState.paused ||
          life == AppLifecycleState.hidden ||
          life == AppLifecycleState.detached) {
        setState(() => _message = null);
        return;
      }
      _sub ??= Vosk.events.listen(_onEvent);
      // ціль - до запуску: перші результати можуть прийти одразу
      setState(() {
        _target = t;
        _partial = '';
        _message = null;
      });
      try {
        await Vosk.start();
      } catch (_) {
        if (mounted) setState(() => _target = null);
        rethrow;
      }
      // запобіжник: мікрофон не лишається увімкненим назавжди
      _limit?.cancel();
      _limit = Timer(const Duration(minutes: 2), _stop);
    } on PlatformException catch (e) {
      if (e.code == 'NOMODEL' || e.code == 'MODEL') {
        // моделі немає або вона пошкоджена (плагін її прибрав) - завантажити знову
        if (await VoiceInput.instance.modelOnPhone().catchError((Object _) => false)) {
          _say(tr.voiceTryAgain);
        } else {
          _offer = true;
          _say(tr.voiceModelBroken);
        }
      } else {
        _say(tr.voiceUnavailable(e.message ?? e.code));
      }
    } catch (e) {
      _say(tr.voiceUnavailable('$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download() async {
    if (_downloading != null) return;
    setState(() {
      _offer = false;
      _cancelDownload = false;
      _downloading = 0;
      _message = null;
    });
    try {
      await VoiceInput.instance.download(
        onProgress: (p) {
          if (mounted) setState(() => _downloading = p);
        },
        cancelled: () => _cancelDownload || !mounted,
      );
      _say(tr.voiceModelReady);
    } catch (e) {
      _offer = true; // дотик по смужці - докачати
      _say(isVoiceDownloadCancelled(e) ? tr.voiceDownloadPaused : voiceDownloadError(e));
    } finally {
      if (mounted) setState(() => _downloading = null);
    }
  }

  void _say(String m) {
    if (mounted) setState(() => _message = m);
  }

  void _stop() {
    _limit?.cancel();
    if (_target == null) return;
    Vosk.stop();
    // остаточний текст має прийти одразу; якщо ні - не висіти в «слухаю»
    _limit = Timer(const Duration(seconds: 3), () {
      if (!mounted || _target == null) return;
      Vosk.cancel();
      setState(() {
        _target = null;
        _partial = '';
      });
    });
  }

  void _onEvent(VoskEvent e) {
    final t = _target;
    // слухають не для поля (обхід голосом, чат помічника)
    if (!mounted || t == null) return;
    if (e.isPartial) {
      setState(() => _partial = e.text);
      return;
    }
    if (e.isError) {
      setState(() {
        _target = null;
        _partial = '';
        _message = tr.voiceRecognitionError(e.text);
      });
      return;
    }
    if (t.mounted && e.text.isNotEmpty) _insert(t, e.text);
    if (e.isFinal) _limit?.cancel();
    setState(() {
      _partial = '';
      if (e.isFinal) _target = null;
    });
  }

  void _insert(EditableTextState t, String spoken) {
    final w = t.widget;
    var add = spoken;
    if (_isNumeric(w)) {
      final n = spokenToNumber(spoken, decimal: w.keyboardType.decimal ?? false);
      if (n == null) {
        _say(tr.voiceNotNumber(spoken));
        return;
      }
      add = n;
      // число замінює вміст поля, якщо там нічого не виділено частково
      final v = w.controller.value;
      final whole = !v.selection.isValid ||
          v.selection.isCollapsed ||
          (v.selection.start == 0 && v.selection.end == v.text.length);
      if (whole) {
        t.userUpdateTextEditingValue(
            TextEditingValue(text: add, selection: TextSelection.collapsed(offset: add.length)),
            SelectionChangedCause.keyboard);
        return;
      }
    }
    final cap = w.textCapitalization == TextCapitalization.sentences;
    t.userUpdateTextEditingValue(
        insertSpoken(w.controller.value, add, capitalize: cap), SelectionChangedCause.keyboard);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final kb = mq.viewInsets.bottom;
    final listening = _target != null || VoiceInputHost.debugSpeech.value != null;
    final show = _available && (listening || (_focused != null && kb > 0));
    // смужка над клавіатурою - для застосунку клавіатура вища на смужку; без
    // клавіатури (диктування триває) - смужка внизу як системна панель, щоб
    // «клавіатура відкрита» (viewInsets) не вмикалось хибно. Висоту смужки (і
    // разової підказки) бачать і ті, хто міряє клавіатуру напряму
    // (картка уроку над клавіатурою, вікна з полями - `keyboardInset`)
    final hint = show && _hint == true && _hintAllowed && !listening;
    if (hint) {
      // висота підказки - після кадру (текст переноситься по-різному)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final b = _hintKey.currentContext?.findRenderObject();
        final h = b is RenderBox && b.hasSize ? b.size.height : 0.0;
        if (mounted && (h - _hintH).abs() > 0.5) setState(() => _hintH = h);
      });
    }
    final barH = kVoiceBarHeight + (hint ? _hintH : 0);
    final over = show && kb > 0 ? barH : 0.0;
    if (VoiceInputHost.barOverKeyboard.value != over) {
      WidgetsBinding.instance.addPostFrameCallback((_) => VoiceInputHost.barOverKeyboard.value = over);
    }
    MediaQueryData data = mq;
    if (show && kb > 0) {
      data = mq.copyWith(viewInsets: mq.viewInsets.copyWith(bottom: kb + barH));
    } else if (show) {
      data = mq.copyWith(
        padding: mq.padding.copyWith(bottom: mq.padding.bottom + barH),
        viewPadding: mq.viewPadding.copyWith(bottom: mq.viewPadding.bottom + barH),
      );
    }
    // будова завжди та сама (Stack -> MediaQuery -> застосунок): інакше
    // навігатор зі всіма відкритими екранами перебудувався б з нуля
    return Stack(alignment: Alignment.topLeft, children: [
      // застосунок бачить клавіатуру вищою на смужку - нічого не перекривається
      MediaQuery(data: data, child: widget.child),
      if (show)
        Positioned(
          left: 0,
          right: 0,
          bottom: kb > 0 ? kb : mq.padding.bottom,
          height: kVoiceBarHeight,
          // торкання смужки - «всередині» поля: фокус не губиться
          child: TextFieldTapRegion(child: _bar(listening)),
        ),
      // разова підказка над смужкою: можна не друкувати
      if (hint)
        Positioned(
          left: 0,
          right: 0,
          bottom: (kb > 0 ? kb : mq.padding.bottom) + kVoiceBarHeight,
          child: TextFieldTapRegion(child: _hintCard()),
        ),
    ]);
  }

  Widget _hintCard() => Material(
        key: _hintKey,
        color: AppColors.popupBg,
        child: Container(
          margin: const EdgeInsets.fromLTRB(10, 8, 10, 6),
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
          decoration: BoxDecoration(
            color: AppColors.panel,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.create, width: 1.5),
          ),
          child: Row(children: [
            Expanded(
              child: Text(VoiceInput.instance.modelHere.value ? tr.voiceHint : tr.voiceHintFirst(kVoskModelMb), style: TextStyle(color: AppColors.text, fontSize: 14, height: 1.3)),
            ),
            // хрестик, а не слово: текст на всю ширину - підказка вдвічі нижча
            // без tooltip: підказка - над навігатором, спливати їй ніде (немає Overlay)
            TapZone(
              key: const ValueKey('voice-hint-ok'),
              label: tr.voiceHintOk,
              onTap: _hintSeen,
              child: Icon(TablerIcons.x, color: AppColors.create, size: 24),
            ),
          ]),
        ),
      );

  /// Уся смужка - одна кнопка: медова «Натисни й скажи»; поки слухає - темна з
  /// медовим ободком, сказане й «Стоп».
  Widget _bar(bool listening) {
    final dl = _downloading;
    final numeric = _focused != null && _isNumeric(_focused!.widget);
    // моделі немає - теж медова кнопка: її треба натиснути
    final idle = !listening && dl == null && _message == null && !_busy;
    final text = listening
        ? (((VoiceInputHost.debugSpeech.value ?? _partial)).isEmpty ? tr.voiceSpeak : (VoiceInputHost.debugSpeech.value ?? _partial))
        : dl != null
            ? (dl >= 1 ? tr.voiceUnpacking : tr.voiceDownloading((dl * 100).round()))
            : _message != null
            ? _message!
            : _offer
            ? tr.voiceModelOnce(kVoskModelMb)
            : (numeric ? tr.voiceTapSayNumber : tr.voiceTapSay);
    final honey = idle;
    final fg = honey ? const Color(0xFF2A1A05) : (listening ? AppColors.text : AppColors.textMuted);
    return Material(
      color: AppColors.popupBg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        child: Row(children: [
          Expanded(
            child: Semantics(
              button: true,
              label: listening ? tr.voiceStop : (numeric ? tr.voiceTapSayNumber : tr.voiceTapSay),
              child: GestureDetector(
                key: const ValueKey('voice-mic'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _hintSeen();
                  // моделі ще немає: уся смужка - «Завантажити», а не вузька кнопка збоку
                  listening ? _stop() : (_offer && dl == null ? _download() : _start());
                },
                child: Container(
                  height: kVoiceBarHeight - 8,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: honey ? AppColors.create : AppColors.panel,
                    borderRadius: BorderRadius.circular(12),
                    border: honey ? null : Border.all(color: listening ? AppColors.danger : AppColors.create, width: 2),
                  ),
                  child: Row(children: [
                    _busy
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.create))
                        : Icon(listening || dl != null ? TablerIcons.player_stop : _offer ? TablerIcons.download : TablerIcons.microphone,
                            color: listening || dl != null ? AppColors.danger : fg, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: LayoutBuilder(builder: (context, box) => Text(
                          // вузький екран: «…число» не вміщується рядком - коротше, а не обрізано
                          idle && numeric && !_offer && textWidthOf(context, text, const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)) > box.maxWidth
                              ? tr.voiceTapSay
                              : text,
                          // повідомлення й сказане - двома рядками в ту саму висоту смужки
                          textScaler: honey && !_offer ? null : const TextScaler.linear(1.1),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: fg, height: honey && !_offer ? null : 1.15, fontSize: 15, fontWeight: honey ? FontWeight.bold : FontWeight.normal))),
                    ),
                    if (listening)
                      Text(tr.voiceStop,
                          style: TextStyle(color: AppColors.danger, fontSize: 15, fontWeight: FontWeight.bold)),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
