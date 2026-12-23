part of 'archive.dart';

/// NexioSchedule exported a map of preferences, including several nested
/// JSON strings. Decode only recognised timetable fields at this boundary.
abstract final class _CmpArchive {
  static Json _map(Object? value) {
    if (value == null) return {};
    final decoded = unpack(value);
    if (decoded is! Json) throw const FormatException('备份格式不正确');
    return decoded;
  }

  static Archive decode(Json data) {
    if (data.containsKey('schedule_name') && data.containsKey('courses')) {
      if (data.containsKey('settings')) {
        throw const FormatException('这是普通课表 JSON，请使用课表 JSON 导入入口，不能按本地备份恢复');
      }
      final schedule = _schedule({
        ...data,
        'time_config': _map(data['time_config']),
        'semester_settings': _map(data['semester_settings']),
        'teaching_week_reorganizations': _map(
          data['teaching_week_reorganizations'],
        ),
      });
      if (data.containsKey('holiday')) applyHoliday(schedule, data['holiday']);
      return Archive(Library(schedules: [schedule]), single: true);
    }

    final names = _names(data);
    final selected = data.str('current_schedule_id', names.first);
    final members = <String, String>{};
    final folders = <String>{};
    for (final folder in records(unpack(data['schedule_folders']))) {
      final folderName = folder.str('name');
      if (folderName.trim().isEmpty || folder['schedules'] is! List) {
        throw const FormatException('课表目录无效');
      }
      folders.add(folderName);
      for (final name in strings(folder['schedules'])) {
        if (!names.contains(name)) throw const FormatException('课表目录无效');
        members.putIfAbsent(name, () => folderName);
      }
    }
    if (!names.contains(selected) ||
        data.containsKey('current_schedule_id') &&
            data['current_schedule_id'] is! String) {
      throw const FormatException('课表目录无效');
    }
    final holidays = _map(data['holiday_by_schedule']);
    final schedules = <Schedule>[];
    for (final name in names) {
      final prefix = 'schedule_${name}_';
      final binding = 'schedule_time_config_$name';
      final configId = data[binding] ?? data['current_time_config_id'] ?? 0;
      if (configId is! num ||
          !configId.isFinite ||
          configId < 0 ||
          configId % 1 != 0) {
        throw const FormatException('作息时间无效');
      }
      final config = _map(data['time_config_${configId.toInt()}']);
      if (config.isEmpty) {
        for (final p in periodKeys) {
          config['${p}Sections'] = data.integer('$prefix${p}_sections', 4);
        }
        config['sectionTimes'] = _map(data['${prefix}section_times']);
      }
      final schedule = _schedule({
        'schedule_name': name,
        'folder': members[name] ?? '',
        'semester_settings': {
          for (final key in [
            'total_weeks',
            'current_week',
            'class_start_time',
            'smart_weekend',
            'show_non_current_week',
          ])
            if (data.containsKey('$prefix$key')) key: data['$prefix$key'],
        },
        'time_config': config,
        'courses': data.containsKey('${prefix}courses')
            ? unpack(data['${prefix}courses'])
            : <Json>[],
        'teaching_week_reorganizations': _map(
          data['${prefix}teaching_week_reorganizations'],
        ),
      });
      if (holidays.containsKey(name)) {
        applyHoliday(schedule, holidays[name]);
      } else if (data.containsKey('${prefix}holiday_entries')) {
        applyHoliday(schedule, {
          'holiday_entries': data['${prefix}holiday_entries'],
        });
      } else if (!data.containsKey('holiday_by_schedule') && name == selected) {
        // Before holiday partitions existed the single list belonged only to
        // the active schedule. Applying it globally cancels unrelated classes.
        applyHoliday(schedule, data);
      }
      schedules.add(schedule);
    }

    final rawAgenda = unpack(data['agenda_items']);
    if (data.containsKey('agenda_items') && rawAgenda is! List) {
      throw const FormatException('日程数据不完整');
    }
    final selectedShifts = strings(unpack(data['shift_selected_schedules']));
    return Archive(
      Library(
        schedules: schedules,
        folders: folders.toList(),
        selected: names.indexOf(selected),
        shifts: selectedShifts.where(names.contains).toSet(),
        agenda: _agenda([
          for (final entry in records(rawAgenda)) _event(entry),
        ]),
      ),
      hasAgenda: data.containsKey('agenda_items'),
      hasAppearance: false,
    );
  }

  static List<String> _names(Json data) {
    const prefix = 'schedule_',
        binding = 'schedule_time_config_',
        suffix = '_courses';
    final declared = data.containsKey('schedule_names');
    final names = declared
        ? strings(unpack(data['schedule_names']))
        : {
            for (final key in data.keys)
              if (key.startsWith(prefix) &&
                  !key.startsWith(binding) &&
                  key.endsWith(suffix) &&
                  key.length > prefix.length + suffix.length)
                key.substring(prefix.length, key.length - suffix.length),
            for (final key in data.keys)
              if (key.startsWith(binding)) key.substring(binding.length),
          }.toList();
    if (names.isEmpty && !declared) throw const FormatException('无法识别备份，请检查文件');
    if (names.isEmpty ||
        names.length != names.toSet().length ||
        names.any(
          (name) =>
              name.trim().isEmpty ||
              !data.containsKey('$prefix$name$suffix') &&
                  !data.containsKey('$binding$name'),
        )) {
      throw const FormatException('课表目录无效');
    }
    return names;
  }

  static Schedule _schedule(Json record) {
    final prefs = object(record['semester_settings']);
    if (record.str('schedule_name').trim().isEmpty) {
      throw const FormatException('课表设置无效');
    }
    final rules = object(record['teaching_week_reorganizations']);
    if (rules.isNotEmpty &&
        (rules.integer('schema_version', 1) != 1 || rules['rules'] is! List)) {
      throw const FormatException('教学周重组区间错误');
    }
    final schedule = Schedule.fromJson(record);
    if (parseDate(prefs['class_start_time']) == null) {
      if (schedule.rules.isNotEmpty) throw const FormatException('开课日期无效');
      // Only pre-date backups use this snapshot as the week anchor.
      if (prefs.containsKey('current_week')) {
        if (!isInteger(prefs['current_week'])) {
          throw const FormatException('课表设置无效');
        }
        final week = prefs.integer('current_week').clamp(1, schedule.weeks);
        schedule.start = schedule.start.monday.addDays(7 * (1 - week));
      }
    }
    schedule.routine.validate();
    return schedule;
  }

  static Json _event(Json raw) {
    final repeat = _map(raw['repeat']);
    final month = repeat.integer('month');
    return {
      ...raw,
      'startTime': raw['start'] ?? raw['startTime'],
      'endTime': raw['end'] ?? raw['endTime'],
      'reminderMinutes': raw['reminder'] ?? raw['reminderMinutes'],
      'repeat': raw['exam'] != null
          ? null
          : {
              ...repeat,
              if (repeat.integer('unit') == 5 &&
                  numbers(repeat['months']).isEmpty &&
                  month >= 1 &&
                  month <= 12)
                'months': [month],
            },
    };
  }

  static const _rules = {
    'before': 'holiday_before_course_exclusion',
    'after': 'holiday_end_course_exclusion',
  };

  static void applyHoliday(Schedule schedule, Object? raw) {
    final holiday = _map(raw);
    final years = _map(
      holiday['holiday_entries'] ?? holiday['entries'] ?? holiday,
    );
    final entries = <Holiday>[];
    for (final entry in years.entries.where(
      (e) => e.key.startsWith('entries_'),
    )) {
      final rows = unpack(entry.value);
      if (rows is! List) throw const FormatException('节假日日期有误');
      for (final row in records(rows)) {
        // Earlier versions saved teaching-week coordinates. Resolve them
        // against this schedule before any subsequent term edits can move them.
        final week = row.integer('followWeek');
        final day = row.integer('followWeekday');
        if (row['type'] == 1 &&
            row.str('followDate').isEmpty &&
            week > 0 &&
            week <= schedule.weeks &&
            day >= 1 &&
            day <= 7) {
          entries.add(
            Holiday.fromJson({
              ...row,
              'followDate': schedule.dateOf(week, day).iso,
            }),
          );
        } else {
          entries.add(Holiday.fromJson(row));
        }
      }
    }
    schedule.holidays = entries;
    for (final rule in _rules.entries) {
      if (!holiday.containsKey(rule.value)) continue;
      final row = _map(holiday[rule.value]);
      final first = row.integer('startSection'),
          last = row.integer('endSection');
      if (row.integer('schema_version', 1) != 1 ||
          row['enabled'] is! bool ||
          row.flag('enabled') && (first < 1 || last < first || last > 36)) {
        throw const FormatException('节假日设置无效');
      }
      schedule.options[rule.key] = {
        'enabled': row.flag('enabled'),
        'startSection': first,
        'endSection': last,
      };
    }
  }

  static Json exportHoliday(Schedule schedule) {
    final years = <int, List<Json>>{};
    for (final h in schedule.holidays) {
      years.putIfAbsent(h.start.year, () => []).add(h.toJson());
    }
    final options = ScheduleJson.options(schedule.options);
    return {
      'holiday_entries': {
        for (final entry in years.entries)
          'entries_${entry.key}': jsonEncode(entry.value),
      },
      for (final rule in _rules.entries)
        if (options[rule.key] != null)
          rule.value: {
            'schema_version': 1,
            'enabled': false,
            'startSection': 1,
            'endSection': 1,
            ...object(options[rule.key]),
          },
    };
  }
}
