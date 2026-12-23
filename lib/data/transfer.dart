import 'dart:convert';
import '../domain/schedule.dart';
import '../domain/values.dart';
import 'archive.dart';
import 'calendar.dart';
import 'network.dart';
import 'plain.dart';
import 'share.dart';

enum FileFormat {
  json('JSON', 'json'),
  calendar('ICS', 'ics'),
  text('文本', 'txt');

  const FileFormat(this.label, this.extension);
  final String label, extension;
  String encode(Schedule s, {int? alarm}) {
    if (s.courseCount == 0 || this != FileFormat.json && s.courses.isEmpty) {
      throw const FormatException('当前课表没有课程');
    }
    return switch (this) {
      FileFormat.json => jsonEncode(ShareFormat.encode(s)),
      FileFormat.calendar => CalendarFormat.encode(s, alarm: alarm),
      FileFormat.text => PlainSchedule.encode(s),
    };
  }
}

enum ImportMode { create, append, replace }

class Transfer {
  static Schedule decode(String source, Schedule current) {
    if (source.length > Archive.limit ||
        utf8.encode(source).length > Archive.limit) {
      throw const FormatException('文件不能超过 8 MB');
    }
    final text = source.trim();
    if (text.startsWith('BEGIN:VCALENDAR')) {
      return CalendarFormat.decode(text, current);
    }
    if (text.startsWith('{')) {
      final lines = const LineSplitter().convert(text);
      if (lines.length >= 5 &&
          lines[0].trimRight().endsWith('}') &&
          lines[1].trimLeft().startsWith('[') &&
          lines[2].trimLeft().startsWith('{')) {
        return wakeUp(lines, current);
      }
      return ShareFormat.decode(Archive.read(text), current);
    }
    return PlainSchedule.decode(text, current);
  }

  static Schedule wakeUp(List<String> lines, Schedule current) {
    final slots = objects(jsonDecode(lines[1]));
    final meta = Archive.read(lines[2]);
    final names = {
      for (final c in objects(jsonDecode(lines[3])))
        c['id']: c.str('courseName'),
    };
    final details = objects(jsonDecode(lines[4]));
    final date = meta.str('startDate').split('T').first;
    final start = parseDate(date);
    return ShareFormat.decode({
      'config': {
        if (start != null) 'semesterStartDate': start.iso,
        'semesterTotalWeeks': meta.integer('maxWeek', current.weeks),
      },
      'courses': [
        for (final d in details)
          {
            'name': names[d['id']],
            'teacher': d['teacher'],
            'position': d['room'],
            'day': d['day'],
            'startSection': d.integer('startNode', 1),
            'endSection': d.integer('startNode', 1) + d.integer('step', 1) - 1,
            if (d.flag('ownTime')) ...{
              'isCustomTime': true,
              'customStartTime': d['startTime'],
              'customEndTime': d['endTime'],
            },
            'weeks': [
              for (
                int i = d.integer('startWeek', 1).clamp(1, 101);
                i <= d.integer('endWeek').clamp(0, 100);
                i++
              )
                if (d.integer('type') == 0 ||
                    d.integer('type') == (i.isOdd ? 1 : 2))
                  i,
            ],
          },
      ],
      'timeSlots': [
        for (final slot in slots)
          if (slot.str('startTime') != '00:00' &&
              slot.integer('node') <= meta.integer('nodes', 36))
            {...slot, 'number': slot['node']},
      ],
    }, current)..name = meta.str('tableName', 'WakeUp 导入课表');
  }

  static Future<Schedule> starLink(
    String input,
    Schedule current, {
    Network client = const Network(),
  }) async {
    final code = RegExp(
      r'(?:输入[：:]\s*)?([a-zA-Z0-9_-]{5,30})',
    ).firstMatch(input)?[1];
    if (code == null) throw const FormatException('请输入有效的分享码');
    final response = Archive.read(
      await client.request(
        Uri.https('api.starlinkkb.cn', '/share/curriculum/$code'),
      ),
    );
    final data = object(response['data']);
    final date = data.str('startDate');
    final slots = <Json>[];
    for (final e in object(data['sectionMinutes']).entries) {
      if (e.value is! List || e.value.length != 2) {
        throw const FormatException('课程时间有误');
      }
      final values = (e.value as List).map((v) => int.parse('$v')).toList();
      if (values.first < 0 ||
          values.last >= 1440 ||
          values.last <= values.first) {
        throw const FormatException('课表时间有误');
      }
      slots.add({
        'number': int.parse(e.key),
        'startTime': hm(values.first),
        'endTime': hm(values.last),
      });
    }
    return ShareFormat.decode({
      'config': {
        if (date.length >= 10) 'semesterStartDate': date.substring(0, 10),
        'semesterTotalWeeks': data.integer('totalWeeks', current.weeks),
      },
      'courses': [
        for (final c in objects(data['courses']))
          {
            'name': c.str('name'),
            'teacher': c['teacher'] == '无' ? '' : c.str('teacher'),
            'position': c.str('location').replaceFirst(RegExp('^@'), '').trim(),
            'day': c.integer('weekday'),
            'startSection': c.integer('startSection'),
            'endSection': c.integer('endSection', c.integer('startSection')),
            'weeks': [
              for (final w in c['weeks'] as List? ?? []) int.parse('$w'),
            ],
          },
      ],
      'timeSlots': slots,
    }, current)..name = '星链导入课表';
  }

  /// Validation precedes mutation. Appending uses the receiving schedule's
  /// week numbers and bell times. Replacing keeps its folder and identity.
  static void apply(Library library, Schedule source, ImportMode mode) {
    source.routine.validate();
    final active = library.active;
    switch (mode) {
      case ImportMode.create:
        library.add(source);
      case ImportMode.append:
        if (source.courses.any(
          (c) =>
              c.custom == null && c.last > active.routine.count ||
              c.weeks.any((w) => w > active.weeks),
        )) {
          throw const FormatException('当前课表的周数或节次不足，请新建课表');
        }
        active.addAll(source.allCourses);
      case ImportMode.replace:
        source.name = active.name;
        source.folder = active.folder;
        library.schedules[library.selected] = source;
    }
  }
}
