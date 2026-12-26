import '../domain/schedule.dart';
import '../domain/widget_appearance.dart';
import 'app_theme.dart';
import 'kit.dart';
import 'widget_wallpaper.dart';
import 'widget_preview_data.dart';

/// The same faces are used in the carousel, the flight and the editor.
class WidgetPreview extends StatelessWidget {
  const WidgetPreview(
    this.kind,
    this.style,
    this.data, {
    this.editing = false,
    super.key,
  });
  static const wide = 340.0, height = wide / 2.15;
  final WidgetKind kind;
  final Json style;
  final WidgetPreviewData data;
  final bool editing;

  @override
  Widget build(BuildContext context) {
    final night = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final photo = style.str(editing ? 'wallpaper' : 'image').isNotEmpty;
    final hidden = photo && night && style.flag('hideDarkPhoto');
    final dark =
        hidden ||
        switch (style.integer('theme')) {
          1 => false,
          2 => true,
          _ => night,
        };
    final opacity = style.real('opacity', .95).clamp(0.0, 1.0);
    final backdrop = photo && !hidden;
    final panel = hidden
        ? Colors.black
        : dark
        ? const Color(0xff1c1d20)
        : kind == WidgetKind.upcoming
        ? Colors.white
        : const Color(0xfff8f8f8);
    final custom = style.integer('ink');
    final ink = hidden
        ? Colors.white
        : custom != 0
        ? Color(custom)
        : dark
        ? Colors.white
        : const Color(0xff1d1d21);
    final width = kind.square ? height : wide;
    final primary = switch (kind) {
      WidgetKind.upcoming => data.upcoming,
      WidgetKind.schedule when data.advance => data.tomorrow,
      _ => data.today,
    };
    Widget day(PreviewDay value) => _WidgetDay(
      kind: kind,
      preview: data,
      day: value,
      scale: style.real('scale', 1).clamp(.8, 1.5),
      ink: ink,
      opacity: opacity,
      dark: dark,
    );

    return FittedBox(
      fit: BoxFit.contain,
      child: MediaQuery.withNoTextScaling(
        child: SizedBox(
          width: width,
          height: height,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: ShapeDecoration(
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(color: ink.withValues(alpha: opacity * .07)),
              ),
            ),
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (backdrop)
                    Opacity(
                      opacity: opacity,
                      child: WidgetWallpaper(style, editing: editing),
                    ),
                  NexioCard(
                    color: panel.withValues(
                      alpha: backdrop ? opacity * .4 : opacity,
                    ),
                    radius: 24,
                    children: [
                      SizedBox(
                        height: height,
                        child: Padding(
                          padding: EdgeInsets.all(
                            kind == WidgetKind.upcoming ? 14 : 10,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: day(primary)),
                              if (kind == WidgetKind.pair) ...[
                                const SizedBox(width: 8),
                                Expanded(child: day(data.tomorrow)),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WidgetDay extends StatelessWidget {
  const _WidgetDay({
    required this.kind,
    required this.preview,
    required this.day,
    required this.scale,
    required this.ink,
    required this.opacity,
    required this.dark,
  });
  final WidgetKind kind;
  final WidgetPreviewData preview;
  final PreviewDay day;
  final bool dark;
  final double scale, opacity;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final (:label, :items, :now, :today, :week) = day;
    final WidgetPreviewData(:compact, :sample, :showTeacher) = preview;
    final single = kind == WidgetKind.upcoming;
    final wide = kind == WidgetKind.schedule;
    final rows = single || scale > (wide ? 1.28 : 1.1) ? 1 : 2;
    final extra = items.length - rows;
    final muted = ink.withValues(alpha: ink.a * .57);
    Widget heading(String text) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        style: TextStyle(
          color: muted,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    bool current(Occurrence item) =>
        item.course != null &&
        !now.isBefore(item.start) &&
        now.isBefore(item.end);
    Color tint(Occurrence item) =>
        systemCourseColors(context, item.course)?.tint ?? Color(item.color);
    String info(Occurrence e) => [
      compact.room(e.room),
      if (showTeacher) e.teacher,
    ].where((s) => s.isNotEmpty).join(' ');

    Widget row(Occurrence e) {
      final active = current(e);
      final accent = tint(e);
      final background = active
          ? accent.withValues(alpha: .11 * opacity)
          : (dark ? const Color(0xff303034) : Colors.white).withValues(
              alpha: opacity,
            );
      final time = hm(e.span.start), end = hm(e.span.end);
      final details = [
        if (wide && e.course != null) context.section(e.course!),
        info(e),
      ].where((text) => text.isNotEmpty).join(' ');
      final caption = TextStyle(
        color: muted,
        fontSize: 12 * scale,
        height: 1.08,
      );
      final title = compact.course(e.title);
      String remaining() {
        final minutes = (e.end.difference(now).inSeconds / 60).ceil();
        return context.fmt('%d分钟结束', [minutes]);
      }

      return DecoratedBox(
        decoration: ShapeDecoration(
          color: background,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: wide ? 5 : 3),
          child: Row(
            children: [
              if (wide) ...[
                SizedBox(
                  width: 42,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$time\n$end',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12 * scale,
                        color: muted,
                        height: 1.16,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 7),
              ],
              Container(
                width: 4,
                margin: const EdgeInsets.symmetric(vertical: 3),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                      flex: 5,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14 * scale,
                          fontWeight: FontWeight.w600,
                          color: ink,
                          height: 1.14,
                        ),
                      ),
                    ),
                    if (!wide)
                      Flexible(
                        flex: 4,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '$time-$end',
                            semanticsLabel: active
                                ? "${context.tr('正在上课')} $time-$end"
                                : null,
                            style: caption,
                          ),
                        ),
                      ),
                    if (details.isNotEmpty)
                      Flexible(
                        flex: 4,
                        child: Text(
                          details,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: caption,
                        ),
                      ),
                  ],
                ),
              ),
              if (active && wide)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 105),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      remaining(),
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w600,
                        fontSize: 14 * scale,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    Widget next(Occurrence e) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: 130,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (current(e))
              Text(
                context.tr('正在上课'),
                style: TextStyle(fontSize: 12, color: tint(e)),
              ),
            Text(
              compact.course(e.title),
              style: TextStyle(
                fontSize: 17 * scale,
                fontWeight: FontWeight.w600,
                color: ink,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            for (final (icon, detail) in [
              (
                Icons.schedule_rounded,
                '${hm(e.span.start)} - ${hm(e.span.end)}',
              ),
              if (info(e).isNotEmpty)
                (Icons.location_on_rounded, sample ? e.room : info(e)),
            ])
              Row(
                children: [
                  Icon(icon, size: 13, color: muted),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: muted, fontSize: 12 * scale),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Flexible(
              child: Align(
                alignment: Alignment.centerLeft,
                child: heading(
                  sample && kind == WidgetKind.compact
                      ? context.weekday(5)
                      : label,
                ),
              ),
            ),
            if (extra > 0 && !single)
              heading('+$extra')
            else if (kind != WidgetKind.pair)
              heading(
                week < 1
                    ? context.tr('未开学')
                    : !sample && context.read.span.onBreak(week)
                    ? context.tr('放假中')
                    : context.week(week),
              ),
          ],
        ),
        if (items.isEmpty)
          Expanded(
            child: Center(
              child: Text(
                context.fmt('%s暂无安排', [context.tr(today ? '今日' : '明日')]),
                style: TextStyle(color: muted, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ),
          )
        else if (single) ...[
          Expanded(child: next(items.first)),
          if (extra > 0)
            Row(
              children: [
                if (sample)
                  Flexible(child: heading(context.tr('还剩 2 节课')))
                else
                  heading('+$extra'),
                for (final e in items.skip(sample ? 0 : 1).take(6))
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.only(left: 4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tint(e),
                    ),
                  ),
              ],
            ),
        ] else
          for (final e in items.take(rows)) ...[
            const SizedBox(height: 7),
            Expanded(child: row(e)),
          ],
      ],
    );
  }
}
