import 'kit.dart';

/// Timetable and launcher previews store some values as fractions, but edit
/// and announce them in whole display units.
class AppearanceSliders {
  const AppearanceSliders(this.context, this.style, this.change);
  final BuildContext context;
  final Json style;
  final ValueChanged<Json> change;

  Widget build(
    String title,
    String key,
    int initial,
    int min,
    int max, {
    String unit = 'dp',
    double factor = 1,
    double offset = 0,
    bool enabled = true,
    bool showPlus = false,
    String disabledText = '需设置壁纸',
    Map<double, String>? levels,
  }) {
    final values = levels?.keys.toList();
    final stored = style.real(
      key,
      values?[initial] ?? initial / factor + offset,
    );
    final value = values == null
        ? ((stored - offset) * factor).round().clamp(min, max)
        : values.indexOf(
            values.reduce(
              (a, b) => (a - stored).abs() < (b - stored).abs() ? a : b,
            ),
          );
    final label = context.tr(title);
    String display(double n) => values == null
        ? '${showPlus && n > 0 ? '+' : ''}${n.round()} $unit'.trim()
        : context.tr(levels![values[n.round()]]!);
    void update(int v) => change({key: values?[v] ?? v / factor + offset});

    return Padding(
      padding: EdgeInsets.fromLTRB(14, levels == null ? 14 : 8, 14, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: DefaultTextStyle(
              style: TextStyle(
                color: enabled
                    ? context.ink
                    : context.ink.withValues(alpha: .4),
                fontSize: 17,
                height: 1.32,
                fontWeight: FontWeight.w500,
              ),
              child: Row(
                children: [
                  Expanded(flex: 3, child: Text(label)),
                  const SizedBox(width: 6),
                  if (enabled && values == null) ...[
                    NexioInlineNumber(
                      label: label,
                      value: value,
                      min: min,
                      max: max,
                      showPlus: showPlus,
                      onChanged: update,
                    ),
                    if (unit.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      Text(unit),
                    ],
                  ] else
                    Flexible(
                      flex: 2,
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(
                          enabled
                              ? display(value.toDouble())
                              : context.tr(disabledText),
                          textAlign: TextAlign.end,
                          style: enabled
                              ? null
                              : const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.normal,
                                ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(2),
            child: MiuixSlider(
              key: ValueKey(key),
              semanticsLabel: label,
              semanticFormatterCallback: display,
              activeColor: context.accent,
              haptics: context.model.prefs.flag('haptic', true),
              value: value.toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              mark: initial.toDouble(),
              snapThreshold: levels == null ? .05 : .01,
              divisions: max - min,
              onChanged: enabled ? (v) => update(v.round()) : null,
            ),
          ),
        ],
      ),
    );
  }
}
