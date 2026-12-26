import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/platform/device.dart';

class BackupVault extends Device {
  int writes = 0;
  String? record;
  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    if (method == 'backupFolder') return null;
    if (method == 'readSecret') {
      expectSync(args, 'webdav');
      return record as T?;
    }
    expectSync(method, 'writeSecret');
    final values = object(args);
    expectSync(values['name'], 'webdav');
    writes++;
    record = values['value'] as String?;
    return null;
  }
}

class BackupNetwork extends Network {
  final requests = <({Uri url, String method, String? depth})>[];
  FutureOr<String> Function(Uri) answer = (uri) =>
      '<d:multistatus xmlns:d="DAV:"><d:response><d:href>${uri.path}</d:href></d:response></d:multistatus>';

  @override
  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 0,
    Duration timeout = Duration.zero,
  }) async {
    requests.add((url: url, method: method, depth: headers['Depth']));
    return answer(url);
  }
}
