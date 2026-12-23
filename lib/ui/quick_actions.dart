import 'dart:math' as math;
import 'card_overlay.dart';
import 'kit.dart';

enum EntryAction { edit, copy, delete, add, select }

Future<EntryAction?> quickActions(
  BuildContext context, {
  required Rect? anchor,
  required Widget preview,
  bool canCopy = false,
}) => showCardOverlay<EntryAction>(
  context,
  (c) => _QuickMenu(
    anchor: anchor,
    preview: preview,
    canCopy: canCopy,
    onAction: (action) => Navigator.pop(c, action),
  ),
  quick: true,
  duration: const Duration(milliseconds: 220),
  anchorPoint: anchor?.center,
);

class _QuickMenu extends StatelessWidget {
  const _QuickMenu({
    required this.preview,
    this.canCopy = false,
    required this.anchor,
    required this.onAction,
  });
  final Widget preview;
  final bool canCopy;
  final Rect? anchor;
  final ValueChanged<EntryAction> onAction;

  Rect? _localAnchor(BuildContext context) {
    final global = anchor;
    if (global == null || !global.isFinite || global.isEmpty) return null;
    final window = MediaQuery.of(
      Navigator.of(context, rootNavigator: true).context,
    );
    final panels = DisplayFeatureSubScreen.subScreensInBounds(
      Offset.zero & window.size,
      DisplayFeatureSubScreen.avoidBounds(window),
    );
    final origin =
        panels.where((p) => p.contains(global.center)).firstOrNull?.topLeft ??
        Offset.zero;
    return global.shift(-origin);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final media = MediaQuery.of(context);
    final insets = EdgeInsets.fromLTRB(
      math.max(media.viewPadding.left, media.viewInsets.left),
      math.max(media.viewPadding.top, media.viewInsets.top),
      math.max(media.viewPadding.right, media.viewInsets.right),
      math.max(media.viewPadding.bottom, media.viewInsets.bottom),
    );
    final minX = insets.left + 12;
    final width = math.max(
      0.0,
      math.min(size.width - insets.horizontal - 24, canCopy ? 184.0 : 130.0),
    );
    final rect = _localAnchor(context);
    final maxLeft = math.max(minX, size.width - width - insets.right - 12);
    final left = (rect?.left ?? (size.width - width) / 2).clamp(minX, maxLeft);
    final minY = insets.top + 6;
    final maxY = math.max(minY, size.height - insets.bottom - 64);
    final top = rect == null
        ? size.height / 2 - 28
        : rect.top > minY + 62
        ? rect.top - 62
        : rect.bottom + 6;
    return Stack(
      children: [
        if (rect != null)
          Positioned.fromRect(
            rect: rect,
            child: IgnorePointer(
              child: Transform.scale(scale: 1.05, child: preview),
            ),
          ),
        Positioned(
          left: left,
          top: top.clamp(minY, maxY),
          width: width,
          child: SoftGlass(
            material: context.glass,
            radius: 18,
            child: SizedBox(
              height: 56,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: canCopy ? 184 : 130,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Glyph(
                        Icons.edit_square,
                        '编辑',
                        () => onAction(EntryAction.edit),
                        size: 22,
                      ),
                      if (canCopy)
                        Glyph(
                          Icons.copy_rounded,
                          '复制课程',
                          () => onAction(EntryAction.copy),
                          size: 22,
                        ),
                      Glyph(
                        Icons.delete_outline_rounded,
                        '删除',
                        () => onAction(EntryAction.delete),
                        size: 24,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
