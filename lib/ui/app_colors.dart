import 'package:flutter/widgets.dart';
import 'package:flutter_miuix/miuix.dart';

@immutable
class AppSemanticColors {
  final Color success;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color warning;
  final Color warningContainer;
  final Color onWarningContainer;
  final Color info;
  final Color infoContainer;
  final Color onInfoContainer;
  final Color holidayBackground;
  final Color holidayForeground;
  final Color makeupBackground;
  final Color makeupForeground;
  final Color timetableForeground;
  final Color timetableMutedForeground;

  const AppSemanticColors({
    required this.success,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.info,
    required this.infoContainer,
    required this.onInfoContainer,
    required this.holidayBackground,
    required this.holidayForeground,
    required this.makeupBackground,
    required this.makeupForeground,
    required this.timetableForeground,
    required this.timetableMutedForeground,
  });
}

extension AppSemanticTheme on MiuixThemeData {
  AppSemanticColors get semantic =>
      brightness == Brightness.dark ? _dark : _light;
}

const _light = AppSemanticColors(
  success: Color(0xFF15803D),
  successContainer: Color(0xFFDCFCE7),
  onSuccessContainer: Color(0xFF14532D),
  warning: Color(0xFFA16207),
  warningContainer: Color(0xFFFEF3C7),
  onWarningContainer: Color(0xFF78350F),
  info: Color(0xFF1D4ED8),
  infoContainer: Color(0xFFE0ECFF),
  onInfoContainer: Color(0xFF173B7A),
  holidayBackground: Color(0xFFE8F7ED),
  holidayForeground: Color(0xFF176B38),
  makeupBackground: Color(0xFFFFF1E6),
  makeupForeground: Color(0xFF9A3412),
  timetableForeground: Color(0xFF172033),
  timetableMutedForeground: Color(0xFF475569),
);

const _dark = AppSemanticColors(
  success: Color(0xFF4ADE80),
  successContainer: Color(0xFF14532D),
  onSuccessContainer: Color(0xFFDCFCE7),
  warning: Color(0xFFFBBF24),
  warningContainer: Color(0xFF451A03),
  onWarningContainer: Color(0xFFFEF3C7),
  info: Color(0xFF60A5FA),
  infoContainer: Color(0xFF182B4D),
  onInfoContainer: Color(0xFFC8DCFF),
  holidayBackground: Color(0xFF143A27),
  holidayForeground: Color(0xFF8BE0A8),
  makeupBackground: Color(0xFF482415),
  makeupForeground: Color(0xFFFFB27A),
  timetableForeground: Color(0xFFE5E7EB),
  timetableMutedForeground: Color(0xFF94A3B8),
);
