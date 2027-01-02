import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/repository.dart';
import '../services/feedback.dart';
import '../ui/common.dart';
import '../ui/nav_drawer.dart';
import '../ui/theme.dart';
import '../l10n/l10n.dart';
import '../tutorial/guided.dart';
import '../ui/keyboard_dialog.dart';

/// Зворотний зв'язок (пункт бічного меню): поле для тексту, який
/// надсилається листом розробникам (див. [FeedbackService]).
class FeedbackScreen extends StatefulWidget {
  /// Відправник — підміняється в тестах.
  final Future<FeedbackResult> Function(String message) send;
  /// Для меню навігації (немає - у шапці стрілка «назад»).
  final Repository? repo;
  const FeedbackScreen({super.key, this.send = FeedbackService.send, this.repo});

  static String get intro => tr.feedbackIntro;

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _ctrl = TextEditingController();
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) {
      setState(() => _error = tr.feedbackTooShort);
      return;
    }
    if (_sending) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _sending = true;
    });
    final result = await widget.send(text);
    if (!mounted) return;
    setState(() => _sending = false);
    if (result == FeedbackResult.sent) {
      _ctrl.clear();
      // без окремого вікна з «Гаразд»: коротке повідомлення внизу й назад
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: SnackText(tr.feedbackThanks, kind: SnackKind.done)),
      );
      Navigator.of(context).pop();
      return;
    }
    await _showFailure(text, notConfigured: result == FeedbackResult.notConfigured);
  }

  /// Не вдалося надіслати: текст лишається в полі, а його можна скопіювати й
  /// надіслати з пошти вручну.
  Future<void> _showFailure(String text, {required bool notConfigured}) {
    final reason = notConfigured
        ? tr.feedbackNotConfigured
        : tr.feedbackSendFailed;
    return showAppDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr.notSent),
        content: Text(
          tr.feedbackCopyHint(reason, notConfigured, FeedbackService.email),
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.text),
        ),
        actions: [
          KeyboardTuck(child: Row(children: [
            Expanded(
              child: PillButton(
                text: tr.copyAction,
                bg: AppColors.neutralBtn,
                fg: AppColors.text,
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(
                      text: tr.feedbackTo(FeedbackService.email, text)));
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: SnackText(tr.feedbackCopied, kind: SnackKind.done)),
                    );
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PillButton(
                  text: tr.ok, bg: AppColors.accent, onPressed: () => Navigator.pop(ctx)),
            ),
          ])),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repo;
    return Scaffold(
      drawer: repo == null ? null : NavDrawer(repo: repo, current: NavSection.feedback),
      body: SafeArea(
        child: Stack(children: [
          ScreenColumn(children: [
            widget.repo == null
                ? TopBar(title: tr.feedbackTitle, onBack: () => Navigator.pop(context))
                : NavTopBar(title: tr.feedbackTitle),
            // усе гортається: з клавіатурою на невисокому телефоні пояснення, поле й кнопка не вміщуються
            Expanded(child: LayoutBuilder(builder: (context, box) => SingleChildScrollView(child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Text(
                FeedbackScreen.intro,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.text, fontSize: 15, height: 1.35),
              ),
            ),
            // поле не на весь екран: до 260 заввишки, «Надіслати» - одразу під ним
            // (і в уроці картка пасічника не лягає на поле)
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  height: (box.maxHeight - 200).clamp(110.0, 260.0),
                  child: TourTarget('feedback-input', child: TextField(
                  controller: _ctrl,
                  autofocus: true,
                  expands: true,
                  maxLines: null,
                  minLines: null,
                  maxLength: FeedbackService.maxLength,
                  textAlignVertical: TextAlignVertical.top,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(color: AppColors.text),
                  decoration: InputDecoration(hintText: tr.yourMessage),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                )),
                ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_error!, style: TextStyle(color: AppColors.danger, fontSize: 12.5)),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: TourTarget('feedback-send', child: PillButton(
                text: _sending ? tr.sending : tr.send,
                bg: AppColors.accent,
                height: 50,
                radius: 16,
                width: double.infinity,
                onPressed: _sending ? null : _send,
              )),
            ),
            // урок: поле нижче, «Надіслати» - над карткою пасічника (на малому
            // екрані запас стискається разом із полем, без переповнення)
            const LessonSlack(),
            ])))),
          ]),
          const Positioned.fill(child: ScreenFrame()),
        ]),
      ),
    );
  }
}
