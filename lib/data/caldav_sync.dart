part of 'model.dart';

/// One foreground owner for discovery, previews and scheduled imports. A
/// cancelled connection can never be used to commit a late response.
class CalDavSync {
  CalDavSync(this._app, [this._transport]);
  final AppModel _app;
  final Network? _transport;
  static const _store = 'caldav';
  CalDavHistory get history => CalDavHistory(object(_app.prefs[_store]));
  Schedule? get target {
    final id = history.targetId;
    return _app.library.schedules.where((s) => s.localId == id).singleOrNull;
  }

  NetworkScope? _scope;
  CalDavPlan? _pending;
  bool _editing = false;
  bool get _allowed =>
      !_app._disposed && _app.onboarded && NexioSession.accepted(_app.prefs);
  void editing(bool value) {
    _editing = value;
    cancel();
  }

  void cancel() {
    _scope?.close();
    _scope = null;
    _pending = null;
  }

  Future<CalDavSource?> restore() async {
    final key = history.key;
    if (key.isEmpty) return null;
    final secret = await _app.secrets.read(_store);
    if (key != history.key || key != secret.str('key')) return null;
    return CalDavSource.fromSecret(secret);
  }

  Future<void> bind(CalDavSource source, Schedule schedule) async {
    cancel();
    final key = newId();
    await _app.secrets.write(_store, source.secret(key));
    if (_app._disposed || !_app.library.schedules.contains(schedule)) return;
    _app.put(_store, {
      'key': key,
      'target': schedule.localId ??= newId(),
      'hours': history.key.isNotEmpty && target == null ? 0 : history.hours,
    });
    await _app.saved;
  }

  Future<void> clear() async {
    setInterval(0);
    await _app.secrets.write(_store, null);
    _app.prefs.remove(_store);
    _app.changed(sync: false);
    await _app.saved;
  }

  void setTarget(Schedule schedule) {
    cancel();
    _app.put(_store, {
      'key': history.key,
      'target': schedule.localId ??= newId(),
      'hours': history.hours,
    });
  }

  void setInterval(int hours) {
    if (hours != 0 && !CalDavHistory.intervals.contains(hours)) {
      throw ArgumentError.value(hours);
    }
    cancel();
    _app.put(_store, {...history.data, 'hours': hours});
  }

  Future<T> _run<T>(Future<T> Function(Network) work) async {
    if (!_allowed) throw const DavException('请先同意隐私政策');
    if (_scope != null) throw const DavException('正在导入…');
    final scope = NetworkScope();
    _scope = scope;
    _pending = null;
    try {
      final result = await work(_transport ?? Network(scope: scope));
      if (scope != _scope || !_allowed) throw const DavException('请求已取消');
      return result;
    } finally {
      scope.close();
      if (scope == _scope) _scope = null;
    }
  }

  Future<List<CalDavCalendar>> discover(
    String server,
    String user,
    String password,
  ) => _run((net) => CalDav(server, user, password, client: net).discover());

  Future<CalDavPlan> preview() async {
    final schedule = target;
    if (schedule == null) throw const DavException('请选择目标课表');
    final state = _app.prefs[_store];
    final selected = ImportTarget(schedule);
    final (first, last) = selected.window(_app.today);
    final result = await _run((net) async {
      final source = await restore();
      if (source == null) throw const DavException('请先填写服务器地址、账号并选择日历');
      if (state != _app.prefs[_store] || !_allowed) {
        throw const DavException('请求已取消');
      }
      final raw = await source
          .connect(net)
          .read(first, last, calendar: source.calendar.url, term: schedule);
      final base = Schedule(
        start: schedule.start,
        weeks: schedule.weeks,
        rules: schedule.rules,
        routine: schedule.routine,
      );
      return compute(_parse, (
        raw,
        base,
        first,
        last,
        selected.fresh,
      ), debugLabel: 'CalDAV');
    });
    if (state != _app.prefs[_store] ||
        target != schedule ||
        !selected.unchanged) {
      throw const DavException('目标课表已更改，请重新导入');
    }
    return _pending = CalDavPlan.merge(selected, result);
  }

  static CalendarImport _parse(
    (String, Schedule, DateTime, DateTime, bool) input,
  ) {
    final (raw, base, first, last, fresh) = input;
    return CalDav.preview((raw, base, first, last), deriveTerm: fresh);
  }

  Future<void> apply(CalDavPlan plan) async {
    if (!_allowed || _pending != plan || target != plan.target.schedule) {
      throw const DavException('目标课表已更改，请重新导入');
    }
    _pending = null;
    plan.apply();
    final now = _app.clock().millisecondsSinceEpoch;
    _app.put(_store, {
      ...history.data,
      'last': now,
      'attempt': now,
      'failure': '',
      'added': plan.added,
      'updated': plan.updated,
      'removed': plan.removed,
    }, sync: true);
    await _app.saved;
    if (_app.saveError case final message?) throw DavException(message);
  }

  void failed(String message) {
    _app.put(_store, {
      ...history.data,
      'attempt': _app.clock().millisecondsSinceEpoch,
      'failure': message,
    });
  }

  Future<void> resume() async {
    if (_editing ||
        _scope != null ||
        !_allowed ||
        _app.saveError != null ||
        !history.due(_app.clock()) ||
        target == null) {
      return;
    }
    final state = _app.prefs[_store];
    try {
      final plan = await preview();
      if (plan.preview.incomplete && plan.removed > 0) {
        _pending = null;
        throw const DavException('日历中有无法解析的日程，请手动确认后再导入');
      }
      await apply(plan);
    } on Exception catch (e) {
      if (!_allowed || _editing || state != _app.prefs[_store]) return;
      failed(calDavProblem(e));
    }
  }
}
