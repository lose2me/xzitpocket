import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../domain/agenda.dart';
import '../domain/reminders.dart';
import '../domain/reschedule.dart';
import '../domain/course.dart';
import '../domain/course_groups.dart';
import '../domain/schedule.dart';
import '../domain/shift.dart';
import '../domain/teaching_span.dart';
import '../domain/values.dart';
import '../domain/widget_days.dart';
import '../domain/widget_appearance.dart';
import '../platform/device.dart';
import '../platform/secrets.dart';
import 'archive.dart';
import 'caldav.dart';
import 'caldav_import.dart';
import 'caldav_settings.dart';
import 'dav.dart';
import 'calendar.dart';
import 'network.dart';
import 'mcp/host.dart';
import 'import_target.dart';
import 'local_snapshot.dart';
import 'services.dart';
import 'diagnostics.dart';
import 'updates/controller.dart';
import 'agenda_calendar.dart';
import 'weather.dart';
import 'translations.dart';

export 'diagnostics.dart' show LogAction;

part 'agenda_sync.dart';
part 'caldav_sync.dart';

class AppModel extends ChangeNotifier {
  AppModel({
    this.device = const Device(),
    this.weatherService,
    Library? data,
    Json? preferences,
    this.persistent = true,
    DateTime Function()? clock,
  }) : library = data ?? Library(),
       prefs = preferences ?? {},
       clock = clock ?? DateTime.now {
    _savedImages = _images;
    agendaSync = AgendaSync(this);
  }
  final Device device;
  late final secrets = SecretStore(device);
  late final AgendaSync agendaSync;
  McpHost? _mcp;
  McpHost get mcp => _mcp ??= McpHost(this);

  CalDavSync? _calDav;
  CalDavSync get calDav => _calDav ??= CalDavSync(this);

  void resumeCalDav() {
    if (prefs.containsKey('caldav')) unawaited(calDav.resume());
  }

  void _statusChanged() {
    if (!_disposed) notifyListeners();
  }

  final WeatherService? weatherService;
  late final weather = WeatherFeed(
    weatherService ?? WeatherService(null, clock),
    prefs,
    clock,
    () => changed(sync: false),
    statusChanged: _statusChanged,
  );
  final bool persistent;
  final DateTime Function() clock;
  Library library;
  Json prefs;
  Directory? files;
  Schedule get schedule => library.active;
  TeachingSpan? _span;
  TeachingSpan get span => _span ??= TeachingSpan(schedule, library.agenda);

  int systemLanguage = 0;
  int get language => prefs.integer('language', systemLanguage).clamp(0, 4);
  void selectLanguage(int value) {
    if (value < 0) {
      prefs.remove('language');
    } else {
      prefs['language'] = value;
    }
    changed();
  }

  Json get reminderSettings => object(prefs['reminders']);

  void updateReminders(Json changes) =>
      put('reminders', {...reminderSettings, ...changes}, sync: true);
  Json get style => library.appearance;
  DateTime get today => clock().date;
  bool get onboarded => prefs.flag('onboarded');
  bool get comparing => prefs.flag('shift');

  DiagnosticLog? _log;
  DiagnosticLog get diagnostics => _log ??= DiagnosticLog(
    files == null
        ? null
        : Directory(
            '${(Platform.isIOS ? Directory.systemTemp : files!).path}/diagnostics',
          ),
    clock,
  );
  void trace(LogAction event) => _log?.record(event);
  void recordCrash(StackTrace? stack) => _log?.crash(stack);

  UpdateController? _updates;
  UpdateController get updates =>
      _updates ??= UpdateController(prefs, _persist, device, session, clock);

  NexioSession? _session;
  NexioSession get session =>
      _session ??= NexioSession(prefs, device, _persist);

  void agree() {
    prefs['consentVersion'] = NexioSession.policyVersion;
    put('onboarded', true, sync: true);
  }

  Future<void> revoke() async {
    final closingMcp = _mcp?.close();
    prefs.remove('mcpEnabled');
    _calDav?.cancel();
    if (prefs['caldav'] case final Json state) {
      prefs['caldav'] = {...state, 'hours': 0};
    }
    _updates?.dispose();
    _updates = null;
    _session?.close();
    _session = null;
    final finishing = _log?.stop();
    _nativeTimer?.cancel();
    _planRevision++;
    weather.dispose();
    prefs.remove('consentVersion');
    put('onboarded', false);
    await closingMcp;
    await finishing;
    await saved;
  }

  Future<void> startServices() async {
    if (!persistent || !onboarded || !NexioSession.accepted(prefs)) return;
    await saved;
    if (!_disposed && onboarded && saveError == null) {
      if (prefs.flag('mcpEnabled')) unawaited(mcp.restore());
      await session.start(clock);
    }
  }

  void setComparison(bool active) {
    if (active && library.shifts.isEmpty) library.shifts.add(schedule.name);
    put('shift', active);
  }

  void toggleComparison(String name) {
    if (!library.shifts.remove(name)) library.shifts.add(name);
    changed(sync: false);
  }

  int get startTab => comparing ? 1 : prefs.integer('tab', 1).clamp(0, 1);
  int get currentWeek {
    if (!comparing) return schedule.initialWeek(today, agenda: library.agenda);
    final w = schedule.weekAt(today);
    if (w > 0 &&
        w < schedule.weeks &&
        today.weekday > 5 &&
        schedule.smartWeekend &&
        !schedule.isPause(today) &&
        today.weekday > comparison(w).days.length) {
      return w + 1;
    }
    return w.clamp(1, schedule.weeks);
  }

  ShiftWeek comparison(int week) => ShiftWeek(
    schedule,
    library.schedules.where((s) => library.shifts.contains(s.name)).toList(),
    week,
  );

  String? saveError, systemError;
  bool recovered = false;
  bool _disposed = false;
  Future<void> _pending = Future.value();
  Timer? _nativeTimer;
  int _revision = 0;
  int _planRevision = 0;
  Future<void> _native = Future.value();
  Future<void> get saved => _pending;

  // The native store retains two snapshots. Keep their images alive through
  // a restart and retire an old image only when its snapshot is superseded.
  Set<String> get _images => {
    if (style.str('wallpaper').isNotEmpty) style.str('wallpaper'),
    ...widgetImages(object(prefs['widget'])),
  };
  late Set<String> _savedImages;
  Set<String> _previousImages = {};
  static final _ownedImage = RegExp(
    r'^(?:wallpaper|widget)-[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}\.(?:img|png)$',
  );

  Future<void> _writeSnapshot() async {
    final images = _images;
    final retired = _previousImages.difference(_savedImages)..removeAll(images);
    final previous = _savedImages.difference(images);
    final snapshot = LocalSnapshot(library, prefs, previous);
    await device.save(await snapshot.encode());
    _previousImages = previous;
    _savedImages = images;
    final dir = files;
    if (dir == null || retired.isEmpty) return;
    retired.removeAll(_images);
    for (final name in retired.where(_ownedImage.hasMatch)) {
      try {
        await File('${dir.path}/$name').delete();
      } on FileSystemException {
        // Cleanup must never turn a committed database write into an error.
      }
    }
  }

  static Future<AppModel> open({Device device = const Device()}) async {
    final (dir, latest) = await (device.files(), device.load()).wait;
    if (latest == null) return AppModel(device: device)..files = dir;
    for (final previous in [false, true]) {
      final raw = previous ? await device.load(previous: true) : latest;
      if (raw == null) break;
      try {
        final snapshot = LocalSnapshot.decode(raw);
        // A previous snapshot can predate a withdrawal. Never assume that
        // an older onboarding flow covered today's online services.
        if (previous || !NexioSession.accepted(snapshot.prefs)) {
          snapshot.prefs.remove('consentVersion');
          snapshot.prefs.remove('onboarded');
        }
        return AppModel(
            device: device,
            data: snapshot.library,
            preferences: snapshot.prefs,
          )
          ..files = dir
          .._previousImages = previous ? {} : snapshot.previousImages
          ..recovered = previous;
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      }
    }
    throw const FormatException('本地数据库无法读取，已保留原文件');
  }

  void put(String key, dynamic value, {bool sync = false}) {
    prefs[key] = value;
    changed(sync: sync);
  }

  void upsert(Course course) {
    trace(LogAction.editCourse);
    final list = schedule.courses;
    final index = list.indexWhere((c) => c.id == course.id);
    if (index < 0) {
      schedule.saveMeetings(
        [course],
        previousId: schedule.drafts.any((d) => d.id == course.id)
            ? course.id
            : null,
      );
    } else {
      list[index] = course;
    }
    changed();
  }

  void setAgenda(Agenda item) {
    trace(LogAction.editAgenda);
    library.agenda.removeWhere((a) => a.id == item.id);
    library.agenda.add(item);
    changed();
  }

  void deleteAgenda(String id) {
    library.agenda.removeWhere((a) => a.id == id);
    changed();
  }

  void remove(Occurrence o, {bool weekOnly = false}) {
    final c = o.course;
    if (c != null) {
      final target = library.schedules
          .where((s) => s.name == o.source)
          .firstOrNull;
      if (target == null || !target.courses.any((item) => item.id == c.id)) {
        return;
      }
      target.replaceMeeting(o, all: !weekOnly);
    }
    if (o.agenda != null) return deleteAgenda(o.id);
    changed();
  }

  void select(Schedule s) {
    final id = library.schedules.indexOf(s);
    if (id < 0) return;
    library.selected = id;
    changed();
  }

  void restore(Archive archive) {
    if (archive.single) {
      library.add(archive.library.active);
    } else {
      final incoming = archive.library;
      if (!archive.hasAgenda) incoming.agenda = library.agenda;
      if (!archive.hasAppearance) incoming.appearance = library.appearance;
      library = incoming;
    }
    changed();
  }

  List<Occurrence> entries(DateTime date, {bool preview = false}) =>
      schedule.on(date, preview: preview, agenda: library.agenda);

  /// Today's page may start on tomorrow after the evening summary. An
  /// ongoing event stays visible, even when it belongs to yesterday.
  DateTime preferredDay(DateTime now) {
    final today = now.date;
    final days = WidgetDays(object(prefs['reminders']), const {});
    final summary = days.summary;
    if (summary == null || summary == 0 || now.isBefore(today.at(summary))) {
      return today;
    }
    final at = days.tomorrowAt(today, [
      ...entries(today.addDays(-1)).where((e) => e.end.isAfter(today)),
      ...entries(today),
    ]);
    return at != null && !now.isBefore(at) ? today.addDays(1) : today;
  }

  void changed({bool sync = true}) {
    if (_disposed) return;
    _span = null;
    agendaSync._observe();
    notifyListeners();
    _persist();
    if (sync) refreshSystem();
  }

  void _persist() {
    if (!persistent || _disposed) return;
    // Merge intermediate slider events, while keeping one writer at a time.
    // A write that already started is allowed to complete before the next one.
    final revision = ++_revision;
    _pending = _pending.then((_) async {
      if (revision != _revision) return;
      try {
        await _writeSnapshot();
        if (saveError != null) {
          saveError = null;
          if (!_disposed) {
            notifyListeners();
            refreshSystem();
          }
        }
      } catch (_) {
        trace(LogAction.saveFailed);
        saveError = '未能保存到本机，请检查存储空间后重试';
        if (!_disposed) notifyListeners();
      }
    });
  }

  Future<bool> refreshAccent({bool enable = false}) async {
    if (!persistent || _disposed || (!enable && !prefs.flag('monet'))) {
      return false;
    }
    try {
      final result = await device.call<Map>('monet');
      if (result == null || _disposed || (!enable && !prefs.flag('monet'))) {
        return false;
      }
      final current = object(prefs['systemColors']);
      final colors = <String, Json>{};
      bool refresh = !prefs.flag('monet');
      for (final mode in ['light', 'dark']) {
        final palette = object(result[mode]);
        if (palette['primary'] is! int ||
            !palette.values.every((v) => v is int)) {
          return false;
        }
        colors[mode] = palette;
        refresh |= !mapEquals(palette, object(current[mode]));
      }
      if (refresh) {
        prefs.remove('accent');
        prefs['monet'] = true;
        put('systemColors', colors, sync: true);
      }
      return true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  ReminderPlan get _plan => ReminderPlan(
    schedule: schedule,
    messages: Translations.language(language),
    settings: reminderSettings,
    widget: {
      ...widgetDisplay(object(prefs['widget'])),
      'monet': prefs.flag('monet'),
    },
    now: clock(),
    agenda: library.agenda,
  );

  Future<int> repostLive() async {
    await saved;
    if (_disposed || !persistent || !onboarded || saveError != null) {
      throw const FormatException('无法刷新课程提醒和桌面小部件');
    }
    final request = _plan.currentLive();
    if (request == null) return 0;
    final count = await device.call<int>('repostLive', request);
    if (count == null || count < 0) {
      throw const FormatException('请先授予通知权限');
    }
    return count;
  }

  void refreshSystem() {
    if (_disposed || !persistent || !onboarded) return;
    final revision = ++_planRevision;
    _nativeTimer?.cancel();
    _nativeTimer = Timer(const Duration(milliseconds: 350), () {
      if (agendaSync.pending) {
        unawaited(agendaSync.reconcile());
      }
      _native = _native.then((_) => _sync(revision));
    });
  }

  // Expanding six months of repeating items and encoding the result can take
  // multiple frames on a phone. Never send a stale or unsaved plan to the OS.
  Future<void> _sync(int revision) async {
    await saved;
    if (_disposed || revision != _planRevision || saveError != null) return;
    String? error;
    try {
      final payload = await compute(
        _encodePlan,
        _plan,
        debugLabel: 'schedule reminders',
      );
      if (_disposed || revision != _planRevision) return;
      await device.refresh(payload);
    } on FormatException catch (e) {
      error = e.message;
    } on PlatformException catch (e) {
      error = e.message ?? '系统服务不可用';
    } on MissingPluginException {
      error = '当前平台暂不支持系统联动';
    } on Exception {
      error = '无法刷新课程提醒和桌面小部件';
    }
    if (!_disposed && revision == _planRevision && systemError != error) {
      if (error != null) trace(LogAction.reminderFailed);
      systemError = error;
      notifyListeners();
    }
  }

  static String _encodePlan(ReminderPlan plan) =>
      jsonEncode(plan.build(courseQueries: Device.android));

  @override
  void dispose() {
    _disposed = true;
    unawaited(_mcp?.close());
    _calDav?.cancel();
    _log?.dispose();
    _updates?.dispose();
    _session?.close();
    weather.dispose();
    _nativeTimer?.cancel();
    super.dispose();
  }
}
