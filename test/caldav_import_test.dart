import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/data/caldav_import.dart';
import 'package:xzitpocket/data/calendar.dart';
import 'package:xzitpocket/data/import_target.dart';
import 'package:xzitpocket/data/local_snapshot.dart';
import 'package:xzitpocket/data/share.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

void main() {
  final start = DateTime(2026, 12, 21);
  CalendarImport read({
    int count = 3,
    List<String> ids = const ['math'],
    bool fresh = false,
  }) => CalendarFormat.plan(
    '''BEGIN:VCALENDAR
${ids.map((id) => '''BEGIN:VEVENT
UID:$id
DTSTART:20261221T080000
DTEND:20261221T084500
RRULE:FREQ=WEEKLY;COUNT=$count
SUMMARY:数学
LOCATION:教室｜教师
DESCRIPTION:服务器备注
END:VEVENT''').join('\n')}
END:VCALENDAR''',
    Schedule(start: start),
    from: start,
    through: start.addDays(69),
    source: CalendarSource.calDav,
    deriveTerm: fresh,
  );
  final single = read().schedule.courses.single;
  test(
    'a fresh term uses the query window only for filtering, not for its start date',
    () {
      final s = Schedule(start: start.addDays(-30), weeks: 20);
      final target = ImportTarget(s);
      expect(target.window(start), (start.addDays(-120), start.addDays(240)));
      final plan = CalDavPlan.merge(target, read(fresh: true));
      expect(s.courses, isEmpty);
      expect((plan.added, plan.updated, plan.removed), (1, 0, 0));
      plan.apply();
      expect((s.start, s.weeks), (start, 3));
      expect(ImportTarget(s).window(start), (start, start.addDays(20)));
    },
  );
  test(
    'only managed rows are replaced and local metadata survives changed weeks',
    () {
      final manual = single.copy(id: 'local');
      final managed = single.copy(
        color: 0xffaabbcc,
        note: '自定义备注',
        weekNotes: {2: '小测'},
      );
      final draft = CourseDraft(name: '未排课');
      final holiday = Holiday(start, start, '假日');
      final s = Schedule(
        start: start.addDays(2),
        weeks: 12,
        courses: [
          managed,
          manual,
          managed.copy(id: 'cdav_discontinued'),
        ],
        drafts: [draft],
        holidays: [holiday],
      );
      final target = ImportTarget(s);
      expect(target.window(start), (start, start.addDays(83)));
      final plan = CalDavPlan.merge(target, read(count: 4));
      expect((plan.added, plan.updated, plan.removed), (0, 1, 1));
      expect(s.courses, hasLength(3));
      plan.apply();
      expect((s.start, s.weeks), (start.addDays(2), 12));
      expect(s.holidays.single, same(holiday));
      expect(s.drafts.single, same(draft));
      expect(s.courses.first, same(manual));
      final saved = s.courses.last;
      expect(saved.weekNotes, {2: '小测'});
      expect((saved.note, saved.color), ('自定义备注', 0xffaabbcc));
      expect(saved.weeks, {1, 2, 3, 4});
      final again = CalDavPlan.merge(ImportTarget(s), read(count: 4));
      expect((again.added, again.updated, again.removed), (0, 0, 0));
      again.apply();
      expect(s.courses.last, same(saved));
    },
  );
  test(
    'when UIDs change only one unambiguous slot inherits a private note',
    () {
      final previous = single.copy(note: '私人');
      final s = Schedule(start: start, courses: [previous]);
      CalDavPlan plan(List<String> ids) =>
          CalDavPlan.merge(ImportTarget(s), read(ids: ids));
      final replaced = plan(['new']);
      expect(replaced.courses.single.id, isNot(single.id));
      expect(replaced.courses.single.note, '私人');
      final ambiguous = plan(['a', 'b']);
      expect(ambiguous.courses.map((c) => c.note), everyElement('服务器备注'));
      final unchanged = plan(['a', 'math']);
      expect(
        unchanged.courses.singleWhere((c) => c.id == single.id).note,
        '私人',
      );
      expect(
        unchanged.courses.singleWhere((c) => c.id != single.id).note,
        '服务器备注',
      );
      s.courses.add(previous.copy(id: 'cdav_other'));
      expect(plan(['a']).courses.single.note, '服务器备注');
    },
  );
  test(
    'an in-flight response cannot overwrite edits, a new clock or a new term',
    () {
      for (final change in <void Function(Schedule)>[
        (s) => s.courses[0] = single.copy(note: '后改的备注'),
        (s) => s.courses.clear(),
        (s) => s.drafts.add(CourseDraft(name: '后加的草稿')),
        (s) => s.routine.data['morningStartHour'] = 9,
        (s) => s.weeks = 7,
        (s) => s.start = s.start.addDays(7),
      ]) {
        final s = Schedule(start: start, courses: [single]);
        final plan = CalDavPlan.merge(ImportTarget(s), read(count: 4));
        change(s);
        expect(plan.apply, throwsFormatException);
        expect(s.courses.firstOrNull?.weeks, isNot(contains(4)));
      }
    },
  );
  test(
    'a local identity follows reorder and rename but never a copy, term or backup',
    () async {
      final s = Schedule(name: '秋季', courses: [single])..localId = 'binding';
      final library = Library(
        schedules: [
          s,
          Schedule(name: '另一个'),
        ],
      );
      library.rename(s, '新名称');
      library.schedules = library.schedules.reversed.toList();
      final local = LocalSnapshot(library, {}, {});
      final copy = LocalSnapshot.decode(await local.encode()).library;
      expect(copy.schedules.last.name, '新名称');
      expect(copy.schedules.last.localId, 'binding');
      expect(copy.schedules.first.localId, isNull);
      expect(Schedule.fromJson(s.toJson()).localId, isNull);
      expect(s.nextSemester('下学期', start).localId, isNull);
      expect(ShareFormat.encode(s).toString(), isNot(contains('binding')));
      expect(Archive(library).encode(), isNot(contains('binding')));
      expect(Library.fromJson(library.toJson()).schedules.last.localId, isNull);
    },
  );
}
