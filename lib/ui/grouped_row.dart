import 'kit.dart';

/// A row of a continuous settings card. Keeping the rows as separate sliver
/// children allows both very long logs and paginated feeds to stay lazy.
class GroupedRow extends StatelessWidget {
  const GroupedRow({
    super.key,
    required this.first,
    required this.last,
    required this.child,
    this.indent = 16,
    this.endIndent = 16,
  });
  final bool first, last;
  final double indent, endIndent;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    const radius = Radius.circular(22);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.card,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.vertical(
            top: first ? radius : Radius.zero,
            bottom: last ? radius : Radius.zero,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!first) Divider(height: .5, indent: indent, endIndent: endIndent),
          child,
        ],
      ),
    );
  }
}
