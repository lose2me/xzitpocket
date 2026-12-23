import 'kit.dart';

/// Shared by timetable and launcher previews. Both support precise entry
/// and snapping, with the stored value converted to the displayed unit.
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
    Map<double, String>? levels,
  }) {
    final wallpaper = style.str('wallpaper').isNotEmpty;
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
    String display(double n) => values == null
        ? '${n.round()} $unit'.trim()
        : context.tr(levels![values[n.round()]]!);
    void update(double v) =>
        change({key: values?[v.round()] ?? v.round() / factor + offset});
    Future<void> precise() async {
      if (values != null) {
        final v = await choose(
          context,
          title,
          levels!,
          selected: values[value],
        );
        if (v != null && context.mounted) change({key: v});
        return;
      }
      final raw = await editText(
        context,
        title,
        value: '$value',
        limit: 4,
        hint: '$min - $max $unit',
        keyboard: const TextInputType.numberWithOptions(signed: true),
      );
      if (!context.mounted || raw == null) return;
      final v = int.tryParse(raw);
      if (v == null) {
        context.toast('请输入有效数字');
        return;
      }
      update(v.clamp(min, max).toDouble());
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 7),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Opacity(
            opacity: enabled ? 1 : .38,
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(context.tr(title), style: heading),
                ),
                const SizedBox(width: 6),
                Flexible(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: NexioPress(
                      onTap: enabled ? precise : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Text(
                          enabled
                              ? display(value.toDouble())
                              : context.tr(wallpaper ? '已关闭' : '需设置壁纸'),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: enabled ? 16 : 14,
                            color: enabled ? context.ink : context.secondary,
                            fontWeight: enabled
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          MiuixSlider(
            key: ValueKey(key),
            semanticsLabel: context.tr(title),
            semanticFormatterCallback: display,
            activeColor: context.accent,
            haptics: context.model.prefs.flag('haptic', true),
            value: value.toDouble(),
            min: min.toDouble(),
            max: max.toDouble(),
            mark: initial.toDouble(),
            divisions: max - min,
            onChanged: enabled ? update : null,
          ),
        ],
      ),
    );
  }
}
