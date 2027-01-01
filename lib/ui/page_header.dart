part of 'page_shell.dart';

/// One policy for the timetable wallpaper and pinned settings bars. Opaque
/// material never samples the backdrop.
class AppProgressiveBlur extends StatelessWidget {
  const AppProgressiveBlur({
    super.key,
    required this.color,
    this.tintOpacity = .62,
    this.sigma = 5.4,
    this.fadeStart = 0,
  });
  final Color color;
  final double tintOpacity, sigma, fadeStart;

  @override
  Widget build(BuildContext context) {
    if (context.glass == GlassMaterial.solid) return ColoredBox(color: color);
    final smooth = context.model.prefs.flag('couiBlur');
    return ProgressiveBlur(
      color: color,
      style: smooth ? ProgressiveBlurStyle.coui : ProgressiveBlurStyle.radial,
      bands: smooth ? 10 : 8,
      sigma: smooth ? 6.2 : sigma,
      fadeStart: fadeStart,
      tintOpacity: smooth ? tintOpacity * .54 : tintOpacity,
    );
  }
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({
    required this.title,
    required this.hasBackground,
    required this.stripHeight,
  });
  final double stripHeight;
  final bool hasBackground;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final settings = context
        .dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>()!;
    final extent = settings.maxExtent - settings.minExtent;
    final t = extent > 0
        ? ((settings.currentExtent - settings.minExtent) / extent).clamp(
            0.0,
            1.0,
          )
        : 0.0;
    // Until the title folds, a plain page has no content behind the toolbar.
    final scrolled =
        settings.isScrolledUnder == true ||
        (hasBackground && extent > 0 && t < 1);
    final solid = context.glass == GlassMaterial.solid;
    final smooth = !solid && context.model.prefs.flag('couiBlur');
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (scrolled)
            Positioned.fill(
              bottom: smooth ? 8 : 0,
              child: AppProgressiveBlur(
                color: context.bg,
                // Keep moving text blurred behind the title and actions.
                // Only the lower edge should blend into the list.
                fadeStart: 1 - 20 / settings.minExtent,
                tintOpacity: hasBackground ? .23 : .62,
              ),
            ),
          if (title != null)
            Positioned.fill(
              top: settings.minExtent - stripHeight - PageShell.toolbarHeight,
              bottom: stripHeight,
              child: NexioCollapsibleTitle(
                title!,
                collapsedFraction: 1 - t,
                largeStyle: pageTitle.copyWith(color: context.ink),
                compactStyle: barTitle.copyWith(color: context.ink),
              ),
            ),
        ],
      ),
    );
  }
}

class PageAction extends StatelessWidget {
  const PageAction(
    this.symbol,
    this.tooltip,
    this.onTap, {
    this.size = 24,
    this.raised = false,
    this.color,
    super.key,
  });
  final NexioSymbol symbol;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;
  final bool raised;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final bar = context
        .dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    final ink =
        color ??
        (context.dark ? Colors.white : Colors.black).withValues(alpha: .85);
    final icon = NexioIcon(
      symbol,
      color: onTap == null ? ink.withValues(alpha: .42) : ink,
      size: size,
    );
    return Tooltip(
      message: context.tr(tooltip),
      child: NexioPress(
        onTap: onTap,
        scale: .88,
        child: SizedBox.square(
          dimension: 48,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (raised || bar != null)
                FadeTransition(
                  opacity: raised
                      ? kAlwaysCompleteAnimation
                      : NexioTopBarMaterial.progressOf(context),
                  child: SoftGlass(
                    radius: 21,
                    material: context.glass,
                    tint: context.card.withValues(alpha: .60),
                    blur: 6,
                    child: const SizedBox.square(dimension: 42),
                  ),
                ),
              if (symbol == NexioSymbol.chevronBackward)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 4),
                  child: icon,
                )
              else
                icon,
            ],
          ),
        ),
      ),
    );
  }
}
