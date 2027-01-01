import '../domain/widget_appearance.dart';
import 'kit.dart';
import 'widget_wallpaper.dart';

typedef _Lesson = ({
  String title,
  String start,
  String end,
  String info,
  String room,
  int color,
});
const _math = (
  title: '高等数学',
  start: '08:00',
  end: '09:35',
  info: 'A301｜张老师',
  room: 'A301',
  color: 0xff4caf50,
);
const _today = [
  _math,
  (
    title: '大学英语',
    start: '14:00',
    end: '15:35',
    info: 'B205｜李老师',
    room: 'B205',
    color: 0xff2196f3,
  ),
];
const _tomorrow = [
  (
    title: '线性代数',
    start: '08:00',
    end: '09:35',
    info: 'C102｜王老师',
    room: 'C102',
    color: 0xffff9800,
  ),
  (
    title: '大学物理',
    start: '10:00',
    end: '11:35',
    info: 'D203｜赵老师',
    room: 'D203',
    color: 0xff9c27b0,
  ),
];
const _small = [
  _math,
  (
    title: '大学物理',
    start: '09:55',
    end: '11:30',
    info: 'D203｜赵老师',
    room: 'D203',
    color: 0xffff9800,
  ),
];

/// The same faces are used in the carousel, the flight and the editor.
class WidgetPreview extends StatelessWidget {
  const WidgetPreview(this.kind, this.style, {this.editing = false, super.key});
  static const wide = WidgetKind.previewWidth,
      height = wide / WidgetKind.wideAspect;
  final WidgetKind kind;
  final Json style;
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
    final opacity = style.real('opacity', 1).clamp(0.0, 1.0);
    final backdrop = photo && !hidden;
    final panel = hidden
        ? Colors.black
        : dark
        ? const Color(0xff1a1a1a)
        : kind == WidgetKind.upcoming
        ? Colors.white
        : const Color(0xfff7f7f7);
    final custom = style.integer('ink');
    final ink = hidden
        ? Colors.white
        : custom != 0
        ? Color(custom)
        : dark
        ? Colors.white
        : Colors.black;
    final nameColor = hidden || custom != 0
        ? ink
        : dark
        ? const Color(0xffeeeeee)
        : const Color(0xff1a1a1a);
    final width = kind.square ? height : wide;
    Widget day({bool tomorrow = false}) => _WidgetDay(
      kind: kind,
      tomorrow: tomorrow,
      scale: style.real('scale', 1).clamp(.8, 1.5),
      ink: ink,
      nameColor: nameColor,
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
                borderRadius: BorderRadius.circular(22),
                side: BorderSide(color: ink.withValues(alpha: opacity * .07)),
              ),
            ),
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(22),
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
                    radius: 22,
                    children: [
                      SizedBox(
                        height: height,
                        child: Padding(
                          padding: switch (kind) {
                            WidgetKind.schedule => const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 9,
                            ),
                            WidgetKind.upcoming => const EdgeInsets.all(14),
                            _ => const EdgeInsets.all(9),
                          },
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: day()),
                              if (kind == WidgetKind.pair) ...[
                                const SizedBox(width: 8),
                                Expanded(child: day(tomorrow: true)),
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
    required this.tomorrow,
    required this.scale,
    required this.ink,
    required this.nameColor,
    required this.opacity,
    required this.dark,
  });
  final WidgetKind kind;
  final bool tomorrow;
  final bool dark;
  final double scale, opacity;
  final Color ink, nameColor;

  @override
  Widget build(BuildContext context) {
    final items = tomorrow
        ? _tomorrow
        : kind == WidgetKind.compact
        ? _small
        : _today;
    final label = kind.square
        ? context.weekday(5)
        : context.tr(tomorrow ? '明天 / 周六' : '今天 / 周五');
    final single = kind == WidgetKind.upcoming;
    final wide = kind == WidgetKind.schedule;
    final rows = single || scale > (wide ? 1.28 : 1.1) ? 1 : 2;
    final timeColor = ink.withValues(alpha: ink.a * 8 / 15);
    final info = ink.withValues(alpha: ink.a / 3);
    Widget heading(String text) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        style: TextStyle(
          color: ink.withValues(alpha: ink.a * (single ? .6 : 7 / 15)),
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    Widget row(_Lesson e) {
      final active =
          !tomorrow && (kind == WidgetKind.compact ? e == _math : e != _math);
      final accent = Color(e.color);
      final base = dark ? const Color(0xff262626) : Colors.white;
      final activeColor = kind == WidgetKind.compact
          ? dark
                ? const Color(0xff1b2730)
                : const Color(0xffe1edf7)
          : Color.alphaBlend(const Color(0x1a2196f3), base);
      final background = (active ? activeColor : base).withValues(
        alpha: opacity,
      );
      final time = e.start, end = e.end;
      final details = context.tr(
        wide
            ? e == _math
                  ? '第1-2节｜A301｜张老师'
                  : '第5-6节｜B205｜李老师'
            : e.info,
      );
      final caption = TextStyle(
        color: info,
        fontSize: 12 * scale,
        fontWeight: FontWeight.w500,
        height: wide ? 1.18 : 1.08,
      );
      final title = context.tr(e.title);
      return DecoratedBox(
        decoration: ShapeDecoration(
          color: background,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(wide ? 12 : 14),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: wide ? 12 : 8,
            vertical: wide ? 4 : 3,
          ),
          child: Row(
            children: [
              if (wide) ...[
                SizedBox(
                  width: 35,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(
                      TextSpan(
                        style: caption.copyWith(height: 1.3),
                        children: [
                          TextSpan(
                            text: time,
                            style: TextStyle(color: timeColor),
                          ),
                          TextSpan(text: '\n$end'),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Container(
                width: 4,
                height: wide ? 32 : null,
                margin: wide ? null : const EdgeInsets.symmetric(vertical: 3),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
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
                          fontWeight: FontWeight.w500,
                          color: nameColor,
                          height: wide ? 1.28 : 1.14,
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
                            style: caption.copyWith(color: timeColor),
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
              if (active && wide) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 105),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      context.tr('25分钟结束'),
                      style: TextStyle(
                        color: dark ? const Color(0xff42a5f5) : accent,
                        fontWeight: FontWeight.w500,
                        fontSize: 14 * scale,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    Widget next(_Lesson e) {
      final style = TextStyle(
        color: timeColor,
        fontSize: 14 * scale,
        fontWeight: FontWeight.w500,
        height: 1.2,
      );
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: WidgetPreview.height - 28,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.tr(e.title),
                style: TextStyle(
                  fontSize: 17 * scale,
                  fontWeight: FontWeight.w500,
                  height: 1.25,
                  color: nameColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              for (final (icon, detail) in [
                (Icons.access_time_filled_rounded, '${e.start} - ${e.end}'),
                (Icons.location_on_rounded, e.room),
              ]) ...[
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(
                      icon,
                      size: 12,
                      color: ink.withValues(alpha: ink.a * .20),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: single ? 0 : 4),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: heading(label),
                ),
              ),
              if (kind != WidgetKind.pair) heading(context.week(10)),
            ],
          ),
        ),
        if (single) ...[
          Expanded(child: next(_math)),
          Row(
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    context.tr('还剩 2 节课'),
                    style: TextStyle(color: info, fontSize: 12),
                  ),
                ),
              ),
              for (final e in _today)
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.only(left: 4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(e.color),
                  ),
                ),
            ],
          ),
        ] else
          for (final e in items.take(rows)) ...[
            SizedBox(height: wide ? 8 : 7),
            Expanded(child: row(e)),
          ],
      ],
    );
  }
}
