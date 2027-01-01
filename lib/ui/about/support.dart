import '../../data/appreciations.dart';
import '../kit.dart';
import '../paged_list.dart';

class SupportPage extends StatefulWidget {
  const SupportPage({super.key, required this.client, this.embedded = false});
  final AppreciationClient client;
  final bool embedded;
  @override
  State<SupportPage> createState() => _SupportState();
}

class _SupportState extends State<SupportPage> {
  late final podium = widget.client.top();
  @override
  Widget build(BuildContext context) => PageShell(
    '捐赠支持',
    maxWidth: 672,
    embedded: widget.embedded,
    contentSliver: PagedList<Appreciation>(
      fetch: widget.client.recent,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SupportHero(),
          FutureBuilder<List<Appreciation>>(
            future: podium,
            builder: (c, result) => result.hasData && result.data!.isNotEmpty
                ? _Podium(result.data!)
                : const SizedBox.shrink(),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: NexioSection(context.tr('最近支持'), top: 24)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 12, bottom: 8),
                  child: Text(
                    context.tr('持续更新'),
                    textAlign: TextAlign.end,
                    style: TextStyle(color: context.actionColor, fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      empty: NexioCard(
        padding: const EdgeInsets.all(28),
        children: [
          Text(
            context.tr('还没有公开的捐赠记录'),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.actionColor, fontSize: 14),
          ),
        ],
      ),
      failure: '名单暂时没拉下来',
      grouped: true,
      item: (item, _) => _Supporter(item),
    ),
  );
}

const _gold = Color(0xffe8c26a);

class _SupportHero extends StatelessWidget {
  const _SupportHero();
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (c, constraints) {
      final wide = constraints.maxWidth >= 544;
      final copy = Column(
        crossAxisAlignment: wide
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          Text(
            c.tr('名字留在这一页'),
            style: heading.copyWith(height: 24 / 17),
            textAlign: wide ? TextAlign.start : TextAlign.center,
          ),
          smallGap,
          Text(
            c.tr('课表一直免费，服务器和域名不是。你的每一份支持，都会变成下一次更新。'),
            textAlign: wide ? TextAlign.start : TextAlign.center,
            style: TextStyle(fontSize: 14, height: 1.5, color: c.actionColor),
          ),
        ],
      );
      final code = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 250),
        child: Column(
          children: [
            Container(
              width: wide ? 236 : 228,
              padding: const EdgeInsets.all(8),
              decoration: ShapeDecoration(
                color: Colors.white,
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: const BorderSide(color: Color(0x0f000000)),
                ),
              ),
              child: ClipRSuperellipse(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Image.asset(
                    'assets/images/zanshangma.webp',
                    semanticLabel: c.tr('赞赏码'),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            gap,
            Text(
              c.tr('微信扫码 金额随意'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              c.tr('支持原作者 HaoZai000'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.summaryColor,
                fontSize: 11.5,
                height: 16 / 11.5,
              ),
            ),
            Text(
              c.tr('备注里留句话，名字会出现在下面的支持名单里'),
              style: TextStyle(
                color: c.actionColor,
                fontSize: 11.5,
                height: 16 / 11.5,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
      return NexioCard(
        children: [
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: wide ? 28 : 20,
              vertical: wide ? 26 : 22,
            ),
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, .24),
                radius: .82,
                colors: [
                  _gold.withValues(alpha: c.dark ? .10 : .15),
                  _gold.withValues(alpha: 0),
                ],
              ),
            ),
            child: wide
                ? Row(
                    spacing: 32,
                    children: [
                      Expanded(child: copy),
                      code,
                    ],
                  )
                : Column(spacing: 20, children: [copy, code]),
          ),
        ],
      );
    },
  );
}

extension on Appreciation {
  bool anonymous(BuildContext context) =>
      nickname.isEmpty || nickname == '匿名' || nickname == context.tr('匿名');
  String label(BuildContext context) =>
      anonymous(context) ? context.tr('匿名') : nickname;
  Widget avatar(BuildContext context, double size) => SizedBox.square(
    dimension: size,
    child: anonymous(context)
        ? Opacity(
            opacity: .65,
            child: Image.asset(
              'assets/images/anonymous.png',
              excludeFromSemantics: true,
            ),
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              color: context.accent.withValues(alpha: .12),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  nickname.characters.first.toUpperCase(),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: context.accent,
                    fontSize: size * .36,
                  ),
                ),
              ),
            ),
          ),
  );
}

class _Supporter extends StatelessWidget {
  const _Supporter(this.value);
  final Appreciation value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    child: Row(
      spacing: 12,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        value.avatar(context, 40),
        Expanded(
          flex: 3,
          child: Column(
            spacing: 2,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value.label(context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (value.remark.isNotEmpty)
                Text(
                  value.remark,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 17 / 12.5,
                    color: context.actionColor,
                  ),
                ),
            ],
          ),
        ),
        Flexible(
          flex: 2,
          child: Column(
            spacing: 2,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value.amount,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (value.time.isNotEmpty)
                Text(
                  value.time,
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 11.5, color: context.actionColor),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Podium extends StatelessWidget {
  const _Podium(this.people);
  final List<Appreciation> people;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      NexioSection(context.tr('累计赞助'), top: 24),
      NexioCard(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -.4),
                radius: 1.35,
                colors: [Color(0x1fe8c26a), Color(0x00e8c26a)],
              ),
            ),
            child: LayoutBuilder(
              builder: (c, box) => Row(
                spacing: 8,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final rank in [2, 1, 3])
                    Expanded(
                      child: _Slot(
                        rank,
                        people.elementAtOrNull(rank - 1),
                        wide: box.maxWidth >= 500,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ],
  );
}

class _Slot extends StatelessWidget {
  const _Slot(this.rank, this.person, {required this.wide});
  final int rank;
  final Appreciation? person;
  final bool wide;
  @override
  Widget build(BuildContext context) {
    final dark = context.dark;
    final first = rank == 1;
    final accent = switch (rank) {
      1 => dark ? _gold : const Color(0xffb07c11),
      2 => dark ? const Color(0xffc5cdd8) : const Color(0xff6c7683),
      _ => dark ? const Color(0xffd4a574) : const Color(0xffa46a32),
    };
    final avatar = (first ? 60.0 : 48.0) + (wide ? 8 : 0);
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: accent.withValues(alpha: first ? .34 : .20)),
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        shape: shape,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: first ? .16 : .07),
            context.bg,
          ],
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 14),
          _Medallion(size: avatar, person: person, accent: accent),
          smallGap,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              person?.label(context) ?? context.tr('虚位以待'),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: first ? 13.5 : 12.5,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              person?.amount ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: first ? 12.5 : 12, color: accent),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            alignment: Alignment.center,
            constraints: BoxConstraints(
              minHeight: const [0.0, 52, 40, 34][rank].toDouble(),
            ),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: dark ? .10 : .07),
              border: Border(
                top: BorderSide(
                  width: .5,
                  color: accent.withValues(alpha: .18),
                ),
              ),
            ),
            child: Text(
              '$rank',
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w500,
                fontSize: const [0.0, 26, 21, 19][rank].toDouble(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Medallion extends StatelessWidget {
  const _Medallion({
    required this.size,
    required this.person,
    required this.accent,
  });
  final double size;
  final Appreciation? person;
  final Color accent;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    child: AspectRatio(
      aspectRatio: 1,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: .32),
          shape: BoxShape.circle,
        ),
        child: person?.avatar(context, size - 4),
      ),
    ),
  );
}
