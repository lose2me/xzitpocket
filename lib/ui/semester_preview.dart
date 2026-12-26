import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import '../domain/course.dart';
import '../domain/schedule.dart';
import '../domain/semester.dart';
import 'adaptive.dart';
import 'app_theme.dart';
import 'kit.dart';
import 'course_lines.dart';
import 'operation.dart';
import 'empty_state.dart';

part 'semester_grid.dart';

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
  Future<void> export() async {
    final name = widget.schedule.name;
    if (!await confirm(
          context,
          '保存为图片',
          context.fmt('将课表「%s」保存为图片？', [name]),
        ) ||
        !mounted) {
      return;
    }
    await perform(() async {
      final device = context.read.device;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final boundary =
          imageKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) throw const FormatException('生成课表图片失败');
      final data = await semesterPng(boundary);
      if (!mounted) return;
      final saved = await device.exportFile('$name.png', data);
      if (mounted && saved) context.toast('导出成功');
    });
  }

  @override
  Widget build(BuildContext context) {
    final schedule = widget.schedule;
    final semester = Semester(schedule);
    return singlePanel(
      context,
      Stack(
        fit: StackFit.expand,
        children: [
          // Build the full poster behind the opaque page only during export.
          if (busy)
            Positioned(
              top: 0,
              left: 0,
              width: math.max(720, 40 + _Grid.minimumWidth(semester, 1)),
              child: ExcludeSemantics(
                child: MediaQuery.withNoTextScaling(
                  child: RepaintBoundary(
                    key: imageKey,
                    child: _Poster(name: schedule.name, semester: semester),
                  ),
                ),
              ),
            ),
          Scaffold(
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  SizedBox(
                    height: 52,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          if (!widget.embedded)
                            PageAction(
                              NexioSymbol.chevronBackward,
                              '返回',
                              () => Navigator.maybePop(context),
                            ),
                          const Spacer(),
                          if (schedule.courses.isNotEmpty)
                            PageAction(
                              NexioSymbol.download,
                              '保存为图片',
                              busy ? null : export,
                              size: 26,
                            ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (c, box) {
                        final scale =
                            MediaQuery.textScalerOf(c).scale(13).clamp(13, 26) /
                            13;
                        final minWidth =
                            8 + _Grid.minimumWidth(semester, scale);
                        final width = math.max(minWidth, box.maxWidth);
                        return SingleChildScrollView(
                          padding: EdgeInsets.only(
                            bottom: MediaQuery.paddingOf(c).bottom + 40,
                          ),
                          physics: bounce,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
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
                                  const SizedBox(height: 20),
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
        ],
      ),
      enabled: !widget.embedded,
    );
  }
}

class _Poster extends StatelessWidget {
  const _Poster({required this.name, required this.semester});
  final String name;
  final Semester semester;

  @override
  Widget build(BuildContext context) => Material(
    color: context.bg,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: context.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr('学期课表预览'),
            style: TextStyle(fontSize: 14, color: context.secondary),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (_, box) => _Grid(semester, width: box.maxWidth, scale: 1),
          ),
        ],
      ),
    ),
  );
}

/// The poster uses 3 pixels per logical pixel, bounded for very large grids.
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
    if (data == null) throw const FormatException('生成课表图片失败');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image.dispose();
  }
}
