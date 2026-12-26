import '../domain/agenda.dart';
import '../domain/course.dart';
import '../domain/grid.dart';
import '../domain/lesson_conflicts.dart';
import '../domain/schedule.dart';
import 'entry_time.dart';
import 'kit.dart';

/// Each tab owns its text, clock and color. A slot seeds both tabs once.
sealed class EntryForm {
  EntryForm(
    String? title,
    String? location,
    String? notes,
    this.span,
    this._color,
  ) : name = TextEditingController(text: title),
      room = TextEditingController(text: location),
      note = TextEditingController(text: notes);

  final TextEditingController name, room, note;
  Span span;
  int? _color;
  int get color => _color ?? courseColor(name.text);
  set color(int value) => _color = value;

  int get start => span.start;
  int get end => span.end % 1440;

  void dispose() {
    name.dispose();
    room.dispose();
    note.dispose();
  }
}

class LessonForm extends EntryForm {
  LessonForm(this.schedule, Slot slot, CourseRecord? source, {bool add = false})
    : previous = add && source is Course ? null : source,
      teacher = TextEditingController(text: source?.teacher),
      multiple = source == null,
      custom = source is Course ? source.custom != null : slot.span != null,
      super(
        source?.name,
        source?.room,
        add && source is Course ? null : source?.note,
        (source is Course
                ? source.range(schedule.lessonsOn(slot.date))
                : null) ??
            slot.range ??
            const Span(480, 540),
        source?.color,
      ) {
    first = switch (source) {
      Course c => c.first,
      CourseDraft() => 0,
      null =>
        slot.lesson?.index ??
            Slot.lessonAt(schedule.lessonsOn(slot.date), start)?.index ??
            1,
    };
    last = source is Course ? source.last : slot.last ?? first;
    if (previous case Course c) {
      days.add(c.day);
      weeks.addAll(c.weeks);
    } else if (source == null) {
      final follow = slot.range == null
          ? null
          : schedule.holidayOn(slot.date)?.follow;
      final week = follow == null ? 0 : schedule.weekAt(follow);
      if (follow != null && week >= 1 && week <= schedule.weeks) {
        days.add(follow.weekday);
        weeks.add(week);
      } else {
        days.add(slot.date.weekday);
      }
    }
  }

  final Schedule schedule;
  final CourseRecord? previous;
  final TextEditingController teacher;
  final bool multiple;
  Set<int> days = {}, weeks = {};
  late int first, last;
  bool custom;

  late final _index = LessonConflicts(schedule);
  List<LessonConflict> get conflicts => _index.check(
    days: days,
    weeks: weeks,
    first: first,
    last: last,
    custom: custom ? span : null,
    editing: previous?.id,
  );

  void changeDays(Set<int> next) {
    if (next.isEmpty || (!multiple && !days.contains(next.single))) weeks = {};
    days = next;
  }

  String? validate() {
    if (days.isEmpty) return '请选择上课星期';
    if (weeks.isEmpty) return '请选择上课周次';
    if (custom) return EntryKind.course.timeError(start, end);
    if (first < 1 || last < first || last > schedule.routine.count) {
      return '请选择上课节次';
    }
    return null;
  }

  List<Course> meetings() {
    final ordered = days.toList()..sort();
    final memo = limited(note.text);
    final original = previous;
    return [
      for (final day in ordered)
        Course(
          id: day == ordered.first ? original?.id : null,
          name: name.text.trim(),
          day: day,
          weeks: weeks,
          room: room.text.trim(),
          teacher: teacher.text.trim(),
          note: memo,
          color: color,
          first: first,
          last: last,
          custom: custom ? span : null,
          weekNotes: original != null && original.note == memo
              ? original.weekNotes
              : const {},
        ),
    ];
  }

  @override
  void dispose() {
    teacher.dispose();
    super.dispose();
  }
}

class AgendaForm extends EntryForm {
  AgendaForm(Slot slot, Agenda? item, EntryKind initial)
    : id = item?.id,
      date = item?.date ?? slot.date,
      exam = item?.exam ?? initial == EntryKind.exam,
      seat = TextEditingController(text: item?.seat),
      reminder = item?.reminder,
      repeat = {...?item?.repeat},
      super(
        item?.title,
        item?.room,
        item?.note,
        item?.span ?? slot.span ?? const Span(540, 600),
        item == null || item.color == 0 ? palette[1] : item.color,
      );

  final String? id;
  final TextEditingController seat;
  DateTime date;
  bool exam;
  int? reminder;
  Json repeat;

  EntryKind get kind => exam ? EntryKind.exam : EntryKind.agenda;

  String? validate() {
    final timeError = kind.timeError(start, end);
    if (timeError != null || exam || repeat.isEmpty) return timeError;
    if (parseDate(repeat['until'])?.isBefore(date) ?? false) {
      return '重复结束日期早于开始日期';
    }
    if (AgendaPattern(date, repeat).through(DateTime(9999, 12, 31)).isEmpty) {
      return '所选规则在有效日期内没有日程';
    }
    return null;
  }

  Agenda event() => Agenda(
    id: id,
    title: limited(name.text),
    date: date,
    span: span,
    room: limited(room.text, 30),
    note: note.text.trim(),
    color: color,
    seat: exam ? seat.text.trim() : null,
    reminder: reminder,
    repeat: exam ? {} : repeat,
  );

  @override
  void dispose() {
    seat.dispose();
    super.dispose();
  }
}
