import '../../domain/values.dart';

/// One definition drives the client schema and the validation before dispatch.
class ScheduleTool {
  const ScheduleTool(
    this.name,
    this.description, [
    this.parameters = const [],
    this.required = const [],
    this.write = false,
  ]);
  final String name, description;
  final List<String> parameters, required;
  final bool write;

  static const _integer = {
    'day',
    'week',
    'day_of_week',
    'from_day_of_week',
    'start_section',
    'end_section',
    'week_type',
    'total_weeks',
    'current_week',
    'block_id',
  };
  Map<String, String> get types => {
    for (final field in parameters)
      field: switch (field) {
        'all' => 'boolean',
        'weeks' || 'days' => 'array',
        _ => _integer.contains(field) ? 'integer' : 'string',
      },
    if (write) ...{'confirm': 'boolean', 'pending_id': 'string'},
  };

  Json describe() => {
    'name': name,
    'description': write
        ? '$description。首次调用预览。仅在用户同意后携带 confirm=true 和 pending_id 再次调用。'
        : description,
    'inputSchema': {
      'type': 'object',
      'properties': {
        for (final field in types.entries)
          field.key: {
            'type': field.value,
            if (field.value == 'array') 'items': {'type': 'integer'},
          },
      },
      'additionalProperties': false,
      if (required.isNotEmpty && !write) 'required': required,
    },
    'annotations': {'readOnlyHint': !write, 'openWorldHint': false},
  };

  void validate(Json arguments) {
    final accepted = types;
    for (final e in arguments.entries) {
      final value = e.value;
      final valid = switch (accepted[e.key]) {
        'integer' => value is int,
        'boolean' => value is bool,
        'array' =>
          value is List &&
              value.isNotEmpty &&
              value.length <= 100 &&
              value.every((n) => n is int),
        'string' => value is String && value.length <= 300,
        _ => false,
      };
      if (!valid) throw const FormatException('未知参数或参数格式有误');
    }
    if (write && arguments.flag('confirm')) {
      if (arguments.str('pending_id').isEmpty) {
        throw const FormatException('确认需要预览标识');
      }
      return;
    }
    for (final key in required) {
      if (!arguments.containsKey(key)) throw FormatException('缺少参数 $key');
    }
  }
}

const _target = ['course_id', 'course_name', 'from_day_of_week', 'all'];
const _course = [
  'name',
  'day_of_week',
  'start_section',
  'end_section',
  'weeks',
  'week_type',
  'location',
  'teacher',
  'note',
  'start_time',
  'end_time',
];
const _special = ['name', 'start_time', 'end_time', 'days', 'item_name'];
const _block = ['block_id', 'block_name', 'day_of_week'];
const tools = [
  ScheduleTool('get_semester_info', '查看当前学期、起始日期、总周数和当前周。'),
  ScheduleTool('get_courses_on_date', '按 YYYY-MM-DD 查询当日课程及特殊时段，默认今天。', [
    'date',
  ]),
  ScheduleTool('get_week_courses', '查询教学周的实际课程和特殊时段，默认当前周。', ['week']),
  ScheduleTool('get_next_class', '查询接下来七天的下一节课。'),
  ScheduleTool('search_courses', '搜索课程和特殊时段。', ['query'], ['query']),
  ScheduleTool('get_special_courses', '按星期查询当前作息的特殊时段，周一为 1。', ['day']),
  ScheduleTool('get_special_blocks', '查询指定日期生效的作息方案中的全部特殊时段。', ['date']),
  ScheduleTool('add_course', '新增课程，星期和节次从 1 开始，也可使用 HH:mm 时间', _course, [
    'name',
    'day_of_week',
  ], true),
  ScheduleTool(
    'update_course',
    '按编号或名称修改课程',
    [..._target, ..._course],
    [],
    true,
  ),
  ScheduleTool('delete_course', '按编号或名称删除课程', _target, [], true),
  ScheduleTool(
    'move_course_occurrence',
    '仅移动一天的课程，日期为 YYYY-MM-DD',
    [..._target, 'from_date', 'to_date', 'start_section', 'end_section'],
    ['from_date', 'to_date'],
    true,
  ),
  ScheduleTool(
    'cancel_class_on_date',
    '仅取消指定日期的课程',
    ['date', 'course_name', 'course_id'],
    ['date'],
    true,
  ),
  ScheduleTool('add_special_course', '在当前作息下添加特殊时段，days 为星期数组', _special, [
    'name',
    'start_time',
    'end_time',
    'days',
  ], true),
  ScheduleTool(
    'update_special_course',
    '修改特殊时段及星期安排',
    [..._block, ..._special],
    [],
    true,
  ),
  ScheduleTool('delete_special_course', '删除一个特殊时段或其中一天', _block, [], true),
  ScheduleTool(
    'add_holiday',
    '新增放假区间，日期为 YYYY-MM-DD',
    ['start_date', 'end_date', 'name'],
    ['start_date'],
    true,
  ),
  ScheduleTool('remove_holiday', '按日期或名称移除假期', ['date', 'name'], [], true),
  ScheduleTool(
    'set_semester_info',
    '修改开学日期、总周数或当前周',
    ['class_start', 'total_weeks', 'current_week'],
    [],
    true,
  ),
  ScheduleTool('undo_last_change', '撤回本次连接的上一次变更', [], [], true),
];

DateTime argumentDate(Json data, String key, [DateTime? fallback]) {
  if (!data.containsKey(key) && fallback != null) return fallback;
  final day = parseDate(data[key]);
  if (day == null || day.year < 1900 || day.year > 2200) {
    throw FormatException('请检查日期 $key');
  }
  return day;
}

int validInt(int value, int first, int last) {
  if (value < first || value > last) {
    throw FormatException('数值应在 $first 到 $last 之间');
  }
  return value;
}
