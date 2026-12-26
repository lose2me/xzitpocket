import 'kit.dart';
import 'page_morph.dart';

class SettingsRoute extends HomeRoute {
  SettingsRoute({
    required super.builder,
    required this.source,
    required this.initial,
    required super.animate,
  }) : super(
         enter: NexioMorphTransition.openDuration,
         exit: pageReturnDuration,
       );

  final GlobalKey source;
  final Rect initial;

  @override
  Widget transition(
    BuildContext context,
    Animation<double> motion,
    Widget child,
  ) => Stack(
    fit: StackFit.expand,
    children: [
      FadeTransition(
        opacity: motion,
        child: const ColoredBox(color: Color(0x29000000)),
      ),
      pageMorph(
        key: const ValueKey('settings-morph'),
        anchor: entryAnchor(source.currentContext) ?? initial,
        animation: motion,
        radius: initial.height / 2,
        child: child,
      ),
    ],
  );
}
