import 'actions.dart';
import 'appearance.dart';
import 'kit.dart';
import 'chrome.dart';

class ScheduleMenu extends StatelessWidget {
  const ScheduleMenu({
    super.key,
    required this.controller,
    required this.isWeek,
    required this.week,
    this.preview,
    required this.openSettings,
  });
  final MenuController controller;
  final bool isWeek;
  final int week;
  final Json? preview;
  final VoidCallback openSettings;

  static void selectView(AppModel model, bool isWeek, bool enabled) {
    final name = isWeek ? 'timeline' : 'dayTimeline';
    if (enabled == model.style.flag(name)) return;
    model.library.appearance = {...model.style, name: enabled};
    model.changed(sync: false);
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final style = visibleScheduleStyle(context, preview ?? model.style);
    final chrome = ScheduleChrome(
      context,
      isWeek || style.str('wallpaper').isNotEmpty ? style : const {},
    );
    final name = isWeek ? 'timeline' : 'dayTimeline';
    final timeline = style.flag(name);
    final standard = isWeek ? '周视图' : '日视图';
    Widget icon(NexioSymbol symbol) =>
        NexioIcon(symbol, size: 23, color: context.ink);
    return SizedBox(
      width: ScheduleGlyph.slot,
      // The floating menu ends 15 dp from the edge. Keep the anchor and
      // the visible trigger together as the menu grows.
      child: Padding(
        padding: const EdgeInsets.only(left: 5, right: 3),
        child: NexioMorphMenu(
          controller: controller,
          width: Strings.of(context) == 4 ? 258 : 200,
          label: context.tr('更多'),
          haptics: model.prefs.flag('haptic', true),
          surfaceBuilder: glassMenuSurface,
          isolateSubmenuBackdrop: true,
          group: model.comparing
              ? null
              : NexioMenuGroup(
                  context.tr('切换视图'),
                  context.tr(timeline ? '时间轴视图' : standard),
                  [
                    for (final value in [false, true])
                      NexioMenuItem(
                        context.tr(value ? '时间轴视图' : standard),
                        () => selectView(model, isWeek, value),
                        selected: value == timeline,
                      ),
                  ],
                  icon: icon(NexioSymbol.gridView),
                ),
          items: [
            if (!model.comparing)
              NexioMenuItem(
                context.tr('课程管理'),
                () => CourseManager.open(context),
                icon: icon(NexioSymbol.backup),
              ),
            NexioMenuItem(
              context.tr('课表外观'),
              () => AppearancePage.open(context, week, tab: isWeek ? 1 : 0),
              icon: icon(NexioSymbol.background),
            ),
            if (model.prefs.integer('mode') == 1)
              NexioMenuItem(
                context.tr('设置'),
                openSettings,
                icon: icon(NexioSymbol.settings),
              ),
          ],
          child: ScheduleGlyph(NexioSymbol.more, chrome: chrome),
        ),
      ),
    );
  }
}
