import 'package:flutter/widgets.dart';

import '../core/locale_controller.dart';
import 'app_localizations.dart';
import 'bn_map.dart';

export 'app_localizations.dart';

/// App copy helper: Bangla mode returns BN overrides; English mode returns the EN literal.
class L10n {
  static AppLocalizations of(BuildContext context) => AppLocalizations.of(context);

  static String t(String english) {
    if (LocaleController.instance.languageCode != 'bn') return english;
    return kBnOverrides[english] ?? english;
  }
}

extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);

  String tr(String english) => L10n.t(english);
}
