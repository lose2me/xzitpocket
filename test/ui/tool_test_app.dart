import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xzitpocket/ui/app_theme.dart';

Widget toolTestApp({required Widget home}) => MaterialApp(
  localizationsDelegates: FLocalizations.localizationsDelegates,
  supportedLocales: FLocalizations.supportedLocales,
  builder: (context, child) => FTheme(data: AppTheme.light, child: child!),
  home: home,
);
