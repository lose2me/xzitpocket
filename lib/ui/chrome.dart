import 'dart:math' show max;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/services.dart';

import 'kit.dart';

/// Keep the photo, crop and palette in the saved style. Only the visible
/// timetable switches to the system surface when the device goes dark.
Json visibleScheduleStyle(BuildContext context, Json style) {
  if (style.flag('hideDarkPhoto') &&
      style.str('wallpaper').isNotEmpty &&
      MediaQuery.platformBrightnessOf(context) == Brightness.dark) {
    return {...style}
      ..remove('wallpaper')
      ..remove('ink')
      ..remove('cardInk');
  }
  return style;
}

SystemUiOverlayStyle systemBars({required bool darkSurface}) =>
    (darkSurface ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
        .copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
          systemNavigationBarIconBrightness: darkSurface
              ? Brightness.light
              : Brightness.dark,
        );

/// Keep the editor preview, app bar, week header and glass buttons in sync.
/// A custom foreground only belongs to the timetable, never the settings menu.
class ScheduleChrome {
  factory ScheduleChrome(BuildContext context, Json style) {
    final explicit = style.integer('ink');
    final wall = style.str('wallpaper').isNotEmpty;
    final level = style.real('wallLuma', context.dark ? 0 : 1);
    final brightness = style.real('brightness', 1).clamp(0.0, 1.5);
    final light = brightness < 1
        ? level * brightness
        : level + (1 - level) * (brightness - 1);
    final mode = wall ? style.integer('wallTheme') : 1;
    final dark = switch (mode) {
      0 => light < 128 / 255,
      2 => false,
      3 => true,
      _ => context.dark,
    };
    return ScheduleChrome._(
      explicit != 0 || mode != 1,
      explicit != 0
          ? Color(explicit)
          : mode == 1
          ? context.ink
          : dark
          ? Colors.white
          : const Color(0xff141414),
      context.dark,
      context.glass == GlassMaterial.liquid,
      context.secondary,
      !wall && context.model.prefs.flag('monet') ? context.bg : null,
    );
  }
  const ScheduleChrome._(
    this.custom,
    this.ink,
    this.systemDark,
    this.liquid,
    this.secondary,
    this._dynamicBackground,
  );
  final Color? _dynamicBackground;
  final bool custom, systemDark, liquid;
  final Color ink, secondary;
  bool get dark => custom ? ink.computeLuminance() > .5 : systemDark;
  Color get muted => custom ? ink.withValues(alpha: .68) : secondary;
  Color? get glassTint => !custom
      ? null
      : dark
      ? const Color(0x66121212)
      : const Color(0x66fafafa);
  Color _film(double alpha) => (dark ? Colors.black : Colors.white).withValues(
    alpha: alpha.clamp(0.0, 1.0),
  );

  // The schedule applies the liquid adjustment after darkening. Today
  // applies it before darkening and boosts only the two header cards.
  Color courseSurface(Json style) {
    final base = style.real('opacity', .34) * (dark ? .8 : 1);
    return _film(base - .15 - (liquid ? .04 : 0));
  }

  Color surface(Json style, {bool highlight = false}) {
    final base = style.real('opacity', .34) - (liquid ? .04 : 0);
    final opacity = base.clamp(0.0, 1.0) * (dark ? .8 : 1);
    return _film(opacity + (highlight ? .15 : 0));
  }

  Color courseInk(Color tint, {required bool glass, required bool muted}) {
    if (muted) {
      if (glass) {
        return dark ? const Color(0x66ffffff) : const Color(0x4d000000);
      }
      return tint.withValues(alpha: dark ? .28 : .45);
    }
    if (!glass) return tint;
    final hsv = HSVColor.fromColor(tint);
    return hsv
        .withSaturation(hsv.saturation * (dark ? .5 : .84))
        .withValue((hsv.value + (dark ? .4 : .5)).clamp(.0, 1.0))
        .toColor();
  }

  Color get background =>
      _dynamicBackground ?? (dark ? Colors.black : const Color(0xfff7f7f7));
}

/// The same material settings are used by day cards, week cards and separators.
class ScheduleGlass extends StatelessWidget {
  const ScheduleGlass({
    super.key,
    required this.style,
    required this.radius,
    required this.tint,
    this.shared = true,
    required this.child,
  });
  final Json style;
  final double radius;
  final Color tint;
  final bool shared;
  final Widget child;
  @override
  Widget build(BuildContext context) => SoftGlass(
    radius: radius,
    shadow: false,
    card: true,
    trackPointer: false,
    useSharedBackdrop: shared,
    // Frost changes floating controls. Schedule cards keep their soft lens.
    material: switch (context.glass) {
      GlassMaterial.frost => GlassMaterial.soft,
      final mode => mode,
    },
    tint: tint,
    blur: style.real('blur', 12) / MediaQuery.devicePixelRatioOf(context),
    rim: style.flag('rim', true),
    edgeThickness: style.real('edgeThickness', 1),
    refraction: style.real('refraction', 5),
    child: child,
  );
}

/// Limit the readback on the first translucent frames. Once the bar reaches
/// 14% opacity the whole gradient, including the clear edge, is visible.
class _BarReveal extends CustomClipper<Rect> {
  _BarReveal(this.fade) : super(reclip: fade);
  final Animation<double> fade;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(
    0,
    0,
    size.width,
    size.height * (fade.value * 7).clamp(0.0, 1.0),
  );

  @override
  bool shouldReclip(_BarReveal old) => old.fade != fade;
}

/// Draw the material above the scrolling content, below the text and controls.
/// A stationary photo also needs blur. The buttons still follow the scroll.
class ScheduleBarShade extends StatelessWidget {
  const ScheduleBarShade({
    super.key,
    required this.height,
    required this.chrome,
    required this.wallpaper,
    this.week = false,
  });
  final double height;
  final bool week;
  final ScheduleChrome chrome;
  final bool wallpaper;

  @override
  Widget build(BuildContext context) {
    final solid = context.glass == GlassMaterial.solid;
    // An empty placeholder needs the same scroll treatment as a plain page.
    final fade = wallpaper && !solid && !GlassBackdrop.isLoadingOf(context)
        ? kAlwaysCompleteAnimation
        : NexioTopBarMaterial.progressOf(context);
    final coui = !solid && context.model.prefs.flag('couiBlur');
    final strip = height + (week ? 26 : 18) - (coui ? 8 : 0);
    return IgnorePointer(
      child: SizedBox(
        height: strip,
        child: ClipRect(
          clipper: solid ? null : _BarReveal(fade),
          child: FadeTransition(
            opacity: fade,
            child: solid
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0, .4, .7, 1],
                        colors: [
                          for (final alpha in const [.98, .92, .6, .0])
                            chrome.background.withValues(alpha: alpha),
                        ],
                      ),
                    ),
                  )
                : AppProgressiveBlur(color: chrome.background, tintOpacity: .2),
          ),
        ),
      ),
    );
  }
}

/// The week and comparison views share the same pinned date row. The
/// scrollbar includes the bar in its padding so cards can pass underneath.
class WeekScrollView extends StatelessWidget {
  const WeekScrollView({
    super.key,
    required this.chrome,
    required this.wallpaper,
    required this.barHeight,
    required this.wide,
    required this.bottom,
    this.weekdays,
    required this.child,
    this.controller,
    this.scrollKey,
  });
  final ScheduleChrome chrome;
  final bool wallpaper, wide;
  final double barHeight, bottom;
  final Widget? weekdays;
  final Widget child;
  final ScrollController? controller;
  final Key? scrollKey;

  static double weekdayHeight(bool wide) => wide ? 51 : 40;

  // The two dp gap belongs below the weekdays, outside the toolbar.
  static const weekdayGap = 2.0;
  static double gridTop(double barHeight, bool wide) =>
      barHeight + weekdayHeight(wide) + weekdayGap;

  @override
  Widget build(BuildContext context) {
    final daysHeight = weekdayHeight(wide);
    final header = gridTop(barHeight, wide);
    return Stack(
      fit: StackFit.expand,
      children: [
        SingleChildScrollView(
          dragStartBehavior: DragStartBehavior.down,
          key: scrollKey,
          controller: controller,
          physics: MiuixBounce.fromDown,
          padding: EdgeInsets.only(top: header, bottom: bottom),
          // A plain grid can move as one layer. Glass cards sample the
          // wallpaper at their new screen position on every scroll.
          child: wallpaper ? child : RepaintBoundary(child: child),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: ScheduleBarShade(
            height: header,
            week: true,
            chrome: chrome,
            wallpaper: wallpaper,
          ),
        ),
        if (weekdays != null)
          Positioned(
            left: 0,
            right: 0,
            top: barHeight,
            height: daysHeight,
            child: Listener(
              key: const ValueKey('weekday-row'),
              behavior: HitTestBehavior.opaque,
              child: weekdays,
            ),
          ),
      ],
    );
  }
}

class ScheduleGlyph extends StatelessWidget {
  const ScheduleGlyph(this.symbol, {super.key, required this.chrome});
  static const slot = 50.0; // 42 dp button and 4 dp on either side.
  final NexioSymbol symbol;
  final ScheduleChrome chrome;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 42,
    child: Stack(
      fit: StackFit.expand,
      children: [
        FadeTransition(
          opacity: NexioTopBarMaterial.progressOf(context),
          child: SoftGlass(
            radius: 24,
            control: GlassControl.toolbar,
            tint: chrome.glassTint,
            material: context.glass,
            child: const SizedBox.expand(),
          ),
        ),
        Center(
          child: NexioIcon(
            symbol,
            size: symbol == NexioSymbol.convertFile ? 27 : 23,
            color: chrome.custom
                ? chrome.ink
                : (chrome.dark ? Colors.white : Colors.black).withValues(
                    alpha: .85,
                  ),
          ),
        ),
      ],
    ),
  );
}

class ScheduleHeader extends StatelessWidget {
  const ScheduleHeader({
    super.key,
    required this.title,
    required this.chrome,
    required this.isWeek,
    required this.center,
    required this.actions,
    this.onTap,
    this.leading,
    this.compact = false,
  });
  final String title;
  final ScheduleChrome chrome;
  final bool isWeek, center, compact;
  static double extent(bool compact) => compact ? 47 : 52;
  final List<Widget> actions;
  final VoidCallback? onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    const end = 12.0;
    final trailing = end + actions.length * ScheduleGlyph.slot;
    // Reserve the same space on both sides even in comparison mode, where
    // the switch button is hidden but the weather alert stays on screen.
    final inset = leading == null ? trailing : max(112.0, trailing);
    return SizedBox(
      height: extent(compact),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: center
                ? inset
                : compact
                ? 16
                : 30,
            right: center ? inset : trailing,
            child: Align(
              alignment: center ? Alignment.center : Alignment.centerLeft,
              child: NexioPress(
                onTap: onTap,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          // Align the text baseline with the Android title.
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            title,
                            style: barTitle.copyWith(
                              color: chrome.ink,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 3),
                    Align(
                      // The 9 × 14 glyph is centered in a square icon path.
                      widthFactor: 9 / 14,
                      child: NexioIcon(
                        NexioSymbol.arrowUpDown,
                        size: 14,
                        color: chrome.ink.withValues(alpha: isWeek ? .6 : .5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (leading != null)
            Positioned(
              left: 16,
              width: inset - 16,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: leading!,
              ),
            ),
          Positioned(
            right: end,
            child: Row(children: actions),
          ),
        ],
      ),
    );
  }
}
