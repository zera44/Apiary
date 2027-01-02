import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import '../services/voice_input.dart';
import 'common.dart';
import 'theme.dart';

/// «Завантажити голос · 137 МБ»: один раз, далі працює без інтернету. Та сама кнопка в обході голосом, у знайомстві
/// й у налаштуваннях. Дотик під час завантаження - зупинити (докачується з того ж місця).
class VoiceOffer extends StatefulWidget {
  /// Голос готовий.
  final FutureOr<void> Function() onReady;

  /// Інший напис замість «Завантажити голос · 137 МБ».
  final String? label;
  const VoiceOffer({super.key, required this.onReady, this.label});

  @override
  State<VoiceOffer> createState() => _VoiceOfferState();
}

class _VoiceOfferState extends State<VoiceOffer> {
  final _voice = VoiceInput.instance;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_voice.fetching) unawaited(_join()); // уже качається (почали у знайомстві)
  }

  Future<void> _join() async {
    setState(() => _error = null);
    try {
      await _voice.fetch();
      if (mounted) await widget.onReady();
    } catch (e) {
      if (mounted) {
        setState(() => _error = isVoiceDownloadCancelled(e) ? tr.voiceDownloadPaused : voiceDownloadError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double?>(
        valueListenable: _voice.progress,
        builder: (context, p, _) => Column(mainAxisSize: MainAxisSize.min, children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(_error!,
                  key: const ValueKey('voice-offer-error'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          BigButton(
              key: const ValueKey('voice-offer'),
              icon: TablerIcons.microphone,
              text: p == null ? widget.label ?? tr.voiceModelOnce(kVoskModelMb) : tr.voiceDownloading((p * 100).round()),
              bg: AppColors.accent,
              onPressed: () => p == null ? unawaited(_join()) : _voice.stopFetch()),
        ]),
      );
}
