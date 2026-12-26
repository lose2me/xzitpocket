import '../domain/widget_appearance.dart';
import '../platform/device.dart';
import 'course_access.dart';
import 'kit.dart';
import 'widget_gallery.dart';
import 'minute_timer.dart';
import 'operation.dart';
import 'widget_preview_data.dart';

class WidgetsPage extends StatefulWidget {
  const WidgetsPage({super.key, this.embedded = false});
  final bool embedded;
  @override
  State<WidgetsPage> createState() => _WidgetsState();
}

class _WidgetsState extends State<WidgetsPage> with Operation {
  late final _clock = MinuteTimer(() => context.read.clock(), _refresh);
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (!preview.sample) {
          _clock.start();
          _refresh();
        }
      },
      onPause: _clock.stop,
    );
  }

  late WidgetPreviewData preview;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    preview = WidgetPreviewData(context);
    if (preview.sample) {
      _clock.stop();
    } else {
      _clock.start();
    }
  }

  void _refresh() => setState(() => preview = WidgetPreviewData(context));

  @override
  void dispose() {
    _lifecycle.dispose();
    _clock.stop();
    super.dispose();
  }

  WidgetKind kind = WidgetKind.schedule;
  final Json draft = {};
  void put(String key, dynamic v) {
    final m = context.read;
    draft.remove(key);
    m.put('widget', {...object(m.prefs['widget']), key: v}, sync: true);
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final data = {...object(m.prefs['widget']), ...draft};
    final scale = data.real('scale', 1).clamp(.8, 1.5);
    final opacity = data.real('opacity', .95).clamp(0.0, 1.0);
    Widget feature(String title, String description) => Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 8, right: 12),
            width: 8,
            height: 1,
            color: context.accent,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr(title), style: heading),
                const SizedBox(height: 2),
                Text(
                  context.tr(description),
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.3,
                    color: context.secondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    Widget slide(
      String key,
      String label,
      double value,
      double min,
      double max,
      int n,
    ) => NexioPreferenceFocus.mark(
      context,
      context.tr(label),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: Text(context.tr(label), style: heading)),
                Text('${(value * 100).round()}%'),
              ],
            ),
            MiuixSlider(
              semanticsLabel: context.tr(label),
              semanticFormatterCallback: (v) => '${(v * 100).round()}%',
              activeColor: context.accent,
              haptics: m.prefs.flag('haptic', true),
              mark: key == 'scale' ? 1 : .95,
              value: value,
              min: min,
              max: max,
              divisions: n,
              onChanged: (v) => setState(() => draft[key] = v),
              onChangeEnd: (v) => put(key, v),
            ),
          ],
        ),
      ),
    );
    return PageShell(
      '桌面小部件',
      embedded: widget.embedded,
      floatingBottom: true,
      bottom: Device.android
          ? NexioButton(
              context.tr('添加到桌面'),
              onPressed: busy
                  ? null
                  : () => perform(() async {
                      final ok = await m.device.call<bool>(
                        'addWidget',
                        kind.index,
                      );
                      if (context.mounted && ok != true) {
                        context.toast('请长按桌面，从小部件列表中添加');
                      }
                    }),
            )
          : null,
      children: [
        WidgetGallery(
          preview: preview,
          kind: kind,
          settings: data,
          onChanged: (value) => setState(() => kind = value),
        ),
        const SizedBox(height: 24),
        feature('今日课程一目了然', '桌面显示当天课程、时间、地点和教师信息'),
        feature('明日课程提前预览', '开启次日课程提醒后，智能显示明日课程'),
        feature(
          '进行中课程高亮',
          Device.android ? '正在上课的课程高亮显示剩余时间' : '突出显示正在上课的课程和结束时间',
        ),
        feature('智能显示状态', '智能提醒今日课程当前状态'),
        if (Device.ios) feature('跟随桌面外观', '支持浅色、深色与系统着色外观'),
        if (Device.android)
          NexioCard(
            children: [
              OptionTile<int>('小组件适应布局', data.integer('padding'), const {
                0: '标准',
                1: '4×6',
                2: '4×7',
                3: '4×6 无字',
                4: '4×7 无字',
              }, (value) => put('padding', value)),
            ],
          ),
        NexioSection(context.tr('显示内容')),
        NexioCard(
          children: [
            ToggleTile(
              '隐藏已结束课程',
              data.flag('hideFinished', true),
              (v) => put('hideFinished', v),
            ),
            ToggleTile(
              '显示教师',
              data.flag('teacher', true),
              (v) => put('teacher', v),
            ),
            ToggleTile(
              '显示日程',
              data.flag('agenda', true),
              (v) => put('agenda', v),
            ),
          ],
        ),
        NexioSection(context.tr('外观')),
        NexioCard(
          children: [
            NexioTile(
              context.tr('深色模式'),
              detail: context.tr(
                ['跟随系统', '浅色', '深色'][data.integer('theme').clamp(0, 2)],
              ),
              onTap: () async {
                final v = await choose(context, '深色模式', {
                  0: '跟随系统',
                  1: '浅色',
                  2: '深色',
                }, selected: data.integer('theme'));
                if (v != null && mounted) put('theme', v);
              },
            ),
            slide('scale', '字体大小', scale, .8, 1.5, 14),
            slide('opacity', '背景不透明度', opacity, 0, 1, 20),
          ],
        ),
        const Note('未单独自定义的小部件会使用默认外观。'),
        const Note('长按桌面添加小部件，支持的尺寸与样式取决于系统。课表内容会显示在桌面上。'),
        if (Device.android) ...[smallGap, const CourseAccess()],
      ],
    );
  }
}
