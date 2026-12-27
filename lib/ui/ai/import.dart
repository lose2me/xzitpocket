import 'dart:async';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import '../../data/plain.dart';
import '../../domain/course.dart';
import '../../domain/grid.dart';
import '../../domain/schedule.dart';
import '../card_overlay.dart';
import '../editor.dart';
import '../kit.dart';
import '../operation.dart';

typedef _Input = (String, Schedule, String);
PlainPreview _parse(_Input data) =>
    PlainSchedule.preview(data.$1, data.$2, unnamed: data.$3);

class AiImportPage extends StatefulWidget {
  const AiImportPage({super.key});
  @override
  State<AiImportPage> createState() => _AiImportState();
}

class _AiImportState extends State<AiImportPage>
    with Operation, SingleTickerProviderStateMixin {
  final focus = FocusNode();
  late final reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    reverseDuration: const Duration(milliseconds: 180),
  );
  late final height = CurvedAnimation(
    parent: reveal,
    curve: Curves.easeOutCubic,
  );
  late final original = context.read.schedule;
  PlainPreview? preview;
  Timer? timer;
  int revision = 0;
  bool waiting = false;

  @override
  void initState() {
    super.initState();
    // Materialize the animation objects while the element is active. A
    // lazy field initializer can otherwise try to read TickerMode from a
    // deactivated context during dispose on slower renderers.
    reveal;
    height;
  }

  @override
  void dispose() {
    timer?.cancel();
    height.dispose();
    reveal.dispose();
    focus.dispose();
    super.dispose();
  }

  void changed(String text) {
    timer?.cancel();
    final version = ++revision;
    if (!waiting) setState(() => waiting = true);
    if (text.trim().isEmpty) {
      display(false);
      return;
    }
    // Transmit the term settings only when moving a large paste to an isolate.
    final template = Schedule(
      start: original.start,
      weeks: original.weeks,
      routine: original.routine,
    );
    final input = (text, template, context.tr('未命名课程'));
    timer = Timer(const Duration(milliseconds: 120), () async {
      final next = text.length > 4096
          ? await compute(_parse, input)
          : _parse(input);
      if (!mounted || version != revision) return;
      setState(() {
        preview = next;
        waiting = false;
      });
      display(true);
    });
  }

  void display(bool visible) {
    if (MediaQuery.disableAnimationsOf(context)) {
      reveal.value = visible ? 1 : 0;
      if (!visible) setState(() => preview = null);
    } else if (visible) {
      reveal.forward();
    } else {
      reveal.reverse().then((_) {
        if (mounted) setState(() => preview = null);
      });
    }
  }

  Future<void> edit(Course item) async {
    focus.unfocus();
    final draft = preview!.schedule;
    final date = draft.dateOf(item.weeks.first, item.day);
    final saved = await sheet<bool>(
      context,
      EntryEditor(slot: Slot(date), course: item, preview: draft),
      full: true,
    );
    if (mounted && saved == true) setState(() {});
  }

  void confirmImport() => perform(() async {
    final result = preview!;
    final model = context.read;
    focus.unfocus();
    final append = await showCardOverlay<bool>(
      context,
      (_) => _ConfirmImport(result, original.courseCount),
      nested: true,
    );
    if (!mounted ||
        append == null ||
        result != preview ||
        model.schedule != original) {
      return;
    }
    result.applyTo(original, append: append);
    model.changed();
    await model.saved;
    if (!mounted) return;
    context.toast(
      model.saveError ??
          context.fmt(append ? '成功添加 %d 门课程' : '成功导入 %d 门课程', [
            result.schedule.courseCount,
          ]),
    );
    Navigator.pop(context);
  });

  Widget input() => ListenableBuilder(
    listenable: focus,
    builder: (context, child) => AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 150),
      decoration: ShapeDecoration(
        color: context.ink.withValues(alpha: context.dark ? .10 : .032),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: focus.hasFocus ? context.accent : Colors.transparent,
            width: 1.5,
          ),
        ),
      ),
      child: child,
    ),
    child: TextField(
      focusNode: focus,
      minLines: 1,
      maxLines: 12,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      onChanged: changed,
      style: TextStyle(color: context.ink, fontSize: 17, height: 1.36),
      decoration: InputDecoration(
        hintText: context.tr('请粘贴AI返回的课表数据'),
        hintMaxLines: 3,
        hintStyle: TextStyle(color: context.actionColor),
        isDense: true,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
      ),
    ),
  );

  Widget summary(PlainPreview result) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 17, 16, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.fmt('已识别 %d 门课程', [result.schedule.courseCount]),
          style: TextStyle(
            color: context.accent,
            fontSize: 23,
            fontWeight: FontWeight.w400,
          ),
        ),
        if (result.hasConfig)
          Text(
            context.fmt(
                  '已识别节次配置：上午%d节 下午%d节 晚上%d节',
                  result.schedule.routine.counts,
                ) +
                context.tr(result.hasTimes ? '（含上课时间，导入时自动应用）' : '（导入时自动应用）'),
            style: TextStyle(fontSize: 14, color: context.actionColor),
          ),
        if (result.warnings.isNotEmpty)
          Text(
            context.fmt('提示 %d 条', [result.warnings.length]),
            style: TextStyle(fontSize: 14, color: context.actionColor),
          ),
      ],
    ),
  );

  Widget course(Course item) {
    final label =
        context.weekday(item.day) +
        context.fmt('｜第%d-%d节', [item.first, item.last]) +
        (item.room.isEmpty ? '' : context.fmt('｜%s', [item.room]));
    return NexioTile(
      item.name,
      subtitle: '$label\n${context.weeks(item.weeks)}',
      leading: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color(item.color),
        ),
      ),
      leadingGap: 10,
      verticalPadding: 17,
      onTap: () => edit(item),
    );
  }

  // Only visible preview rows are laid out, even for a whole year of classes.
  Widget group(int count, Widget Function(int) build) => DecoratedSliver(
    decoration: ShapeDecoration(
      color: context.card,
      shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(22)),
    ),
    sliver: SliverList.builder(
      itemCount: count,
      // A zero-height row would cause the sliver to build the entire list
      // on the first frame. Large batches share the section fade instead.
      itemBuilder: (c, i) => count > 20
          ? build(i)
          : SizeTransition(
              sizeFactor: height,
              alignment: Alignment.topCenter,
              child: build(i),
            ),
    ),
  );

  Widget results(PlainPreview data) {
    final courses = data.schedule.courses;
    final warnings = data.warnings;
    return SliverFadeTransition(
      opacity: height,
      sliver: SliverIgnorePointer(
        ignoring: waiting || busy,
        sliver: SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: SizeTransition(
                sizeFactor: height,
                child: NexioSection(context.tr('解析预览')),
              ),
            ),
            group(1 + courses.length + (courses.isEmpty ? 0 : 1), (index) {
              if (index == 0) return summary(data);
              if (index > courses.length) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: NexioButton(
                    context.tr('确定导入'),
                    flat: true,
                    onPressed: confirmImport,
                  ),
                );
              }
              return Column(
                children: [
                  if (index > 1)
                    Divider(
                      height: 1,
                      thickness: .5,
                      indent: 16,
                      endIndent: 16,
                      color: context.ink.withValues(alpha: .08),
                    ),
                  course(courses[index - 1]),
                ],
              );
            }),
            if (warnings.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: SizeTransition(sizeFactor: height, child: gap),
              ),
              group(warnings.length + 1, (i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Text(context.tr('提示详情'), style: heading),
                  );
                }
                final w = warnings[i - 1];
                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    6,
                    16,
                    i == warnings.length ? 16 : 6,
                  ),
                  child: Text(
                    context.fmt(w.text, w.values),
                    style: TextStyle(color: context.summaryColor, fontSize: 14),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PageShell(
    'AI 文本导入',
    contentTop: 0,
    contentSliver: SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [NexioSection(context.tr('课表数据'), top: 6), input()],
          ),
        ),
        if (preview case final data?) results(data),
        SliverToBoxAdapter(child: _Instructions(preview != null)),
      ],
    ),
  );
}

class _Instructions extends StatelessWidget {
  const _Instructions(this.hasPreview);
  final bool hasPreview;
  @override
  Widget build(BuildContext context) {
    final prompt = context.tr(PlainSchedule.prompt);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NexioSection(context.tr('使用说明'), top: hasPreview ? 21 : 32),
        NexioCard(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              context.tr('请将以下提示词发送给 AI ，再将 AI 返回的文本粘贴到上方输入框。'),
              style: const TextStyle(
                fontSize: 15,
                height: 1.46,
                fontWeight: FontWeight.w500,
              ),
            ),
            gap,
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: SingleChildScrollView(
                primary: false,
                physics: bounce,
                child: Text(
                  prompt,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.36,
                    color: context.actionColor,
                  ),
                ),
              ),
            ),
            gap,
            NexioButton(
              context.tr('复制提示词'),
              primary: false,
              flat: true,
              onPressed: () async {
                if (context.read.prefs.flag('haptic', true)) {
                  HapticFeedback.selectionClick();
                }
                await Clipboard.setData(ClipboardData(text: prompt));
                if (context.mounted) context.toast('提示词已复制到剪切板');
              },
            ),
          ],
        ),
        const SizedBox(height: 108),
      ],
    );
  }
}

class _ConfirmImport extends StatefulWidget {
  const _ConfirmImport(this.result, this.before);
  final PlainPreview result;
  final int before;
  @override
  State<_ConfirmImport> createState() => _ConfirmImportState();
}

class _ConfirmImportState extends State<_ConfirmImport> {
  bool append = false;
  @override
  Widget build(BuildContext context) {
    final n = widget.result.schedule.courseCount;
    final before = widget.before;
    final text = before == 0
        ? context.fmt('共 %d 门课程', [n])
        : append
        ? context.fmt('当前课表 %d 门 + 新增 %d 门 → 共 %d 门', [before, n, before + n]) +
              context.tr('\n保留现有课程，不覆盖')
        : context.fmt('当前课表 %d 门 → 新课表 %d 门', [before, n]);
    return DialogPanel(
      title: context.tr(append ? '增量添加到当前课表？' : '导入并覆盖当前课表？'),
      summary:
          text +
          (widget.result.hasConfig
              ? context.fmt(
                  '\n将同时应用节次配置：\n上午%d节 下午%d节 晚上%d节',
                  widget.result.schedule.routine.counts,
                )
              : ''),
      children: [
        gap,
        NexioPress(
          onTap: () {
            if (context.read.prefs.flag('haptic', true)) {
              HapticFeedback.selectionClick();
            }
            setState(() => append = !append);
          },
          child: Row(
            children: [
              Semantics(
                checked: append,
                child: NexioCheckMark(value: append),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('增量添加'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      context.tr(append ? '保留现有课程，追加到当前课表' : '关闭则清空现有课表后导入'),
                      style: TextStyle(
                        fontSize: 14,
                        color: context.actionColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SheetActions(
          () => Navigator.pop(context, append),
          ok: append ? '确认添加' : '确认导入',
        ),
      ],
    );
  }
}
