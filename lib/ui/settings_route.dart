import 'dart:ui' as ui;
import 'kit.dart';
import 'page_morph.dart';

class SettingsRoute extends HomeRoute<void> {
  SettingsRoute({
    required super.builder,
    required this.source,
    required this.initial,
    required super.animate,
  }) : button = animate ? source.capture() : null,
       super(
         enter: NexioMorphTransition.openDuration,
         exit: NexioMorphTransition.closeDuration,
       );

  final NexioMorphBackdrop source;
  final Rect initial;
  final ui.Image? button;

  @override
  void dispose() {
    button?.dispose();
    super.dispose();
  }

  @override
  Widget transition(
    BuildContext context,
    Animation<double> motion,
    Widget child,
  ) => NexioMorphTransition(
    key: const ValueKey('settings-morph'),
    anchor: entryAnchor(source.origin) ?? initial,
    animation: motion,
    sourceRadius: initial.height / 2,
    capsule: context.bg,
    sourceImage: button,
    child: RepaintBoundary(child: child),
  );
}
