import 'dart:convert';
import '../domain/agenda.dart';
import '../domain/schedule.dart';
import '../domain/schedule_json.dart';
import '../domain/values.dart';

part 'cmp_archive.dart';

/// User data only. Service passwords, local file paths, onboarding consent,
/// and device-specific permissions do not cross the backup boundary.
class Library {
  Library({
    List<Schedule>? schedules,
    List<Agenda>? agenda,
    this.selected = 0,
    List<String>? folders,
    Set<String>? shifts,
    Json? appearance,
  }) : schedules = schedules ?? [Schedule()],
       agenda = agenda ?? [],
       folders = folders ?? ['默认文件夹'],
       shifts = shifts ?? {},
       appearance = appearance ?? {};
  List<Schedule> schedules;
  List<Agenda> agenda;
  List<String> folders;
  Set<String> shifts;
  Json appearance;
  int selected;
  Schedule get active => schedules[selected];

  String available(String base, {Schedule? except}) {
    var name = base.trim().isEmpty ? '新课表' : base.trim();
    final initial = name;
    int n = 2;
    while (schedules.any((s) => s != except && s.name == name)) {
      name = '$initial ($n)';
      n++;
    }
    return name;
  }

  void rename(Schedule s, String name) {
    if (name.trim().isEmpty) throw const FormatException('课表名称不能为空');
    final next = available(name, except: s);
    if (shifts.remove(s.name)) shifts.add(next);
    s.name = next;
  }

  void add(Schedule s) {
    s.name = available(s.name);
    if (s.folder.isNotEmpty && !folders.contains(s.folder)) {
      folders.add(s.folder);
    }
    schedules.add(s);
    selected = schedules.length - 1;
  }

  void remove(Schedule s) => removeSelection({s}, {});
  void removeFolder(String name) => removeSelection({}, {name});

  /// Folder selection disbands folders. Only explicitly selected schedules
  /// are removed. Check the complete operation before applying any part.
  void removeSelection(Set<Schedule> deleted, Set<String> disbanded) {
    if (schedules.every(deleted.contains)) throw StateError('至少保留一张课表');
    final old = active;
    shifts.removeAll(schedules.where(deleted.contains).map((s) => s.name));
    schedules.removeWhere(deleted.contains);
    folders.removeWhere(disbanded.contains);
    for (final s in schedules) {
      if (disbanded.contains(s.folder)) s.folder = '';
    }
    selected = deleted.contains(old) ? 0 : schedules.indexOf(old);
  }

  void renameFolder(String old, String next) {
    if (old == next) return;
    if (next.trim().isEmpty || folders.contains(next)) {
      throw const FormatException('文件夹已存在');
    }
    final index = folders.indexOf(old);
    if (index < 0) return;
    folders[index] = next;
    for (final s in schedules.where((s) => s.folder == old)) {
      s.folder = next;
    }
  }

  Json toJson() => {
    'version': 3,
    'schedules': schedules.map((e) => e.toJson()).toList(),
    'agenda': agenda.map((e) => e.toJson()).toList(),
    'folders': folders,
    'shifts': shifts.toList(),
    'appearance': ScheduleJson.appearance(appearance, local: true),
    'selected': selected,
  };
  factory Library.fromJson(Json j, {bool local = false}) {
    if (j['version'] != 3 || j['schedules'] is! List) {
      throw const FormatException('备份版本不兼容');
    }
    for (final key in ['agenda', 'folders', 'shifts']) {
      if (j.containsKey(key) && j[key] is! List) {
        throw const FormatException('备份中的记录列表已损坏');
      }
    }
    if (j.containsKey('appearance') && j['appearance'] is! Json) {
      throw const FormatException('备份格式不正确');
    }
    final list = records(j['schedules']).map(Schedule.fromJson).toList();
    if (list.isEmpty ||
        list.length != (j['schedules'] as List).length ||
        list.map((e) => e.name).toSet().length != list.length) {
      throw const FormatException('课表目录损坏');
    }
    final folders = strings(j['folders']).toSet();
    for (final s in list) {
      if (s.folder.isNotEmpty) folders.add(s.folder);
      s.routine.validate();
    }
    // The first Today view inherits the saved week mode. Later choices
    // belong to each view independently.
    final appearance = ScheduleJson.appearance(
      object(j['appearance']),
      local: local,
    );
    if (appearance.flag('timeline')) {
      appearance.putIfAbsent('dayTimeline', () => true);
    }
    return Library(
      schedules: list,
      selected: j.integer('selected').clamp(0, list.length - 1),
      agenda: _agenda(j['agenda']),
      folders: folders.toList(),
      shifts: strings(
        j['shifts'],
      ).where((n) => list.any((s) => s.name == n)).toSet(),
      appearance: appearance,
    );
  }
}

List<Agenda> _agenda(Object? data) {
  final result = records(data).map(Agenda.fromJson).toList();
  if (result.map((e) => e.id).toSet().length != result.length) {
    throw const FormatException('日程标识重复');
  }
  return result;
}

class Archive {
  const Archive(
    this.library, {
    this.single = false,
    this.hasAgenda = true,
    this.hasAppearance = true,
  });
  final bool hasAgenda, hasAppearance;
  final Library library;
  final bool single;
  static const limit = 8 * 1024 * 1024;
  static void checkSize(String text) {
    if (text.length > limit || utf8.encode(text).length > limit) {
      throw const FormatException('文件不能超过 8 MB');
    }
  }

  static Json read(String text) {
    checkSize(text);
    final value = decodeJson(text.trim());
    if (value is! Json) throw const FormatException('备份格式不正确');
    return value;
  }

  static Archive decode(String text) {
    final root = read(text);
    final wrapped =
        (root.containsKey('backupId') || root.containsKey('version')) &&
        !root.containsKey('schedules') &&
        !root.containsKey('schedule_names') &&
        !root.containsKey('schedule_name') &&
        root['data'] is Json;
    final j = wrapped ? object(root['data']) : root;
    if (j.containsKey('schedules')) {
      return Archive(
        Library.fromJson(j),
        hasAgenda: j.containsKey('agenda'),
        hasAppearance: j.containsKey('appearance'),
      );
    }
    return _CmpArchive.decode(j);
  }

  static Json holidayData(Schedule schedule) =>
      _CmpArchive.exportHoliday(schedule);
  static void readHolidays(Schedule schedule, Object? raw) =>
      _CmpArchive.applyHoliday(schedule, raw);
  String encode() {
    final contents = single ? library.active.toJson() : library.toJson();
    if (!single) {
      contents['appearance'] = ScheduleJson.appearance(
        object(contents['appearance']),
      );
    }
    if (!hasAppearance) contents.remove('appearance');
    if (!hasAgenda) contents.remove('agenda');
    final text = jsonEncode(contents);
    if (utf8.encode(text).length > limit) {
      throw const FormatException('备份超过 8 MB，请单独备份课表');
    }
    return text;
  }
}
