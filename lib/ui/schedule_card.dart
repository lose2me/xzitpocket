import '../domain/grid.dart';
import '../domain/schedule.dart';
import 'agenda_marks.dart';
import 'app_theme.dart';
import 'chrome.dart';
import 'card_origins.dart';
import 'course_label.dart';
import 'kit.dart';

/// Grid, expanded and side-by-side cards use the same backing and tint.
/// Custom text overrides apply to the compact timetable only.
class ScheduleCardPaint {
  const ScheduleCardPaint._(this.tint, this.ink, this.surface, this.glass);

  final Color tint, ink, surface;
  final bool glass;

  factory ScheduleCardPaint.expanded(
    BuildContext context,
    Occurrence item,
    Json style,
  ) => ScheduleCardPaint(
    context,
    item,
    style,
    wallpaper:
        style.str('wallpaper').isNotEmpty && style.flag('cardGlass', true),
    expanded: true,
  );

  factory ScheduleCardPaint(
    BuildContext context,
    Occurrence e,
    Json style, {
    required bool wallpaper,
    bool expanded = false,
  }) {
    final muted = e.inactive || e.cancelled;
    final glass = wallpaper && context.glass != GlassMaterial.solid;
    final dynamicColors = muted ? null : systemCourseColors(context, e.course);
    final original = dynamicColors?.tint ?? e.tintOf(context);
    final inactive = context.model.prefs.flag('monet')
        ? context.actionColor
        : const Color(0xff9e9e9e);
    final base = muted ? inactive : original;
    final chrome = ScheduleChrome(context, style);
    final alpha = (style.real('colorStrength', .12) * (glass ? 1.3 : 1)).clamp(
      0.0,
      1.0,
    );
    final color = base.withValues(alpha: muted ? alpha * .7 : alpha);
    final tint = style.str('wallpaper').isEmpty
        ? color
        : Color.alphaBlend(color, chrome.surface(style));
    Color foreground() {
      if (muted) {
        if (expanded) {
          return chrome.dark
              ? Colors.white.withValues(alpha: .88)
              : Colors.black.withValues(alpha: .82);
        }
        return chrome.courseInk(base, glass: glass, muted: true);
      }
      if (!expanded && style.flag('solidText')) {
        return (chrome.dark ? Colors.white : Colors.black).withValues(
          alpha: .74,
        );
      }
      final custom = style.integer('cardInk');
      if (!expanded && custom != 0) return Color(custom);
      if (dynamicColors == null) {
        return chrome.courseInk(base, glass: glass, muted: false);
      }
      return readableCourseText(
        dynamicColors.text,
        Color.alphaBlend(tint, chrome.background),
      );
    }

    final surface = !wallpaper && style.str('wallpaper').isEmpty
        ? Color.alphaBlend(color, chrome.background)
        : tint;
    final ink = foreground();
    if (MediaQuery.highContrastOf(context)) {
      // A photograph can change luminance inside a single glyph. Give the
      // card a known backing without mutating the selected photo or ink.
      final opaque = Color.alphaBlend(surface, chrome.background);
      final text = readableCourseText(Color.alphaBlend(ink, opaque), opaque);
      return ScheduleCardPaint._(original, text, opaque, false);
    }
    return ScheduleCardPaint._(original, ink, surface, wallpaper);
  }

  Widget wrap(Json style, double radius, Widget child) {
    if (glass) {
      return ScheduleGlass(
        style: style,
        radius: radius,
        tint: surface,
        child: child,
      );
    }
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(color: surface, child: child),
    );
  }
}

class ScheduleCard extends StatelessWidget {
  const ScheduleCard({
    super.key,
    required this.block,
    required this.style,
    required this.wallpaper,
    this.textScale = 1,
    this.active = false,
    this.floating = false,
    this.onTap,
    this.onLongPress,
  });
  final Block block;
  final Json style;
  final bool wallpaper, active, floating;
  final double textScale;
  final VoidCallback? onTap, onLongPress;
  @override
  Widget build(BuildContext context) {
    final e = block.first;
    final paint = ScheduleCardPaint(context, e, style, wallpaper: wallpaper);
    final radius = style.real('radius', 10).clamp(0.0, 48.0);
    Widget content = CourseLabel(
      floating: floating,
      block: block,
      style: style,
      foreground: paint.ink,
      tint: paint.tint,
      textScale: textScale,
    );
    if (e.agenda?.exam == false) {
      content = AgendaStripe(color: paint.tint, child: content);
    }
    content = paint.wrap(style, radius, content);
    return CardOrigin(
      e,
      child: NexioPress(
        onTap: onTap,
        onLongPress: onLongPress,
        label: [
          e.title,
          context.timeSpan(e.span),
          if (style.flag('room', true) && e.room.isNotEmpty) e.room,
        ].join(' '),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: active ? 1 : 0),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : Duration(milliseconds: active ? 260 : 200),
          curve: Curves.fastOutSlowIn,
          child: content,
          builder: (context, alpha, child) => alpha == 0
              ? child!
              : DecoratedBox(
                  key: ValueKey('live-${e.id}'),
                  position: DecorationPosition.foreground,
                  decoration: ShapeDecoration(
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(radius),
                      side: BorderSide(
                        color: context.scheduleAccent.withValues(alpha: alpha),
                        width: 2,
                        strokeAlign: BorderSide.strokeAlignOutside,
                      ),
                    ),
                  ),
                  child: child,
                ),
        ),
      ),
    );
  }
}
