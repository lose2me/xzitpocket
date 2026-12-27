import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/platform/ai_envelope.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/platform/secrets.dart';

class _LocalServer extends Device {
  Uint8List? key;
  late Uint8List publicKey;
  @override
  Future<T?> call<T>(String method, [Object? args]) {
    if (method == 'sealAi') {
      final map = args as Map;
      publicKey = map['publicKey'] as Uint8List;
      key = map['key'] as Uint8List;
    }
    return super.call<T>(method, args);
  }

  Future<Json> respond(Json envelope, {bool changeTag = false}) async {
    expect(envelope.keys, unorderedEquals(['ek', 'iv', 'ct']));
    expect(base64Decode(envelope.str('ek')), hasLength(256));
    final nonce = base64Decode(envelope.str('iv'));
    final data = await super.call<Uint8List>('openAi', {
      'key': key,
      'iv': nonce,
      'data': base64Decode(envelope.str('ct')),
    });
    expect(jsonDecode(utf8.decode(data!)), {'name': '测试教室'});
    nonce[0] ^= 1;
    final sealed = await super.call<List>('sealAi', {
      'publicKey': publicKey,
      'key': key,
      'iv': nonce,
      'data': utf8.encode('{"ok":true}'),
    });
    final reply = Uint8List.fromList(sealed!.last as Uint8List);
    if (changeTag) reply.last ^= 1;
    return {'iv': base64Encode(nonce), 'ct': base64Encode(reply)};
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('isolated secrets survive overwrite and deletion on device', (
    t,
  ) async {
    final name = 'test-${newId()}';
    final store = SecretStore(const Device());
    expect(await store.read(name), isEmpty);
    try {
      const first = {'key': 'test-key', 'name': '非英语'};
      await store.write(name, first);
      expect(await store.read(name), first);
      await Future.wait([
        store.write(name, {'key': 'second'}),
        store.write(name, {'key': 'last'}),
      ]);
      expect(await SecretStore(const Device()).read(name), {'key': 'last'});
    } finally {
      await store.write(name, null);
    }
    expect(await store.read(name), isEmpty);
  });

  testWidgets('native AI replies match the e0733a6 Rust and JVM vector', (
    t,
  ) async {
    // ai_crypto.rs::aes_gcm_matches_server_vector and AiCryptoSessionTest
    // use the same 11-byte message followed by its 16-byte authentication tag.
    final plain = await const Device().call<Uint8List>('openAi', {
      'key': Uint8List.fromList(List.generate(32, (i) => i)),
      'iv': Uint8List.fromList(List.generate(12, (i) => 15 - i)),
      'data': base64Decode('zFXdMDT3wcuTtt6Aiu55XIwjBB86w8JGrDmY'),
    });
    expect(plain, utf8.encode('hello nexio'));
  });

  testWidgets(
    'native AI envelope authenticates both directions without network',
    (t) async {
      final local = _LocalServer();
      final client = AiEnvelope(local);
      const request = {'name': '测试教室'};
      expect(await client.exchange(request, local.respond), {'ok': true});
      expect(local.key, everyElement(0));
      await expectLater(
        client.exchange(
          request,
          (data) => local.respond(data, changeTag: true),
        ),
        throwsFormatException,
      );
    },
  );
}
