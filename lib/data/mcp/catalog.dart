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
        ? '$description仅在用户同意后携带 confirm=true 和 pending_id 再次调用。'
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
  ScheduleTool('get_courses_on_date', '查某天课程与特殊课程，不传 date 为今天。', ['date']),
  ScheduleTool('get_week_courses', '查某教学周课表与特殊课程，不传 week 为当前周。', ['week']),
  ScheduleTool('get_semester_info', '学期信息：当前周、总周数、开学日期。'),
  ScheduleTool('get_next_class', '下一节要上的课，含特殊课程。'),
  ScheduleTool(
    'search_courses',
    '按课程名、教师、地点或备注搜索，含特殊课程。',
    ['query'],
    ['query'],
  ),
  ScheduleTool('get_special_courses', '特殊课程（早读/大课间等无编号时段）及其按星期的安排。', ['day']),
  ScheduleTool('get_special_blocks', '查询指定日期生效的作息方案中的全部特殊时段。', ['date']),
  ScheduleTool('add_course', '新增课程；先预览后确认。', _course, [
    'name',
    'day_of_week',
  ], true),
  ScheduleTool(
    'update_course',
    '修改课程，含星期、节次与周次；先预览后确认。',
    [..._target, ..._course],
    [],
    true,
  ),
  ScheduleTool('delete_course', '删除课程；先预览后确认。', _target, [], true),
  ScheduleTool('add_special_course', '新增特殊课程（自定时间与星期）；先预览后确认。', _special, [
    'name',
    'start_time',
    'end_time',
    'days',
  ], true),
  ScheduleTool(
    'update_special_course',
    '改特殊课程的时间、名称或星期安排；先预览后确认。',
    [..._block, ..._special],
    [],
    true,
  ),
  ScheduleTool(
    'delete_special_course',
    '删除特殊课程，可按某一天取消；先预览后确认。',
    _block,
    [],
    true,
  ),
  ScheduleTool(
    'move_course_occurrence',
    '只把某一天的课移到另一天；先预览后确认。',
    [..._target, 'from_date', 'to_date', 'start_section', 'end_section'],
    ['from_date', 'to_date'],
    true,
  ),
  ScheduleTool(
    'cancel_class_on_date',
    '停掉某天的课；先预览后确认。',
    ['date', 'course_name', 'course_id'],
    ['date'],
    true,
  ),
  ScheduleTool(
    'add_holiday',
    '新增放假区间；先预览后确认。',
    ['start_date', 'end_date', 'name'],
    ['start_date'],
    true,
  ),
  ScheduleTool('remove_holiday', '删除假期；先预览后确认。', ['date', 'name'], [], true),
  ScheduleTool(
    'set_semester_info',
    '改开学日期、总周数或当前周。',
    ['class_start', 'total_weeks', 'current_week'],
    [],
    true,
  ),
  ScheduleTool('undo_last_change', '撤销上一次修改。', [], [], true),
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
