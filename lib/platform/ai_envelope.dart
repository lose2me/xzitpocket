import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/values.dart';
import 'device.dart';

// SPKI from AiServerKey.PUBLIC_KEY_PEM in the pinned Android release.
final _publicKey = base64Decode(
  'MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA49D6/61K00ruiFPLyjuZ'
  'FuBkZgf04YLyQoVac6JMyRTZGIyqxqiD6XgK+NNNasZFgkJZIZ2zCcopKPOy56sd'
  'yAK+NCDtOTs2uvFPutUR01/zFDrpMV4xYB+0zMRqfM4whovta4q6AihkLgyunhBE'
  'joHe7NOWDYznweHSCOWjGz+66u1jKVzX+TX7nkT34GVJIiEHtfhR9sB2MzPISK9X'
  '3w0PAdGRNCj/VhXgwkPsAMfqYw5XTgg0N01mB1OJUkcrNRtKCueVcteNEckU6hRm'
  'Ph+kmHLKhwaG0v7d3HuYCiQhdGCQ6prOQfmjjmyjL38xaCLV4VSts9lBNDoQWSSk'
  'lQIDAQAB',
);

/// A single authenticated exchange. The server wraps its reply with the
/// request's one-time AES key and a different nonce. Only ek/iv/ct go on wire.
class AiEnvelope {
  const AiEnvelope(this.device);
  final Device device;

  Future<Json> exchange(
    Json request,
    Future<Json> Function(Json envelope) send,
  ) async {
    final random = Random.secure();
    Uint8List bytes(int count) =>
        Uint8List.fromList(List.generate(count, (_) => random.nextInt(256)));
    final key = bytes(32);
    final iv = bytes(12);
    try {
      final sealed = await device.call<List>('sealAi', {
        'publicKey': _publicKey,
        'key': key,
        'iv': iv,
        'data': utf8.encode(jsonEncode(request)),
      });
      final [Uint8List wrapped, Uint8List encrypted] = sealed!;
      final reply = await send({
        'ek': base64Encode(wrapped),
        'iv': base64Encode(iv),
        'ct': base64Encode(encrypted),
      });
      final nonce = base64Decode(reply.str('iv'));
      final cipher = base64Decode(reply.str('ct'));
      if (nonce.length != 12 || listEquals(nonce, iv) || cipher.length <= 16) {
        throw const FormatException('无法验证 AI 响应');
      }
      final result = await device.call<Uint8List>('openAi', {
        'key': key,
        'iv': nonce,
        'data': cipher,
      });
      final value = jsonDecode(utf8.decode(result!));
      if (value is Json) return value;
      throw const FormatException('返回数据无法解析');
    } on PlatformException {
      throw const FormatException('无法验证 AI 响应');
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }
}
