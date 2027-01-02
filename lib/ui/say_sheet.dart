import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../assistant/assistant_voice.dart' show Dictation, VoiceText;
import '../l10n/l10n.dart';
import '../services/round_voice.dart';
import 'theme.dart';
import 'voice_offer.dart';

/// Вікно «Слухаю…»: людина каже одну річ, і вікно закривається само, щойно [parse] її зрозумів. null - закрили.
/// [hint] - що саме сказати. Голос ще не завантажено - тут же кнопка «Завантажити голос».
Future<T?> showSaySheet<T extends Object>(BuildContext context,
        {required String hint, required T? Function(String text) parse, RoundEars? ears}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.popupBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => _SaySheet<T>(hint: hint, parse: parse, ears: ears ?? debugEars?.call() ?? PhoneEars()),
    );

/// Тести й знімки: замість мікрофона телефона.
RoundEars Function()? debugEars;

class _SaySheet<T extends Object> extends StatefulWidget {
  final String hint;
  final T? Function(String text) parse;
  final RoundEars ears;
  const _SaySheet({required this.hint, required this.parse, required this.ears});

  @override
  State<_SaySheet<T>> createState() => _SaySheetState<T>();
}

class _SaySheetState<T extends Object> extends State<_SaySheet<T>> with WidgetsBindingObserver {
  final _dict = Dictation();
  EarsState? _state;
  bool _missed = false, _done = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.ears.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && mounted && !_done) Navigator.of(context).maybePop();
  }

  Future<void> _start() async {
    final s = await widget.ears.prepare();
    if (!mounted) return;
    setState(() => _state = s);
    if (s == EarsState.ready) await widget.ears.start(_heard);
  }

  void _heard(VoiceText t) {
    if (!mounted || _done) return;
    _dict.add(t);
    setState(() {});
    if (!t.isPhrase || _dict.text.isEmpty) return;
    final out = widget.parse(_dict.text);
    if (out == null) {
      setState(() => _missed = true);
      return;
    }
    _done = true;
    unawaited(HapticFeedback.mediumImpact());
    Navigator.of(context).pop(out);
  }

  @override
  Widget build(BuildContext context) {
    final text = _dict.text;
    TextStyle st(double size, {Color? c, FontWeight w = FontWeight.w700}) =>
        TextStyle(color: c ?? AppColors.text, fontSize: size, height: 1.25, fontWeight: w);
    return SafeArea(
      child: SingleChildScrollView(
        key: const ValueKey('say-sheet'),
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
                color: AppColors.create,
                shape: BoxShape.circle,
                border: Border.all(
                    color: AppColors.popupBg, width: 4, strokeAlign: BorderSide.strokeAlignOutside)),
            child: Icon(TablerIcons.microphone, size: 56, color: AppColors.bg),
          ),
          const SizedBox(height: 14),
          ...switch (_state) {
            null => [Text(tr.voicePreparing, textAlign: TextAlign.center, style: st(16))],
            EarsState.ready => [
                Text(text.isEmpty ? tr.roundListening : '«$text»',
                    key: const ValueKey('say-text'), textAlign: TextAlign.center, style: st(18, w: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(_missed ? tr.sayAgain(widget.hint) : tr.sayLike(widget.hint),
                    textAlign: TextAlign.center, style: st(15, c: AppColors.textMuted, w: FontWeight.w600)),
              ],
            EarsState.noModel => [VoiceOffer(onReady: _start)],
            EarsState.noMic => [Text(tr.voiceNoMic, textAlign: TextAlign.center, style: st(15))],
            EarsState.unavailable => [Text(tr.sayUnavailable, textAlign: TextAlign.center, style: st(15))],
          },
        ]),
      ),
    );
  }
}
