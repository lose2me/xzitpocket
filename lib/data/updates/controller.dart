import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import '../../domain/values.dart';
import '../../platform/device.dart';
import '../network.dart';
import '../services.dart';
import 'release.dart';

enum UpdateStage { idle, checking, available, downloading, ready, installing }

typedef UpdateTransport = Network Function(NetworkScope);

/// One staged package per installation. Channel changes discard both the
/// metadata and any in-flight result so an old reply cannot replace a new one.
class UpdateController extends ChangeNotifier {
  UpdateController(
    this._prefs,
    this._persist,
    this.device,
    this.session,
    this.clock, {
    UpdateTransport? transport,
  }) : _network = transport ?? ((scope) => Network(scope: scope));

  final Json _prefs;
  final void Function() _persist;
  final Device device;
  final NexioSession session;
  final DateTime Function() clock;
  final UpdateTransport _network;
  NetworkScope? _scope;
  Future<void>? _load;
  Future<bool>? _checking;
  bool _disposed = false;
  bool get active => !_disposed && session.active;
  List<String> _abis = const [];
  Directory? _folder;
  bool store = false;
  bool get storeOnly => store && _folder == null;
  ReleaseVersion current = ReleaseVersion.parse('3.0.0')!;
  AppRelease? release;
  UpdateStage stage = UpdateStage.idle;
  final progress = ValueNotifier<int>(0);
  int get percent => progress.value;
  bool downloadFailed = false;
  bool get automatic => _prefs.flag('autoUpdate', true);
  bool get reminders => _prefs.flag('updateReminder', true);
  bool get beta => _prefs.flag('updateBeta');
  bool get hasMirror => ReleaseSource.gitee.api.isNotEmpty;
  ReleaseSource get source =>
      hasMirror && (beta || _prefs.flag('useGitee', true))
      ? ReleaseSource.gitee
      : ReleaseSource.github;
  bool get needsPrompt =>
      active &&
      automatic &&
      reminders &&
      release != null &&
      stage == UpdateStage.available &&
      _prefs.str('ignoreUpdate') != release!.version.tag;

  void setAutomatic(bool value) => _set('autoUpdate', value);
  void setReminders(bool value) => _set('updateReminder', value);
  void ignore() => _set('ignoreUpdate', release!.version.tag);
  void setBeta(bool value) => _set('updateBeta', value, reset: true);
  void setSource(ReleaseSource value) =>
      _set('useGitee', value == ReleaseSource.gitee, reset: true);

  void _set(String key, Object value, {bool reset = false}) {
    if (_prefs[key] == value) return;
    _prefs[key] = value;
    if (reset) {
      _cancelRequest();
      _prefs.remove('updateCache');
      release = null;
      stage = UpdateStage.idle;
    }
    _persist();
    notifyListeners();
  }

  Future<void> load() => _load ??= _restore();
  String get _channel => '${source.name}/${beta ? "beta" : "stable"}';
  Json get _cache => object(_prefs['updateCache']);

  Future<void> _restore() async {
    final info = object(await device.call<Map>('updateInfo'));
    if (_disposed) return;
    current = ReleaseVersion.parse(info.str('version')) ?? current;
    _abis = strings(info['abis']);
    store = info.flag('store');
    final path = info.str('directory');
    if (path.isNotEmpty) _folder = Directory(path);
    final cache = _cache;
    if (cache.str('channel') == _channel) {
      final saved = AppRelease.cached(source, object(cache['release']));
      if (saved != null && saved.version.compareTo(current) > 0) {
        release = saved;
      }
    }
    stage = release == null ? UpdateStage.idle : UpdateStage.available;
    if (active && _folder != null) {
      final candidate = release;
      final valid = await _verify(candidate, clean: true);
      if (_disposed) return;
      if (valid && candidate != null && candidate == release) {
        stage = UpdateStage.ready;
      }
    }
    notifyListeners();
  }

  /// A failed check does not consume the daily check or discard a cached APK.
  Future<bool> check({bool manual = false}) async {
    if (!active || !manual && !automatic) return false;
    try {
      await load();
    } on Exception {
      _load = null;
      return false;
    }
    if (!active) return false;
    if (_checking != null) return _checking!;
    if (stage == UpdateStage.downloading || stage == UpdateStage.installing) {
      return false;
    }
    final date = clock().iso;
    final cache = _cache;
    if (!manual &&
        (!automatic ||
            cache.str('channel') == _channel && cache.str('day') == date)) {
      return true;
    }
    final request = NetworkScope();
    _scope = request;
    return _checking = _check(date, request);
  }

  Future<bool> _check(String date, NetworkScope request) async {
    final previous = stage;
    stage = UpdateStage.checking;
    notifyListeners();
    try {
      final latest = await AppRelease.newest(
        _network(request),
        source,
        beta,
        _abis,
      );
      if (!active || _scope != request) return false;
      final found = latest != null && latest.version.compareTo(current) > 0
          ? latest
          : null;
      final ready = _folder != null && await _verify(found, clean: true);
      if (!active || _scope != request) return false;
      release = found;
      stage = found == null
          ? UpdateStage.idle
          : ready
          ? UpdateStage.ready
          : UpdateStage.available;
      _prefs['updateCache'] = {
        'channel': _channel,
        'day': date,
        if (found != null) 'release': found.toJson(),
      };
      _persist();
      return true;
    } on Exception {
      if (_scope == request) stage = previous;
      return false;
    } finally {
      if (_scope == request) {
        _checking = null;
        _scope = null;
        if (!_disposed) notifyListeners();
      }
    }
  }

  Json _packageInfo(AppRelease item) => {
    'tag': item.version.tag,
    'version': item.version.number,
    'size': item.package!.size,
    'sha256': item.package!.sha256,
  };
  Future<bool> _verify(AppRelease? item, {bool clean = false}) async =>
      await device.call<bool>('verifyUpdate', {
        if (item?.package != null) ..._packageInfo(item!),
        'clean': clean,
      }) ??
      false;

  Future<bool> download() async {
    final item = release;
    final asset = item?.package;
    if (!active ||
        stage != UpdateStage.available ||
        item == null ||
        asset == null ||
        _folder == null) {
      return false;
    }
    final request = NetworkScope();
    _scope = request;
    progress.value = 0;
    downloadFailed = false;
    stage = UpdateStage.downloading;
    notifyListeners();
    File? partial;
    try {
      final folder = await _folder!.create(recursive: true);
      partial = File('${folder.path}/${newId()}.part');
      await _network(request).download(
        asset.url,
        partial,
        allowed: source.allows,
        bytes: asset.size,
        progress: (received) {
          final next = received * 100 ~/ asset.size;
          if (next != percent && request == _scope) {
            progress.value = next;
          }
        },
      );
      if (!active || _scope != request) return false;
      final valid = await device.call<bool>('verifyUpdate', {
        ..._packageInfo(item),
        'partial': partial.uri.pathSegments.last,
      });
      if (!active || _scope != request || valid != true) return false;
      stage = UpdateStage.ready;
      return true;
    } on Exception {
      return false;
    } finally {
      if (request == _scope) {
        if (stage == UpdateStage.downloading) {
          downloadFailed = true;
          stage = UpdateStage.available;
        }
        _scope = null;
        notifyListeners();
      }
      if (partial != null && await partial.exists()) await partial.delete();
    }
  }

  void cancelDownload() {
    if (stage != UpdateStage.downloading) return;
    _cancelRequest();
    stage = UpdateStage.available;
    notifyListeners();
  }

  void _cancelRequest() {
    _scope?.close();
    _scope = null;
    _checking = null;
  }

  Future<String> install() async {
    if (!active || stage != UpdateStage.ready) return 'invalid';
    stage = UpdateStage.installing;
    notifyListeners();
    final item = release!;
    try {
      final result = await device.call<String>(
        'installUpdate',
        _packageInfo(item),
      );
      if (result == 'invalid' && release == item) stage = UpdateStage.available;
      return result ?? 'failed';
    } on Exception {
      return 'failed';
    } finally {
      if (stage == UpdateStage.installing) stage = UpdateStage.ready;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> openStore() async {
    if (!active || !store) return false;
    try {
      return await device.call<bool>('updateStore') ?? false;
    } on Exception {
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelRequest();
    progress.dispose();
    super.dispose();
  }
}
