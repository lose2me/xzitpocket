part of 'catalog.dart';

class _FolderTarget extends StatelessWidget {
  const _FolderTarget(this.folder, this.subtitle);
  final String folder, subtitle;

  @override
  Widget build(BuildContext context) => NexioCard(
    radius: 16,
    color: context.chip,
    children: [
      NexioTile(
        folder.isEmpty ? context.tr('全部课表') : folder,
        subtitle: subtitle,
        leading: NexioIcon(
          folder.isEmpty ? NexioSymbol.moveFile : NexioSymbol.folder,
          size: 22,
          color: context.accent,
        ),
        height: 44,
        verticalPadding: 11,
        leadingGap: 12,
        chevron: false,
        onTap: () => Navigator.pop(context, folder),
      ),
    ],
  );
}

class _CatalogBar extends StatelessWidget {
  const _CatalogBar({
    required this.visible,
    this.share,
    this.rename,
    this.move,
    this.remove,
  });
  final bool visible;
  final VoidCallback? share, rename, move, remove;

  static Widget _transition(
    Widget child,
    Animation<double> motion,
  ) => AnimatedBuilder(
    animation: motion,
    child: child,
    builder: (_, child) {
      final exiting = motion.status == AnimationStatus.reverse;
      const curve = Curves.fastOutSlowIn;
      final t = exiting
          ? 1 - curve.transform(1 - motion.value)
          : curve.transform(motion.value);
      final sigma = exiting
          ? 12 * (1 - t)
          : 8 * (1 - curve.transform(math.min(1, motion.value * 320 / 300)));
      return IgnorePointer(
        ignoring: exiting,
        child: Transform.scale(
          scale: .6 + .4 * t,
          alignment: Alignment.bottomCenter,
          child: Opacity(
            opacity: t,
            child: ImageFiltered(
              enabled: sigma > .01,
              imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: child,
            ),
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final insets = MediaQuery.paddingOf(context);
    return Positioned(
      left: insets.left,
      right: insets.right,
      bottom: floatingBarBottom(insets),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: FractionallySizedBox(
            widthFactor: .72,
            child: AnimatedSwitcher(
              duration: reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 320),
              reverseDuration: reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              transitionBuilder: _transition,
              child: !visible
                  ? null
                  : NexioShortcutBar(
                      showLabels: true,
                      haptics: context.read.prefs.flag('haptic', true),
                      surfaceBuilder: (c, child) => SoftGlass(
                        radius: 28,
                        material: c.glass,
                        tint: c.dark
                            ? const Color(0x8a121212)
                            : const Color(0x99ffffff),
                        child: child,
                      ),
                      items: [
                        NexioShortcut(
                          NexioSymbol.forward,
                          context.tr('分享'),
                          context.withHaptic(Haptic.keyboard, share),
                          size: 24,
                        ),
                        NexioShortcut(
                          NexioSymbol.edit,
                          context.tr('编辑'),
                          context.withHaptic(Haptic.keyboard, rename),
                          size: 24,
                        ),
                        NexioShortcut(
                          NexioSymbol.moveFile,
                          context.tr('移动'),
                          context.withHaptic(Haptic.keyboard, move),
                          size: 24,
                        ),
                        NexioShortcut(
                          NexioSymbol.delete,
                          context.tr('删除'),
                          context.withHaptic(Haptic.keyboard, remove),
                          size: 24,
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
