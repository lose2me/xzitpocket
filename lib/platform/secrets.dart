import 'dart:async';
import 'dart:convert';

import '../domain/values.dart';
import 'device.dart';

/// Keep each credential and its destination in one protected record. A restore
/// or an interrupted edit can't pair a previously saved key with a new host.
class SecretStore {
  SecretStore(this.device);
  final Device device;
  Future<void> _pending = Future.value();

  Future<Json> read(String name) async {
    await _pending;
    final raw = await device.call<String>('readSecret', name);
    return raw == null ? {} : object(jsonDecode(raw));
  }

  Future<void> write(String name, Json? record) {
    final args = {
      'name': name,
      'value': record == null ? null : jsonEncode(record),
    };
    final saved = _pending.then((_) => device.call<void>('writeSecret', args));
    // The caller receives the original error. Later edits can still succeed.
    _pending = saved.onError<Exception>((_, _) {});
    return saved;
  }
}
