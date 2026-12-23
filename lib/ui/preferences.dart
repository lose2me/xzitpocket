import 'package:flutter/services.dart';
import '../platform/device.dart';
import 'appearance.dart';
import 'holidays.dart';
import 'kit.dart';
import 'onboarding.dart';
import 'weather.dart';
import '../data/weather.dart';

class Preferences extends StatelessWidget {
  const Preferences({super.key, this.embedded = false, this.androidApi = 0});
  final int androidApi;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final prefs = model.prefs;
    final solid = context.glass == GlassMaterial.solid;
    final follow = prefs.integer('theme') == ThemeMode.system.index;
    final weather = prefs.flag('weather', true);
    final feed = model.weather;
    Widget option(
      String name,
      String key,
      List<String> choices, {
      int initial = 0,
      String? subtitle,
    }) => OptionTile<int>(
      name,
      prefs.integer(key, initial).clamp(0, choices.length - 1),
      choices.asMap(),
      (value) => model.put(key, value, sync: key == 'language'),
      subtitle: subtitle,
    );
    return PageShell(
      '应用个性化',
      embedded: embedded,
      children: [
        const _ThemePicker(),
        NexioCard(
          children: [
            ToggleTile(
              '自动切换深色模式',
              follow,
              (value) => model.put(
                'theme',
                (value ? ThemeMode.system : ThemeMode.light).index,
              ),
            ),
            if (androidApi >= 31)
              ToggleTile('莫奈取色', prefs.flag('monet'), (enabled) async {
                if (!enabled) {
                  model.put('monet', false, sync: true);
                } else if (!await model.refreshAccent(enable: true) &&
                    context.mounted) {
                  context.toast('需要 Android 12 或更高版本');
                }
              }, subtitle: '跟随系统壁纸对应用进行配色'),
          ],
        ),
        gap,
        NexioCard(
          children: [
            option('应用材质效果', 'material', glassLabels),
            OptionTile<bool>(
              '渐进模糊样式',
              prefs.flag('couiBlur'),
              const {false: '默认样式', true: 'COUI 样式'},
              solid ? null : (value) => model.put('couiBlur', value),
              subtitle: solid ? '无材质档下不可用' : null,
            ),
          ],
        ),
        NexioSection(context.tr('应用设置')),
        NexioCard(
          children: [
            option('主界面风格', 'mode', homeStyles, subtitle: '沉浸模式隐藏底部导航'),
            option(
              '默认首页',
              'tab',
              tabLabels,
              initial: 1,
              subtitle: '首次启动时默认显示的页面',
            ),
            if (androidApi >= 34)
              ToggleTile(
                '预测性返回动画',
                prefs.flag('predictive', true),
                (v) => model.put('predictive', v),
                subtitle: '返回进度实时跟随手指的动画',
              ),
            ToggleTile(
              '显示天气',
              weather,
              (v) => model.put('weather', v),
              subtitle: '今日页与课表顶栏的天气显示',
            ),
            ToggleTile(
              '应用触感反馈',
              prefs.flag('haptic', true),
              (v) => model.put('haptic', v),
              subtitle: '点击、滑动、底栏切换等操作的震动反馈',
            ),
            if (Device.android) const RecentsTile(),
          ],
        ),
        gap,
        NexioCard(
          children: [
            option('设置语言', 'language', languages, initial: Strings.of(context)),
            NexioTile(
              context.tr('课表外观'),
              onTap: () => AppearancePage.open(context, model.currentWeek),
            ),
          ],
        ),
        NexioSection(context.tr('数据源')),
        NexioCard(
          children: [
            OptionTile<WeatherSource>(
              '天气数据源',
              feed.source,
              {for (final choice in WeatherSource.values) choice: choice.label},
              feed.choose,
              subtitle: feed.current.isEmpty
                  ? '选择城市或使用大致位置后显示天气'
                  : context.fmt('当前地区 %s', [
                      weatherCity(context, feed.current),
                    ]),
            ),
            if (weather)
              NexioTile(
                context.tr('天气'),
                detail: weatherCity(context, feed.current),
                onTap: () => context.push(const WeatherPage()),
              ),
            const HolidaySourceTile(),
          ],
        ),
      ],
    );
  }
}

class _ThemePicker extends StatelessWidget {
  const _ThemePicker();
  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final selection =
        ThemeMode.values[model.prefs.integer('theme').clamp(0, 2)];
    final effective = selection == ThemeMode.system
        ? (MediaQuery.platformBrightnessOf(context) == Brightness.dark
              ? ThemeMode.dark
              : ThemeMode.light)
        : selection;
    Widget choice(ThemeMode mode) {
      final active = effective == mode;
      final light = mode == ThemeMode.light;
      final title = context.tr(light ? '浅色模式' : '深色模式');
      return Expanded(
        child: NexioPreferenceFocus.mark(
          context,
          title,
          Semantics(
            selected: active,
            child: NexioPress(
              onTap: () {
                if (!active) model.put('theme', mode.index);
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    padding: const EdgeInsets.all(3),
                    decoration: ShapeDecoration(
                      shape: RoundedSuperellipseBorder(
                        borderRadius: BorderRadius.circular(26),
                        side: BorderSide(
                          width: 3,
                          color: active ? context.accent : Colors.transparent,
                        ),
                      ),
                    ),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: ClipRSuperellipse(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(
                          'assets/images/theme_preview_${light ? 'light' : 'night'}.png',
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                  ),
                  smallGap,
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: active ? context.accent : context.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 21),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              choice(ThemeMode.light),
              const SizedBox(width: 4),
              choice(ThemeMode.dark),
            ],
          ),
        ),
      ),
    );
  }
}

/// This is a device-local Android task preference. Only report a successful
/// change after the host has applied it to the current task.
class RecentsTile extends StatefulWidget {
  const RecentsTile({super.key});
  @override
  State<RecentsTile> createState() => _RecentsState();
}

class _RecentsState extends State<RecentsTile> {
  bool? hidden;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    update();
  }

  Future<void> update([bool? value]) async {
    if (busy) return;
    if (value != null) setState(() => busy = true);
    try {
      final result = await context.read.device.call<bool>(
        'hideFromRecents',
        value,
      );
      if (mounted) setState(() => hidden = result);
    } on PlatformException {
      if (mounted && value != null) context.toast('未能更改最近任务卡片的显示状态');
    } on MissingPluginException {
      if (mounted) setState(() => hidden = null);
    } finally {
      if (mounted && busy) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ToggleTile(
    '隐藏后台',
    hidden ?? false,
    update,
    enabled: hidden != null && !busy,
    subtitle: '返回桌面时，隐藏应用的最近任务卡片',
  );
}
