import 'package:flutter/widgets.dart';
import 'package:flutter_miuix/miuix.dart';

import '../../ui/app_theme.dart';

import 'package:phosphor_icons/phosphor_icons.dart';

import '../../ui/app_components.dart';

class ProfileSectionLabel extends StatelessWidget {
  final String title;

  const ProfileSectionLabel({super.key, required this.title});

  @override
  Widget build(BuildContext context) => MiuixSmallTitle(
    title,
    insideMargin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  );
}

class ProfileSettingsGroup extends StatelessWidget {
  const ProfileSettingsGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => MiuixCard(
    insideMargin: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < children.length; index++) ...[
          if (index > 0)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: MiuixHorizontalDivider(),
            ),
          children[index],
        ],
      ],
    ),
  );
}

Widget _settingIcon(IconData icon) => MiuixIcon(icon: icon);

class ProfileSettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? value;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onPointerUp;

  const ProfileSettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.value,
    this.onTap,
    this.onLongPress,
    this.onPointerUp,
  });

  @override
  Widget build(BuildContext context) {
    final start = _settingIcon(icon);
    final end = value == null
        ? null
        : [Text(value!, style: context.theme.textStyles.body2)];
    final tile = onTap == null && onLongPress == null
        ? MiuixBasicComponent(title: title, startAction: start, endActions: end)
        : MiuixArrowPreference(
            title: title,
            startAction: start,
            endActions: end,
            onClick: onTap,
          );
    final result = onLongPress == null
        ? tile
        : GestureDetector(onLongPress: onLongPress, child: tile);
    if (onPointerUp == null) return result;
    return Listener(
      onPointerUp: (_) => onPointerUp!(),
      onPointerCancel: (_) => onPointerUp!(),
      child: result,
    );
  }
}

class ProfileSettingsExpandableTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? value;
  final bool expanded;
  final bool expandable;
  final Widget child;
  final VoidCallback onTap;

  const ProfileSettingsExpandableTile({
    super.key,
    required this.icon,
    required this.title,
    required this.expanded,
    required this.child,
    required this.onTap,
    this.expandable = true,
    this.value,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    expanded: expandable ? expanded : null,
    child: MiuixBasicComponent(
      title: title,
      startAction: _settingIcon(icon),
      onClick: expandable ? onTap : null,
      endActions: [
        if (value != null) Text(value!, style: context.theme.textStyles.body2),
        if (expandable)
          MiuixIcon(
            icon: expanded
                ? PhosphorIconsRegular.caretDown
                : PhosphorIconsRegular.caretRight,
            size: 18,
          ),
      ],
      bottomAction: expandable && expanded ? child : null,
    ),
  );
}

class ProfileSettingsOption<T> {
  final T value;
  final String label;

  const ProfileSettingsOption({required this.value, required this.label});
}

class ProfileSettingsInlineControlTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget child;
  final VoidCallback? onTap;

  const ProfileSettingsInlineControlTile({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => MiuixBasicComponent(
    title: title,
    startAction: _settingIcon(icon),
    endActions: [child],
    onClick: onTap,
  );
}

class ProfileSettingsChoiceTile<T> extends StatelessWidget {
  final IconData icon;
  final String title;
  final T value;
  final List<ProfileSettingsOption<T>> options;
  final ValueChanged<T> onChanged;

  const ProfileSettingsChoiceTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final labels = [for (final option in options) option.label];
    final index = options.indexWhere((option) => option.value == value);

    if (options.isEmpty) return ProfileSettingsTile(icon: icon, title: title);
    return MiuixWindowDropdownPreference(
      title: title,
      startAction: _settingIcon(icon),
      items: labels,
      selectedIndex: index < 0 ? 0 : index,
      onSelectedIndexChange: (index) => onChanged(options[index].value),
    );
  }
}

class ProfileSettingsSliderTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final double value;
  final double min;
  final double max;
  final double defaultValue;
  final String suffix;
  final double displayMultiplier;
  final int displayDecimals;
  final ValueChanged<double> onChanged;

  const ProfileSettingsSliderTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.onChanged,
    this.suffix = '',
    this.displayMultiplier = 1,
    this.displayDecimals = 1,
  });

  @override
  Widget build(BuildContext context) => MiuixSliderPreference(
    title: title,
    startAction: _settingIcon(icon),
    valueText:
        '${(value * displayMultiplier).toStringAsFixed(displayDecimals)}$suffix',
    value: value,
    min: min,
    max: max,
    showKeyPoints: true,
    keyPoints: [defaultValue],
    onValueChange: onChanged,
  );
}

class ProfileSettingsColorTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color? value;
  final List<Color> colors;
  final ValueChanged<Color?> onChanged;
  final VoidCallback? onCustomColorPressed;
  final Color? lastCustomColor;
  final bool allowReset;
  final String resetLabel;

  const ProfileSettingsColorTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.colors,
    required this.onChanged,
    this.onCustomColorPressed,
    this.lastCustomColor,
    this.allowReset = true,
    this.resetLabel = '跟随明暗',
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return MiuixBasicComponent(
      title: title,
      startAction: _settingIcon(icon),
      endActions: [
        Text(
          value == null ? resetLabel : _hex(value!),
          style: theme.textStyles.body2,
        ),
      ],
      bottomAction: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (allowReset)
              AppIconButton(
                icon: PhosphorIconsRegular.circle,
                onPress: () => onChanged(null),
                tooltip: resetLabel,
              ),
            for (final color in colors)
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.sm),
                child: Semantics(
                  selected: value?.toARGB32() == color.toARGB32(),
                  label: _hex(color),
                  child: MiuixIconButton(
                    backgroundColor: color,
                    onPressed: () => onChanged(color),
                    child: SizedBox.square(
                      dimension: 22,
                      child: value?.toARGB32() != color.toARGB32()
                          ? null
                          : MiuixIcon(
                              icon: PhosphorIconsRegular.check,
                              tint: color.computeLuminance() > 0.45
                                  ? const Color(0xFF000000)
                                  : const Color(0xFFFFFFFF),
                            ),
                    ),
                  ),
                ),
              ),
            if (onCustomColorPressed != null)
              AppIconButton(
                icon: PhosphorIconsRegular.palette,
                iconColor: lastCustomColor,
                onPress: onCustomColorPressed,
                tooltip: '自定义颜色',
              ),
          ],
        ),
      ),
    );
  }
}

String _hex(Color color) =>
    '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

Future<Color?> showProfileColorPicker({
  required BuildContext context,
  required Color initialColor,
}) {
  var color = initialColor;
  return showAppDialog<Color>(
    context: context,
    title: '自定义颜色',
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MiuixColorPicker(
              color: color,
              onColorChanged: (value) => setState(() => color = value),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    variant: AppButtonVariant.secondary,
                    onPress: () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: AppButton(
                    onPress: () => Navigator.pop(context, color),
                    child: const Text('确定'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class ProfileSettingsSwitchTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool value;
  final ValueChanged<bool> onChange;

  const ProfileSettingsSwitchTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.onChange,
  });

  @override
  Widget build(BuildContext context) => MiuixSwitchPreference(
    title: title,
    startAction: _settingIcon(icon),
    value: value,
    onChanged: onChange,
  );
}

class ProfileSettingsHint extends StatelessWidget {
  final String text;

  const ProfileSettingsHint(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
    child: Text(
      text,
      style: context.theme.textStyles.footnote1.copyWith(
        color: context.theme.colors.onSurfaceSecondary,
      ),
    ),
  );
}
