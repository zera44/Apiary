import 'package:flutter/widgets.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../l10n/l10n.dart';

/// Розділи «Налаштувань» (підпункти меню ☰).
enum SettingsPart {
  look(TablerIcons.palette),
  modules(TablerIcons.puzzle),
  templates(TablerIcons.template),
  account(TablerIcons.user);

  final IconData icon;
  const SettingsPart(this.icon);

  /// Розділи, видимі в меню (налаштування помічника - у «Модулях», під його карткою).
  static List<SettingsPart> get visible => values;

  String get label => switch (this) {
        look => tr.settingsSecLook,
        modules => tr.settingsSecModules,
        templates => tr.settingsTabTemplates,
        account => tr.settingsSecAccount,
      };
}
