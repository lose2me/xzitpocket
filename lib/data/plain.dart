import '../domain/messages.dart';
import '../domain/course.dart';
import '../domain/routine.dart';
import '../domain/schedule.dart';
import '../domain/values.dart';

typedef ImportWarning = ({String text, List<Object> values});

/// The editor and parser work on this draft. Replacing courses leaves the
/// semester, holidays, display options and any unrelated agenda untouched.
class PlainPreview {
  const PlainPreview(
    this.schedule,
    this.warnings, {
    required this.hasConfig,
    required this.hasTimes,
  });
  final Schedule schedule;
  final List<ImportWarning> warnings;
  final bool hasConfig, hasTimes;

  void applyTo(Schedule current, {required bool append}) {
    final courses = schedule.courses;
    if (courses.isEmpty) throw const FormatException('未找到课程数据');
    final routine = hasConfig ? schedule.routine : current.routine;
    if (append &&
        current.courses.any(
          (c) => c.custom == null && c.last > routine.count,
        )) {
      throw const FormatException('新作息的节次不足以保留现有课程，请调整节次配置');
    }
    if (courses.any(
      (c) =>
          (c.custom == null && c.last > routine.count) ||
          c.weeks.any((w) => w > current.weeks),
    )) {
      throw const FormatException('当前课表的周数或节次不足，请新建课表');
    }
    current.addAll(courses, replace: !append);
    if (hasConfig) current.routine = routine;
  }
}

/// A failed row never leaves a partial time configuration on the live schedule.
class PlainSchedule {
  static const prompt = '''请根据课表信息按以下格式返回，包含节次配置和课程列表两部分：

第一部分 - 节次配置（放在课程列表之前，时间行可选，无时间则不输出）：
上午节数=N
下午节数=N
晚上节数=N
上午时间=1:08:00-08:45,2:08:55-09:40
下午时间=1:14:00-14:45,2:14:55-15:40
晚上时间=1:19:00-19:45,2:19:55-20:40

第二部分 - 课程列表（每行一门课程，用"|"分隔）：
课程名称|教室|教师|星期几|开始节次|结束节次|周次

字段说明：
- 星期几：1=周一 ... 7=周日
- 周次：英文逗号分隔，连续周次展开，例：1-6周和10-12周写为 1,2,3,4,5,6,10,11,12
- 教室和教师无法识别则留空

重要：同名但教师或教室不同的课程必须分行输出，只有名称、教室、教师、星期、节次完全相同时才可合并周次。

示例：
上午节数=4
下午节数=4
晚上节数=2
上午时间=1:08:00-08:45,2:08:55-09:40,3:10:00-10:45,4:10:55-11:40
下午时间=1:14:00-14:45,2:14:55-15:40,3:16:00-16:45,4:16:55-17:40
晚上时间=1:19:00-19:45,2:19:55-20:40
高等数学|A101|张三|1|1|2|1,2,3,4,5,6,7,8,9,10
高等数学|B202|李四|3|3|4|1,2,3,4,5,6,7,8,9,10
大学英語|||3|3|4|1,2,3,4,5,6,7,8

请严格按此格式返回，不要添加其他说明文字。''';

  static const _labels = [
    ['上午节数', '上午節數', 'morning sections', '午前の時限数'],
    ['下午节数', '下午節數', 'afternoon sections', '午後の時限数'],
    ['晚上节数', '晚上節數', 'evening sections', '夜の時限数'],
    ['上午时间', '上午時間', 'morning times', '午前時刻'],
    ['下午时间', '下午時間', 'afternoon times', '午後時刻'],
    ['晚上时间', '晚上時間', 'evening times', '夜の時刻', '夜時刻'],
  ];

  static Set<int> weeks(String raw, int max) {
    final result = <int>{};
    final expr = raw
        .replaceAll(RegExp(r'\s|第|周|週|[()（）]'), '')
        .replaceAll(RegExp('[、，]'), ',')
        .replaceAll(RegExp('[—–~至]'), '-')
        .replaceAll('單', '单')
        .replaceAll('雙', '双');
    for (final section in expr.split(',')) {
      final match = RegExp(
        r'^(\d{1,3})(?:-(\d{1,3}))?([单双]?)$',
      ).firstMatch(section);
      if (match == null) throw const FormatException('周次格式有误');
      final first = int.parse(match[1]!),
          last = int.parse(match[2] ?? match[1]!);
      if (first < 1 || last > max || first > last) {
        throw FormatException('周次应在 1 到 $max 之间');
      }
      for (int i = first; i <= last; i++) {
        if (match[3] == '' || (match[3] == '单') == i.isOdd) result.add(i);
      }
    }
    if (result.isEmpty) throw const FormatException('请至少选择一周');
    return result;
  }

  static Schedule decode(String text, Schedule current) {
    final result = preview(text, current);
    if (result.warnings.isNotEmpty) {
      throw FormatException(
        const Messages().fmt(
          result.warnings.first.text,
          result.warnings.first.values,
        ),
      );
    }
    if (result.schedule.courses.isEmpty) throw const FormatException('未找到课程数据');
    return result.schedule;
  }

  static PlainPreview preview(
    String text,
    Schedule current, {
    String unnamed = '未命名课程',
  }) {
    final lines = text
        .replaceAll('｜', '|')
        .replaceAll('＝', '=')
        .replaceAll('：', ':')
        .split(RegExp(r'[;\n；]'));
    final config = <int, String>{};
    final rows = <int, List<String>>{};
    final warnings = <ImportWarning>[];
    void warn(String text, List<Object> values) =>
        warnings.add((text: text, values: values));
    for (final (index, line) in lines.indexed) {
      final raw = line.trim();
      if (raw.isEmpty || raw.startsWith('```')) continue;
      final eq = raw.indexOf('=');
      if (eq > 0 && !raw.contains('|')) {
        final key = raw.substring(0, eq).trim().toLowerCase();
        final pos = _labels.indexWhere((l) => l.contains(key));
        if (pos >= 0) {
          config[pos] = raw.substring(eq + 1).trim();
          continue;
        }
      }
      final fields = raw.split('|').map((s) => s.trim()).toList();
      if (fields.length == 7 &&
          const [
            '课程名称',
            '課程名稱',
            'course name',
            '授業名',
          ].contains(fields.first.toLowerCase()) &&
          int.tryParse(fields[3]) == null) {
        continue;
      }
      rows[index + 1] = fields;
    }
    Routine routine = current.routine;
    if (config.isNotEmpty) {
      try {
        routine = _configure(current.routine, config);
      } on FormatException {
        warn('节次配置无效，已保留当前作息', []);
        config.clear();
      }
    }
    final result = <(String, String, String, int, int, int), Set<int>>{};
    final max = routine.count;
    for (final row in rows.entries) {
      final i = row.key, v = row.value;
      if (v.length != 7) {
        warn('第%d行：应有七列，已跳过', [i]);
        continue;
      }
      final name = v[0].isEmpty ? unnamed : limited(v[0], 200);
      final d = v[3]
          .replaceFirst(RegExp(r'^(周|星期|週)'), '')
          .replaceAll('天', '日');
      final day = int.tryParse(d) ?? days.indexOf(d) + 1;
      final first = int.tryParse(v[4]) ?? 0;
      final last = int.tryParse(v[5]) ?? 0;
      if (day < 1 || day > 7) {
        warn('第%d行「%s」：星期几无效，已跳过', [i, name]);
      } else if (first < 1 || first > max) {
        warn('第%d行「%s」：开始节次无效（应为 1-%d），已跳过', [i, name, max]);
      } else if (last < first || last > max) {
        warn('第%d行「%s」：结束节次无效（应为 %d-%d），已跳过', [i, name, first, max]);
      } else {
        try {
          final list = weeks(v[6], current.weeks);
          final key = (
            name,
            limited(v[1], 200),
            limited(v[2], 150),
            day,
            first,
            last,
          );
          (result[key] ??= {}).addAll(list);
        } on FormatException {
          warn('第%d行「%s」：周次无效，已跳过', [i, name]);
        }
      }
    }
    final courses = <Course>[];
    for (final entry in result.entries) {
      final (name, room, teacher, day, first, last) = entry.key;
      courses.add(
        Course(
          name: name,
          room: room,
          teacher: teacher,
          day: day,
          first: first,
          last: last,
          weeks: entry.value,
        ),
      );
    }
    final schedule = Schedule(
      name: '文本导入课表',
      start: current.start,
      weeks: current.weeks,
      routine: config.isEmpty ? Routine(current.routine.data) : routine,
      courses: courses,
    );
    return PlainPreview(
      schedule,
      warnings,
      hasConfig: config.isNotEmpty,
      hasTimes: config.keys.any((key) => key >= 3),
    );
  }

  static Routine _configure(Routine source, Map<int, String> config) {
    final r = Routine(source.toJson());
    final times = object(r.data['sectionTimes']);
    for (int i = 0; i < 3; i++) {
      final p = periodKeys[i];
      if (config.containsKey(i)) {
        final n = int.tryParse(config[i]!) ?? -1;
        if (n < 0 || n > 6) throw const FormatException();
        r.data['${p}Sections'] = n;
      }
      final line = config[i + 3];
      if (line == null) continue;
      // Materialized section times must take precedence over a quick routine.
      r.data['quickTimeEnabled'] = false;
      r.data.remove('routines');
      for (final part in line.split(RegExp('[、，,]'))) {
        final at = part.indexOf(':');
        if (at <= 0) throw const FormatException();
        final n = int.tryParse(part.substring(0, at).trim()) ?? 0;
        final value = Span.parse(part.substring(at + 1).trim());
        if (value == null || n < 1 || n > r.counts[i]) {
          throw const FormatException();
        }
        times['${p}_$n'] = value.toString();
      }
    }
    r.data['sectionTimes'] = times;
    r.validate();
    return r;
  }

  static String encode(Schedule s) {
    if (s.courses.any(
      (c) =>
          c.custom != null ||
          [
            c.name,
            c.room,
            c.teacher,
          ].any((v) => v.contains(RegExp(r'[|；;\r\n]'))),
    )) {
      throw const FormatException('含自定义时间或分隔符，请使用 JSON 导出');
    }
    final lessons = s.routine.lessons();
    return [
      for (int i = 0; i < 3; i++) ...[
        '${periods[i]}节数=${s.routine.counts[i]}',
        if (s.routine.counts[i] > 0)
          '${periods[i]}时间=${lessons.where((v) => v.period == i).map((v) => "${v.relative}:${v.span}").join(",")}',
      ],
      for (final c in s.courses)
        [
          c.name,
          c.room,
          c.teacher,
          c.day,
          c.first,
          c.last,
          (c.weeks.toList()..sort()).join(','),
        ].join('|'),
    ].join('\n');
  }
}
