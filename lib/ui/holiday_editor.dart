import '../data/holidays.dart';
import '../domain/schedule.dart';
import '../domain/teaching_weeks.dart';
import 'edit_sheet.dart';
import 'kit.dart';

/// Dismissing the sheet leaves the original intact. A confirmed deletion
/// returns an explicit empty entry.
typedef HolidayChange = ({Holiday? entry});

class HolidayEditor extends StatefulWidget {
  const HolidayEditor(
    this.term,
    this.initial, {
    super.key,
    required this.work,
    this.previous,
  });
  final Schedule term;
  final Holiday? previous;
  final bool work;
  final DateTime initial;

  @override
  State<HolidayEditor> createState() => _HolidayEditorState();
}

class _HolidayEditorState extends State<HolidayEditor> {
  late final name = TextEditingController(text: widget.previous?.name);
  late DateTime first = widget.previous?.start ?? widget.initial;
  late DateTime? second = widget.work
      ? widget.previous == null
            ? null
            : HolidayCalendar.suggestedDay(
                widget.previous!,
                widget.term.holidays,
              )
      : widget.previous?.end ?? first;
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  String get title {
    if (widget.previous == null) return widget.work ? '添加调休工作日' : '添加节假日';
    return widget.work ? '编辑调休工作日' : '编辑节假日';
  }

  void save() {
    final end = widget.work ? first : second ?? first;
    if (widget.work && second == null) {
      setState(() => error = '请选择补课日期');
      return;
    }
    if (widget.work && first == second) {
      setState(() => error = '补课日期和调休日不能相同');
      return;
    }
    if (widget.term.holidays.any(
      (h) =>
          h != widget.previous &&
          h.custom &&
          !h.start.isAfter(end) &&
          !h.end.isBefore(first),
    )) {
      setState(() => error = '已有自定义安排与当前日期重叠');
      return;
    }
    Navigator.pop<HolidayChange>(context, (
      entry: Holiday(
        first,
        end,
        name.text.trim(),
        follow: widget.work ? second : null,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final term = widget.term;
    final work = widget.work;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: name,
      builder: (context, value, form) => EditSheet(
        title,
        onSave: value.text.trim().isEmpty ? null : save,
        child: form!,
      ),
      child: EditForm(
        children: [
          NexioCard(
            color: context.chip,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            children: [
              TextField(
                controller: name,
                maxLength: 50,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  hintText: context.tr('名称'),
                  counterText: '',
                  border: InputBorder.none,
                ),
              ),
            ],
          ),
          NexioSection(context.tr(work ? '调休日期' : '假期日期')),
          NexioCard(
            color: context.card.withValues(alpha: .65),
            children: [
              NexioMonthCalendar(
                mode: work ? NexioDateMode.dual : NexioDateMode.range,
                first: first,
                second: second,
                firstYear: term.start.year,
                lastYear: term.lastYear,
                editSecond: widget.previous != null,
                weekdayLabel: (d) => context.weekday(d, short: true),
                separator: context.tr('补'),
                monthLabel: (d) => context.fmt('%d年%d月', [d.year, d.month]),
                dateLabel: (d) => context.fmt('%d月%d日', [d.month, d.day]),
                onChanged: (start, end) => setState(() {
                  first = start;
                  second = end;
                  error = null;
                }),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    context.tr(error!),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
          if (widget.previous != null)
            DeleteAction(
              '删除记录',
              work ? '确定要删除这条调休工作日记录吗？' : '确定要删除这条节假日记录吗？',
              () => Navigator.pop<HolidayChange>(context, (entry: null)),
            ),
        ],
      ),
    );
  }
}
