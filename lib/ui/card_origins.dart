import 'package:flutter/widgets.dart';
import 'package:nexio_ui/nexio_ui.dart' show NexioCardMotion;
import '../domain/schedule.dart';

/// A week or day page only hides the items participating in this expansion.
/// Keep the row laid out while the detail route owns its visual position.
class CardOrigins extends StatefulWidget {
  const CardOrigins({super.key, required this.child});
  final Widget child;

  static void expand(
    BuildContext context,
    List<Occurrence> items,
    NexioCardMotion motion,
  ) {
    context.findAncestorStateOfType<_CardOriginsState>()?.expand(items, motion);
  }

  @override
  State<CardOrigins> createState() => _CardOriginsState();
}

// Repeated courses reuse the same id across weeks. Shift schedules can
// also contain the same record. Only hide this particular occurrence.
typedef _Origin = (String source, DateTime date, bool agenda, String id);

_Origin _key(Occurrence item) =>
    (item.source, item.date, item.agenda != null, item.id);

class _CardOriginsState extends State<CardOrigins> {
  Map<_Origin, List<Animation<double>>> fades = const {};

  void expand(List<Occurrence> items, NexioCardMotion motion) {
    final keys = items.map(_key).toSet();
    final opacity = motion.sourceOpacity;
    setState(() {
      fades = {
        ...fades,
        for (final key in keys) key: [...?fades[key], opacity],
      };
    });

    // The next card can already be opening while this route reverses.
    // Release only this route's contribution, even on a repeated tap.
    motion.completed.then((_) {
      if (!mounted) return;
      final next = {...fades};
      for (final key in keys) {
        final rest = [...next.remove(key)!]..remove(opacity);
        if (rest.isNotEmpty) next[key] = rest;
      }
      setState(() => fades = next);
    });
  }

  @override
  Widget build(BuildContext context) =>
      _ExpandedItems(fades, child: widget.child);
}

class _ExpandedItems extends InheritedModel<_Origin> {
  const _ExpandedItems(this.fades, {required super.child});
  final Map<_Origin, List<Animation<double>>> fades;

  @override
  bool updateShouldNotify(_ExpandedItems oldWidget) => oldWidget.fades != fades;

  @override
  bool updateShouldNotifyDependent(
    _ExpandedItems oldWidget,
    Set<_Origin> dependencies,
  ) => dependencies.any((key) => fades[key] != oldWidget.fades[key]);
}

class CardOrigin extends StatelessWidget {
  const CardOrigin(this.item, {super.key, required this.child});
  final Occurrence item;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final key = _key(item);
    final scope = InheritedModel.inheritFrom<_ExpandedItems>(
      context,
      aspect: key,
    );
    final layers = scope?.fades[key];
    if (layers == null) return child;
    return FadeTransition(
      opacity: layers.reduce(AnimationMin<double>.new),
      child: child,
    );
  }
}
