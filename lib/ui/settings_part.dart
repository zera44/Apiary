import 'package:flutter/widgets.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';
import '../logic/modules.dart';

/// Розділи «Налаштувань» (підпункти меню ☰).
enum SettingsPart {
  look(TablerIcons.palette),
  modules(TablerIcons.puzzle),
  assistant(TablerIcons.robot),
  templates(TablerIcons.template),
  account(TablerIcons.user),
  data(TablerIcons.database),
  about(TablerIcons.info_circle);

  final IconData icon;
  const SettingsPart(this.icon);

  /// Розділи, видимі в меню: налаштування помічника - лише з модулем «Помічник ШІ».
  static List<SettingsPart> get visible =>
      [for (final p in values) if (p != assistant || Modules.has(AppModule.ai)) p];

  String get label => switch (this) {
        look => tr.settingsSecLook,
        modules => tr.settingsSecModules,
        assistant => tr.settingsSecAssistant,
        templates => tr.settingsTabTemplates,
        account => tr.settingsTabAccount,
        data => tr.settingsSecData,
        about => tr.settingsSecAbout,
      };
}
