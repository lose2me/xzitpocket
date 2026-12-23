import 'dart:math' as math;
import 'kit.dart';
import 'card_overlay.dart';

class CoursePalette extends StatelessWidget {
  const CoursePalette(
    this.color, {
    super.key,
    required this.onChanged,
    this.compact = false,
  });

  final bool compact;
  final int color;
  final ValueChanged<int> onChanged;

  Future<void> _pickColor(BuildContext context) async {
    FocusScope.of(context).unfocus();
    var draft = Color(color);
    final picked = await showCardOverlay<int>(
      context,
      (c) => GlassDialog(
        alignment: Alignment.bottomCenter,
        tint: c.card.withValues(alpha: c.dark ? .84 : .80),
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 7, bottom: 14),
                child: Text(
                  c.tr('选择颜色'),
                  style: heading,
                  textAlign: TextAlign.center,
                ),
              ),
              StatefulBuilder(
                builder: (c, update) => NexioColorPalette(
                  color: draft,
                  colorLabel: c.tr('选择颜色'),
                  opacityLabel: c.tr('不透明度'),
                  radius: 20,
                  indicatorRadius: 12,
                  onChanged: (value) => update(() => draft = value),
                ),
              ),
              SheetActions(() => Navigator.pop(c, draft.toARGB32()), top: 16),
            ],
          ),
        ),
      ),
      nested: true,
    );
    if (picked != null && context.mounted) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final custom = !palette.contains(color);
    final time = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    Widget swatch(int i, double size) {
      final last = i == palette.length;
      final picked = last ? custom : palette[i] == color;
      final plus = last && !custom;
      final fill = last ? color : palette[i];
      return Semantics(
        selected: picked,
        child: NexioPress(
          label: last ? context.tr('自定义颜色') : context.fmt('颜色 %d', [i + 1]),
          onTap: last ? () => _pickColor(context) : () => onChanged(fill),
          child: AnimatedContainer(
            duration: time,
            curve: Curves.fastOutSlowIn,
            width: size,
            height: size,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: context.accent.withValues(alpha: picked ? 1 : 0),
                width: 2,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: plus
                    ? context.ink.withValues(alpha: context.dark ? .06 : .04)
                    : Color(fill).withValues(alpha: context.dark ? .22 : .16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: plus
                  ? Center(
                      child: NexioIcon(
                        NexioSymbol.add,
                        size: size * .52,
                        color: context.secondary,
                      ),
                    )
                  : null,
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (c, b) {
        final size = math.min(
          compact ? 37.0 : 42.0,
          (b.maxWidth - (b.maxWidth < 260 ? 30 : 60)) / 6,
        );
        return Column(
          children: [
            for (int row = 0; row < 2; row++) ...[
              if (row != 0) const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (int col = 0; col < 6; col++) swatch(row * 6 + col, size),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}
