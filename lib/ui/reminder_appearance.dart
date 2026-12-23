import '../data/translations.dart';
import '../domain/reminders.dart';
import 'ai.dart';
import 'kit.dart';
import 'operation.dart';
import 'card_overlay.dart';

part 'reminder_preview.dart';

Future<void> showReminderAppearance(
  BuildContext context, {
  required bool activity,
  required bool island,
  Rect? anchor,
}) => showCardOverlay<void>(
  context,
  (c) => _Appearance(activity: activity, island: island, anchor: anchor),
  anchorPoint: anchor?.center,
  duration: const Duration(milliseconds: 509),
);

class _Appearance extends StatelessWidget {
  const _Appearance({
    required this.activity,
    required this.island,
    this.anchor,
  });
  final Rect? anchor;
  final bool activity, island;

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final settings = model.reminderSettings;
    final compact = settings.integer('scope').clamp(0, 3);
    final live = settings.flag('activity', true);
    final slots = LiveAppearance(settings);
    final ai = settings.flag('useAiAliases');
    Widget side(String title, String key, LiveSlot slot) =>
        OptionTile(title, slot, const {
          LiveSlot.course: '课程名称',
          LiveSlot.location: '上课地点',
          LiveSlot.countdown: '倒计时',
        }, (mode) => model.updateReminders({key: mode.index}));
    return GlassDialog(
      anchor: anchor,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      radius: 34,
      tint: context.bg.withValues(alpha: .96),
      child: SingleChildScrollView(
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
                        fontWeight: FontWeight.w600,
                        fontSize: 20,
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
            if (activity) ...[
              const SizedBox(height: 8),
              NexioCard(
                children: [
                  OptionTile<bool>('通知样式', live, {
                    true: island ? '灵动岛' : '实况通知',
                    false: '普通通知',
                  }, (value) => model.updateReminders({'activity': value})),
                ],
              ),
              NexioCardExpand(
                visible: live,
                builder: (_) => Column(
                  children: [
                    gap,
                    NexioCard(
                      children: [
                        if (island) ...[
                          side('灵动岛左侧', 'islandLeft', slots.left),
                          side('灵动岛右侧', 'islandRight', slots.right),
                          side('课中灵动岛右侧', 'islandInClass', slots.inClass),
                        ] else
                          side('实时动态右侧', 'liveRight', slots.android),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            NexioSection(context.tr('通知精简')),
            NexioCard(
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
                        (value) =>
                            model.updateReminders({'useAiAliases': value}),
                      ),
                      if (ai)
                        NexioTile(
                          context.tr('一键精简'),
                          subtitle: context.tr('选择课程名和地点，预览简称后应用'),
                          onTap: () => context.push(const AiPage()),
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
            ),
          ],
        ),
      ),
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
