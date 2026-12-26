import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../domain/values.dart';
import '../platform/device.dart';
import 'network.dart';

const serviceOrigin = String.fromEnvironment(
  'NEXIO_SERVICE_ORIGIN',
  defaultValue: 'https://nexioschedule.icu',
);

Uri api(String path, [Map<String, String>? parameters]) => Uri.parse(
  serviceOrigin,
).replace(path: '/api/$path', queryParameters: parameters);

/// This object is scoped to one acceptance of the policy. Only the native
/// bridge knows how to obtain an app-scoped identifier on each platform.
class NexioSession {
  NexioSession(this._prefs, this._device, this._persist, {Network? transport}) {
    _network = transport ?? Network(scope: _scope);
  }

  static const policyVersion = 4;
  static bool accepted(Json prefs) =>
      prefs.integer('consentVersion') >= policyVersion;
  final Json _prefs;
  final Device _device;
  final void Function() _persist;
  final _scope = NetworkScope();
  late final Network _network;
  bool _closed = false;
  bool get active => !_closed && accepted(_prefs);
  Future<Json>? _profile;

  void close() {
    _closed = true;
    _profile = null;
    _scope.close();
  }

  void _check() {
    if (!active) throw const FormatException('请先同意隐私政策');
  }

  Future<Json> profile() async {
    _check();
    final info = await (_profile ??= _readProfile());
    _check();
    return info;
  }

  Future<Json> _readProfile() async {
    try {
      final p = object(await _device.call<Map>('profile'));
      _check();
      if (p.str('platform') == 'harmony') {
        p['device_id'] = _prefs.putIfAbsent('deviceId', newId);
        _persist();
      }
      if (p.str('device_id').isEmpty) throw const FormatException('无法获取设备标识');
      return Map.unmodifiable(p);
    } on Exception {
      _profile = null;
      rethrow;
    }
  }

  /// Public repository requests use the consent scope without loading a profile.
  Future<Uint8List> publicBytes(Uri url, {required int limit}) async {
    _check();
    final bytes = await _network.bytes(url, limit: limit);
    _check();
    return bytes;
  }

  Future<String> request(
    String path, {
    Map<String, String>? query,
    Json? body,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    _check();
    final text = await _network.request(
      api(path, query),
      method: body == null ? 'GET' : 'POST',
      headers: body == null
          ? const {}
          : const {'Content-Type': 'application/json; charset=utf-8'},
      body: body == null ? null : jsonEncode(body),
      timeout: timeout,
      limit: 2 * 1024 * 1024,
    );
    _check();
    return text;
  }

  Future<Json> json(
    String path, {
    Map<String, String>? query,
    Json? body,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final data = jsonDecode(
      await request(path, query: query, body: body, timeout: timeout),
    );
    if (data is! Json) throw const FormatException('返回数据无法解析');
    return data;
  }

  Future<void>? _startup;
  Future<void> start(
    DateTime Function() clock, {
    Future<void> Function(Duration) wait = Future<void>.delayed,
  }) {
    if (!active) return Future.value();
    return _startup ??= _report(clock, wait);
  }

  Future<void> _report(
    DateTime Function() clock,
    Future<void> Function(Duration) wait,
  ) async {
    final Json p;
    try {
      p = await profile();
    } on Exception {
      return;
    }
    Future<void> send(String type) async {
      final event = {
        'device_id': p['device_id'],
        'event_type': type,
        'timestamp': clock().millisecondsSinceEpoch,
        'android_version': p['os_version'],
        for (final key in [
          'app_version',
          'device_model',
          'brand',
          'manufacturer',
          'sdk_level',
          'platform',
        ])
          key: p[key],
      };
      for (var i = 0; i < 3 && active; i++) {
        try {
          await request(
            'stats/report',
            body: event,
            timeout: const Duration(seconds: 15),
          );
          if (type == 'install' && active) {
            _prefs['installReported'] = true;
            _persist();
          }
          return;
        } on Exception {
          if (i < 2 && active) await wait(Duration(seconds: 1 << i));
        }
      }
    }

    await Future.wait([
      send('active'),
      if (!_prefs.flag('installReported')) send('install'),
    ]);
  }
}
