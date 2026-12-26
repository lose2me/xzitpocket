import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/data/services.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/platform/device.dart';

typedef ApiRequest = ({Uri url, String method, Json body});

class ServiceDouble extends Network {
  final requests = <ApiRequest>[];
  final device = ProfileDevice();
  final prefs = <String, dynamic>{'consentVersion': NexioSession.policyVersion};
  int saves = 0;
  FutureOr<Object> Function(ApiRequest) reply = (_) => {'ok': true};
  NexioSession open() =>
      NexioSession(prefs, device, () => saves++, transport: this);
  @override
  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 0,
    Duration timeout = Duration.zero,
  }) async {
    expectSync(url.scheme, 'https');
    if (body != null) {
      expectSync(headers['Content-Type'], startsWith('application/json'));
    }
    final req = (
      url: url,
      method: method,
      body: body == null ? <String, dynamic>{} : jsonDecode(body) as Json,
    );
    requests.add(req);
    return jsonEncode(await reply(req));
  }
}

class ProfileDevice extends Device {
  final info = <String, dynamic>{
    'device_id': 'app-specific',
    'platform': 'android',
    'device_model': 'model',
    'os_version': '17',
    'brand': 'example',
    'sdk_level': 37,
    'manufacturer': 'OEM',
    'app_version': '3.0.0',
    'build': 3001,
  };
  int reads = 0;
  Completer<void>? pending;
  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    expectSync(method, 'profile');
    reads++;
    await pending?.future;
    return info as T;
  }
}
