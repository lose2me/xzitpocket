import 'app_context.dart';

class OptionTile<T extends Object> extends StatelessWidget {
  const OptionTile(
    this.title,
    this.value,
    this.choices,
    this.onChanged, {
    super.key,
    this.subtitle,
    this.literalOptions = false,
    this.summaries,
    this.maxHeight,
  });
  final String title;
  final T value;
  final String? subtitle;
  final Map<T, String> choices;
  final Map<T, String>? summaries;
  final bool literalOptions;
  final double? maxHeight;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => NexioOptionDropdown<T>(
    title: context.tr(title),
    subtitle: subtitle == null ? null : context.tr(subtitle!),
    value: value,
    options: literalOptions
        ? choices
        : choices.map((key, label) => MapEntry(key, context.tr(label))),
    summaries: summaries?.map((key, text) => MapEntry(key, context.tr(text))),
    onChanged: onChanged,
    maxHeight: maxHeight,
    width: Strings.of(context) == 4
        ? 260
        : summaries == null
        ? 200
        : 220,
    haptics: context.model.prefs.flag('haptic', true),
    surfaceBuilder: glassMenuSurface,
  );
}

/// Menu order is independent of the three original stored material indices.
class MaterialOption extends StatelessWidget {
  const MaterialOption({super.key});

  @override
  Widget build(BuildContext context) =>
      OptionTile<GlassMaterial>('应用材质效果', context.glass, const {
        GlassMaterial.soft: '柔光玻璃',
        GlassMaterial.liquid: '液态玻璃',
        GlassMaterial.frost: '清透磨砂',
        GlassMaterial.solid: '无材质',
      }, (value) => context.read.put('material', value.index));
}

class HomeOptions extends StatelessWidget {
  const HomeOptions({super.key, required this.showPredictiveBack});
  final bool showPredictiveBack;

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final prefs = model.prefs;
    return Column(
      children: [
        OptionTile<int>(
          '主界面风格',
          prefs.integer('mode').clamp(0, 1),
          const {0: '默认模式', 1: '沉浸模式'},
          (value) => model.put('mode', value),
          subtitle: '沉浸模式隐藏底部导航',
        ),
        OptionTile<int>(
          '默认首页',
          prefs.integer('tab', 1).clamp(0, 1),
          const {0: '今日', 1: '课程表'},
          (value) => model.put('tab', value),
          subtitle: '首次启动时默认显示的页面',
        ),
        if (showPredictiveBack)
          ToggleTile(
            '预测性返回动画',
            prefs.flag('predictive', true),
            (value) => model.put('predictive', value),
            subtitle: '返回进度实时跟随手指的动画',
          ),
      ],
    );
  }
}

class Segments extends StatelessWidget {
  const Segments(
    this.values,
    this.selected,
    this.onChanged, {
    super.key,
    this.icons = const [],
    this.transparent = false,
  });
  final List<String> values;
  final int selected;
  final ValueChanged<int> onChanged;
  final List<IconData> icons;
  final bool transparent;
  @override
  Widget build(BuildContext context) => NexioSegmentedControl(
    options: values.map(context.tr).toList(),
    index: selected,
    onSelected: onChanged,
    icons: icons,
    haptics: context.model.prefs.flag('haptic', true),
    color: transparent
        ? Colors.transparent
        : context.card.withValues(alpha: .85),
  );
}

class ToggleTile extends StatelessWidget {
  const ToggleTile(
    this.name,
    this.value,
    this.change, {
    super.key,
    this.subtitle,
    this.enabled = true,
    this.onTap,
    this.detail,
    this.literal = false,
    this.literalSubtitle = false,
    this.detailFlex = 2,
    this.height = 56,
    this.verticalPadding = 16,
  });
  final bool literal, literalSubtitle;
  final int detailFlex;
  final double height, verticalPadding;
  final String name;
  final String? subtitle, detail;
  final bool value, enabled;
  final ValueChanged<bool> change;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => NexioTile(
    literal ? name : context.tr(name),
    subtitle: subtitle == null || literal || literalSubtitle
        ? subtitle
        : context.tr(subtitle!),
    detail: detail,
    detailFlex: detailFlex,
    height: height,
    verticalPadding: verticalPadding,
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onTap != null && detail != null) ...[
          NexioIcon(
            NexioSymbol.chevronForward,
            size: 17,
            color: context.secondary,
          ),
          const SizedBox(width: 6),
        ],
        MiuixSwitch(
          label: literal ? name : context.tr(name),
          value: value,
          onChanged: enabled ? change : null,
          activeColor: context.accent,
          haptics: context.model.prefs.flag('haptic', true),
        ),
      ],
    ),
    onTap:
        onTap ??
        () {
          context.haptic(Haptic.selection);
          change(!value);
        },
    enabled: enabled,
  );
}

class EntryField extends StatelessWidget {
  const EntryField(
    this.label,
    this.controller, {
    super.key,
    this.hint = '非必填',
    this.maxLength = 120,
    this.minHeight = 54,
    this.obscure = false,
    this.focus = false,
    this.keyboard,
    this.onChanged,
    this.onSubmitted,
  });
  final String label, hint;
  final int maxLength;
  final double minHeight;
  final bool obscure, focus;
  final TextInputType? keyboard;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged, onSubmitted;
  @override
  Widget build(BuildContext context) => NexioPreferenceFocus.mark(
    context,
    context.tr(label),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Row(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Text(
                context.tr(label),
                style: heading.copyWith(fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextField(
                controller: controller,
                autofocus: focus,
                onChanged: onChanged,
                onSubmitted: onSubmitted,
                obscureText: obscure,
                enableSuggestions: !obscure,
                autocorrect: !obscure,
                enableIMEPersonalizedLearning: !obscure,
                maxLength: maxLength,
                textAlign: TextAlign.end,
                keyboardType: keyboard,
                textInputAction: TextInputAction.done,
                style: TextStyle(color: context.ink, fontSize: 17),
                decoration: InputDecoration(
                  hintText: context.tr(hint),
                  counterText: '',
                  hintStyle: TextStyle(color: context.secondary),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
