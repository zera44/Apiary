import 'package:flutter/widgets.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import '../logic/app_part.dart';

/// Розділи «Налаштувань» (підпункти меню ☰).
enum SettingsPart {
  look(TablerIcons.palette),
  modules(TablerIcons.puzzle),
  templates(TablerIcons.template),
  account(TablerIcons.user);

  final IconData icon;
  const SettingsPart(this.icon);

  /// Розділи, видимі в меню. «Модулі» - рідкісне: вони в «Загальному» → «Додатково».
  /// «Шаблони» - це шаблони вуликів для карти: лише в «Обходах».
  static List<SettingsPart> get visible => [
        for (final p in values)
          if (p != modules && (p != templates || AppParts.current.value == AppPart.rounds)) p
      ];

  String get label => switch (this) {
        look => tr.settingsSecLook,
        modules => tr.settingsSecModules,
        templates => tr.settingsTabTemplates,
        account => tr.settingsSecAccount,
      };
}
