import 'dart:math' as math;
import 'package:flutter/services.dart';

import 'adaptive.dart';
import 'appearance_controls.dart';
import 'chrome.dart';
import 'home.dart';
import 'kit.dart';
import 'wallpaper.dart';
import 'appearance_tools.dart';

const _ease = Cubic(.3, .5, .2, 1);

class AppearancePage extends StatefulWidget {
  const AppearancePage({
    super.key,
    required this.week,
    this.tab = 1,
    this.entrance = const AlwaysStoppedAnimation(1),
  });

  final int week, tab;
  final Animation<double> entrance;

  static Future<void> open(BuildContext context, int week, {int tab = 1}) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Navigator.of(context).push<void>(
      PageRouteBuilder(
        transitionDuration: Duration(milliseconds: reduced ? 0 : 380),
        reverseTransitionDuration: Duration(milliseconds: reduced ? 0 : 500),
        pageBuilder: (_, animation, _) =>
            AppearancePage(week: week, tab: tab, entrance: animation),
      ),
    );
  }

  @override
  State<AppearancePage> createState() => _AppearanceState();
}

class _AppearanceState extends State<AppearancePage> {
  late final progress = CurvedAnimation(
    parent: widget.entrance,
    curve: _ease,
    reverseCurve: _ease.flipped,
  );
  late Json draft = {...context.read.style};
  late int tab = context.read.comparing ? 1 : widget.tab;
  AppearancePanel? panel;
  bool picking = false;
  final photos = WallpaperDraft();

  bool get hasWallpaper => draft.str('wallpaper').isNotEmpty;
  Duration get motion => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 320);

  void change(Json update) => setState(() => draft = {...draft, ...update});
  void select(AppearancePanel? value) => setState(() => panel = value);
  void reset() {
    photos.discardPreview();
    setState(() {
      draft = {
        for (final key in ['timeline', 'dayTimeline'])
          if (draft.containsKey(key)) key: draft[key],
      };
    });
  }

  void clearImage() {
    photos.discardPreview();
    setState(() {
      draft = {
        ...draft,
      }..removeWhere((key, _) => key.startsWith('wall') || key == 'brightness');
    });
  }

  Future<void> photo({bool fromFiles = false}) async {
    if (picking) return;
    final m = context.read;
    picking = true;
    try {
      final data = await photos.pick(m, fromFiles: fromFiles);
      if (mounted && data != null) change(data);
    } catch (_) {
      if (mounted) context.toast('无法载入图片，请选择 24 MB 以内的图片');
    } finally {
      picking = false;
    }
  }

  @override
  void dispose() {
    progress.dispose();
    photos.dispose();
    super.dispose();
  }

  void apply() {
    final model = context.read;
    photos.retain(draft);
    model.library.appearance = {...draft};
    model.changed(sync: false);
    Navigator.pop(context);
  }

  Widget toolbar(double width) {
    final compact =
        width < 328 || MediaQuery.textScalerOf(context).scale(16) > 23;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        appearanceAction(context, apply, save: false, compact: compact),
        if (!context.model.comparing)
          Flexible(
            child: Container(
              padding: const EdgeInsets.all(3),
              width: 120,
              height: 40,
              decoration: const ShapeDecoration(
                shape: StadiumBorder(),
                color: Color(0xe6323232),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedAlign(
                    alignment: tab == 0
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    duration: motion,
                    curve: _ease,
                    child: const FractionallySizedBox(
                      widthFactor: .5,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          shape: StadiumBorder(),
                          color: Colors.white12,
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final page in [0, 1])
                        Expanded(
                          child: Semantics(
                            selected: tab == page,
                            child: NexioPress(
                              label: context.tr(page == 0 ? '今日' : '课程表'),
                              onTap: () => setState(() => tab = page),
                              child: Center(
                                child: NexioIcon(
                                  page == 0
                                      ? NexioSymbol.album
                                      : NexioSymbol.months,
                                  color: tab == page
                                      ? Colors.white
                                      : Colors.white70,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        appearanceAction(context, apply, save: true, compact: compact),
      ],
    );
  }

  Widget tools() => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasWallpaper)
          appearanceTool(
            context,
            '清除壁纸',
            NexioSymbol.close,
            clearImage,
            clear: true,
            hold: photo,
          )
        else
          appearanceTool(
            context,
            '选择壁纸',
            NexioSymbol.image,
            photo,
            hold: () => photo(fromFiles: true),
          ),
        Container(
          width: 2,
          height: 36,
          color: Colors.white12,
          margin: const EdgeInsets.symmetric(horizontal: 18),
        ),
        appearanceTool(
          context,
          '效果',
          NexioSymbol.background,
          () => select(AppearancePanel.effects),
        ),
        const SizedBox(width: 24),
        appearanceTool(
          context,
          '自定义',
          NexioSymbol.gridView,
          () => select(AppearancePanel.layout),
        ),
      ],
    ),
  );

  Widget editor(BuildContext context, BoxConstraints box) {
    final area = box.biggest;
    final safe = MediaQuery.paddingOf(context);
    final w = area.width - safe.horizontal, h = area.height - safe.vertical;
    final side = w >= 740 || (w >= 560 && h < 500);
    final opened = panel != null;
    final left = safe.left + (w < 330 ? 10 : 20);
    final top = safe.top + (h < 500 ? 4 : 16);
    // The original preview moves towards the screen centre as it enlarges
    // from 65% to 75%. Leave the tool row above the system navigation bar.
    const scale = .75;
    const offsetFactor = (1 - scale) / (1 - .65);
    final normalTop =
        area.height * (1 - scale) / 2 +
        (area.height * .028 - 10) * offsetFactor;
    final gapBelow = area.height * (1 - scale) - normalTop;
    final bottom = math.max(safe.bottom + 4, (gapBelow - 40) / 3);
    final controlWidth = (w * .42).clamp(292.0, 400.0);
    final end = opened && !side ? area.height : area.height - bottom - 64;
    final start = opened && !side
        ? math.max(8.0, normalTop - 90 * offsetFactor)
        : h < 500
        ? top + 20
        : math.max(top, math.min(normalTop, end - area.height * scale));
    final availableW = w - (opened && side ? controlWidth + 20 : 0);
    final fit = math
        .min(
          scale,
          math.min((availableW - 12) / area.width, (end - start) / area.height),
        )
        .clamp(.12, scale);
    final centerX = safe.left + availableW / 2;
    final target = Rect.fromLTWH(
      centerX - area.width * fit / 2,
      start,
      area.width * fit,
      area.height * fit,
    );
    final child = CropPreview(
      key: const ValueKey('appearance-preview'),
      style: draft,
      change: change,
      enabled: panel == null,
      child: Home.preview(week: widget.week, tab: tab, style: draft),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        TweenAnimationBuilder<Rect?>(
          tween: RectTween(begin: target, end: target),
          duration: motion,
          curve: _ease,
          builder: (context, rect, _) => AnimatedBuilder(
            animation: progress,
            child: child,
            builder: (_, child) {
              final frame = Rect.lerp(
                Offset.zero & area,
                rect,
                progress.value,
              )!;
              return Transform.translate(
                offset: frame.topLeft,
                child: Transform.scale(
                  scale: frame.width / area.width,
                  alignment: Alignment.topLeft,
                  child: ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(29 * progress.value),
                    child: child,
                  ),
                ),
              );
            },
          ),
        ),
        IgnorePointer(
          ignoring: opened,
          child: AnimatedOpacity(
            opacity: opened ? 0 : 1,
            duration: motion,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ScaleTransition(
                  scale: progress.drive(Tween(begin: 1.5, end: 1.0)),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        left,
                        top,
                        safe.right + (w < 330 ? 10 : 20),
                        0,
                      ),
                      child: toolbar(w),
                    ),
                  ),
                ),
                Positioned(
                  bottom: bottom,
                  left: safe.left + 6,
                  right: safe.right + 6,
                  height: 56,
                  child: AppearanceToolTransition(
                    progress: progress,
                    child: tools(),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (opened)
          ModalBarrier(
            color: Colors.transparent,
            onDismiss: () => select(null),
            semanticsLabel: context.tr('关闭'),
          ),
        Positioned(
          top: side ? safe.top + 10 : 0,
          bottom: side ? safe.bottom + 10 : 0,
          left: side ? null : safe.left,
          right: side ? safe.right + 10 : safe.right,
          width: side ? controlWidth : null,
          child: AnimatedSwitcher(
            duration: motion,
            switchInCurve: _ease,
            switchOutCurve: Curves.easeIn,
            layoutBuilder: (child, old) =>
                Stack(fit: StackFit.expand, children: [...old, ?child]),
            transitionBuilder: (child, animation) => SlideTransition(
              position: Tween(
                begin: side ? const Offset(1.1, 0) : const Offset(0, 1),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
            child: panel == null
                ? null
                : AppearanceControls(
                    key: ValueKey(panel),
                    panel: panel!,
                    side: side,
                    style: draft,
                    change: change,
                    reset: reset,
                    pickFile: () => photo(fromFiles: true),
                    pickPhoto: photo,
                    close: () => select(null),
                  ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: panel == null,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) select(null);
    },
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBars(darkSurface: true),
      child: Scaffold(
        backgroundColor: const Color(0xff1b1b1b),
        resizeToAvoidBottomInset: false,
        body: singlePanel(context, LayoutBuilder(builder: editor)),
      ),
    ),
  );
}
