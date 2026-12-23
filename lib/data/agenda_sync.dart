part of 'model.dart';

/// Write only after a local commit. A pending change survives a crash, and
/// a newer agenda snapshot always wins over an in-flight calendar write.
class AgendaSync {
  AgendaSync(this._model) : _items = List.of(_model.library.agenda);
  final AppModel _model;
  List<Agenda> _items;
  Future<void> _queue = Future.value();
  int _revision = 0;
  String? error;
  bool configuring = false;

  Json get _prefs => _model.prefs;
  bool get enabled => _prefs.flag('agendaCalendar');
  bool get clearing => _prefs.flag('agendaCalendarClear');
  bool get _harmony => Platform.operatingSystem == 'ohos';
  String get _version {
    final now = _model.clock();
    return [
      1,
      now.timeZoneName,
      now.timeZoneOffset.inMinutes,
      _prefs.integer('language'),
      if (_harmony) now.year,
    ].join('/');
  }

  bool get pending =>
      clearing || enabled && _prefs['agendaCalendarVersion'] != _version;

  void _observe() {
    if (listEquals(_items, _model.library.agenda)) return;
    _items = List.of(_model.library.agenda);
    _revision++;
    _prefs.remove('agendaCalendarVersion');
  }

  /// Only explicit user actions can prompt for calendar permission. Choosing
  /// to stop without cleanup must work even after permission was revoked.
  Future<void> configure(bool value, {bool cleanup = true}) async {
    if (configuring || _model._disposed) return;
    configuring = true;
    _model._calendarStatusChanged();
    try {
      if (value || cleanup) {
        if (!await _model.device.calendarPermission()) {
          throw const FormatException('请先在系统设置中允许日历访问');
        }
      }
      if (_model._disposed) return;
      _revision++;
      _prefs['agendaCalendar'] = value;
      _prefs['agendaCalendarClear'] = !value && cleanup;
      _prefs.remove('agendaCalendarVersion');
      error = null;
      _model.changed(sync: false);
      await _model.saved;
      if (_model.saveError != null) throw FormatException(_model.saveError!);
      if (pending) await reconcile();
    } finally {
      configuring = false;
      _model._calendarStatusChanged();
    }
  }

  Future<void> reconcile() {
    if (_model._disposed || !_model.persistent || !pending) {
      return Future.value();
    }
    final revision = ++_revision;
    return _queue = _queue.then((_) => _write(revision));
  }

  Future<void> _write(int revision) async {
    bool current() => !_model._disposed && revision == _revision;
    await _model.saved;
    if (!current() || _model.saveError != null || !pending) return;
    final version = _version;
    final clear = clearing;
    try {
      final input = (
        items: clear ? <Agenda>[] : _items,
        harmony: _harmony,
        today: _model.today,
        messages: Translations.language(_prefs.integer('language')),
      );
      final payload = await compute(
        AgendaCalendar.encode,
        input,
        debugLabel: 'agenda calendar',
      );
      if (!current()) return;
      await _model.device.syncAgenda(payload);
      if (!current()) return;
      if (!clear) _prefs['agendaCalendarVersion'] = version;
      _prefs.remove('agendaCalendarClear');
      error = null;
      _model.changed(sync: false);
      await _model.saved;
    } on Exception catch (e) {
      if (!current()) return;
      error = e is FormatException && e.source == null
          ? e.message
          : '日程已保存到本机，系统日历尚未同步';
      _model._calendarStatusChanged();
    }
  }
}
