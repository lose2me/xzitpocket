import '../domain/widget_appearance.dart';
import '../platform/device.dart';
import 'course_access.dart';
import 'kit.dart';
import 'widget_gallery.dart';
import 'widget_guide.dart';
import 'operation.dart';

class WidgetsPage extends StatefulWidget {
  const WidgetsPage({
    super.key,
    this.embedded = false,
    this.showOptions = false,
  });
  final bool embedded;
  final bool showOptions;
  @override
  State<WidgetsPage> createState() => _WidgetsState();
}

class _WidgetsState extends State<WidgetsPage> {
  WidgetKind kind = WidgetKind.schedule;
  late bool options = widget.showOptions;
  final Json draft = {};

  @override
  void didUpdateWidget(WidgetsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.showOptions != oldWidget.showOptions) {
      options = widget.showOptions;
    }
  }

  void put(String key, dynamic v) {
    final m = context.read;
    draft.remove(key);
    m.put('widget', {...object(m.prefs['widget']), key: v}, sync: true);
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final data = {...object(m.prefs['widget']), ...draft};
    final compact =
        MediaQuery.sizeOf(context).height -
            MediaQuery.viewPaddingOf(context).vertical <
        500;
    final add = NexioButton(
      context.tr('添加到桌面'),
      onPressed: context.withHaptic(
        Haptic.tap,
        () => WidgetGuide.current.open(context),
      ),
    );
    return PageShell(
      '桌面小部件',
      embedded: widget.embedded,
      floatingBottom: !compact,
      actions: [
        Semantics(
          expanded: options,
          child: PageAction(
            options ? NexioSymbol.close : NexioSymbol.more,
            '其他操作',
            context.withHaptic(
              Haptic.tap,
              () => setState(() => options = !options),
            ),
          ),
        ),
      ],
      bottom: compact
          ? null
          : Builder(
              // Keep the floating action out of the glass panel's sampled background.
              builder: (context) => AnimatedOpacity(
                opacity: ModalRoute.isCurrentOf(context) == false ? 0 : 1,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 150),
                child: add,
              ),
            ),
      // The introduction reserves 120 dp including system navigation.
      contentBottom: compact
          ? null
          : 120 - MediaQuery.paddingOf(context).bottom,
      children: [
        WidgetGallery(
          kind: kind,
          settings: data,
          onChanged: (value) => setState(() => kind = value),
        ),
        if (compact)
          Padding(padding: const EdgeInsets.only(top: 12), child: add),
        NexioCardExpand(visible: !options, builder: (_) => introduction(data)),
        NexioCardExpand(visible: options, builder: (_) => preferences(data)),
      ],
    );
  }

  Widget introduction(Json data) {
    Widget feature(String title, String description) => Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 7, right: 12),
            width: 8,
            height: 1,
            color: context.accent,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(title),
                  style: heading.copyWith(
                    fontSize: 16,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.tr(description),
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: context.actionColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: NexioCard(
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
          ),
      ],
    );
  }

  Widget preferences(Json data) {
    final m = context.model;
    final scale = data.real('scale', 1).clamp(.8, 1.5);
    final opacity = data.real('opacity', 1).clamp(0.0, 1.0);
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
              mark: 1,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (Device.android) ...[
          smallGap,
          NexioCard(children: [WidgetPinTile(kind)]),
          smallGap,
          const CourseAccess(),
        ],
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
            ToggleTile('显示日程', data.flag('agenda'), (v) => put('agenda', v)),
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
      ],
    );
  }
}
