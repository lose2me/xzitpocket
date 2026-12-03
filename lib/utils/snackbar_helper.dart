import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_miuix/miuix.dart';

import '../ui/app_colors.dart';
import '../ui/app_theme.dart';

enum ToastSeverity { info, success, warning, error }

final _opacity = ValueNotifier(1.0);
DateTime? _lastFeedbackAt;
OverlayState? _rootOverlay;
OverlayEntry? _entry;

void setAppToastOpacity(double value) {
  _opacity.value = value.clamp(0.0, 1.0);
}

bool appFeedbackShownSince(DateTime moment) =>
    _lastFeedbackAt?.isAfter(moment) ?? false;

void markAppRefreshHandled() => _lastFeedbackAt = DateTime.now();

void showAppSnackBar(
  BuildContext context,
  String message, {
  Duration duration = const Duration(seconds: 3),
  ToastSeverity severity = ToastSeverity.info,
}) {
  final overlay = context.mounted
      ? Overlay.maybeOf(context, rootOverlay: true)
      : _rootOverlay;
  if (overlay == null || !overlay.mounted) return;

  markAppRefreshHandled();
  _rootOverlay = overlay;
  dismissAppSnackBar();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => _AppSnackbar(
      key: ObjectKey(entry),
      message: message,
      duration: duration,
      severity: severity,
      onDone: () {
        if (identical(_entry, entry)) dismissAppSnackBar();
      },
    ),
  );
  _entry = entry;
  overlay.insert(entry);
}

void dismissAppSnackBar() {
  final entry = _entry;
  _entry = null;
  entry?.remove();
  entry?.dispose();
}

class _AppSnackbar extends StatefulWidget {
  const _AppSnackbar({
    super.key,
    required this.message,
    required this.duration,
    required this.severity,
    required this.onDone,
  });

  final String message;
  final Duration duration;
  final ToastSeverity severity;
  final VoidCallback onDone;

  @override
  State<_AppSnackbar> createState() => _AppSnackbarState();
}

class _AppSnackbarState extends State<_AppSnackbar> {
  final _host = MiuixSnackbarHostState();

  @override
  void initState() {
    super.initState();
    unawaited(
      _host
          .showSnackbar(
            widget.message,
            duration: MiuixSnackbarDuration.custom(
              math.max(1, widget.duration.inMilliseconds),
            ),
          )
          .then((_) {
            if (mounted) widget.onDone();
          }),
    );
  }

  @override
  void dispose() {
    _host.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final semantic = theme.semantic;
    final (background, foreground) = switch (widget.severity) {
      ToastSeverity.info => (semantic.infoContainer, semantic.onInfoContainer),
      ToastSeverity.success => (
        semantic.successContainer,
        semantic.onSuccessContainer,
      ),
      ToastSeverity.warning => (
        semantic.warningContainer,
        semantic.onWarningContainer,
      ),
      ToastSeverity.error => (
        theme.colors.errorContainer,
        theme.colors.onErrorContainer,
      ),
    };
    return IgnorePointer(
      child: SafeArea(
        minimum: const EdgeInsets.symmetric(horizontal: 16),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(
              bottom: MiuixNavigationBarDefaults.itemHeight + 8,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ValueListenableBuilder(
                valueListenable: _opacity,
                builder: (context, opacity, child) =>
                    Opacity(opacity: opacity, child: child),
                child: MiuixSnackbarHost(
                  state: _host,
                  canSwipeToDismiss: false,
                  builder: (context, data) => MiuixSnackbar(
                    data: data,
                    colors: MiuixSnackbarColors(
                      containerColor: background,
                      contentColor: foreground,
                      actionContentColor: foreground,
                      dismissActionContentColor: foreground,
                      actionContainerColor: background,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
