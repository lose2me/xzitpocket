import '../kit.dart';

/// Stays pinned below the collapsing title without duplicating the form or
/// instantiating a scroll view for every filter.
class FeedbackFilter extends StatelessWidget {
  const FeedbackFilter(this.labels, this.selected, this.change, {super.key});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> change;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (c, geometry) => PinnedHeaderSliver(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 7, 16, 0),
        child: Stack(
          children: [
            if (geometry.overlap > 0)
              Positioned.fill(
                child: SoftGlass(
                  material: c.glass,
                  trackPointer: false,
                  tint: c.card.withValues(alpha: .48),
                  radius: 24,
                  child: const SizedBox.expand(),
                ),
              ),
            Segments(
              labels,
              selected,
              change,
              transparent: geometry.overlap > 0,
            ),
          ],
        ),
      ),
    ),
  );
}
