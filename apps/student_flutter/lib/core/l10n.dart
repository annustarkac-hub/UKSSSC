import 'package:cupertino_ui/cupertino_ui.dart' as cupertino show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';

/// Material/Cupertino localizations now live in material_ui/cupertino_ui; the
/// gen-l10n default list still points at the deprecated flutter_localizations
/// classes, which do not satisfy material_ui widgets (e.g. AppBar in Hindi).
const List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates = [
  AppLocalizations.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  cupertino.GlobalCupertinoLocalizations.delegate,
];
