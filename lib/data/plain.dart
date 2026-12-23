import '../domain/course.dart';
import '../domain/routine.dart';
import '../domain/schedule.dart';
import '../domain/values.dart';

/// A failed row never leaves a partial time configuration on the live schedule.
class PlainSchedule {
  static const prompt = '''请把我提供的课表转换为纯文本，每行一门课。只输出以下七列，以竖线分隔，保留空教室或教师的分隔符。
课程名称|教室|教师|星期几|开始节次|结束节次|周次
星期一至日分别用 1 至 7。周次用数字、逗号和短横线，如 1-8,10,12。不同星期、时段、教室或教师请分别列出。
如果还给出了作息表，请先分别列出上午、下午和晚上的节数和时间。例如
上午节数=2
上午时间=1:08:00-08:45,2:08:55-09:40
没有提供的时间不要推测。''';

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
    final lines = text
        .replaceAll('｜', '|')
        .replaceAll('＝', '=')
        .replaceAll('：', ':')
        .split(RegExp(r'[;\n；]'));
    final config = <int, String>{};
    final rows = <int, List<String>>{};
    for (int i = 0; i < lines.length; i++) {
      final raw = lines[i].trim();
      if (raw.isEmpty ||
          raw.startsWith('\x60\x60\x60') ||
          raw.startsWith('课程名称|') ||
          raw.startsWith('課程名稱|')) {
        continue;
      }
      final eq = raw.indexOf('=');
      if (eq > 0 && !raw.contains('|')) {
        final pos = _labels.indexWhere(
          (l) => l.contains(raw.substring(0, eq).trim().toLowerCase()),
        );
        if (pos >= 0) {
          config[pos] = raw.substring(eq + 1).trim();
          continue;
        }
      }
      final values = raw.split('|').map((s) => s.trim()).toList();
      if (values.length != 7 || values[0].isEmpty) {
        throw FormatException('第 ${i + 1} 行需要课程名称和七列内容');
      }
      rows[i + 1] = values;
    }
    if (rows.isEmpty) throw const FormatException('未找到课程数据');
    final r = Routine(current.routine.toJson());
    if (config.isNotEmpty) {
      final times = object(r.data['sectionTimes']);
      r.data.remove('routines');
      for (int i = 0; i < 3; i++) {
        final p = periodKeys[i];
        if (config.containsKey(i)) {
          final n = int.tryParse(config[i]!) ?? -1;
          if (n < 0 || n > 6) {
            throw FormatException('${periods[i]}节数须在 0 至 6 之间');
          }
          r.data['${p}Sections'] = n;
        }
        final line = config[i + 3];
        if (line == null) continue;
        for (final part in line.split(RegExp('[，,]'))) {
          final at = part.indexOf(':');
          final n = at < 0
              ? 0
              : (int.tryParse(part.substring(0, at).trim()) ?? 0);
          final value = Span.parse(part.substring(at + 1).trim());
          if (value == null || n < 1 || n > r.counts[i]) {
            throw FormatException('${periods[i]}节次或时间有误');
          }
          times['${p}_$n'] = value.toString();
        }
      }
      r.data['sectionTimes'] = times;
      r.validate();
    }
    final colors = <String, int>{};
    final result = <String, Course>{};
    for (final row in rows.entries) {
      final v = row.value;
      final d = v[3]
          .replaceFirst(RegExp(r'^(周|星期|週)'), '')
          .replaceAll('天', '日');
      final day = int.tryParse(d) ?? days.indexOf(d) + 1;
      final first = int.tryParse(v[4]) ?? 0;
      final last = int.tryParse(v[5]) ?? 0;
      if (day < 1 || day > 7 || first < 1 || last > r.count || last < first) {
        throw FormatException('第 ${row.key} 行星期或节次无效，当前每天 ${r.count} 节');
      }
      final key = v.take(6).join('|');
      final before = result[key];
      try {
        final list = weeks(v[6], current.weeks);
        result[key] = before == null
            ? Course(
                name: limited(v[0], 200),
                room: limited(v[1], 200),
                teacher: limited(v[2], 150),
                day: day,
                first: first,
                last: last,
                weeks: list,
                color: colors.putIfAbsent(
                  v[0],
                  () => palette[colors.length % palette.length],
                ),
              )
            : before.copy(weeks: {...before.weeks, ...list});
      } on FormatException catch (e) {
        throw FormatException('第 ${row.key} 行${e.message}');
      }
    }
    return Schedule(
      name: '文本导入课表',
      start: current.start,
      weeks: current.weeks,
      routine: r,
      courses: result.values.toList(),
    );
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
