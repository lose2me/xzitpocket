import 'appearance_sheet.dart';
import 'appearance_slider.dart';
import 'kit.dart';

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
    height: 58,
  );

  List<List<Widget>> effects(BuildContext context) {
    final slider = AppearanceSliders(context, style, change).build;
    final wallpaper = style.str('wallpaper').isNotEmpty;
    final card = wallpaper && style.flag('cardGlass', true);
    final material = context.glass;
    final glass = card && material != GlassMaterial.solid;
    final lens = card && material.refracts;
    final reason = material == GlassMaterial.solid
        ? '无材质'
        : !wallpaper
        ? '需设置壁纸'
        : '已关闭';
    final blur = wallpaper && style.real('wallBlur') > 0;

    return [
      [
        OptionTile('默认主题', wallpaper ? style.integer('wallTheme') : 1, const {
          0: '跟随壁纸',
          1: '跟随应用',
          2: '浅色模式',
          3: '深色模式',
        }, wallpaper ? (v) => change({'wallTheme': v}) : null),
      ],
      [
        slider(
          '壁纸亮度',
          'brightness',
          0,
          -50,
          50,
          unit: '',
          showPlus: true,
          factor: 100,
          offset: 1,
          enabled: wallpaper,
        ),
        ToggleTile(
          '壁纸模糊',
          blur,
          (v) => change({'wallBlur': v ? 12.0 : 0.0}),
          height: 58,
          enabled: wallpaper,
        ),
      ],
      [
        slider('卡片着色程度', 'colorStrength', 12, 0, 100, unit: '%', factor: 100),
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
      ],
      [
        slider(
          '卡片模糊',
          'blur',
          12,
          0,
          24,
          unit: 'px',
          enabled: glass,
          disabledText: reason,
        ),
        slider(
          '卡片折射',
          'refraction',
          2,
          0,
          4,
          enabled: lens,
          disabledText: reason,
          levels: {0: '关闭', 3.75: '较弱', 5: '默认', 6.25: '较强', 7.5: '最强'},
        ),
        slider(
          '边缘厚度',
          'edgeThickness',
          1,
          0,
          3,
          enabled: lens,
          disabledText: reason,
          levels: {.8: '较小', 1: '默认', 1.2: '较大', 1.5: '最大'},
        ),
        toggle('高光描边', 'rim', enabled: card),
      ],
      [
        if (blur) slider('模糊程度', 'wallBlur', 12, 1, 48, unit: 'px'),
        toggle('深色模式隐藏壁纸', 'hideDarkPhoto', initial: false, enabled: wallpaper),
        toggle('卡片玻璃效果', 'cardGlass', enabled: wallpaper),
        toggle(
          '顶栏渐进模糊',
          'progressiveBlur',
          initial: false,
          enabled: wallpaper && material != GlassMaterial.solid,
        ),
        OptionTile('顶栏文字颜色', style.integer('ink'), const {
          0: '跟随主题',
          0xffffffff: '白色',
          0xff161616: '黑色',
        }, (v) => change({'ink': v})),
      ],
      [
        NexioTile(context.tr('选择壁纸'), onTap: pickPhoto),
        NexioTile(context.tr('从文件选择壁纸'), onTap: pickFile),
      ],
    ];
  }

  List<List<Widget>> layout(BuildContext context) {
    final slider = AppearanceSliders(context, style, change).build;
    final week = !style.flag('timeline');
    final ink = style.flag('solidText') ? 1 : style.integer('cardInk');
    final scale = context.model.style.real('fontScale', 1);
    return [
      [
        slider(
          '课程卡片高度',
          'rowHeight',
          54,
          34,
          92,
          enabled: week,
          disabledText: '时间轴按真实时长',
        ),
        slider('课程卡片圆角', 'radius', 10, 0, 48),
      ],
      [
        OptionTile('卡片内容对齐方式', style.integer('align'), const {
          1: '顶部居左',
          2: '顶部居中',
          3: '中间居左',
          0: '中间居中',
        }, (v) => change({'align': v})),
        OptionTile('卡片文字颜色', ink, const {
          0: '彩色',
          1: '纯色',
          0xffffffff: '白色',
          0xff161616: '黑色',
        }, (v) => change({'solidText': v == 1, 'cardInk': v == 1 ? 0 : v})),
        // Preserve the wider range only for previously saved outlying values.
        slider(
          '卡片文字缩放比例',
          'fontScale',
          100,
          scale < .8 ? 50 : 80,
          scale > 1.5 ? 200 : 150,
          factor: 100,
          unit: '%',
        ),
      ],
      [toggle('显示地点', 'room'), toggle('显示教师', 'teacher')],
      [
        toggle('周视图网格线', 'gridLines', initial: false, enabled: week),
        toggle('午休晚休分界线', 'dividers', enabled: week),
      ],
      [
        OptionTile('课表视图', !week, const {
          false: '周视图',
          true: '时间轴视图',
        }, (v) => change({'timeline': v})),
        if (!week) ...[
          toggle('时间轴按真实时长', 'realDuration'),
          slider('每小时高度', 'hourHeight', 72, 42, 144),
        ],
        if (!context.model.comparing) ...[
          OptionTile('今日视图', style.flag('dayTimeline'), const {
            false: '日视图',
            true: '时间轴视图',
          }, (v) => change({'dayTimeline': v})),
          if (style.flag('dayTimeline'))
            slider('今日每小时高度', 'dayHourHeight', 72, 42, 156),
        ],
      ],
      [NexioTile(context.tr('恢复默认外观'), onTap: reset, chevron: false)],
    ];
  }

  @override
  Widget build(BuildContext context) => AppearanceSheet(
    title: context.tr(panel == AppearancePanel.effects ? '效果' : '自定义'),
    side: side,
    close: close,
    groups: panel == AppearancePanel.effects
        ? effects(context)
        : layout(context),
  );
}
