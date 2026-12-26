import 'package:flutter/services.dart';
import 'chrome.dart';
import 'kit.dart';
import 'appearance_slider.dart';

enum AppearancePanel { effects, layout }

class AppearanceControls extends StatelessWidget {
  const AppearanceControls({
    super.key,
    required this.panel,
    required this.side,
    required this.style,
    required this.change,
    required this.reset,
    required this.pickFile,
    required this.pickPhoto,
    required this.close,
  });
  final AppearancePanel panel;
  final bool side;
  final Json style;
  final ValueChanged<Json> change;
  final VoidCallback reset, close, pickFile, pickPhoto;

  @override
  Widget build(BuildContext context) {
    final wallpaper = style.str('wallpaper').isNotEmpty;
    final glass =
        wallpaper &&
        style.flag('cardGlass', true) &&
        context.glass != GlassMaterial.solid;
    final lens = glass && context.glass.refracts;
    final effects = panel == AppearancePanel.effects;

    Widget toggle(
      String title,
      String key, {
      bool initial = true,
      bool enabled = true,
    }) => ToggleTile(
      title,
      style.flag(key, initial),
      (v) => change({key: v}),
      enabled: enabled,
    );
    Widget viewMode(bool week) {
      final key = week ? 'timeline' : 'dayTimeline';
      final title = week ? '课表视图' : '今日视图';
      final options = {false: week ? '周视图' : '日视图', true: '时间轴视图'};
      final timeline = style.flag(key);
      return NexioTile(
        context.tr(title),
        detail: context.tr(options[timeline]!),
        onTap: () async {
          final selected = await choose(
            context,
            title,
            options,
            selected: timeline,
          );
          if (selected != null && context.mounted) change({key: selected});
        },
      );
    }

    Widget option(
      String title,
      String key,
      Map<int, String> items, {
      bool enabled = true,
      int? selected,
    }) {
      final value = selected ?? style.integer(key);
      return NexioTile(
        context.tr(title),
        detail: context.tr(items[value] ?? items.values.first),
        enabled: enabled,
        onTap: () async {
          final v = await choose(context, title, items, selected: value);
          if (v != null && context.mounted) change({key: v});
        },
      );
    }

    final slider = AppearanceSliders(context, style, change).build;
    final ink = style.flag('solidText') ? 1 : style.integer('cardInk');
    final content = effects
        ? [
            NexioCard(
              children: [
                option(
                  '默认主题',
                  'wallTheme',
                  {0: '跟随壁纸', 1: '跟随应用', 2: '浅色模式', 3: '深色模式'},
                  enabled: wallpaper,
                  selected: wallpaper ? null : 1,
                ),
                toggle(
                  '深色模式隐藏壁纸',
                  'hideDarkPhoto',
                  initial: false,
                  enabled: wallpaper,
                ),
              ],
            ),
            gap,
            NexioCard(
              children: [
                slider(
                  '壁纸亮度',
                  'brightness',
                  0,
                  -50,
                  50,
                  unit: '%',
                  factor: 100,
                  offset: 1,
                  enabled: wallpaper,
                ),
                ToggleTile(
                  '壁纸模糊',
                  style.real('wallBlur') > 0,
                  (v) => change({'wallBlur': v ? 12.0 : 0.0}),
                  enabled: wallpaper,
                ),
                if (wallpaper && style.real('wallBlur') > 0)
                  slider('模糊程度', 'wallBlur', 12, 1, 48, unit: 'px'),
              ],
            ),
            gap,
            NexioCard(
              children: [
                slider(
                  '卡片着色程度',
                  'colorStrength',
                  12,
                  0,
                  100,
                  unit: '%',
                  factor: 100,
                ),
                slider(
                  '卡片不透明度',
                  'opacity',
                  34,
                  0,
                  100,
                  unit: '%',
                  factor: 100,
                  enabled: wallpaper,
                ),
                toggle(
                  '卡片玻璃效果',
                  'cardGlass',
                  enabled: wallpaper && context.glass != GlassMaterial.solid,
                ),
              ],
            ),
            gap,
            NexioCard(
              children: [
                slider('卡片模糊', 'blur', 12, 0, 24, unit: 'px', enabled: glass),
                slider(
                  '卡片折射',
                  'refraction',
                  2,
                  0,
                  4,
                  enabled: lens,
                  levels: {0: '关闭', 3.75: '较弱', 5: '默认', 6.25: '较强', 7.5: '最强'},
                ),
                slider(
                  '边缘厚度',
                  'edgeThickness',
                  1,
                  0,
                  3,
                  enabled: lens,
                  levels: {.8: '较小', 1: '默认', 1.2: '较大', 1.5: '最大'},
                ),
                toggle('卡片边缘高光', 'rim', enabled: glass),
              ],
            ),
            gap,
            NexioCard(
              children: [
                toggle(
                  '顶栏渐进模糊',
                  'progressiveBlur',
                  initial: false,
                  enabled: wallpaper && context.glass != GlassMaterial.solid,
                ),
                option('顶栏文字颜色', 'ink', {
                  0: '跟随主题',
                  0xffffffff: '白色',
                  0xff161616: '黑色',
                }),
              ],
            ),
            gap,
            NexioCard(
              children: [
                NexioTile(context.tr('选择壁纸'), onTap: pickPhoto),
                NexioTile(context.tr('从文件选择壁纸'), onTap: pickFile),
              ],
            ),
          ]
        : [
            NexioCard(
              children: [
                if (!style.flag('timeline'))
                  slider('课程卡片高度', 'rowHeight', 54, 34, 92),
                slider('课程卡片圆角', 'radius', 10, 0, 48),
              ],
            ),
            gap,
            NexioCard(
              children: [
                option('卡片内容对齐方式', 'align', {
                  0: '中间居中',
                  1: '顶部居左',
                  2: '顶部居中',
                  3: '中间居左',
                }),
                Builder(
                  builder: (context) {
                    const items = {
                      0: '彩色',
                      1: '纯色',
                      0xffffffff: '白色',
                      0xff161616: '黑色',
                    };
                    return NexioTile(
                      context.tr('卡片文字颜色'),
                      detail: context.tr(items[ink] ?? '彩色'),
                      onTap: () async {
                        final v = await choose(
                          context,
                          '卡片文字颜色',
                          items,
                          selected: ink,
                        );
                        if (v != null && context.mounted) {
                          change({
                            'solidText': v == 1,
                            'cardInk': v == 1 ? 0 : v,
                          });
                        }
                      },
                    );
                  },
                ),
                slider(
                  '文字缩放比例',
                  'fontScale',
                  100,
                  50,
                  200,
                  factor: 100,
                  unit: '%',
                ),
              ],
            ),
            gap,
            NexioCard(
              children: [
                toggle('显示地点', 'room'),
                toggle('显示教师', 'teacher'),
                toggle('网格线', 'gridLines', initial: false),
                if (!style.flag('timeline')) toggle('午休与晚休分隔线', 'dividers'),
              ],
            ),
            gap,
            NexioCard(
              children: [
                viewMode(true),
                if (style.flag('timeline')) ...[
                  toggle('时间轴按真实时长', 'realDuration'),
                  slider('每小时高度', 'hourHeight', 72, 42, 144),
                ],
                if (!context.model.comparing) ...[
                  viewMode(false),
                  if (style.flag('dayTimeline'))
                    slider('今日每小时高度', 'dayHourHeight', 72, 42, 156),
                ],
              ],
            ),
            gap,
            NexioCard(
              children: [
                NexioTile(context.tr('恢复默认外观'), onTap: reset, chevron: false),
              ],
            ),
          ];

    Widget surface(ScrollController? controller) =>
        AnnotatedRegion<SystemUiOverlayStyle>(
          value: systemBars(darkSurface: context.dark),
          child: SoftGlass(
            radius: side ? 28 : 38,
            roundBottom: side,
            trackPointer: false,
            material: context.glass,
            tint: context.bg.withValues(alpha: .8),
            child: CustomScrollView(
              controller: controller,
              physics: const ClampingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                PinnedHeaderSliver(
                  child: ColoredBox(
                    color: context.bg.withValues(alpha: .85),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!side)
                          Container(
                            width: 44,
                            height: 4,
                            margin: const EdgeInsets.only(top: 8),
                            decoration: ShapeDecoration(
                              color: context.ink.withValues(alpha: .2),
                              shape: const StadiumBorder(),
                            ),
                          ),
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 62,
                                vertical: 10,
                              ),
                              child: Text(
                                context.tr(effects ? '效果' : '自定义'),
                                textAlign: TextAlign.center,
                                style: barTitle,
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: const EdgeInsets.only(left: 14),
                                child: NexioPress(
                                  label: context.tr('关闭'),
                                  onTap: close,
                                  child: SizedBox.square(
                                    dimension: 46,
                                    child: Center(
                                      child: NexioIcon(
                                        NexioSymbol.close,
                                        color: context.ink,
                                        size: 28,
                                      ),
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
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    9,
                    16,
                    side ? 16 : MediaQuery.paddingOf(context).bottom + 16,
                  ),
                  sliver: SliverList.list(children: content),
                ),
              ],
            ),
          ),
        );
    if (side) return surface(null);
    final safe = MediaQuery.paddingOf(context);
    final max = (1 - safe.top / MediaQuery.sizeOf(context).height).clamp(
      .6,
      .96,
    );
    return NotificationListener<DraggableScrollableNotification>(
      onNotification: (event) {
        if (event.extent <= event.minExtent && event.shouldCloseOnMinExtent) {
          close();
        }
        return true;
      },
      child: DraggableScrollableSheet(
        initialChildSize: .43,
        minChildSize: .22,
        maxChildSize: max,
        snap: true,
        snapSizes: const [.43],
        builder: (_, controller) => surface(controller),
      ),
    );
  }
}
