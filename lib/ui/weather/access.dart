part of '../weather.dart';

String _providers(BuildContext c, WeatherSource source) => [
  if (source.needsDistrict) c.tr('小米天气'),
  if (source.usesOpenMeteo) 'Open-Meteo',
  if (source == WeatherSource.weatherCn || source == WeatherSource.fusion)
    c.tr('中国天气网'),
].join(' / ');

Future<void> chooseWeatherSource(
  BuildContext c,
  WeatherFeed feed,
  WeatherSource source,
) async {
  if (source == feed.source) return;
  if (feed.place != null &&
      !await confirm(
        c,
        '天气数据源',
        c.fmt('下次查询将通过 %s 获取当前地区的天气。中国天气网只接收区县代码，区县代码由小米天气根据坐标查询。', [
          _providers(c, source),
        ]),
      )) {
    return;
  }
  if (c.mounted) feed.choose(source);
}

class _WeatherAccess extends StatelessWidget {
  const _WeatherAccess({
    required this.feed,
    this.search,
    this.locate,
    this.clear,
  });
  final WeatherFeed feed;
  final VoidCallback? search, locate, clear;

  @override
  Widget build(BuildContext context) {
    final selected = feed.place;
    final label = selected == null || selected.nearby
        ? context.tr(selected == null ? '选择城市' : '附近')
        : selected.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NexioCard(
          children: [
            NexioTile(context.tr('城市'), detail: label, onTap: search),
            NexioTile(context.tr('使用大致位置'), onTap: locate),
            if (selected != null) ...[
              ToggleTile(
                '今日页面可见时自动刷新',
                feed.prefs.flag('refreshWeather'),
                feed.setAutomatic,
                subtitle: '沿用已选区域，每 15 分钟更新，失败时一分钟后重试',
              ),
              NexioTile(context.tr('清除城市和天气数据'), chevron: false, onTap: clear),
            ],
          ],
        ),
        gap,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            [
              context.fmt('通过 %s 查询天气，手动选择城市无需定位。', [
                _providers(context, feed.source),
              ]),
              if (feed.current.isNotEmpty && feed.source != feed.currentSource)
                context.fmt('刷新后切换至 %s', [context.tr(feed.source.label)]),
            ].join('\n'),
            style: _muted(context),
          ),
        ),
      ],
    );
  }
}

class _WeatherSources extends StatelessWidget {
  const _WeatherSources(this.report);
  final Json report;

  @override
  Widget build(BuildContext context) {
    final keys = strings(report['sources']);
    final sources = keys.isEmpty
        ? [WeatherSource.read(report['model'])]
        : keys.map(WeatherSource.read).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
      child: Column(
        children: [
          Text(
            sources.map((s) => context.tr(s.label)).join(' '),
            style: _muted(context, 11),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 3),
          Text(
            context.tr(sources.length > 1 ? '多家源加权融合，温度取中位数' : '单一数据源，未融合'),
            style: _muted(context, 10),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
