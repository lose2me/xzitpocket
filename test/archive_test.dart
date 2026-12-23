import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/course.dart';

void main() {
  final upstream =
      Platform.environment['XZ_NEXIO_SOURCE'] ?? '../NexioSchedule';
  for (final file in ['backup_single_schedule', 'backup_full_export']) {
    final source = File('$upstream/core/src/jvmTest/resources/$file.json');
    test('read upstream $file and round trip', () {
      final result = Archive.decode(source.readAsStringSync());
      expect(result.library.schedules.length, result.single ? 1 : 5);
      final decoded = Archive.decode(result.encode());
      expect(
        decoded.library.schedules.map((s) => s.courses.length),
        result.library.schedules.map((s) => s.courses.length),
      );
      expect(decoded.library.active.name, result.library.active.name);
      expect(
        decoded.library.active.routine.lessons().length,
        result.library.active.routine.count,
      );
      for (final s in decoded.library.schedules) {
        expect(s.courses.map((c) => c.id).toSet().length, s.courses.length);
      }
    }, skip: !source.existsSync());
  }
  test('PR 96 and #42: restore same name and section without overwrites', () {
    final c = Course(name: '数学', day: 1, weeks: [1, 3]);
    final s = Schedule(courses: [c, c]);
    final copy = Archive.decode(jsonEncode(s.toJson())).library.active;
    expect(copy.courses.map((e) => e.id).toSet(), hasLength(2));
    expect(copy.courses.first.name, copy.courses.last.name);
    for (final bad in [
      '{}',
      '{"schedule_name":"x","courses":[{}]}',
      '{"schedules":[]}',
      'null',
      'xxx',
    ]) {
      expect(() => Archive.decode(bad), throwsFormatException);
    }
  });
  test('folder rename, shift selection and deletion remain consistent', () {
    final lib = Library();
    final old = lib.active;
    lib.shifts.add(old.name);
    lib.add(Schedule(name: '新', folder: '我的'));
    lib.rename(old, '新');
    expect(lib.shifts, {'新 (2)'});
    lib.removeFolder('我的');
    expect(lib.active.folder, '');
    lib.remove(old);
    expect(lib.active.name, '新');
    expect(() => lib.remove(lib.active), throwsStateError);
  });
}
