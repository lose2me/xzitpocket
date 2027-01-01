import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart' show DragStartBehavior;

import '../domain/widget_appearance.dart';
import 'kit.dart';
import 'widget_editor.dart';
import 'widget_preview.dart';

class WidgetGallery extends StatefulWidget {
  const WidgetGallery({
    super.key,
    required this.kind,
    required this.onChanged,
    required this.settings,
  });
  final WidgetKind kind;
  final ValueChanged<WidgetKind> onChanged;
  final Json settings;

  @override
  State<WidgetGallery> createState() => _WidgetGalleryState();
}

class _WidgetGalleryState extends State<WidgetGallery> {
  static const pages = WidgetKind.pages;
  late final paging = PageController(
    initialPage: pages.indexOf(widget.kind),
    keepPage: false,
  );
  bool get reduced => MediaQuery.disableAnimationsOf(context);
  double get page => paging.hasClients && paging.position.hasContentDimensions
      ? paging.page!
      : paging.initialPage.toDouble();

  @override
  void dispose() {
    paging.dispose();
    super.dispose();
  }

  void select(int i) {
    if (reduced) {
      paging.jumpToPage(i);
    } else {
      paging.animateToPage(
        i,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget card(BuildContext context, int index) {
    final kind = pages[index];
    return AnimatedBuilder(
      animation: paging,
      child: Center(
        child: Hero(
          tag: kind,
          child: WidgetPreview(kind, kind.appearance(widget.settings)),
        ),
      ),
      builder: (context, child) {
        if (reduced) return child!;
        final delta = (page - index).clamp(-1.0, 1.0);
        final distance = delta.abs();
        final blur = ((distance - .12) / .88).clamp(0.0, 1.0) * 8;
        final scale = 1 - .2 * distance;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .0016)
            ..rotateY(-delta * 56 * math.pi / 180)
            ..scaleByDouble(scale, scale, 1, 1),
          child: ImageFiltered(
            enabled: blur > .08,
            imageFilter: ui.ImageFilter.blur(
              sigmaX: blur,
              sigmaY: blur,
              tileMode: TileMode.decal,
            ),
            child: child!,
          ),
        );
      },
    );
  }

  Widget _indicator() => AnimatedBuilder(
    animation: paging,
    builder: (_, _) => NexioPageIndicator(
      position: page,
      labels: [for (final kind in pages) context.tr(kind.title)],
      haptics: context.model.prefs.flag('haptic', true),
      onSelected: select,
    ),
  );

  Widget _customize(BuildContext context) => NexioPreferenceFocus.mark(
    context,
    context.tr('自定义'),
    NexioPress(
      onTap: context.withHaptic(
        Haptic.tap,
        () => WidgetEditor.open(context, widget.kind),
      ),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: context.ink.withValues(alpha: .052),
          shape: const StadiumBorder(),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const NexioIcon(NexioSymbol.gridView, size: 16),
              const SizedBox(width: 6),
              Text(
                context.tr('自定义'),
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Keep the preview centred when its controls would fall under the
      // floating button in a short landscape window.
      final beside =
          box.maxWidth >= 520 && MediaQuery.sizeOf(context).height < 440;
      final side = beside
          ? math.max(136.0, (box.maxWidth - WidgetPreview.wide) / 2)
          : 0.0;
      final width = box.maxWidth - 2 * side;
      final height =
          math.min(WidgetPreview.wide, width) / WidgetKind.wideAspect;
      return Padding(
        padding: EdgeInsetsDirectional.only(start: side),
        child: Flex(
          direction: beside ? Axis.horizontal : Axis.vertical,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: width,
              height: height + 11,
              child: Padding(
                padding: const EdgeInsets.only(top: 11),
                child: PageView.builder(
                  key: const ValueKey('widget-gallery'),
                  controller: paging,
                  clipBehavior: beside ? Clip.hardEdge : Clip.none,
                  dragStartBehavior: DragStartBehavior.down,
                  itemCount: pages.length,
                  onPageChanged: (i) => widget.onChanged(pages[i]),
                  itemBuilder: card,
                ),
              ),
            ),
            SizedBox(
              width: beside ? side : width,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [_indicator(), _customize(context)],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
