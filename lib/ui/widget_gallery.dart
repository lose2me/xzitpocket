import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart' show DragStartBehavior;

import '../domain/widget_appearance.dart';
import 'kit.dart';
import 'widget_editor.dart';
import 'widget_preview.dart';
import 'widget_preview_data.dart';

class WidgetGallery extends StatefulWidget {
  const WidgetGallery({
    super.key,
    required this.kind,
    required this.onChanged,
    required this.settings,
    required this.preview,
  });
  final WidgetKind kind;
  final ValueChanged<WidgetKind> onChanged;
  final Json settings;
  final WidgetPreviewData preview;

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
          child: WidgetPreview(
            kind,
            kind.appearance(widget.settings),
            widget.preview,
          ),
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

  @override
  Widget build(BuildContext context) => Column(
    children: [
      LayoutBuilder(
        builder: (context, box) {
          final height = math.min(WidgetPreview.wide, box.maxWidth) / 2.15;
          return SizedBox(
            height: height + 11,
            child: Padding(
              padding: const EdgeInsets.only(top: 11),
              child: PageView.builder(
                key: const ValueKey('widget-gallery'),
                controller: paging,
                clipBehavior: Clip.none,
                dragStartBehavior: DragStartBehavior.down,
                itemCount: pages.length,
                onPageChanged: (i) => widget.onChanged(pages[i]),
                itemBuilder: card,
              ),
            ),
          );
        },
      ),
      AnimatedBuilder(
        animation: paging,
        builder: (_, _) => NexioPageIndicator(
          position: page,
          labels: [for (final kind in pages) context.tr(kind.title)],
          haptics: context.model.prefs.flag('haptic', true),
          onSelected: select,
        ),
      ),
      NexioPreferenceFocus.mark(
        context,
        context.tr('自定义'),
        NexioPress(
          onTap: () => WidgetEditor.open(context, widget.kind, widget.preview),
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
      ),
    ],
  );
}
