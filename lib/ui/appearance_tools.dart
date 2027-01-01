import 'dart:ui' as ui;

import 'kit.dart';
import 'wallpaper.dart';

class AppearanceToolTransition extends AnimatedWidget {
  const AppearanceToolTransition({
    super.key,
    required Animation<double> progress,
    required this.child,
  }) : super(listenable: progress);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final progress = (listenable as Animation<double>).value;
    final remaining = 1 - progress;
    final blur = 8 * remaining;
    return Transform.translate(
      offset: Offset(0, 80 * remaining),
      child: Opacity(
        opacity: progress,
        child: ImageFiltered(
          enabled: blur > .01,
          imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: child,
        ),
      ),
    );
  }
}

Widget appearanceAction(
  BuildContext context,
  VoidCallback? apply, {
  required bool save,
  required bool compact,
}) {
  final label = context.tr(save ? '应用' : '取消');
  return NexioPress(
    onTap: save ? apply : () => Navigator.pop(context),
    label: compact ? label : null,
    child: SoftGlass(
      material: context.glass,
      radius: 22,
      rim: false,
      tint: save ? const Color(0xe12c68c8) : const Color(0xe14d4d4e),
      child: SizedBox(
        width: compact ? 44 : 84,
        height: 40,
        child: Center(
          child: compact
              ? NexioIcon(
                  save ? NexioSymbol.ok : NexioSymbol.close,
                  color: Colors.white,
                  size: 22,
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: heading.copyWith(color: Colors.white),
                    ),
                  ),
                ),
        ),
      ),
    ),
  );
}

Widget appearanceTool(
  BuildContext context,
  String label,
  NexioSymbol icon,
  VoidCallback tap, {
  bool clear = false,
  VoidCallback? hold,
}) => NexioPress(
  key: ValueKey(label),
  label: context.tr(label),
  scale: .92,
  onTap: tap,
  onLongPress: hold,
  child: Container(
    width: 56,
    height: 56,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: clear ? const Color(0xffa73636) : const Color(0xff363636),
    ),
    child: NexioIcon(icon, color: Colors.white, size: 26),
  ),
);

class CropPreview extends StatefulWidget {
  const CropPreview({
    super.key,
    required this.style,
    required this.change,
    required this.child,
    required this.enabled,
  });
  final Json style;
  final ValueChanged<Json> change;
  final Widget child;
  final bool enabled;

  @override
  State<CropPreview> createState() => _CropPreviewState();
}

class _CropPreviewState extends State<CropPreview> {
  late WallpaperCrop crop;
  late Offset origin;

  @override
  Widget build(BuildContext context) {
    final canCrop = widget.enabled && widget.style.str('wallpaper').isNotEmpty;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onScaleStart: !canCrop
          ? null
          : (d) {
              crop = WallpaperCrop.from(widget.style);
              origin = d.localFocalPoint;
            },
      onScaleUpdate: !canCrop
          ? null
          : (d) => widget.change(
              crop.transform(context.size!, origin, d.localFocalPoint, d.scale),
            ),
      onDoubleTap: !canCrop
          ? null
          : () => widget.change({'wallScale': 1.0, 'wallX': 0.0, 'wallY': 0.0}),
      child: RepaintBoundary(child: widget.child),
    );
  }
}
