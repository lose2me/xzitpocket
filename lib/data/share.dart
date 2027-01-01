import 'dart:convert';
import '../domain/course.dart';
import '../domain/routine.dart';
import '../domain/schedule.dart';
import '../domain/values.dart';
import 'archive.dart';
import 'network.dart';
import 'services.dart';

/// The interchange format is intentionally separate from a private backup.
/// IDs, local timestamps, folders, other schedules and the agenda stay local.
class ShareFormat {
  static Json encode(Schedule schedule, {DateTime? at}) {
    final r = schedule.routine;
    final slots = r.lessons(at, 0);

    return {
      'schedule_name': schedule.name,
      'settings': {
        ...schedule.settings,
        for (var i = 0; i < 3; i++) '${periodKeys[i]}_sections': r.counts[i],
        'teaching_week_reorganizations': {
          'schema_version': 1,
          'rules': schedule.rules.map((x) => x.toJson()).toList(),
        },
      },
      'times': {
        for (var i = 0; i < 3; i++)
          periodKeys[i]: {
            for (final l in slots.where((v) => v.period == i))
              '${l.relative}': l.span.toString(),
          },
        'section_names': object(r.data['sectionNames']),
      },
      'courses': [
        for (final c in schedule.allCourses)
          c.toJson()
            ..remove('id')
            ..remove('lastModified')
            ..['colorRes'] = c.color.toSigned(32),
      ],
      'routines': r.seasons.isNotEmpty
          ? r.exportedSeasons
          : [
              if (r.customDays.isNotEmpty ||
                  objects(r.data['specialBlocks']).isNotEmpty)
                {
                  ...r.toJson()..remove('routines'),
                  'effectiveMonth': 1,
                  'effectiveDay': 1,
                  'name': '默认作息',
                },
            ],
      if (schedule.holidays.isNotEmpty ||
          schedule.options['before'] != null ||
          schedule.options['after'] != null)
        'holiday': Archive.holidayData(schedule),
    };
  }

  static int _exact(Object? value, int min, int max, String label) {
    if (value is! num ||
        !value.isFinite ||
        value % 1 != 0 ||
        value < min ||
        value > max) {
      throw FormatException('$label 应是 $min 到 $max 之间的整数');
    }
    return value.toInt();
  }

  static Schedule decode(Json data, Schedule current) {
    if (data.containsKey('semester_settings') ||
        data.containsKey('schedules') ||
        data.containsKey('schedule_names')) {
      throw const FormatException('这是备份文件，请使用「本地备份」恢复');
    }
    if (data.containsKey('config') && !data.containsKey('settings')) {
      return decode(fromTimeSlots(data), current);
    }
    if (data.containsKey('settings') && data['settings'] is! Json) {
      throw const FormatException('课表设置无效');
    }
    final settings = object(data['settings']);
    final total = _exact(
      settings['total_weeks'] ?? current.weeks,
      1,
      100,
      '学期周数',
    );
    final start = settings.containsKey('class_start_time')
        ? parseDate(settings['class_start_time'])
        : current.start;
    if (start == null) throw const FormatException('开课日期无效');
    final times = object(data['times']);
    final sections = object(times['period_sections']);
    final base = current.routine;
    final customTimes =
        times.isNotEmpty ||
        periodKeys.any((p) => settings.containsKey('${p}_sections')) ||
        data['routines'] != null;
    final r = customTimes
        ? Routine({
            for (int i = 0; i < 3; i++)
              '${periodKeys[i]}Sections': _exact(
                sections[periodKeys[i]] ??
                    settings['${periodKeys[i]}_sections'] ??
                    base.counts[i],
                0,
                6,
                '${periods[i]}节数',
              ),
            'sectionTimes': {
              for (final k in periodKeys)
                for (final e in object(times[k]).entries)
                  '${k}_${e.key}': e.value,
            },
            'sectionNames': object(times['section_names']),
            'routines': objects(data['routines']),
          })
        : Routine(base.toJson());
    r.validate();
    final courses = data['courses'];
    if (courses is! List || courses.isEmpty || courses.length > 10000) {
      throw const FormatException('请提供有效的课程列表');
    }
    final records = <Json>[];
    for (final entry in courses) {
      // A shared file cannot claim a local identity or acquire CalDAV
      // ownership. Private backup restoration uses a separate codec.
      final c = object(entry)
        ..remove('id')
        ..remove('lastModified');
      final name = c.str('name').trim();
      if (name.isEmpty) throw const FormatException('缺少课程名称');
      if (CourseDraft.matches(c)) {
        records.add(c);
        continue;
      }
      _exact(c['dayOfWeek'], 1, 7, '星期');
      if (c.containsKey('selectedWeeks')) {
        final values = c['selectedWeeks'];
        if (values is! List ||
            values.map((v) => _exact(v, 1, total, '周次')).toSet().length !=
                values.length) {
          throw FormatException('「$name」周次无效或重复');
        }
      }
      if (['startWeek', 'endWeek', 'weekType'].any(c.containsKey)) {
        final first = _exact(c['startWeek'], 1, total, '开始周');
        _exact(c['endWeek'], first, total, '结束周');
        _exact(c['weekType'], 0, 2, '单双周');
      }
      if (!c.flag('isCustomTime')) {
        if (!c.containsKey('startSection') &&
            c.containsKey('startTotalMinutes')) {
          final begin = _exact(c['startTotalMinutes'], 0, 1439, '开始时间');
          final end = _exact(
            c['endTotalMinutes'],
            begin + 1,
            begin + 1439,
            '结束时间',
          );
          c.addAll(
            slotFields(
              Span(begin, end),
              r.lessons(start, c.integer('dayOfWeek')),
            ),
          );
        } else {
          final first = _exact(c['startSection'], 1, r.count, '开始节次');
          _exact(c['endSection'], first, r.count, '结束节次');
        }
      }
      c['weekNotes'] = {
        for (final e in object(c['weekNotes']).entries)
          if ((int.tryParse(e.key) ?? 0) <= total) e.key: e.value,
      };
      records.add(c);
    }
    final s = Schedule.fromJson({
      'schedule_name': limited(data.str('schedule_name', '导入课表'), 80),
      'settings': {
        ...settings,
        'class_start_time': start.iso,
        'total_weeks': total,
      },
      'courses': records,
      'time_config': r.data,
      'teaching_week_reorganizations':
          settings['teaching_week_reorganizations'],
    });
    if (data['holiday'] != null) Archive.readHolidays(s, data['holiday']);
    return s;
  }

  static (int, int)? exactSections(Span span, List<Lesson> lessons) {
    if (span.overnight) return null;
    final first = lessons.where((l) => l.span.start == span.start).firstOrNull;
    final last = lessons.where((l) => l.span.end == span.end).firstOrNull;
    if (first == null || last == null || first.index > last.index) return null;
    return (first.index, last.index);
  }

  static Json slotFields(
    Span span,
    List<Lesson> lessons, {
    bool custom = false,
  }) {
    if (!custom) {
      if (exactSections(span, lessons) case (final first, final last)) {
        return {'startSection': first, 'endSection': last};
      }
    }
    return {
      'isCustomTime': true,
      'customStartTime': hm(span.start),
      'customEndTime': hm(span.end),
    };
  }

  /// Normalize the slot-based format without filling in the destination's
  /// semester or bell times until the user chooses a timetable.
  static Json fromTimeSlots(Json data, {String name = '拾光课程表导入'}) {
    final config = object(data['config']);
    final slots = <int, Span>{};
    for (final item in objects(data['timeSlots'])) {
      final n = item.integer('number');
      final span = Span.parse(
        "${item.str('startTime')}-${item.str('endTime')}",
      );
      if (n < 1 || span == null || slots.containsKey(n)) {
        throw const FormatException('拾光节次无效');
      }
      slots[n] = span;
    }
    final groups = <List<Span>>[];
    bool regular = slots.isNotEmpty;
    for (int i = 1; i <= slots.length; i++) {
      final span = slots[i];
      if (span == null) {
        regular = false;
        break;
      }
      if (i == 1 || span.start - slots[i - 1]!.end > 30) groups.add([]);
      groups.last.add(span);
      if (groups.last.length > 6 || groups.length > 3) regular = false;
    }
    final records = <Json>[];
    for (final c in objects(data['courses'])) {
      final a = c.integer('startSection'), b = c.integer('endSection', a);
      if (numbers(c['weeks']).isEmpty) throw const FormatException('拾光课程缺少周次');
      if (!regular && slots.isNotEmpty && !c.flag('isCustomTime')) {
        if (!slots.containsKey(a) ||
            !slots.containsKey(b) ||
            slots[a]!.start >= slots[b]!.end) {
          throw const FormatException('课程节次找不到对应时间');
        }
        c.addAll(slotFields(Span(slots[a]!.start, slots[b]!.end), const []));
      }
      records.add({
        ...c,
        'dayOfWeek': c['day'],
        'classroom': c['position'],
        'selectedWeeks': c['weeks'],
        'endSection': b,
        if (c['color'] is int) 'colorRes': c['color'],
      });
    }
    return {
      'schedule_name': name,
      'settings': {
        if (config['semesterStartDate'] != null)
          'class_start_time': config['semesterStartDate'],
        if (config['semesterTotalWeeks'] != null)
          'total_weeks': config['semesterTotalWeeks'],
      },
      'courses': records,
      if (regular)
        'times': {
          'period_sections': {
            for (int i = 0; i < 3; i++)
              periodKeys[i]: i < groups.length ? groups[i].length : 0,
          },
          for (int i = 0; i < groups.length; i++)
            periodKeys[i]: {
              for (int n = 0; n < groups[i].length; n++)
                '${n + 1}': groups[i][n].toString(),
            },
        },
    };
  }
}

/// Only invoked after an explicit share-code action. The local file formats
/// never call this service.
class ShareCodes {
  const ShareCodes([this.client = const Network()]);
  final Network client;
  static final endpoint = api('share');
  Future<({String code, int minutes})> create(Schedule s) async {
    if (s.courseCount == 0) throw const FormatException('当前课表没有课程');
    final response = Archive.read(
      await client.request(
        endpoint,
        method: 'POST',
        headers: {'Content-Type': 'application/json; charset=utf-8'},
        body: jsonEncode({
          'schedule_name': s.name,
          'schedule_data': ShareFormat.encode(s),
        }),
        limit: 16384,
      ),
    );
    final code = response.str('code').trim();
    if (code.isEmpty || code.length > 128 || code.contains('\n')) {
      throw const FormatException('未获得分享口令');
    }
    return (
      code: code,
      minutes: (response.integer('expires_in', 1800) / 60).ceil(),
    );
  }

  static final _label = RegExp(
    r'^(?:口令|分享口令|共有コード|code)[ \t]*[：:][ \t]*(.+)$',
    multiLine: true,
    caseSensitive: false,
  );

  Future<String> fetch(String text) async {
    // A pasted share caption also contains the name of the sender's schedule.
    // Send only the code line, never the whole message.
    final code = (_label.firstMatch(text.trim())?.group(1) ?? text).trim();
    if (code.isEmpty || code.length > 128 || code.contains('\n')) {
      throw const FormatException('请输入有效的分享口令');
    }
    return client.request(endpoint.replace(queryParameters: {'code': code}));
  }
}
