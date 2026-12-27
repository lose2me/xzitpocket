import 'package:material_color_utilities/material_color_utilities.dart'
    show Hct;
import '../domain/course.dart';
import 'kit.dart';

/// Theme construction includes tonal palettes. Cache both modes across
/// timetable edits and only build them again when a theme input changes.
class AppThemes {
  Object? _key;
  late ThemeData light, dark;

  void update(Json prefs) {
    final key = (
      prefs.flag('monet') ? prefs['systemColors'] : null,
      prefs.flag('predictive', true),
    );
    if (key == _key) return;
    _key = key;
    light = build(prefs, Brightness.light);
    dark = build(prefs, Brightness.dark);
  }

  static ThemeData build(Json prefs, Brightness brightness) {
    final colors = systemColors(prefs, brightness);
    final theme = nexioTheme(brightness: brightness, colorScheme: colors);
    return theme.copyWith(
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          ...theme.pageTransitionsTheme.builders,
          TargetPlatform.android: prefs.flag('predictive', true)
              ? const PredictiveBackPageTransitionsBuilder()
              : const FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }

  static ColorScheme? systemColors(Json prefs, Brightness brightness) {
    if (!prefs.flag('monet')) return null;
    final colors = object(object(prefs['systemColors'])[brightness.name]);
    if (colors['primary'] is! int) return null;
    final seed = ColorScheme.fromSeed(
      brightness: brightness,
      seedColor: Color(colors.integer('primary')),
    );
    Color? color(String key) =>
        colors[key] is int ? Color(colors.integer(key)) : null;
    return seed.copyWith(
      primary: color('primary'),
      secondary: color('secondary'),
      tertiary: color('tertiary'),
      secondaryContainer: color('secondaryContainer'),
      tertiaryContainer: color('tertiaryContainer'),
      onPrimary: color('onPrimary'),
      onPrimaryContainer: color('onPrimaryContainer'),
      onSecondaryContainer: color('onSecondaryContainer'),
      onTertiaryContainer: color('onTertiaryContainer'),
      surface: color('surface'),
      surfaceContainerLow: color('background'),
      onSurface: color('onSurface'),
      onSurfaceVariant: color('onSurfaceVariant'),
      outlineVariant: color('outlineVariant'),
    );
  }
}

typedef CourseColors = ({Color tint, Color text});

// Each Material scheme has only three course colors. Share the HCT conversion
// across visible weeks and let the old scheme go when the system palette changes.
final _coursePalettes = Expando<List<CourseColors>>();

List<CourseColors> _coursePalette(ColorScheme scheme) {
  final tone = scheme.brightness == Brightness.dark ? 80.0 : 40.0;
  CourseColors pair(Color seed, Color foreground) {
    final hct = Hct.fromInt(seed.toARGB32());
    return (
      tint: Color(Hct.from(hct.hue, hct.chroma, tone).toInt()),
      text: foreground,
    );
  }

  return [
    pair(scheme.primary, scheme.onPrimaryContainer),
    pair(scheme.secondaryContainer, scheme.onSecondaryContainer),
    pair(scheme.tertiaryContainer, scheme.onTertiaryContainer),
  ];
}

CourseColors? systemCourseColors(BuildContext context, CourseRecord? course) {
  if (course == null || !context.model.prefs.flag('monet')) return null;
  final scheme = Theme.of(context).colorScheme;
  final palette = _coursePalettes[scheme] ??= _coursePalette(scheme);
  return palette[course.tone];
}

/// Adapted from NexioSchedule's ScheduleColors.kt.
Color readableCourseText(Color preferred, Color background) {
  final backdrop = background.computeLuminance() + .05;
  final ink = preferred.computeLuminance() + .05;
  if (ink / backdrop >= 4.5 || backdrop / ink >= 4.5) return preferred;
  return backdrop / .05 >= 1.05 / backdrop ? Colors.black : Colors.white;
}
