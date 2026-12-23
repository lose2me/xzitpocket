import '../domain/grid.dart';
import 'agenda_marks.dart';
import 'app_theme.dart';
import 'chrome.dart';
import 'course_label.dart';
import 'kit.dart';

class ScheduleCard extends StatelessWidget {
  const ScheduleCard({
    super.key,
    required this.block,
    required this.style,
    required this.wallpaper,
    this.textScale = 1,
    this.active = false,
    this.stacked = false,
    this.floating = false,
    this.onTap,
    this.onLongPress,
  });
  final Block block;
  final Json style;
  final bool wallpaper, active, stacked, floating;
  final double textScale;
  final VoidCallback? onTap, onLongPress;
  @override
  Widget build(BuildContext context) {
    final e = block.first;
    final muted = block.muted;
    final glass = wallpaper && context.glass != GlassMaterial.solid;
    final dynamicColors = muted ? null : systemCourseColors(context, e.course);
    final original = dynamicColors?.tint ?? e.tintOf(context);
    final inactive = context.model.prefs.flag('monet')
        ? context.actionColor
        : const Color(0xff9e9e9e);
    final base = muted ? inactive : original;
    final chrome = ScheduleChrome(context, style);
    final radius = style.real('radius', 10).clamp(0.0, 48.0);
    final alpha = (style.real('colorStrength', .12) * (glass ? 1.3 : 1)).clamp(
      0.0,
      1.0,
    );
    final color = base.withValues(alpha: muted ? alpha * .7 : alpha);
    final tint = style.str('wallpaper').isEmpty
        ? color
        : Color.alphaBlend(color, chrome.surface(style));
    Color foreground() {
      if (muted) return chrome.courseInk(base, glass: glass, muted: true);
      if (style.flag('solidText')) {
        return (chrome.dark ? Colors.white : Colors.black).withValues(
          alpha: .74,
        );
      }
      final custom = style.integer('cardInk');
      if (custom != 0) return Color(custom);
      if (dynamicColors == null) {
        return chrome.courseInk(base, glass: glass, muted: false);
      }
      return readableCourseText(
        dynamicColors.text,
        Color.alphaBlend(tint, chrome.background),
      );
    }

    Widget content = CourseLabel(
      floating: floating,
      block: block,
      style: style,
      foreground: foreground(),
      tint: original,
      textScale: textScale,
    );
    if (stacked && block.covered > 0) {
      content = block.height - block.covered < 12
          ? const SizedBox.expand()
          : Padding(
              padding: EdgeInsets.only(top: block.covered),
              child: content,
            );
    }
    if (e.agenda?.exam == false) {
      content = AgendaStripe(color: original, child: content);
    }
    if (wallpaper) {
      content = ScheduleGlass(
        style: style,
        radius: radius,
        tint: tint,
        child: content,
      );
    } else {
      content = ClipRSuperellipse(
        borderRadius: BorderRadius.circular(radius),
        // Same backing as the timetable. A translucent foreground alone
        // lets text on partly covered cards show through the new card.
        child: ColoredBox(
          color: style.str('wallpaper').isEmpty
              ? Color.alphaBlend(color, chrome.background)
              : tint,
          child: content,
        ),
      );
    }
    return NexioPress(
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
                      color: context.accent.withValues(alpha: alpha),
                      width: 2,
                      strokeAlign: BorderSide.strokeAlignOutside,
                    ),
                  ),
                ),
                child: child,
              ),
      ),
    );
  }
}
