part of '../weather.dart';

class _AlertBadge extends StatelessWidget {
  const _AlertBadge(this.alert);
  final Json alert;

  @override
  Widget build(BuildContext context) {
    final dark = context.dark;
    final (seed, light, night) = switch (alert.str('level')) {
      '红色' => (0xffd93025, 0xffb3261e, 0xffff8a80),
      '橙色' => (0xffe8710a, 0xff9a4b00, 0xffffb74d),
      '黄色' => (0xfff2c200, 0xff6f5800, 0xffffe066),
      '蓝色' => (0xff2b6cf6, 0xff1b4fd8, 0xff90b4ff),
      _ => (dark ? 0xffffffff : 0xff000000, 0xff202020, 0xffeeeeee),
    };
    return Container(
      constraints: const BoxConstraints(maxWidth: 60),
      decoration: BoxDecoration(
        color: Color(seed).withValues(alpha: dark ? .24 : .14),
        borderRadius: BorderRadius.circular(4),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Text(
        context.tr(alert.str('kind').isEmpty ? '气象' : alert.str('kind')),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: Color(dark ? night : light),
          fontSize: 12,
          height: 1.25,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _WeatherAlerts extends StatelessWidget {
  const _WeatherAlerts(this.alerts);
  final List<Json> alerts;

  @override
  Widget build(BuildContext context) => _SkyCard(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final alert in alerts) ...[
          if (alert != alerts.first) const Divider(height: 26),
          _AlertRow(
            alert,
            key: ValueKey((alert['title'], alert['date'], alert['time'])),
          ),
        ],
      ],
    ),
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
  );
}

class _AlertRow extends StatefulWidget {
  const _AlertRow(this.alert, {super.key});
  final Json alert;

  @override
  State<_AlertRow> createState() => _AlertRowState();
}

class _AlertRowState extends State<_AlertRow> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final alert = widget.alert;
    final level = alert.str('level');
    final color = switch (level) {
      '红色' => const Color(0xffd9534f),
      '橙色' => const Color(0xffe8833a),
      '黄色' => const Color(0xffe8b23a),
      _ => const Color(0xff4a90d9),
    };
    final kind = alert.str('kind');
    final title = kind.isEmpty
        ? alert.str('title')
        : level.isEmpty
        ? context.fmt('%s预警', [context.tr(kind)])
        : context.fmt('%s%s预警', [context.tr(kind), context.tr(level)]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                title,
                style: heading.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            if (level.isNotEmpty) ...[
              const SizedBox(width: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: color.withValues(alpha: .14),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  child: Text(
                    context.tr(level),
                    style: TextStyle(
                      fontSize: 11,
                      color: color,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (alert.str('time').isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            context.fmt('%s 发布', [alert.str('time')]),
            style: _muted(context, 11),
          ),
        ],
        if (alert.str('detail').isNotEmpty) ...[
          Divider(height: 21, color: context.ink.withValues(alpha: .06)),
          LayoutBuilder(
            builder: (c, b) {
              final style = _muted(
                c,
                13,
              ).copyWith(height: 21 / 13, letterSpacing: 0);
              final text = alert.str('detail');
              final measure = TextPainter(
                text: TextSpan(
                  text: text,
                  style: DefaultTextStyle.of(c).style.merge(style),
                ),
                textDirection: Directionality.of(c),
                textScaler: MediaQuery.textScalerOf(c),
                maxLines: 4,
              )..layout(maxWidth: b.maxWidth);
              final more = measure.didExceedMaxLines;
              measure.dispose();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  resizeContent(
                    c,
                    alignment: Alignment.topLeft,
                    child: Text(
                      text,
                      maxLines: expanded ? null : 4,
                      overflow: expanded
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      style: style,
                    ),
                  ),
                  if (more)
                    NexioPress(
                      onTap: () => setState(() => expanded = !expanded),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(2, 8, 8, 4),
                        child: Text(
                          c.tr(expanded ? '收起' : '展开全文'),
                          style: TextStyle(
                            color: color,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
        if (alert.str('publisher').isNotEmpty) ...[
          smallGap,
          Text(
            context.fmt('来源 %s', [alert.str('publisher')]),
            style: _muted(context, 11),
          ),
        ],
      ],
    );
  }
}

class _Indices extends StatelessWidget {
  const _Indices(this.items);
  final List<Json> items;
  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    return _SkyCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(context.tr('生活指数'), style: _muted(context, 14)),
          ),
          gap,
          LayoutBuilder(
            builder: (c, b) {
              const gutter = 8.0;
              final columns = b.maxWidth >= 260 * scale ? 2 : 1;
              final width = (b.maxWidth - gutter * (columns - 1)) / columns;
              return Wrap(
                spacing: gutter,
                runSpacing: gutter,
                children: [
                  for (final item in items.take(8))
                    SizedBox(width: width, child: _IndexTile(item)),
                ],
              );
            },
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
    );
  }
}

class _IndexTile extends StatelessWidget {
  const _IndexTile(this.item);
  final Json item;

  @override
  Widget build(BuildContext context) {
    final name = item.str('name'),
        level = item.str('level'),
        tip = item.str('tip');
    final style = _muted(context, 12).copyWith(height: 17 / 12);
    return NexioPress(
      onTap: tip.isEmpty
          ? null
          : () => _openWeatherDetail(context, name, [
              Text(level, style: heading),
              gap,
              Text(tip, style: const TextStyle(fontSize: 16, height: 1.5)),
            ]),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: context.ink.withValues(alpha: .05),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
            const SizedBox(height: 5),
            Text(
              level.isEmpty ? '—' : level,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: heading.copyWith(fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(12) * 34 / 12,
              child: Text(
                tip,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
