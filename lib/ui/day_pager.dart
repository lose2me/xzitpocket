import 'page_switch.dart';
import 'kit.dart';

/// A day keeps its own scroll controller. Only the active day writes these
/// values, so a shorter neighbouring list cannot clamp the previous position.
class DayPosition {
  double list = 0;
  double? hour;
}

class DayPager extends StatefulWidget {
  const DayPager({
    super.key,
    required this.date,
    required this.onChanged,
    required this.builder,
  });
  final DateTime date;
  final ValueChanged<DateTime> onChanged;
  final Widget Function(DateTime date) builder;

  @override
  State<DayPager> createState() => _DayPagerState();
}

class _DayPagerState extends State<DayPager> {
  static const center = 1000;
  late DateTime origin = widget.date.addDays(-center);

  @override
  void didUpdateWidget(DayPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = widget.date.daysFrom(origin);
    if (index < 0 || index >= center * 2) origin = widget.date.addDays(-center);
  }

  @override
  Widget build(BuildContext context) => HorizontalPageSwitch(
    key: ValueKey(origin),
    pageKey: const ValueKey('day-pages'),
    index: widget.date.daysFrom(origin),
    count: center * 2,
    allowPinch: true,
    onChanged: (index) => widget.onChanged(origin.addDays(index)),
    builder: (_, index) {
      final date = origin.addDays(index);
      return KeyedSubtree(key: ValueKey(date.iso), child: widget.builder(date));
    },
  );
}
