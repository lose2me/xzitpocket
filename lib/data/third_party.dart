import '../domain/messages.dart';
import '../domain/schedule.dart';
import '../domain/values.dart';
import 'archive.dart';
import 'network.dart';
import 'share.dart';

/// Both providers split one lesson into multiple rows. Keep their parsing
/// separate from the exchange format, where rows can have distinct notes,
/// colors and draft state.
abstract final class ThirdParty {
  static List<Json> _rows(Object? rows) {
    if (rows is! List ||
        rows.length > 10000 ||
        !rows.every((row) => row is Json)) {
      throw const FormatException('课表文件中的记录无效');
    }
    return rows.cast<Json>();
  }

  static Schedule wakeUp(List<String> lines, Schedule current) {
    final slots = _rows(decodeJson(lines[1]));
    final meta = Archive.read(lines[2]);
    final names = {
      for (final c in _rows(decodeJson(lines[3]))) c['id']: c.str('courseName'),
    };
    final details = _rows(decodeJson(lines[4]));
    final date = meta.str('startDate').split('T').first;
    final start = parseDate(date);
    final title = limited(meta.str('tableName'), 80);
    return ShareFormat.decode({
      'config': {
        if (start != null) 'semesterStartDate': start.iso,
        'semesterTotalWeeks': meta.integer('maxWeek', current.weeks),
      },
      'courses': _merge([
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
            'weeks': _wakeWeeks(d),
          },
      ]),
      'timeSlots': [
        for (final slot in slots)
          if (slot.str('startTime') != '00:00' &&
              slot.integer('node') <= meta.integer('nodes', 36))
            {...slot, 'number': slot['node']},
      ],
    }, current)..name = title.isEmpty ? 'WakeUp导入课表' : title;
  }

  static List<int> _wakeWeeks(Json data) {
    final first = data.integer('startWeek', 1);
    final last = data.integer('endWeek');
    final type = data.integer('type');
    if (first < 1 || last < first || last > 100 || type < 0 || type > 2) {
      throw const FormatException('课程周次无效');
    }
    return [
      for (var week = first; week <= last; week++)
        if (type == 0 || type == (week.isOdd ? 1 : 2)) week,
    ];
  }

  static Future<String> fetchStarLink(
    String input, {
    Network client = const Network(),
  }) async {
    final label = RegExp(
      r'(?:输入|輸入|分享码|分享碼|共有コード|share code)[：:]\s*([A-Za-z0-9_-]{5,30})(?![A-Za-z0-9_-])',
      caseSensitive: false,
    );
    final code =
        label.firstMatch(input)?[1] ??
        RegExp(r'^[A-Za-z0-9_-]{5,30}$').firstMatch(input.trim())?[0];
    if (code == null) throw const FormatException('请输入有效的分享码');
    return client.request(
      Uri.https('api.starlinkkb.cn', '/share/curriculum/$code'),
    );
  }

  static Schedule starLink(
    String source,
    Schedule current, {
    Messages labels = const Messages(),
  }) {
    String named(String text, String fallback) =>
        text.trim().isEmpty ? labels.tr(fallback) : text;
    final response = Archive.read(source);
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
      'courses': _merge([
        for (final c in _rows(data['courses']))
          {
            'name': named(c.str('name'), '未命名课程'),
            'teacher': named(
              c.str('teacher').trim() == '无' ? '' : c.str('teacher'),
              '未知教师',
            ),
            'position': named(
              c.str('location').trim().replaceFirst(RegExp('^@'), ''),
              '未排地点',
            ),
            'day': c.integer('weekday'),
            'startSection': c.integer('startSection'),
            'endSection': c.integer('endSection', c.integer('startSection')),
            'weeks': switch (c['weeks']) {
              List values => [for (final w in values) int.parse('$w')],
              _ => throw const FormatException('课程周次无效'),
            },
          },
      ]),
      'timeSlots': slots,
    }, current)..name = '星链导入课表';
  }

  /// First combine consecutive periods for identical week sets. Only then
  /// union the weeks for each resulting block. An explicit clock range is
  /// part of the identity, independent of any stale period numbers.
  static List<Json> _merge(List<Json> rows) {
    final days =
        <
          (String, String, String, int, String?, String?),
          Map<String, _Meetings>
        >{};
    for (final row in rows) {
      final custom = row.flag('isCustomTime');
      final identity = (
        row.str('name').trim(),
        row.str('teacher').trim(),
        row.str('position').trim(),
        row.integer('day'),
        custom ? row.str('customStartTime') : null,
        custom ? row.str('customEndTime') : null,
      );
      final first = custom ? 1 : row.integer('startSection');
      final last = custom ? 1 : row.integer('endSection');
      if (first < 1 || last < first) throw const FormatException('课程节次无效');
      final weeks = numbers(row['weeks']).toSet().toList()..sort();
      if (weeks.isEmpty) throw const FormatException('课程周次无效');
      final groups = days.putIfAbsent(identity, () => {});
      final group = groups.putIfAbsent(weeks.join(','), () => _Meetings(weeks));
      group.sections.add((first, last));
    }
    final result = <Json>[];
    for (final entry in days.entries) {
      final (name, teacher, room, day, begin, end) = entry.key;
      final blocks = <(int, int), Set<int>>{};
      for (final group in entry.value.values) {
        for (final block in group.consecutive) {
          blocks.putIfAbsent(block, () => {}).addAll(group.weeks);
        }
      }
      for (final block in blocks.entries) {
        result.add({
          'name': name,
          'teacher': teacher,
          'position': room,
          'day': day,
          'startSection': block.key.$1,
          'endSection': block.key.$2,
          'weeks': block.value.toList()..sort(),
          if (begin != null) ...{
            'isCustomTime': true,
            'customStartTime': begin,
            'customEndTime': end,
          },
        });
      }
    }
    return result;
  }
}

class _Meetings {
  _Meetings(this.weeks);
  final List<int> weeks;
  final sections = <(int, int)>{};

  Iterable<(int, int)> get consecutive sync* {
    final sorted = sections.toList()..sort((a, b) => a.$1.compareTo(b.$1));
    var (start, end) = sorted.first;
    for (final (first, last) in sorted.skip(1)) {
      if (end + 1 == first) {
        end = last;
      } else {
        yield (start, end);
        start = first;
        end = last;
      }
    }
    yield (start, end);
  }
}
