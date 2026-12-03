import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../services/talker.dart';
import '../utils/snackbar_helper.dart';
import 'app_controls.dart';
import 'app_theme.dart';
import 'app_tokens.dart';

class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.child,
    this.title,
    this.actions = const [],
    this.footer,
    this.root = false,
    this.transparentBackground = false,
    this.resizeToAvoidBottomInset,
    this.systemOverlayStyle,
    this.showBackButton = true,
    this.onRefresh,
    this.refreshing = false,
  });

  final String? title;
  final List<Widget> actions;
  final Widget child;
  final Widget? footer;
  final bool root;
  final bool transparentBackground;
  final bool? resizeToAvoidBottomInset;
  final SystemUiOverlayStyle? systemOverlayStyle;
  final bool showBackButton;
  final Future<void> Function()? onRefresh;
  final bool refreshing;

  @override
  Widget build(BuildContext context) {
    final query = MediaQuery.of(context);
    final theme = context.theme;

    final withKeyboard = resizeToAvoidBottomInset ?? !root;
    final background = transparentBackground ? const Color(0x00000000) : null;
    final title = this.title;
    final refresh = onRefresh;
    final back = root || !showBackButton
        ? null
        : AppTooltip(
            message: '返回',
            child: MiuixIconButton(
              onPressed: () => unawaited(Navigator.maybePop(context)),
              child: MiuixIcon(icon: PhosphorIconsRegular.arrowLeft),
            ),
          );
    final headerActions = [
      ...actions,
      if (refresh != null)
        AppRefreshAction(onRefresh: refresh, refreshing: refreshing),
    ];
    final titlePadding = math.max(
      back == null
          ? MiuixTopAppBarDefaults.titlePadding
          : MiuixTopAppBarDefaults.navigationIconPadding +
                MiuixIconButtonDefaults.minWidth,
      headerActions.isEmpty
          ? MiuixTopAppBarDefaults.titlePadding
          : MiuixTopAppBarDefaults.actionIconPadding +
                headerActions.length * MiuixIconButtonDefaults.minWidth,
    );
    final header = title == null
        ? null
        : MiuixSmallTopAppBar(
            title: title,
            color: background,
            navigationIcon: back,
            actions: headerActions,
            titlePadding: titlePadding,
          );
    final consumesBottomPadding = !root || footer != null;
    final scaffold = MiuixScaffold(
      containerColor: background,
      contentWindowInsets: EdgeInsets.zero,
      topBar: header,
      bottomBar: footer,
      content: (padding) => Padding(
        padding: EdgeInsets.only(
          top: header == null ? 0 : padding.top,
          bottom: footer != null
              ? padding.bottom
              : consumesBottomPadding
              ? query.padding.bottom
              : 0,
        ),
        child: MediaQuery(
          data: query
              .removePadding(
                removeTop: header != null,
                removeBottom: consumesBottomPadding,
              )
              .removeViewInsets(removeBottom: withKeyboard),
          child: child,
        ),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemOverlayStyle ?? theme.systemOverlayStyle,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: withKeyboard ? query.viewInsets.bottom : 0,
        ),
        child: scaffold,
      ),
    );
  }
}

class AppRefreshAction extends StatefulWidget {
  const AppRefreshAction({
    super.key,
    required this.onRefresh,
    this.refreshing = false,
  });

  final Future<void> Function() onRefresh;
  final bool refreshing;

  @override
  State<AppRefreshAction> createState() => _AppRefreshActionState();
}

class _AppRefreshActionState extends State<AppRefreshAction> {
  bool _refreshing = false;

  bool get _busy => _refreshing || widget.refreshing;

  Future<void> _refresh() async {
    if (_busy) return;
    final startedAt = DateTime.now();
    setState(() => _refreshing = true);
    try {
      await widget.onRefresh();
      if (mounted && !appFeedbackShownSince(startedAt)) {
        showAppSnackBar(context, '已刷新', severity: ToastSeverity.success);
      }
    } catch (error, stackTrace) {
      talker.error('刷新失败', error, stackTrace);
      if (mounted) {
        showAppSnackBar(context, '刷新失败', severity: ToastSeverity.error);
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppIconButton(
    icon: PhosphorIconsRegular.arrowsClockwise,
    onPress: _busy ? null : _refresh,
    tooltip: '刷新',
    loading: _busy,
  );
}

class AppContentFrame extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final double topPadding;
  final double bottomPadding;
  final bool safeArea;

  const AppContentFrame({
    super.key,
    required this.child,
    this.maxWidth = AppLayout.contentMaxWidth,
    this.topPadding = AppSpacing.lg,
    this.bottomPadding = AppSpacing.xxl,
    this.safeArea = true,
  });

  @override
  Widget build(BuildContext context) {
    Widget content = LayoutBuilder(
      builder: (context, constraints) {
        final gutter = AppLayout.pageGutter(context);
        final availableWidth = constraints.maxWidth - gutter * 2;
        final width = availableWidth.clamp(0.0, maxWidth).toDouble();
        return Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.only(top: topPadding, bottom: bottomPadding),
            child: SizedBox(width: width, child: child),
          ),
        );
      },
    );
    if (safeArea) content = SafeArea(child: content);
    return content;
  }
}

class AppPageBody extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final bool safeArea;

  /// Whether to reserve the same horizontal page gutter as [AppPageListView].
  ///
  /// Empty states that share a full-width element (e.g. a header or filter)
  /// with the populated list should enable this so the content width stays the
  /// same across the two states.
  final bool pageGutter;

  const AppPageBody({
    super.key,
    required this.child,
    this.maxWidth = AppLayout.contentMaxWidth,
    this.safeArea = true,
    this.pageGutter = false,
  });

  @override
  Widget build(BuildContext context) {
    Widget content = LayoutBuilder(
      builder: (context, constraints) {
        final inset = pageGutter ? AppLayout.pageGutter(context) * 2 : 0.0;
        final width = (constraints.maxWidth - inset)
            .clamp(0.0, maxWidth)
            .toDouble();
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            height: constraints.maxHeight,
            child: child,
          ),
        );
      },
    );
    if (safeArea) content = SafeArea(child: content);
    return content;
  }
}

class AppAdaptiveGrid extends StatelessWidget {
  final List<Widget> children;
  final double minItemWidth;
  final double spacing;
  final int maxColumns;

  const AppAdaptiveGrid({
    super.key,
    required this.children,
    this.minItemWidth = 148,
    this.spacing = AppSpacing.md,
    this.maxColumns = 2,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final availableColumns =
          ((constraints.maxWidth + spacing) / (minItemWidth + spacing)).floor();
      final columns = availableColumns.clamp(1, maxColumns);
      final itemWidth =
          (constraints.maxWidth - spacing * (columns - 1)) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final child in children)
            SizedBox(width: itemWidth, child: child),
        ],
      );
    },
  );
}

class AppPageListView extends StatefulWidget {
  final List<Widget> children;
  final double maxWidth;
  final double topPadding;
  final double bottomPadding;
  final ScrollController? controller;
  final ScrollPhysics? physics;
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;
  final bool primary;
  final bool safeArea;

  /// 显示右侧滚动指示条（长文页面默认显示）。
  final bool showScrollbar;

  const AppPageListView({
    super.key,
    required this.children,
    this.maxWidth = AppLayout.contentMaxWidth,
    this.topPadding = AppSpacing.lg,
    this.bottomPadding = AppSpacing.xxl,
    this.controller,
    this.physics,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.onDrag,
    this.primary = true,
    this.safeArea = true,
    this.showScrollbar = true,
  });

  @override
  State<AppPageListView> createState() => _AppPageListViewState();
}

class _AppPageListViewState extends State<AppPageListView> {
  // 滚动条需要真实的 controller 才能准确跟踪滚动位置：App 内没有
  // PrimaryScrollController，仅靠滚动通知时滑块不会随内容移动。
  ScrollController? _ownController;

  ScrollController? get _scrollController {
    if (widget.controller != null) return widget.controller;
    if (!widget.showScrollbar) return null;
    return _ownController ??= ScrollController();
  }

  @override
  void dispose() {
    _ownController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _scrollController;
    Widget content = LayoutBuilder(
      builder: (context, constraints) {
        final gutter = AppLayout.pageGutter(context);
        final contentWidth = (constraints.maxWidth - gutter * 2)
            .clamp(0.0, widget.maxWidth)
            .toDouble();
        final horizontal = (constraints.maxWidth - contentWidth) / 2;
        Widget list = ListView(
          controller: controller,
          physics: widget.physics,
          primary: controller == null ? widget.primary : false,
          keyboardDismissBehavior: widget.keyboardDismissBehavior,
          padding: EdgeInsets.fromLTRB(
            horizontal,
            widget.topPadding,
            horizontal,
            widget.bottomPadding,
          ),
          children: widget.children,
        );
        // 滑动时显示、停止后淡出（不常驻）。
        if (widget.showScrollbar) {
          list = AppScrollbar(controller: controller!, child: list);
        }
        return list;
      },
    );
    if (widget.safeArea) content = SafeArea(child: content);
    return content;
  }
}

/// Lazy counterpart of [AppPageListView] for long result sets. Keeping this
/// separate preserves the simple `children` API for short static pages while
/// allowing large lists to build only the rows that are visible.
class AppPageListViewBuilder extends StatefulWidget {
  final IndexedWidgetBuilder itemBuilder;
  final int itemCount;
  final double maxWidth;
  final double topPadding;
  final double bottomPadding;
  final ScrollController? controller;
  final ScrollPhysics? physics;
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;
  final bool primary;
  final bool safeArea;

  /// 显示右侧滚动指示条（长文页面默认显示）。
  final bool showScrollbar;

  const AppPageListViewBuilder({
    super.key,
    required this.itemBuilder,
    required this.itemCount,
    this.maxWidth = AppLayout.contentMaxWidth,
    this.topPadding = AppSpacing.lg,
    this.bottomPadding = AppSpacing.xxl,
    this.controller,
    this.physics,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.onDrag,
    this.primary = true,
    this.safeArea = true,
    this.showScrollbar = true,
  }) : assert(itemCount >= 0);

  @override
  State<AppPageListViewBuilder> createState() => _AppPageListViewBuilderState();
}

class _AppPageListViewBuilderState extends State<AppPageListViewBuilder> {
  ScrollController? _ownController;

  ScrollController? get _scrollController {
    if (widget.controller != null) return widget.controller;
    if (!widget.showScrollbar) return null;
    return _ownController ??= ScrollController();
  }

  @override
  void dispose() {
    _ownController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _scrollController;
    Widget content = LayoutBuilder(
      builder: (context, constraints) {
        final gutter = AppLayout.pageGutter(context);
        final contentWidth = (constraints.maxWidth - gutter * 2)
            .clamp(0.0, widget.maxWidth)
            .toDouble();
        final horizontal = (constraints.maxWidth - contentWidth) / 2;
        Widget list = ListView.builder(
          controller: controller,
          physics: widget.physics,
          primary: controller == null ? widget.primary : false,
          keyboardDismissBehavior: widget.keyboardDismissBehavior,
          padding: EdgeInsets.fromLTRB(
            horizontal,
            widget.topPadding,
            horizontal,
            widget.bottomPadding,
          ),
          itemCount: widget.itemCount,
          itemBuilder: widget.itemBuilder,
        );
        // 滑动时显示、停止后淡出（不常驻）。
        if (widget.showScrollbar) {
          list = AppScrollbar(controller: controller!, child: list);
        }
        return list;
      },
    );
    if (widget.safeArea) content = SafeArea(child: content);
    return content;
  }
}

// Miuix 1.4 updates its thumb animation synchronously during layout.
// Keep the draggable SDK scroll bar until that upstream assertion is fixed.
class AppScrollbar extends StatelessWidget {
  const AppScrollbar({
    super.key,
    required this.controller,
    required this.child,
    this.horizontal = false,
  });
  final ScrollController controller;
  final Widget child;
  final bool horizontal;

  @override
  Widget build(BuildContext context) => RawScrollbar(
    controller: controller,
    scrollbarOrientation: horizontal
        ? ScrollbarOrientation.bottom
        : ScrollbarOrientation.right,
    thumbVisibility: horizontal,
    interactive: true,
    thickness: MiuixScrollBarDefaults.thumbWidth,
    radius: const Radius.circular(4),
    thumbColor: context.theme.colors.onSurface.withValues(alpha: 0.28),
    notificationPredicate: (notification) =>
        notification.depth == 0 &&
        notification.metrics.axis ==
            (horizontal ? Axis.horizontal : Axis.vertical),
    child: child,
  );
}
