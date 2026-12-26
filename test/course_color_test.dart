import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/transfer.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/entry_forms.dart';

void main() {
  test('e0733a6 colors use UTF-8 bytes and a logical 64-bit shift', () {
    expect(courseColor(' '), 0xff4caf50);
    expect(courseColor(' 高等数学 '), 0xfff44336);
    expect(courseColor('线性代数'), 0xffff9800);
    expect(courseColor('大学英语'), 0xff4caf50);
    expect(courseColor('🎨 美术'), 0xff2196f3);
    expect(courseColor('C++'), 0xffab47bc);
  });

  test(
    'text, calendar, saved data and drafts agree, irrespective of row order or teacher',
    () {
      final base = Schedule(start: DateTime(2026, 12, 21));
      const math = '高等数学|A101|张老师|1|1|2|1-8';
      const other = '线性代数|B102|李老师|2|3|4|1-16';
      const lab = '高等数学|A301|王老师|4|5|6|2-8双';
      for (final data in ['$math\n$lab\n$other', '$other\n$lab\n$math']) {
        final schedule = Transfer.decode(data, base);
        expect(
          schedule.courses.where((e) => e.name == '高等数学').map((e) => e.color),
          [0xfff44336, 0xfff44336],
        );
        expect(
          schedule.courses.firstWhere((e) => e.name == '线性代数').color,
          0xffff9800,
        );
        final json = schedule.toJson();
        for (final row in json['courses'] as List) {
          row.remove('colorRes');
        }
        expect(
          Schedule.fromJson(json).courses.map((e) => e.color),
          schedule.courses.map((e) => e.color),
        );
      }
      final imported = Transfer.decode('''BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VEVENT
UID:lesson
SUMMARY:高等数学
DTSTART:20261221T080000
DTEND:20261221T094000
DESCRIPTION:教师：不是教师字段
END:VEVENT
END:VCALENDAR''', base).courses.single;
      expect(imported.teacher, isEmpty);
      expect(imported.note, '教师：不是教师字段');
      expect(imported.color, 0xfff44336);
      expect(CourseDraft(name: '高等数学').color, imported.color);
    },
  );

  test(
    'manual color selection takes precedence over future edits and defaults',
    () {
      final base = Schedule(start: DateTime(2026, 12, 21));
      final lesson = LessonForm(base, Slot(base.start), null);
      addTearDown(lesson.dispose);
      lesson.name.text = '高等数学';
      expect(lesson.color, 0xfff44336);
      lesson.name.text = '线性代数';
      expect(lesson.color, 0xffff9800);
      lesson.color = 0xff123456;
      lesson.name.text = '大学英语';
      lesson.weeks = {1};
      final course = lesson.meetings().single;
      expect(course.color, 0xff123456);
      expect(
        Course.fromJson({
          ...course.toJson(),
          'colorRes': 0xff123456.toSigned(32),
        }).color,
        0xff123456,
      );
      expect(course.copy(name: '高等数学').color, 0xff123456);
    },
  );
}
