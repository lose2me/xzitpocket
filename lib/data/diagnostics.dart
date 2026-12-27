import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import '../domain/values.dart';

enum LogAction {
  resume,
  pause,
  today,
  week,
  changeWeek,
  settings,
  preferences,
  schedule,
  editCourse,
  editAgenda,
  reminders,
  widgets,
  importExport,
  backup,
  ai,
  about,
  feedback,
  updates,
  campus,
  support,
  saveFailed,
  reminderFailed,
}

enum RecordingEnd { manual, crash, interrupted, timeout }

/// Only event names and Dart code locations are recorded. This
/// never accepts free-form messages, API responses or form data.
class DiagnosticLog extends ChangeNotifier {
  DiagnosticLog(this.directory, this.clock);
  final Directory? directory;
  final DateTime Function() clock;
  static const duration = Duration(minutes: 30);
  static const _capacity = 512;
  static const _limit = 12;
  final _buffer = StringBuffer();
  Timer? _flushTimer, _expiry;
  DateTime? _start;
  int _written = 0;
  File? _current, _last;
  Future<void> _writes = Future.value();
  Future<void>? _restore;
  Future<bool>? _starting;
  bool _disposed = false, _finishing = false, _failed = false;
  static final _pattern = RegExp(
    r'^recording-\d+-[a-f0-9]{8}\.(open|manual|crash|interrupted|timeout)$',
  );
  static bool _isLog(FileSystemEntity file) =>
      file is File && _pattern.hasMatch(file.uri.pathSegments.last);
  RecordingEnd? reason;
  bool get active => _current != null;
  bool get canShare =>
      _last != null && !active && !_finishing && _starting == null;
  Duration get remaining {
    if (!active) return Duration.zero;
    final elapsed = clock().difference(_start!);
    if (elapsed.isNegative) return duration;
    return elapsed < duration ? duration - elapsed : Duration.zero;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Recovery is lazy so an ordinary launch never scans the log directory.
  Future<void> recover() => _restore ??= _recover();
  Future<void> _recover() async {
    final dir = directory;
    if (dir == null || !await dir.exists()) return;
    final logs = await dir
        .list(followLinks: false)
        .where(_isLog)
        .cast<File>()
        .toList();
    logs.sort((a, b) => b.path.compareTo(a.path));
    for (final (i, file) in logs.indexed) {
      if (file.path.endsWith('.open')) {
        await file.writeAsString('end interrupted\n', mode: FileMode.append);
        final closed = await file.rename(
          _target(file, RecordingEnd.interrupted),
        );
        logs[i] = closed;
      }
    }
    if (logs.isNotEmpty) {
      _last = logs.first;
      reason = RecordingEnd.values.byName(_last!.path.split('.').last);
      _changed();
    }
  }

  static String _target(File file, RecordingEnd end) =>
      '${file.path.substring(0, file.path.length - 4)}${end.name}';

  Future<bool> start(String version, int build) async {
    if (active ||
        _finishing ||
        _starting != null ||
        _disposed ||
        directory == null) {
      return false;
    }
    try {
      return await (_starting = _begin(version, build));
    } on FileSystemException {
      return false;
    } finally {
      _starting = null;
      _changed();
    }
  }

  Future<bool> _begin(String version, int build) async {
    await recover();
    final dir = directory!;
    await dir.create(recursive: true);
    final now = clock();
    final file = File(
      '${dir.path}/recording-${now.microsecondsSinceEpoch}-${newId().substring(0, 8)}.open',
    );
    await file.writeAsString(
      'XZIT Pocket $version+$build ${Platform.operatingSystem}\n'
      'start ${now.toUtc().toIso8601String()}\n',
      flush: true,
    );
    if (_disposed) return false;
    _failed = false;
    _current = file;
    _start = now;
    _written = 0;
    _expiry = Timer(duration, () => unawaited(stop(RecordingEnd.timeout)));
    return true;
  }

  void record(LogAction action) {
    if (!active) return;
    final time = remaining;
    if (time == Duration.zero) {
      unawaited(stop(RecordingEnd.timeout));
      return;
    }
    if (_written >= _capacity) return;
    _written++;
    _buffer.writeln('${(duration - time).inMilliseconds} ${action.name}');
    if (action == LogAction.pause) {
      _flush();
    } else {
      _flushTimer ??= Timer(const Duration(seconds: 2), _flush);
    }
  }

  void _flush() {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_buffer.isEmpty) return;
    final file = _current!;
    final text = _buffer.toString();
    _buffer.clear();
    _writes = _writes.then((_) async {
      try {
        await file.writeAsString(text, mode: FileMode.append, flush: true);
      } on FileSystemException {
        _failed = true;
      }
    });
  }

  // With split debug info, release builds report offsets instead of file
  // names. flutter symbolize needs the virtual offset or the isolate symbol.
  // Never persist process addresses, paths, arguments or arbitrary symbols.
  static final _location = RegExp(
    r'package:xzitpocket/[a-zA-Z0-9_/]+\.dart:\d+:\d+'
    r'|^[ \t]*(#\d{1,3}) abs [0-9a-f]{1,16} '
    r'((?:virt [0-9a-f]{1,16} )?_kDart(?:SnapshotText|IsolateSnapshotInstructions)\+0x[0-9a-f]{1,16})$',
    multiLine: true,
  );

  void crash(StackTrace? stack) {
    if (!active) return;
    for (final frame in _location.allMatches(stack.toString()).take(30)) {
      _buffer.writeln(
        frame[1] == null ? frame[0] : '${frame[1]} abs 0 ${frame[2]}',
      );
    }
    unawaited(stop(RecordingEnd.crash));
  }

  Future<bool> stop([RecordingEnd end = RecordingEnd.manual]) async {
    if (_starting != null) {
      try {
        await _starting;
      } on FileSystemException {
        return false;
      }
    }
    final file = _current;
    if (file == null) return false;
    _finishing = true;
    _expiry?.cancel();
    _buffer.writeln('end ${end.name}');
    _flush();
    _current = null;
    try {
      await _writes;
      if (_failed) return false;
      _last = await file.rename(_target(file, end));
      reason = end;
      final old = await directory!
          .list(followLinks: false)
          .where((entry) => _isLog(entry) && entry.path != _last!.path)
          .toList();
      old.sort((a, b) => b.path.compareTo(a.path));
      for (final entry in old.skip(_limit - 1)) {
        await entry.delete();
      }
      return true;
    } on FileSystemException {
      return false;
    } finally {
      _finishing = false;
      _changed();
    }
  }

  Future<Uint8List> read() async {
    await recover();
    if (!canShare) throw const FormatException('分享失败，请重试');
    return _last!.readAsBytes();
  }

  @override
  void dispose() {
    _disposed = true;
    _flushTimer?.cancel();
    _expiry?.cancel();
    super.dispose();
  }
}
