import '../data/translations.dart';
import '../domain/course.dart';
import '../domain/schedule.dart';
import '../domain/short_label.dart';
import '../domain/widget_days.dart';
import 'app_context.dart';

typedef PreviewDay = ({
  String label,
  bool today,
  int week,
  List<Occurrence> items,
  DateTime now,
});

/// Reuse the same two days throughout a carousel swipe or style edit.
class WidgetPreviewData {
  WidgetPreviewData(BuildContext context) {
    final model = context.model;
    final settings = object(model.prefs['widget']);
    final reminders = model.reminderSettings;
    compact = ShortLabel(reminders, Translations.language(Strings.of(context)));
    showTeacher = settings.flag('teacher', true);
    final now = model.clock();
    final date = now.date;
    final next = date.addDays(1);
    final events = [
      ...model.entries(date.addDays(-1)).where((e) => e.end.isAfter(now)),
      ...model.entries(date),
    ];
    final later = model.entries(next);
    sample =
        events.isEmpty &&
        later.isEmpty &&
        model.schedule.courses.isEmpty &&
        model.library.agenda.isEmpty;
    if (sample) {
      // Never store demonstration courses in the timetable or native plan.
      today = _example(context, false);
      tomorrow = _example(context, true);
      upcoming = (
        label: context.weekday(5),
        today: true,
        week: 10,
        items: today.items,
        now: today.now.date,
      );
      advance = false;
      return;
    }
    final days = WidgetDays(reminders, settings);
    final change = days.tomorrowAt(date, events);
    advance = change != null && !now.isBefore(change);
    PreviewDay day(bool tomorrow, {bool nextOnly = false}) {
      final value = tomorrow ? next : date;
      final title = context.tr(tomorrow ? '明日' : '今日');
      return (
        today: !tomorrow,
        label: '$title ${value.shortDate}',
        week: model.schedule.weekAt(value),
        items: days.preview(tomorrow ? later : events, now, nextOnly: nextOnly),
        now: now,
      );
    }

    today = day(false);
    tomorrow = day(true);
    upcoming = day(advance, nextOnly: true);
  }

  late final ShortLabel compact;
  late final bool showTeacher, advance, sample;
  late final PreviewDay today, tomorrow, upcoming;

  static PreviewDay _example(BuildContext context, bool tomorrow) {
    final date = DateTime(2026, 10, tomorrow ? 31 : 30);
    Occurrence course(
      String name,
      String room,
      String teacher,
      int color,
      int first,
      Span span,
    ) {
      final title = context.tr(name);
      return Occurrence(
        date: date,
        span: span,
        week: 10,
        title: title,
        room: room,
        teacher: context.tr(teacher),
        color: color,
        course: Course(
          id: room,
          name: title,
          day: date.weekday,
          weeks: const [10],
          first: first,
          last: first + 1,
          color: color,
        ),
      );
    }

    return (
      today: !tomorrow,
      label: context.tr(tomorrow ? '明天 / 周六' : '今天 / 周五'),
      week: 10,
      now: tomorrow ? date : date.at(910),
      items: tomorrow
          ? [
              course(
                '线性代数',
                'C102',
                '王老师',
                0xffff9800,
                1,
                const Span(480, 575),
              ),
              course(
                '大学物理',
                'D203',
                '赵老师',
                0xff9c27b0,
                3,
                const Span(600, 695),
              ),
            ]
          : [
              course(
                '高等数学',
                'A301',
                '张老师',
                0xff4caf50,
                1,
                const Span(480, 575),
              ),
              course(
                '大学英语',
                'B205',
                '李老师',
                0xff2196f3,
                5,
                const Span(840, 935),
              ),
            ],
    );
  }
}
