import 'package:vulyk_android/vulyk_android.dart';

import '../data/repository.dart';
import '../l10n/l10n.dart';
import '../logic/visit_reminders.dart';

/// Віджет «Почати обхід» на екрані телефона: один дотик - камера обходу (посилання vulyk://round), під назвою -
/// скільки вуликів пора оглянути.
abstract final class RoundWidgetText {
  static final link = Uri.parse('vulyk://round');

  /// Посилання віджета.
  static bool isRound(Uri? uri) => uri != null && uri.scheme == link.scheme && uri.host == link.host;

  static Future<void> update(Repository repo) async {
    if (!repo.db.isOpen) return;
    final now = DateTime.now();
    final due = (await repo.visitTargets()).where((t) => dueReminder(t, now: now) != null).length;
    await VulykAndroid.widget(title: tr.roundWidget, note: due == 0 ? null : tr.roundWidgetDue(due));
  }
}
