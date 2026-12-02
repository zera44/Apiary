import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';

/// Політика конфіденційності: сторінка в репозиторії (`privacy/index.html`,
/// GitHub Pages). Та сама адреса йде в Google Play Console (Політика
/// конфіденційності й «Безпека даних»). Інша адреса - `--dart-define=APIARY_PRIVACY_URL=…`.
const kPrivacyPolicyUrl = String.fromEnvironment(
  'APIARY_PRIVACY_URL',
  defaultValue: 'https://zera44.github.io/Apiary/privacy/',
);

/// Відкриває політику в браузері тією мовою, що в застосунку.
class PrivacyPolicy {
  /// Підміняється в тестах.
  @visibleForTesting
  static Future<bool> Function(Uri url) launch =
      (u) => launchUrl(u, mode: LaunchMode.externalApplication);

  /// Адреса сторінки: англійська - з `#en`, українська - без нічого.
  static Uri get url {
    final base = Uri.parse(kPrivacyPolicyUrl);
    return tr.languageCode == 'en' ? base.replace(fragment: 'en') : base;
  }

  /// true - браузер відкрився; false - не вдалося (тоді покажіть адресу текстом).
  static Future<bool> open() async {
    try {
      return await launch(url);
    } catch (_) {
      return false;
    }
  }
}
