import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import '../domain/course.dart';
import '../domain/schedule.dart';
import '../domain/semester.dart';
import 'adaptive.dart';
import 'app_theme.dart';
import 'kit.dart';
import 'operation.dart';
import 'empty_state.dart';

class SemesterPreview extends StatefulWidget {
  const SemesterPreview(
    this.schedule, {
    super.key,
    this.embedded = false,
    this.onSwitch,
  });
  final Schedule schedule;
  final bool embedded;
  final VoidCallback? onSwitch;
  @override
  State<SemesterPreview> createState() => _SemesterPreviewState();
}

class _SemesterPreviewState extends State<SemesterPreview> with Operation {
  final imageKey = GlobalKey();
  Future<void> export() => perform(() async {
    final name = widget.schedule.name;
    final device = context.read.device;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final boundary =
        imageKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null || !boundary.hasSize || boundary.size.isEmpty) return;
    final data = await semesterPng(boundary);
    if (!mounted) return;
    final saved = await device.exportFile('$name.png', data);
    if (mounted && saved) context.toast('导出成功');
  });
  @override
  Widget build(BuildContext context) {
    final schedule = widget.schedule;
    final semester = Semester(schedule);
    return singlePanel(
      context,
      Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              SizedBox(
                height: 56,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      if (!widget.embedded)
                        IconButton(
                          tooltip: context.tr('返回'),
                          icon: const NexioIcon(NexioSymbol.chevronBackward),
                          onPressed: () => Navigator.maybePop(context),
                        ),
                      const Spacer(),
                      if (schedule.courses.isNotEmpty)
                        IconButton(
                          tooltip: context.tr('保存图片'),
                          onPressed: busy ? null : export,
                          icon: busy
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const NexioIcon(NexioSymbol.download),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (c, box) {
                    final scale =
                        MediaQuery.textScalerOf(c).scale(13).clamp(13, 26) / 13;
                    final minWidth =
                        8 +
                        20 * scale +
                        7 * (semester.maxLanes * (40 * scale + 4));
                    final width = math.max(minWidth, box.maxWidth);
                    return SingleChildScrollView(
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.paddingOf(c).bottom + 40,
                      ),
                      physics: bounce,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: RepaintBoundary(
                          key: imageKey,
                          child: Container(
                            width: width,
                            color: c.bg,
                            padding: const EdgeInsets.fromLTRB(4, 4, 4, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                  child: Text(
                                    schedule.name,
                                    style: pageTitle,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                gap,
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                  child: Text(
                                    c.tr('学期课表预览'),
                                    style: TextStyle(
                                      color: c.secondary,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                if (schedule.courses.isEmpty)
                                  const PageEmptyState(
                                    NexioSymbol.months,
                                    '暂无课程',
                                    '添加课程后即可预览学期课表',
                                  )
                                else
                                  _Grid(
                                    semester,
                                    scale: scale,
                                    width: width - 8,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: widget.onSwitch == null
            ? null
            : SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(36, 8, 36, 18),
                child: NexioButton(
                  context.tr('切换课表'),
                  onPressed: widget.onSwitch!,
                ),
              ),
      ),
      enabled: !widget.embedded,
    );
  }
}

/// The boundary is inside both scroll views so the exported image contains
/// all seven days and the last section, regardless of the current offset.
Future<Uint8List> semesterPng(RenderRepaintBoundary boundary) async {
  final size = boundary.size;
  final ratio = math.min(
    3.0,
    math.min(
      4096 / size.longestSide,
      math.sqrt(10000000 / (size.width * size.height)),
    ),
  );
  if (!ratio.isFinite || ratio < .6) {
    throw const FormatException('课程过多，无法导出清晰的图片');
  }
  final image = await boundary.toImage(pixelRatio: ratio);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw const FormatException('导出失败');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image.dispose();
  }
}

class _Grid extends StatelessWidget {
  const _Grid(this.semester, {required this.width, required this.scale});
  final Semester semester;
  final double width, scale;
  @override
  Widget build(BuildContext context) {
    final gutter = 20 * scale;
    final column = (width - gutter) / 7;
    final label = 28 * scale;
    final rowHeight = 60 * scale;
    double offset = label;
    final tops = <double>[];
    final elements = <Widget>[];
    for (int day = 0; day < 7; day++) {
      elements.add(
        Positioned(
          left: gutter + day * column,
          width: column,
          top: 0,
          height: label,
          child: Center(
            child: Text(
              context.weekday(day + 1, short: true),
              style: TextStyle(fontSize: 12, color: context.secondary),
            ),
          ),
        ),
      );
    }
    for (final (i, text) in semester.labels.indexed) {
      if (semester.breaks.contains(i)) offset += 16;
      tops.add(offset);
      elements.add(
        Positioned(
          left: 0,
          width: gutter,
          top: offset,
          height: rowHeight,
          child: Center(
            child: Text(
              text,
              style: TextStyle(fontSize: 11, color: context.secondary),
            ),
          ),
        ),
      );
      for (int day = 0; day < 7; day++) {
        elements.add(
          Positioned(
            left: gutter + day * column + 2,
            top: offset + 2,
            width: column - 4,
            height: rowHeight - 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.ink.withValues(alpha: context.dark ? .06 : .025),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        );
      }
      offset += rowHeight;
    }
    for (final (day, lanes) in semester.days.indexed) {
      for (final lane in lanes) {
        final cell = column / lane.count;
        final top = tops[lane.start - 1];
        elements.add(
          Positioned(
            left: gutter + day * column + cell * lane.index + 2,
            top: top + 2,
            width: cell - 4,
            height: tops[lane.end - 2] + rowHeight - top - 4,
            child: _CourseChip(lane.item),
          ),
        );
      }
    }
    return SizedBox(
      width: width,
      height: offset,
      child: Stack(children: elements),
    );
  }
}

/// Preserve the course hue on pastel surfaces when the original ink does
/// not have enough contrast for a compact schedule label.
Color previewInk(Color color, Color surface) {
  final bg = surface.computeLuminance() + .05;
  final fallback = readableCourseText(color, surface);
  if (color == fallback) return color;
  var low = 0.0, high = 1.0;
  for (int i = 0; i < 9; i++) {
    final blend = (low + high) / 2;
    final ink = Color.lerp(color, fallback, blend)!.computeLuminance() + .05;
    if (ink / bg >= 4.5 || bg / ink >= 4.5) {
      high = blend;
    } else {
      low = blend;
    }
  }
  return Color.lerp(color, fallback, high)!;
}

class _CourseChip extends StatelessWidget {
  const _CourseChip(this.course);
  final Course course;
  @override
  Widget build(BuildContext context) {
    final colors = systemCourseColors(context, course);
    final tint = colors?.tint ?? Color(course.color);
    final background = Color.alphaBlend(
      tint.withValues(alpha: context.dark ? .15 : .12),
      context.bg,
    );
    final ink = previewInk(colors?.text ?? tint, background);
    final weeks = context.weeks(course.weeks);
    final title = course.name.isEmpty ? context.tr('特殊课程') : course.name;
    final lines = [
      if (course.custom != null)
        context.section(course)
      else if (course.room.isNotEmpty)
        '@${course.room}',
      if (weeks.isNotEmpty) weeks,
    ];
    void details() {
      sheet(
        context,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetTitle(title, literal: true),
            Text(
              context.courseTimes(course, twoLines: true),
              textAlign: TextAlign.center,
            ),
            if (course.room.isNotEmpty || course.teacher.isNotEmpty) ...[
              smallGap,
              Text(
                [
                  course.room,
                  course.teacher,
                ].where((s) => s.isNotEmpty).join(' '),
              ),
            ],
            gap,
            NexioButton(
              context.tr('关闭'),
              primary: false,
              onPressed: () => Navigator.maybePop(context),
            ),
          ],
        ),
      );
    }

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: details,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
          child: LayoutBuilder(
            builder: (context, box) {
              final scale = MediaQuery.textScalerOf(context);
              final count = math.max(
                1,
                ((box.maxHeight - scale.scale(14) * lines.length) /
                        scale.scale(17))
                    .floor(),
              );
              return Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: box.maxWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          maxLines: count,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            height: 17 / 13,
                            fontWeight: FontWeight.w600,
                            color: ink,
                          ),
                        ),
                        for (final line in lines)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: box.maxWidth * 1.22,
                              ),
                              child: Text(
                                line,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  height: 14 / 11,
                                  color: ink,
                                ),
                              ),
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
    );
  }
}
