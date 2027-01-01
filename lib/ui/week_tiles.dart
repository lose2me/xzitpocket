import 'card_reveal.dart';
import 'kit.dart';

class WeekTile {
  const WeekTile({
    required this.rect,
    required this.child,
    this.inactive = false,
    this.fadeOnly = false,
  });

  final Rect rect;
  final Widget child;
  final bool inactive;
  final bool fadeOnly;
}

/// Each week owns its visible entries. The initial grid and drag landing
/// have their own presentation. Only edits need an entrance or exit clock.
class WeekTiles extends StatefulWidget {
  const WeekTiles({super.key, required this.tiles, required this.settling});

  final Map<LocalKey, WeekTile> tiles;
  final bool settling;

  @override
  State<WeekTiles> createState() => _WeekTilesState();
}

class _WeekTilesState extends State<WeekTiles> {
  // A tap may outlast the last entrance frame. Keep the same child
  // element until this edit leaves the grid, even after the ticker stops.
  final edited = <LocalKey>{};
  final leaving = <LocalKey, WeekTile>{};
  bool reduce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) clear();
  }

  void clear() {
    edited.clear();
    leaving.clear();
  }

  @override
  void didUpdateWidget(WeekTiles oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.settling || oldWidget.settling || reduce) {
      clear();
      return;
    }
    for (final id in oldWidget.tiles.keys) {
      if (!widget.tiles.containsKey(id)) {
        edited.remove(id);
        leaving[id] = oldWidget.tiles[id]!;
      }
    }
    widget.tiles.forEach((id, tile) {
      if (oldWidget.tiles[id]?.inactive != tile.inactive) {
        leaving.remove(id);
        edited.add(id);
      }
    });
  }

  Widget place(LocalKey id, WeekTile tile, {bool exit = false}) {
    Widget child = tile.child;
    if (exit || edited.contains(id)) {
      child = TweenAnimationBuilder<double>(
        key: ValueKey(tile.inactive),
        tween: Tween(begin: exit ? 1 : 0, end: exit ? 0 : 1),
        duration: exit ? CardReveal.exitDuration : CardReveal.enterDuration,
        curve: Curves.fastOutSlowIn,
        onEnd: exit ? () => setState(() => leaving.remove(id)) : null,
        builder: (context, value, child) => tile.fadeOnly
            ? Opacity(opacity: value, child: child)
            : CardReveal.frame(value, child!),
        child: ExcludeSemantics(
          key: ValueKey(exit),
          excluding: exit,
          child: IgnorePointer(ignoring: exit, child: child),
        ),
      );
    }
    return Positioned.fromRect(key: id, rect: tile.rect, child: child);
  }

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      for (final entry in widget.tiles.entries) place(entry.key, entry.value),
      for (final entry in leaving.entries)
        place(entry.key, entry.value, exit: true),
    ],
  );
}
