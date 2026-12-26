import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';

import 'chrome.dart';
import 'kit.dart';

/// Drag the title to resize. Scrolling the preferences leaves the timetable
/// exposed at the same height so changes can be judged against the preview.
class AppearanceSheet extends StatefulWidget {
  const AppearanceSheet({
    super.key,
    required this.title,
    required this.side,
    required this.close,
    required this.groups,
  });
  final String title;
  final bool side;
  final VoidCallback close;
  final List<List<Widget>> groups;

  @override
  State<AppearanceSheet> createState() => _AppearanceSheetState();
}

class _AppearanceSheetState extends State<AppearanceSheet>
    with SingleTickerProviderStateMixin {
  // Fraction of the space below the status bar and the upper margin.
  static const _rest = .47;
  late final extent = AnimationController(vsync: this, value: _rest);

  @override
  void dispose() {
    extent.dispose();
    super.dispose();
  }

  void settle(double velocity) {
    final projected = extent.value - velocity * .13;
    if (projected < .32) {
      widget.close();
      return;
    }
    final target = projected > (_rest + 1) / 2 ? 1.0 : _rest;
    if (MediaQuery.disableAnimationsOf(context)) {
      extent.value = target;
    } else {
      extent.animateTo(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget header(bool raised, double height, Color surface, bool draggable) {
    final bar = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!widget.side)
          Container(
            width: 44,
            height: 4,
            margin: const EdgeInsets.only(top: 8, bottom: 2),
            decoration: ShapeDecoration(
              color: context.ink.withValues(alpha: .2),
              shape: const StadiumBorder(),
            ),
          ),
        Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 62, vertical: 8),
              child: Text(
                widget.title,
                textAlign: TextAlign.center,
                style: barTitle,
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 13),
                child: PageAction(
                  NexioSymbol.close,
                  '关闭',
                  widget.close,
                  raised: raised,
                ),
              ),
            ),
          ],
        ),
      ],
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: draggable ? (_) => extent.stop() : null,
      onVerticalDragUpdate: draggable
          ? (e) {
              extent.value = math.max(.16, extent.value - e.delta.dy / height);
            }
          : null,
      onVerticalDragEnd: draggable
          ? (e) => settle(e.primaryVelocity! / height)
          : null,
      onVerticalDragCancel: draggable ? () => settle(0) : null,
      child: !raised
          ? bar
          : ClipRect(
              child: BackdropFilter(
                enabled: context.glass != GlassMaterial.solid,
                filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: ColoredBox(
                  color: surface.withValues(
                    alpha: context.glass == GlassMaterial.solid ? 1 : .48,
                  ),
                  child: bar,
                ),
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final side = widget.side;
    final draggable = !side && keyboard == 0;
    final surface = context.dark
        ? const Color(0xff282828)
        : const Color(0xffc4c4c4);
    final fill = context.dark
        ? const Color(0x80484848)
        : const Color(0xa6ffffff);
    return Padding(
      padding: EdgeInsets.only(
        top: side ? 0 : safe.top + (draggable ? 5 : 0),
        bottom: keyboard,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final panel = AnnotatedRegion<SystemUiOverlayStyle>(
            value: systemBars(darkSurface: context.dark),
            child: SoftGlass(
              radius: side ? 28 : 38,
              roundBottom: side,
              trackPointer: false,
              material: context.glass,
              tint: surface.withValues(alpha: .985),
              child: CustomScrollView(
                primary: false,
                physics: const ClampingScrollPhysics(),
                slivers: [
                  SliverLayoutBuilder(
                    builder: (_, constraints) => PinnedHeaderSliver(
                      child: header(
                        constraints.scrollOffset > 0,
                        box.maxHeight,
                        surface,
                        draggable,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      side ? 16 : safe.bottom + 16,
                    ),
                    sliver: SliverList.separated(
                      itemCount: widget.groups.length,
                      separatorBuilder: (_, _) => gap,
                      itemBuilder: (_, i) =>
                          NexioCard(color: fill, children: widget.groups[i]),
                    ),
                  ),
                ],
              ),
            ),
          );
          return AnimatedBuilder(
            animation: extent,
            child: panel,
            builder: (_, child) => FractionallySizedBox(
              alignment: Alignment.bottomCenter,
              heightFactor: draggable ? extent.value : 1,
              child: child,
            ),
          );
        },
      ),
    );
  }
}
