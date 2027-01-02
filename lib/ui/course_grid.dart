import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import '../domain/course_groups.dart';
import 'course_group_card.dart';
import 'kit.dart';

typedef CourseGesture = void Function(BuildContext card, CourseGroup group);

class CourseGrid extends StatefulWidget {
  const CourseGrid({
    super.key,
    required this.groups,
    required this.query,
    required this.selection,
    required this.onCreate,
    required this.onTap,
    required this.onLongPress,
  });

  final List<CourseGroup> groups;
  final String? query, selection;
  final VoidCallback onCreate;
  final CourseGesture onTap, onLongPress;

  @override
  State<CourseGrid> createState() => _CourseGridState();
}

class _CourseGridState extends State<CourseGrid>
    with SingleTickerProviderStateMixin {
  late final AnimationController motion;
  List<CourseGroup>? previous;
  String? changing;

  @override
  void initState() {
    super.initState();
    motion = AnimationController(vsync: this);
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(CourseGrid old) {
    super.didUpdateWidget(old);
    final delta = widget.groups.length - old.groups.length;
    if (old.query == widget.query && delta == 0) return;
    motion.stop();
    previous = null;
    changing = null;
    if (old.query != widget.query ||
        delta.abs() != 1 ||
        MediaQuery.disableAnimationsOf(context)) {
      return;
    }

    // Persistence never waits for a transition. Only the grid retains the
    // old ordering until the removed card has finished shrinking.
    final remove = delta < 0;
    final shorter = remove ? widget.groups : old.groups;
    final longer = remove ? old.groups : widget.groups;
    var index = 0;
    while (index < shorter.length &&
        shorter[index].name == longer[index].name) {
      index++;
    }
    changing = longer[index].name;
    if (remove) previous = longer;
    motion.duration = Duration(milliseconds: remove ? 300 : 350);
    motion.forward(from: 0).then((_) {
      if (remove) setState(() => previous = null);
      changing = null;
    });
  }

  Widget card(CourseGroup item, bool animate) {
    Widget child = Builder(
      builder: (context) => NexioPress(
        onLongPress: () => widget.onLongPress(context, item),
        onTap: () => widget.onTap(context, item),
        child: CourseGroupCard(item, selected: widget.selection == item.name),
      ),
    );
    if (animate) {
      final remove = previous != null;
      final opacity = motion.drive(
        CurveTween(
          curve: Interval(
            0,
            remove ? 250 / 300 : 300 / 350,
            curve: Curves.fastOutSlowIn,
          ),
        ),
      );
      child = IgnorePointer(
        ignoring: remove,
        child: FadeTransition(
          opacity: remove ? ReverseAnimation(opacity) : opacity,
          child: ScaleTransition(
            scale: motion
                .drive(CurveTween(curve: Curves.fastOutSlowIn))
                .drive(Tween(begin: remove ? 1.0 : .8, end: remove ? .8 : 1.0)),
            child: child,
          ),
        ),
      );
    }
    return KeyedSubtree(key: ValueKey(item.name), child: child);
  }

  @override
  Widget build(BuildContext context) {
    final groups = previous ?? widget.groups;
    const addKey = ValueKey(NewCourseCard);
    final showAdd = widget.query == null;
    // The platform can finish sorting while a card is pressed. Remap its
    // existing element, including its gesture recognizer, to the new index.
    late final positions = <Key, int>{
      for (var i = 0; i < groups.length; i++) ValueKey(groups[i].name): i,
      if (showAdd) addKey: groups.length,
    };
    return SliverLayoutBuilder(
      builder: (c, box) {
        // Allow eight em for the time label inside the two card insets.
        const gap = 12.0;
        final minWidth = 2 * 14 + 8 * MediaQuery.textScalerOf(c).scale(12);
        final columns = ((box.crossAxisExtent + gap) / (minWidth + gap))
            .floor()
            .clamp(1, PageShell.tabletLayout(c) ? 4 : 2);
        return SliverMasonryGrid.count(
          crossAxisCount: columns,
          mainAxisSpacing: gap,
          crossAxisSpacing: gap,
          childCount: groups.length + (showAdd ? 1 : 0),
          findChildIndexCallback: (key) => positions[key],
          itemBuilder: (_, i) => i == groups.length
              ? NewCourseCard(key: addKey, onTap: widget.onCreate)
              : card(groups[i], groups[i].name == changing),
        );
      },
    );
  }
}
