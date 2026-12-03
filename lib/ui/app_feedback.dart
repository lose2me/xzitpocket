import 'package:flutter_miuix/miuix.dart';

import 'app_theme.dart';

import 'package:flutter/widgets.dart';

import 'app_controls.dart';
import 'app_tokens.dart';

class AppStateView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? description;
  final bool destructive;

  const AppStateView({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final color = destructive ? colors.error : colors.onSurfaceSecondary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: color),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.theme.textStyles.title4.copyWith(
                color: destructive ? colors.error : colors.onSurface,
              ),
            ),
            if (description != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                description!,
                textAlign: TextAlign.center,
                style: context.theme.textStyles.body2.copyWith(
                  color: colors.onSurfaceSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double? maxHeightRatio,
}) => showGeneralDialog<T>(
  context: context,
  barrierColor: const Color(0x00000000),
  transitionDuration: Duration.zero,
  pageBuilder: (context, _, _) => MiuixScaffold(
    containerColor: const Color(0x00000000),
    content: (_) => MiuixOverlayBottomSheet(
      show: true,
      renderInRootScaffold: false,
      onDismissRequest: () => Navigator.pop(context),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight:
              MediaQuery.sizeOf(context).height * (maxHeightRatio ?? 0.85),
        ),
        child: Builder(builder: builder),
      ),
    ),
  ),
);

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required String title,
  String? message,
  bool dismissible = true,
  required WidgetBuilder builder,
}) => showGeneralDialog<T>(
  context: context,
  barrierColor: const Color(0x00000000),
  transitionDuration: Duration.zero,
  pageBuilder: (context, _, _) => MiuixScaffold(
    containerColor: const Color(0x00000000),
    content: (_) => MiuixOverlayDialog(
      show: true,
      renderInRootScaffold: false,
      title: title,
      summary: message,
      onDismissRequest: dismissible ? () => Navigator.pop(context) : null,
      content: Builder(builder: builder),
    ),
  ),
);

Future<bool> showAppConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = '确定',
  String cancelLabel = '取消',
  bool destructive = false,
}) async {
  final result = await showAppDialog<bool>(
    context: context,
    title: title,
    message: message,
    dismissible: !destructive,
    builder: (context) => Row(
      children: [
        Expanded(
          child: AppButton(
            variant: AppButtonVariant.secondary,
            onPress: () => Navigator.pop(context, false),
            child: Text(cancelLabel),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: AppButton(
            variant: destructive
                ? AppButtonVariant.destructive
                : AppButtonVariant.primary,
            onPress: () => Navigator.pop(context, true),
            child: Text(confirmLabel),
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}
