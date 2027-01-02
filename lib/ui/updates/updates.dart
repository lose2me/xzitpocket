import 'dart:async';
import 'dart:ui' as ui;
import '../../data/updates/controller.dart';
import '../../data/updates/history.dart';
import '../../data/updates/release.dart';
import '../kit.dart';
import '../page_morph.dart';
import 'action.dart';
import 'history.dart';
import 'preferences.dart';
import 'version_card.dart';

class UpdatesPage extends StatefulWidget {
  const UpdatesPage(this.updates, {super.key, this.embedded = false});
  final UpdateController updates;
  final bool embedded;
  @override
  State<UpdatesPage> createState() => _UpdatesState();
}

class _UpdatesState extends State<UpdatesPage> {
  final source = NexioMorphBackdrop();
  UpdateController get updates => widget.updates;

  @override
  void initState() {
    super.initState();
    if (updates.active) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (updates.automatic) {
      await updates.check();
    } else {
      try {
        await updates.load();
      } on Exception {
        if (mounted) context.toast('未找到版本信息');
      }
    }
  }

  @override
  void dispose() {
    source.dispose();
    super.dispose();
  }

  void openLog() {
    context.haptic(Haptic.tap);
    final origin = _cardRect(source);
    final animate = origin != null && !MediaQuery.disableAnimationsOf(context);
    final route = _LogRoute(source, origin, animate);
    final nav = Navigator.of(context);
    nav.push(route);
    if (route.animate) {
      source.follow(
        route.animation!,
        gesture: nav.userGestureInProgressNotifier,
      );
    }
  }

  @override
  Widget build(BuildContext context) => source.behind(
    ListenableBuilder(
      listenable: updates,
      builder: (c, _) => PageShell(
        '更新',
        embedded: widget.embedded,
        actions: [
          Center(
            child: NexioMorphMenu(
              label: c.tr('更多'),
              haptics: c.model.prefs.flag('haptic', true),
              width: Strings.of(c) == 4 ? 228 : 200,
              surfaceBuilder: glassMenuSurface,
              items: [
                NexioMenuItem(
                  c.tr('更新设置'),
                  () => c.push(UpdatePreferences(updates)),
                ),
              ],
              child: SizedBox.square(
                dimension: 48,
                child: Center(
                  child: NexioIcon(NexioSymbol.more, size: 24, color: c.ink),
                ),
              ),
            ),
          ),
        ],
        bottom: UpdateAction(updates),
        floatingBottom: true,
        contentBottom: 130 + MediaQuery.viewPaddingOf(context).bottom,
        maxWidth: 472,
        children: [
          FutureBuilder<List<ReleaseHistory>>(
            future: ReleaseHistory.entries,
            initialData: ReleaseHistory.loaded,
            builder: (c, s) => source.source(
              VersionCard(
                updates: updates,
                history: s.data?.firstOrNull,
                open: openLog,
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(c)
                ? Duration.zero
                : const Duration(milliseconds: 320),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, motion) => SizeTransition(
              sizeFactor: motion,
              child: FadeTransition(opacity: motion, child: child),
            ),
            child: updates.release == null
                ? null
                : _ReleaseNotes(updates.release!),
          ),
          if (updates.store) ...[
            gap,
            NexioCard(
              children: [
                NexioTile(
                  c.tr('前往应用商店更新'),
                  onTap: c.withHaptic(
                    Haptic.tap,
                    () => UpdateAction.visitStore(c, updates),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    ),
    dark: context.dark,
  );
}

class _ReleaseNotes extends StatelessWidget {
  const _ReleaseNotes(this.release);
  final AppRelease release;
  @override
  Widget build(BuildContext context) {
    final lines = releaseNotes(release.body);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: NexioCard(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        children: [
          Text(release.version.tag, style: heading.copyWith(fontSize: 15)),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Text(
                line,
                style: TextStyle(
                  fontSize: 13.5,
                  color: context.ink.withValues(alpha: .88),
                  height: 1.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// The flip uses route coordinates. In a two-pane window its origin is
// the right-hand Navigator's overlay, not the edge of the display.
Rect? _cardRect(NexioMorphBackdrop source) {
  final card = source.origin;
  if (card == null) return null;
  return entryAnchor(
    card,
    ancestor: Overlay.of(card).context.findRenderObject(),
  );
}

class _LogRoute extends HomeRoute<void> {
  _LogRoute(this.source, this.origin, bool motion)
    : image = motion ? source.capture() : null,
      super(
        builder: (_) => const ChangeHistoryPage(),
        animate: motion,
        enter: NexioFlipTransition.openDuration,
        exit: NexioFlipTransition.closeDuration,
      );

  final NexioMorphBackdrop source;
  final Rect? origin;
  final ui.Image? image;
  @override
  Widget transition(
    BuildContext context,
    Animation<double> motion,
    Widget child,
  ) {
    if (image == null) return child;
    return NexioFlipTransition(
      animation: motion,
      anchor: _cardRect(source) ?? origin!,
      front: image!,
      child: child,
    );
  }

  @override
  void dispose() {
    image?.dispose();
    super.dispose();
  }
}
