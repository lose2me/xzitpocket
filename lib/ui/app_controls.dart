// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart' show Material, MaterialType;
import 'package:flutter_miuix/miuix.dart';

import 'app_theme.dart';

import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_tokens.dart';

enum AppButtonVariant { primary, secondary, outline, ghost, destructive }

enum AppButtonSize { xs, sm, md }

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.onPress,
    required this.child,
    this.prefix,
    this.suffix,
    this.mainAxisSize = MainAxisSize.min,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.md,
  });

  final VoidCallback? onPress;
  final Widget child;
  final Widget? prefix;
  final Widget? suffix;
  final MainAxisSize mainAxisSize;
  final AppButtonVariant variant;
  final AppButtonSize size;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final buttonColors = switch (variant) {
      .primary => MiuixButtonDefaults.buttonColorsPrimary(context),

      .secondary || .outline => null,
      .ghost => MiuixButtonColors(
        color: const Color(0x00000000),
        disabledColor: const Color(0x00000000),
        contentColor: colors.primary,
        disabledContentColor: colors.disabledOnSurface,
      ),
      .destructive => MiuixButtonColors(
        color: colors.errorContainer,
        disabledColor: colors.disabledSecondary,
        contentColor: colors.onErrorContainer,
        disabledContentColor: colors.disabledOnSurface,
      ),
    };
    final compact = size != AppButtonSize.md;
    return MiuixButton(
      onPressed: onPress,
      colors: buttonColors,
      insideMargin: compact
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 6)
          : MiuixButtonDefaults.insideMargin,
      child: prefix == null && suffix == null
          ? child
          : Row(
              mainAxisSize: mainAxisSize,
              children: [
                if (prefix != null) ...[
                  prefix!,
                  const SizedBox(width: AppSpacing.sm),
                ],
                Flexible(child: child),
                if (suffix != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  suffix!,
                ],
              ],
            ),
    );
  }
}

class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.onPress,
    required this.tooltip,
    this.iconColor,
    this.variant = AppButtonVariant.ghost,
    this.size = AppButtonSize.sm,
    this.loading = false,
  });

  final IconData icon;
  final VoidCallback? onPress;
  final String tooltip;
  final Color? iconColor;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final tint =
        iconColor ??
        switch (variant) {
          .destructive => colors.onErrorContainer,
          .primary => colors.onPrimary,
          _ => onPress == null ? colors.disabledOnSurface : colors.onSurface,
        };
    return AppTooltip(
      message: tooltip,
      child: MiuixIconButton(
        onPressed: loading ? null : onPress,
        backgroundColor: switch (variant) {
          .destructive => colors.errorContainer,
          .primary => colors.primary,
          .outline || .secondary => colors.secondaryContainer,
          .ghost => null,
        },
        child: loading
            ? const MiuixCircularProgressIndicator(size: 20)
            : MiuixIcon(icon: icon, tint: tint, size: size == .xs ? 18 : null),
      ),
    );
  }
}

class AppTooltip extends StatelessWidget {
  const AppTooltip({super.key, required this.message, required this.child});

  final String message;
  final Widget child;

  @override
  Widget build(BuildContext context) => MiuixTooltipBox(
    semanticLabel: message,
    tooltip: (context, scope) =>
        MiuixPlainTooltip(scope: scope, child: Text(message)),
    child: child,
  );
}

/// 状态标签：小号深色/浅色字 + 语义底色（暗色模式自动跟随）。
class AppStatusChip extends StatelessWidget {
  const AppStatusChip({
    super.key,
    required this.status,
    this.suffix,
    this.color,
  });

  final String status;
  final String? suffix;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = appStatusStyle(context, status);
    return MiuixBadge(
      containerColor: color ?? style.background,
      contentColor: style.foreground,
      child: Text(
        suffix == null || suffix!.isEmpty ? status : '$status $suffix',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// 状态色：绿=完成，黄=处理中/进行中，灰=待处理，红=其他。
/// 统一走语义色，保证亮/暗色对比度与列表、详情一致。
({Color background, Color foreground}) appStatusStyle(
  BuildContext context,
  String status,
) {
  final colors = context.theme.colors;
  final semantic = context.theme.semantic;
  return switch (status) {
    '已完工' || '已关闭' || '已评价' || '已完成' || '已结束' || '已截止' => (
      background: semantic.successContainer,
      foreground: semantic.onSuccessContainer,
    ),
    '已接单' || '已转单' || '处理中' || '维修中' || '进行中' => (
      background: semantic.warningContainer,
      foreground: semantic.onWarningContainer,
    ),
    '已上报' ||
    '已提交' ||
    '提交报修' ||
    '报修' ||
    '已上传照片' ||
    '已上传图片' ||
    '待接单' ||
    '未开始' => (
      background: colors.secondaryContainer,
      foreground: colors.onSurfaceSecondary,
    ),
    _ => (background: colors.error, foreground: colors.onError),
  };
}

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onPress;

  /// 内容卡（16）。紧凑行卡/指标卡请显式传
  /// `EdgeInsets.all(AppSpacing.md)`（12）。
  const AppCard({
    super.key,
    required this.child,
    this.padding = MiuixBasicComponentDefaults.insideMargin,
    this.onPress,
  });

  @override
  Widget build(BuildContext context) =>
      MiuixCard(insideMargin: padding, onPressed: onPress, child: child);
}

class AppHighlightedText extends StatelessWidget {
  final String text;
  final String query;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow overflow;

  const AppHighlightedText({
    super.key,
    required this.text,
    required this.query,
    this.style,
    this.maxLines,
    this.overflow = TextOverflow.ellipsis,
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final style = this.style;
    final keyword = query.trim();
    if (keyword.isEmpty) {
      return Text(text, style: style, maxLines: maxLines, overflow: overflow);
    }
    final haystack = text.toLowerCase();
    final needle = keyword.toLowerCase();
    final spans = <TextSpan>[];
    var start = 0;
    while (true) {
      final hit = haystack.indexOf(needle, start);
      if (hit < 0) break;
      if (hit > start) spans.add(TextSpan(text: text.substring(start, hit)));
      spans.add(
        TextSpan(
          text: text.substring(hit, hit + needle.length),
          style: TextStyle(
            color: theme.colors.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      start = hit + needle.length;
    }
    if (spans.isEmpty) {
      return Text(text, style: style, maxLines: maxLines, overflow: overflow);
    }
    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start)));
    }
    return Text.rich(
      TextSpan(style: style, children: spans),
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}

enum AppFieldSize { sm, md }

class AppTextField extends StatelessWidget {
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? hint;
  final String? description;
  final Widget? prefix;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;
  final TextAlign textAlign;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final bool readOnly;
  final bool enabled;
  final bool obscureText;
  final bool expands;
  final int? minLines;
  final int? maxLines;
  final int? maxLength;
  final bool clearable;
  final AppFieldSize size;
  final bool inline;
  final Iterable<String>? autofillHints;

  const AppTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.hint,
    this.description,
    this.prefix,
    this.suffix,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.textAlign = TextAlign.start,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.readOnly = false,
    this.enabled = true,
    this.obscureText = false,
    this.expands = false,
    this.minLines,
    this.maxLines = 1,
    this.maxLength,
    this.clearable = false,
    this.size = AppFieldSize.md,
    this.inline = false,
    this.autofillHints,
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final colors = theme.colors;
    final compact = size == AppFieldSize.sm;
    final margin = inline
        ? const EdgeInsets.symmetric(horizontal: 4, vertical: 4)
        : compact
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
        : MiuixTextFieldDefaults.insideMargin;
    if (readOnly && onTap != null) {
      final value = controller?.text ?? '';

      return MiuixArrowPreference(
        title: label ?? (value.isEmpty ? hint ?? '' : value),
        summary: label == null ? null : (value.isEmpty ? hint : value),
        insideMargin: margin,
        startAction: prefix,
        endActions: suffix == null ? null : [suffix!],
        onClick: enabled ? onTap : null,
        enabled: enabled,
      );
    }
    final inputColors = MiuixTextFieldDefaults.textFieldColors(context);
    final needsInputOptions =
        inputFormatters != null ||
        maxLength != null ||
        autofillHints != null ||
        expands ||
        textAlign != TextAlign.start;
    final Widget field;
    if (needsInputOptions) {
      // The upstream field does not yet expose these EditableText options.
      field = MiuixSurface(
        color: inline ? const Color(0x00000000) : inputColors.backgroundColor,
        cornerRadius: MiuixTextFieldDefaults.cornerRadius,
        child: CupertinoTextField(
          controller: controller,
          focusNode: focusNode,
          decoration: null,
          padding: margin,
          placeholder: hint ?? label,
          placeholderStyle: theme.textStyles.main.copyWith(
            color: inputColors.labelColor,
          ),
          style: theme.textStyles.main.copyWith(color: colors.onSurface),
          cursorColor: colors.primary,
          prefix: prefix,
          suffix: suffix,
          clearButtonMode: clearable
              ? OverlayVisibilityMode.editing
              : OverlayVisibilityMode.never,
          enabled: enabled,
          readOnly: readOnly,
          obscureText: obscureText,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          textCapitalization: textCapitalization,
          textAlign: textAlign,
          inputFormatters: inputFormatters,
          autofillHints: autofillHints,
          maxLength: maxLength,
          expands: expands,
          maxLines: maxLines,
          minLines: minLines,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          onTap: onTap,
        ),
      );
    } else {
      final Widget? trailing =
          suffix ??
          (clearable && controller != null
              ? ListenableBuilder(
                  listenable: controller!,
                  builder: (context, _) => controller!.text.isEmpty
                      ? const SizedBox(width: AppSpacing.lg)
                      : AppIconButton(
                          icon: PhosphorIconsRegular.x,
                          onPress: () {
                            controller!.clear();
                            onChanged?.call('');
                          },
                          tooltip: '清除',
                        ),
                )
              : null);
      // MiuixTextField embeds the SDK's editor, which needs a transparent host.
      field = Material(
        type: MaterialType.transparency,
        child: MiuixTextField(
          controller: controller,
          focusNode: focusNode,
          label: label ?? hint ?? '',
          useLabelAsPlaceholder: label == null && hint != null,
          leadingIcon: prefix == null
              ? null
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: prefix,
                ),
          trailingIcon: trailing == null
              ? null
              : ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: MiuixIconButtonDefaults.minHeight,
                  ),
                  child: Align(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: trailing,
                    ),
                  ),
                ),
          insideMargin: trailing == null || inline
              ? margin
              : margin.copyWith(top: 8, bottom: 8),
          colors: inline
              ? MiuixTextFieldColors(
                  backgroundColor: const Color(0x00000000),
                  labelColor: inputColors.labelColor,
                  borderColor: const Color(0x00000000),
                )
              : inputColors,
          enabled: enabled,
          readOnly: readOnly,
          obscureText: obscureText,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          textCapitalization: textCapitalization,
          singleLine: maxLines == 1,
          maxLines: maxLines,
          minLines: minLines,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
        ),
      );
    }
    if (label == null && description == null) return field;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null && needsInputOptions) ...[
          Text(label!, style: theme.textStyles.body2),
          const SizedBox(height: AppSpacing.sm),
        ],
        field,
        if (description != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            description!,
            style: theme.textStyles.footnote1.copyWith(
              color: colors.onSurfaceSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

class AppTextFormField extends StatelessWidget {
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? hint;
  final String? description;
  final Widget? prefix;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;
  final TextAlign textAlign;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;
  final VoidCallback? onTap;
  final bool readOnly;
  final bool enabled;
  final bool obscureText;
  final bool expands;
  final int? minLines;
  final int? maxLines;
  final int? maxLength;
  final bool clearable;
  final AppFieldSize size;

  const AppTextFormField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.hint,
    this.description,
    this.prefix,
    this.suffix,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.textAlign = TextAlign.start,
    this.onChanged,
    this.onSubmitted,
    this.validator,
    this.onTap,
    this.readOnly = false,
    this.enabled = true,
    this.obscureText = false,
    this.expands = false,
    this.minLines,
    this.maxLines = 1,
    this.maxLength,
    this.clearable = false,
    this.size = AppFieldSize.md,
  });

  @override
  Widget build(BuildContext context) => FormField<String>(
    initialValue: controller?.text,
    validator: validator == null
        ? null
        : (value) => validator!(controller?.text ?? value),
    builder: (state) => AppTextField(
      controller: controller,
      focusNode: focusNode,
      label: label,
      hint: hint,
      description: state.errorText ?? description,
      prefix: prefix,
      suffix: suffix,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      inputFormatters: inputFormatters,
      textCapitalization: textCapitalization,
      textAlign: textAlign,
      onChanged: (value) {
        state.didChange(value);
        onChanged?.call(value);
      },
      onSubmitted: onSubmitted,
      onTap: onTap,
      readOnly: readOnly,
      enabled: enabled,
      obscureText: obscureText,
      expands: expands,
      minLines: minLines,
      maxLines: maxLines,
      maxLength: maxLength,
      clearable: clearable,
      size: size,
    ),
  );
}

class AppCodeField extends StatelessWidget {
  const AppCodeField({
    super.key,
    required this.controller,
    required this.enabled,
    this.focusNode,
    this.hint,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters = const [],
    this.autofillHints,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? hint;
  final bool enabled;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter> inputFormatters;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => AppTextField(
    controller: controller,
    focusNode: focusNode,
    hint: hint,
    enabled: enabled,
    keyboardType: keyboardType,
    textCapitalization: textCapitalization,
    textInputAction: TextInputAction.done,
    textAlign: TextAlign.center,
    maxLength: 6,
    inputFormatters: inputFormatters,
    autofillHints: autofillHints,
    onSubmitted: onSubmitted,
  );
}

class AppTab {
  const AppTab({required this.label, required this.child});
  final String label;
  final Widget child;
}

class AppTabs extends StatefulWidget {
  const AppTabs({
    super.key,
    required this.children,
    this.index,
    this.onChanged,
  });
  final List<AppTab> children;
  final int? index;
  final ValueChanged<int>? onChanged;

  @override
  State<AppTabs> createState() => _AppTabsState();
}

class _AppTabsState extends State<AppTabs> {
  int _index = 0;
  final _visited = <int>{};

  @override
  Widget build(BuildContext context) {
    final selected = widget.index ?? _index;
    _visited.add(selected);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: MiuixTabRow(
            tabs: [for (final tab in widget.children) tab.label],
            selectedTabIndex: selected,
            onTabSelected: (index) {
              if (widget.index == null) setState(() => _index = index);
              widget.onChanged?.call(index);
            },
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Expanded(
          child: IndexedStack(
            index: selected,
            children: [
              for (var index = 0; index < widget.children.length; index++)
                if (_visited.contains(index))
                  TickerMode(
                    enabled: index == selected,
                    child: widget.children[index].child,
                  )
                else
                  const SizedBox.shrink(),
            ],
          ),
        ),
      ],
    );
  }
}

/// 用于底部选项弹窗的单个选项：值、标题、可选副标题与图标。
class AppOption<T> {
  final T value;
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? leading;

  const AppOption({
    required this.value,
    required this.title,
    this.subtitle,
    this.icon,
    this.leading,
  });
}

class AppOptionSheet<T> extends StatelessWidget {
  const AppOptionSheet({
    super.key,
    required this.title,
    required this.options,
    this.value,
  });

  final String title;
  final T? value;
  final List<AppOption<T>> options;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MiuixSmallTitle(title),
        MiuixCard(
          insideMargin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final option in options)
                MiuixRadioButtonPreference(
                  title: option.title,
                  summary: option.subtitle,
                  selected: option.value == value,
                  startAction:
                      option.leading ??
                      (option.icon == null
                          ? null
                          : MiuixIcon(icon: option.icon)),
                  radioButtonLocation: MiuixRadioButtonLocation.end,
                  onClick: () => Navigator.pop(context, option.value),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
