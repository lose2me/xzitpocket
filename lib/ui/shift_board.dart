import 'dart:math' as math;
import 'package:flutter/services.dart';
import '../domain/shift.dart';
import 'kit.dart';
import 'chrome.dart';

class ShiftBoard extends StatelessWidget {
  const ShiftBoard({
    super.key,
    required this.week,
    required this.now,
    required this.barHeight,
  });
  final double barHeight;
  final int week;
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final data = m.comparison(week);
    final labels = data.labels(
      data.dates.contains(now.date) ? now.date : data.dates.first,
    );
    final extra = data.days.any(
      (day) => day.isNotEmpty && day.last.last > data.count,
    );
    final style = visibleScheduleStyle(context, m.style);
    final chrome = ScheduleChrome(context, style);
    final text = chrome.ink;
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 600;
        final rail = wide ? 53.0 : 36.0;
        final width = (box.maxWidth - rail) / data.days.length;
        final row = m.style
            .real(
              'rowHeight',
              wide
                  ? ((box.maxHeight - barHeight - 130) / data.count).clamp(
                      54.0,
                      98.0,
                    )
                  : 54,
            )
            .clamp(36.0, 150.0);
        final offsets = <double>[0];
        final separators = <({double y, String label})>[];
        var y = 0.0;
        for (int n = 1; n <= data.count; n++) {
          if (n > 1 && data.period(n) != data.period(n - 1)) {
            separators.add((y: y, label: data.period(n) == 1 ? '午休' : '晚休'));
            y += 24;
          }
          offsets.add(y);
          y += row;
        }
        if (extra) {
          offsets.add(y);
          y += row;
        }
        Widget label(
          String name, {
          bool bold = false,
          Color? color,
          double? size,
        }) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            name,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
              height: 1.16,
              fontSize: size ?? (wide ? 15 : 13.5),
              color: color ?? text,
            ),
          ),
        );
        return WeekScrollView(
          chrome: chrome,
          wallpaper: style.str('wallpaper').isNotEmpty,
          barHeight: barHeight,
          wide: wide,
          bottom: MediaQuery.paddingOf(context).bottom + 110,
          weekdays: Row(
            children: [
              SizedBox(width: rail),
              for (final d in data.dates)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      label(
                        context.weekday(
                          d.weekday,
                          short: Strings.of(context) == 3,
                        ),
                        bold: true,
                        color: d == now.date ? context.accent : text,
                      ),
                      label(
                        d.shortDate,
                        size: wide ? 13 : 11,
                        color: d == now.date ? context.accent : chrome.muted,
                      ),
                    ],
                  ),
                ),
            ],
          ),
          child: SizedBox(
            height: y,
            child: Stack(
              children: [
                for (final div in separators)
                  Positioned(
                    top: div.y + 2,
                    height: 20,
                    left: 4,
                    right: 4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: text.withValues(alpha: .04),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: label(
                          context.tr(div.label),
                          color: chrome.muted,
                          size: 11,
                        ),
                      ),
                    ),
                  ),
                for (int n = 1; n < offsets.length; n++)
                  Positioned(
                    left: 0,
                    width: rail,
                    top: offsets[n] + 2,
                    height: row - 4,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          label(n > data.count ? context.tr('其他') : '$n'),
                          if (labels[n] case final item?) ...[
                            label(
                              hm(item.span.start),
                              size: wide ? 12 : 10,
                              color: chrome.muted,
                            ),
                            label(
                              hm(item.span.end),
                              size: wide ? 12 : 10,
                              color: chrome.muted,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                for (int day = 0; day < data.days.length; day++)
                  for (final block in data.days[day])
                    Positioned(
                      top: offsets[block.first] + 2,
                      left: rail + day * width + 2,
                      width: math.max(1, width - 4),
                      height: row * (block.last - block.first + 1) - 4,
                      child: _ShiftCell(block, wide),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ShiftCell extends StatelessWidget {
  const _ShiftCell(this.block, this.wide);
  final ShiftBlock block;
  final bool wide;

  void _details(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.bg,
    barrierColor: Colors.black.withValues(alpha: .2),
    clipBehavior: Clip.antiAlias,
    constraints: const BoxConstraints(maxWidth: 620),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
    ),
    builder: (c) => ListView(
      shrinkWrap: true,
      physics: bounce,
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        MediaQuery.viewPaddingOf(c).bottom,
      ),
      children: [
        Center(
          child: Container(
            width: 46,
            height: 4,
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: c.ink.withValues(alpha: .2),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        const SheetTitle('课表详情'),
        for (final e in block.events) ...[
          NexioCard(
            children: [
              NexioTile(
                e.source,
                subtitle: '${e.title} ${c.section(e.course!)}',
                chevron: false,
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final names = block.sources;
    final accent = context.model.prefs.flag('monet')
        ? context.accent
        : const Color(0xff2196f3);
    final ink = accent.withValues(alpha: context.dark ? .90 : .85);
    return NexioPress(
      label: names.join(' '),
      onTap: () {
        if (context.read.prefs.flag('haptic', true)) {
          HapticFeedback.selectionClick();
        }
        _details(context);
      },
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: accent.withValues(alpha: context.dark ? .16 : .14),
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(wide ? 13 : 10),
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                child: LayoutBuilder(
                  builder: (c, box) {
                    final font = wide ? 14.0 : 13.0;
                    final line = MediaQuery.textScalerOf(c).scale(font) * 1.08;
                    final visible = math.max(1, (box.maxHeight / line).floor());
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: box.maxWidth,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final name in names.take(visible))
                                Text(
                                  name,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                  style: TextStyle(
                                    height: 1.08,
                                    fontWeight: FontWeight.w700,
                                    fontSize: font,
                                    color: ink,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (names.length > 1)
              Positioned(
                right: wide ? 6 : 5,
                bottom: wide ? 6 : 5,
                child: DecoratedBox(
                  decoration: BoxDecoration(shape: BoxShape.circle, color: ink),
                  child: const SizedBox.square(dimension: 8),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
