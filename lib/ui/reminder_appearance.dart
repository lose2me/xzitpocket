import '../data/translations.dart';
import '../domain/reminders.dart';
import 'ai/shorten.dart';
import 'kit.dart';
import 'operation.dart';
import 'reminder_access.dart';
import 'card_overlay.dart';

part 'reminder_preview.dart';

Future<void> showReminderAppearance(
  BuildContext context, {
  required Json status,
  Rect? anchor,
}) => showCardOverlay<void>(
  context,
  (c) => _Appearance(status: status, anchor: anchor),
  anchorPoint: anchor?.center,
  blurBackground: true,
  duration: const Duration(milliseconds: 509),
);

class _Appearance extends StatelessWidget {
  const _Appearance({required this.status, this.anchor});
  final Rect? anchor;
  final Json status;

  @override
  Widget build(BuildContext context) {
    return GlassDialog(
      anchor: anchor,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      radius: 34,
      tint: context.bg.withValues(alpha: .96),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 2),
                    child: Text(
                      context.tr('通知外观'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 19,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: NexioIcon(
                    NexioSymbol.close,
                    size: 22,
                    color: context.ink,
                  ),
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 40,
                  ),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _StyleOptions(status),
                    NexioSection(context.tr('通知精简')),
                    const _CompactOptions(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StyleOptions extends StatelessWidget {
  const _StyleOptions(this.status);
  final Json status;

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final settings = model.reminderSettings;
    final choices = NotificationStyle.choices(status);
    if (choices.length <= 1) return const SizedBox.shrink();
    final style = NotificationStyle.read(status, settings);
    final slots = LiveAppearance(settings);
    Widget side(String title, String key, LiveSlot slot, {String? subtitle}) =>
        OptionTile(
          title,
          slot,
          const {
            LiveSlot.course: '课程名称',
            LiveSlot.location: '上课地点',
            LiveSlot.countdown: '倒计时',
          },
          (mode) => model.updateReminders({key: mode.index}),
          subtitle: subtitle,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        NexioCard(
          children: [
            OptionTile<NotificationStyle>(
              '通知样式',
              style,
              choices,
              (next) => model.updateReminders(next.settings),
            ),
          ],
        ),
        NexioCardExpand(
          visible: style != NotificationStyle.plain,
          builder: (_) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              gap,
              NexioCard(
                children: [
                  if (style == NotificationStyle.apple) ...[
                    side('灵动岛左侧', 'islandLeft', slots.left),
                    side('灵动岛右侧', 'islandRight', slots.right),
                    side('课中灵动岛右侧', 'islandInClass', slots.inClass),
                  ] else if (style == NotificationStyle.xiaomi) ...[
                    side('超级岛左侧', 'islandLeft', slots.left),
                    side('超级岛右侧', 'islandRight', slots.right),
                    side('息屏显示', 'islandAod', slots.aod, subtitle: '全天候显示时无效'),
                  ] else
                    side('实时动态右侧', 'liveRight', slots.android),
                ],
              ),
              if (style == NotificationStyle.live && !status.flag('promotion'))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    context.tr('未开启实况通知权限'),
                    style: TextStyle(
                      color: context.secondary,
                      fontSize: 12.5,
                      height: 1.44,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CompactOptions extends StatelessWidget {
  const _CompactOptions();

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final settings = model.reminderSettings;
    final compact = settings.integer('scope').clamp(0, 3);
    final ai = settings.flag('useAiAliases');
    return NexioCard(
      children: [
        OptionTile<int>('精简范围', compact, const {
          0: '原始文本',
          1: '精简地点',
          2: '精简课程',
          3: '精简地点与课程',
        }, (scope) => model.updateReminders({'scope': scope})),
        NexioCardExpand(
          visible: compact > 0,
          builder: (_) => Column(
            children: [
              OptionTile<bool>(
                '精简方式',
                ai,
                const {false: '正则精简', true: 'AI 精简'},
                (value) => model.updateReminders({'useAiAliases': value}),
                summaries: const {false: '按预设规则对地点进行精简', true: '一键按课表生成精简结果'},
              ),
              NexioCardExpand(
                visible: ai,
                builder: (_) => const ShortenLabels(),
              ),
              NexioTile(
                context.tr('查看精简预览'),
                subtitle: context.tr('预览精简后的课程地点'),
                onTap: () => showCardOverlay<void>(
                  context,
                  (c) => const _Preview(),
                  nested: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Dictionary extends StatefulWidget {
  const _Dictionary({required this.ai, required this.value});
  final bool ai;
  final String value;
  @override
  State<_Dictionary> createState() => _DictionaryState();
}

class _DictionaryState extends State<_Dictionary> {
  late String value = widget.value;
  String? error;
  void save() {
    final parse = widget.ai
        ? ShortLabel.parseAbbreviations
        : ShortLabel.parseAliases;
    final invalid = value
        .split('\n')
        .any(
          (line) =>
              line.trim().isNotEmpty &&
              !line.trimLeft().startsWith('#') &&
              parse(line).isEmpty,
        );
    if (invalid) {
      setState(() => error = widget.ai ? '请按原名=简称填写，简称应比原名短' : '每行一条，完整名称=简称');
      return;
    }
    Navigator.pop(context, value.trim());
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetTitle(widget.ai ? '通知精简缩略语' : '自定义简称'),
      const Note('每行一条，完整名称=简称'),
      TextFormField(
        initialValue: value,
        decoration: InputDecoration(
          hintText: context.tr('第一教学楼=一教\n高等数学=高数'),
          errorText: error == null ? null : context.tr(error!),
          errorMaxLines: 3,
        ),
        minLines: 4,
        maxLines: 8,
        maxLength: widget.ai ? null : 3000,
        onChanged: (s) {
          value = s;
          if (error != null) setState(() => error = null);
        },
      ),
      SheetActions(save),
    ],
  );
}
