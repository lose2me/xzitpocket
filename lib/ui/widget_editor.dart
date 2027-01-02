import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/services.dart';

import '../domain/widget_appearance.dart';
import 'adaptive.dart';
import 'appearance_slider.dart';
import 'appearance_tools.dart';
import 'chrome.dart';
import 'course_palette.dart';
import 'kit.dart';
import 'wallpaper.dart';
import 'widget_preview.dart';
import 'widget_wallpaper.dart';

class WidgetEditor extends StatefulWidget {
  const WidgetEditor(this.kind, {super.key});
  final WidgetKind kind;

  static Future<void> open(BuildContext context, WidgetKind kind) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: Duration(milliseconds: reduce ? 0 : 460),
        reverseTransitionDuration: Duration(milliseconds: reduce ? 0 : 360),
        pageBuilder: (_, _, _) => WidgetEditor(kind),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: animation.drive(
            CurveTween(curve: const Interval(0, .7, curve: Curves.easeOut)),
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  State<WidgetEditor> createState() => _EditorState();
}

class _EditorState extends State<WidgetEditor> {
  final photos = WallpaperDraft(previewOf: WidgetWallpaper.previewOf);
  Json get settings => object(context.read.prefs['widget']);
  late Json draft = widget.kind.appearance(settings);
  bool panel = false, busy = false;
  bool get hasPhoto => draft.str('wallpaper').isNotEmpty;
  Duration get motion => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 320);

  void change(Json update) => setState(() => draft = {...draft, ...update});

  Future<void> pick({bool fromFiles = false}) async {
    setState(() => busy = true);
    try {
      final data = await photos.pick(context.read, fromFiles: fromFiles);
      if (mounted && data != null) {
        change({
          ...data,
          'theme': data.real('wallLuma') < 128 / 255 ? 2 : 1,
          'wallAutoTheme': true,
        });
      }
    } on Exception {
      if (mounted) context.toast('无法载入图片，请选择 24 MB 以内的图片');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void clear() => setState(() {
    photos.discardPreview();
    if (draft.flag('wallAutoTheme')) draft['theme'] = 0;
    draft.removeWhere((key, _) => key.startsWith('wall') || key == 'image');
  });

  Future<void> apply() async {
    final model = context.read;
    setState(() => busy = true);
    try {
      if (hasPhoto) {
        final dir = model.files!;
        final saved = widget.kind.appearance(settings);
        if (!await canReuseWidgetImage(dir, saved, draft)) {
          final source = File('${dir.path}/${draft.str('wallpaper')}');
          final bytes = await widgetBackground(source, draft, widget.kind);
          final name = 'widget-${newId()}.png';
          await photos.save(dir, name, bytes);
          draft['image'] = name;
        }
        if (!mounted) return;
      }
      photos.retain(draft);
      model.put('widget', widget.kind.apply(settings, draft), sync: true);
      if (mounted) Navigator.pop(context);
    } on Exception {
      if (mounted) context.toast('无法载入图片，请选择 24 MB 以内的图片');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    photos.dispose();
    super.dispose();
  }

  Widget tools() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (hasPhoto)
        appearanceTool(
          context,
          '清除壁纸',
          NexioSymbol.close,
          clear,
          clear: true,
          hold: pick,
        )
      else
        appearanceTool(
          context,
          '选择壁纸',
          NexioSymbol.image,
          pick,
          hold: () => pick(fromFiles: true),
        ),
      Container(
        width: 2,
        height: 36,
        color: Colors.white12,
        margin: const EdgeInsets.symmetric(horizontal: 18),
      ),
      appearanceTool(
        context,
        '自定义',
        NexioSymbol.gridView,
        () => setState(() => panel = true),
      ),
    ],
  );

  Widget themeOption(int value, String label) {
    final active = draft.integer('theme') == value;
    return Expanded(
      child: Semantics(
        selected: active,
        child: NexioPress(
          onTap: () => change({'theme': value, 'wallAutoTheme': false}),
          child: AnimatedContainer(
            duration: motion,
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color: active ? context.accent : context.chip,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                context.tr(label),
                style: TextStyle(
                  color: active ? Colors.white : context.ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget controls(bool side) {
    final sliders = AppearanceSliders(context, draft, change);
    return Material(
      color: context.dark ? const Color(0xff303032) : const Color(0xffc9c9c9),
      clipBehavior: Clip.antiAlias,
      shape: RoundedSuperellipseBorder(
        borderRadius: side
            ? const BorderRadius.horizontal(left: Radius.circular(38))
            : const BorderRadius.vertical(top: Radius.circular(38)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            if (!side)
              Container(
                width: 44,
                height: 4,
                margin: const EdgeInsets.only(top: 8),
                decoration: ShapeDecoration(
                  color: context.chip,
                  shape: const StadiumBorder(),
                ),
              ),
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  PageAction(
                    NexioSymbol.close,
                    '关闭',
                    () => setState(() => panel = false),
                  ),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(context.tr('自定义'), style: heading),
                    ),
                  ),
                  const SizedBox(width: 58),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                children: [
                  NexioCard(
                    color: context.dark
                        ? context.card
                        : const Color(0xffededed),
                    padding: const EdgeInsets.all(14),
                    children: [
                      Text(context.tr('默认主题'), style: heading),
                      smallGap,
                      Row(
                        children: [
                          themeOption(0, '跟随系统'),
                          const SizedBox(width: 8),
                          themeOption(2, '深色模式'),
                          const SizedBox(width: 8),
                          themeOption(1, '浅色模式'),
                        ],
                      ),
                      if (hasPhoto)
                        ToggleTile(
                          '深色模式隐藏壁纸',
                          draft.flag('hideDarkPhoto'),
                          (enabled) => change({'hideDarkPhoto': enabled}),
                        ),
                    ],
                  ),
                  gap,
                  NexioCard(
                    color: context.dark
                        ? context.card
                        : const Color(0xffededed),
                    children: [
                      ToggleTile(
                        '自定义文字颜色',
                        draft.integer('ink') != 0,
                        (enabled) => change({
                          'ink': enabled ? context.ink.toARGB32() : 0,
                        }),
                      ),
                      if (draft.integer('ink') != 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: CoursePalette(
                            draft.integer('ink'),
                            compact: true,
                            onChanged: (value) => change({'ink': value}),
                          ),
                        ),
                      sliders.build(
                        '卡片文字缩放比例',
                        'scale',
                        100,
                        80,
                        150,
                        unit: '%',
                        factor: 100,
                      ),
                      sliders.build(
                        '壁纸模糊',
                        'wallBlur',
                        8,
                        0,
                        24,
                        enabled: hasPhoto,
                      ),
                      sliders.build(
                        '背景不透明度',
                        'opacity',
                        95,
                        0,
                        100,
                        unit: '%',
                        factor: 100,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget layout(BuildContext context, BoxConstraints box) {
    final safe = MediaQuery.paddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final height = box.maxHeight - safe.vertical;
    final width = box.maxWidth - safe.horizontal;
    final side = width >= 700 || width >= 540 && height < 460;
    final sheetWidth = side ? (width * .47).clamp(286.0, 420.0) : box.maxWidth;
    final sheetHeight = side
        ? box.maxHeight
        : math.min(383.0 + safe.bottom, box.maxHeight * .6);
    final available = width - (side && panel ? sheetWidth : 0);
    final compact = available < 230;
    final top = safe.top + (height < 420 ? 2 : 8);
    final inset = panel ? 59.0 : 0.0;
    final space =
        height - inset - (panel && !side ? sheetHeight - safe.bottom : 0);
    final w = widget.kind.square ? WidgetPreview.height : WidgetPreview.wide;
    final factor = math.max(
      .1,
      math.min(
        math.min(1.0, (width - 32) / WidgetPreview.wide),
        math.min((available - 32) / w, (space - 12) / WidgetPreview.height),
      ),
    );
    final center = Offset(
      safe.left + available / 2,
      panel && !side
          ? top + 50 + WidgetPreview.height * factor / 2
          : box.maxHeight / 2,
    );
    final size = Size(w * factor, WidgetPreview.height * factor);
    final target = Rect.fromCenter(
      center: center,
      width: size.width,
      height: size.height,
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        if (panel)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => panel = false),
          ),
        AnimatedPositioned.fromRect(
          duration: motion,
          curve: Curves.easeOutCubic,
          rect: target,
          child: CropPreview(
            style: draft,
            change: change,
            enabled: !panel,
            child: Hero(
              tag: widget.kind,
              child: WidgetPreview(widget.kind, draft, editing: true),
            ),
          ),
        ),
        Positioned(
          left: safe.left + 16,
          top: top,
          right: safe.right + 16 + (panel && side ? sheetWidth : 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              appearanceAction(context, apply, save: false, compact: compact),
              appearanceAction(context, apply, save: true, compact: compact),
            ],
          ),
        ),
        if (!panel)
          Positioned(
            left: safe.left,
            right: safe.right,
            bottom: safe.bottom + math.min(80, height * .13),
            child: Center(child: tools()),
          ),
        Positioned(
          right: 0,
          bottom: keyboard,
          width: sheetWidth,
          height: keyboard > 0
              ? box.maxHeight - safe.top - keyboard
              : sheetHeight,
          child: AnimatedSwitcher(
            duration: motion,
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            layoutBuilder: (child, prior) =>
                Stack(fit: StackFit.expand, children: [...prior, ?child]),
            transitionBuilder: (child, a) => SlideTransition(
              position: Tween(
                begin: side ? const Offset(1, 0) : const Offset(0, 1),
                end: Offset.zero,
              ).animate(a),
              child: child,
            ),
            child: panel ? controls(side) : null,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !panel,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) setState(() => panel = false);
    },
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBars(darkSurface: true),
      child: Scaffold(
        backgroundColor: const Color(0xff1a1a1a),
        resizeToAvoidBottomInset: false,
        body: IgnorePointer(
          ignoring: busy,
          child: singlePanel(context, LayoutBuilder(builder: layout)),
        ),
      ),
    ),
  );
}
