import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/updates/controller.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/platform/device.dart';
import 'support_service.dart';

Json package(String abi, {String? sha, int bytes = 64}) => {
  'name': 'app-$abi-release.apk',
  'size': bytes,
  'browser_download_url':
      'https://github.com/lose2me/xzitpocket/releases/download/v3.0.1/app-$abi-release.apk',
  'digest': 'sha256:${sha ?? 'a' * 64}',
};

Json release(
  String version, {
  bool draft = false,
  bool prerelease = false,
  List<Json>? assets,
}) => {
  'tag_name': version,
  'draft': draft,
  'prerelease': prerelease,
  'body': '## 更新日志\n- 修复滚动\n1. 改善动画',
  'assets': assets ?? [package('arm64-v8a')],
};

class UpdateServer extends ServiceDouble {
  Completer<void>? pending;
  final began = Completer<void>();
  final downloads = <Uri>[];
  @override
  Future<void> download(
    Uri url,
    File partial, {
    required bool Function(Uri url) allowed,
    required int bytes,
    required void Function(int) progress,
  }) async {
    downloads.add(url);
    expectSync(allowed(url), isTrue);
    await partial.writeAsBytes(List.filled(bytes, 0));
    progress(bytes ~/ 2);
    if (!began.isCompleted) began.complete();
    await pending?.future;
    progress(bytes);
  }
}

class UpdateDevice extends Device {
  UpdateDevice({this.directory});
  final Directory? directory;
  bool valid = true;
  bool storeOnly = false;
  final verified = <Json>[];
  final installs = <Json>[];
  String response = 'started';
  bool cached = false;
  int stores = 0;
  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    switch (method) {
      case 'updateInfo':
        return {
              'version': '3.0.0',
              'store': storeOnly,
              if (!storeOnly) 'abis': ['arm64-v8a', 'armeabi-v7a'],
              if (!storeOnly && directory != null) 'directory': directory!.path,
            }
            as T;
      case 'verifyUpdate':
        final data = args as Json;
        verified.add(data);
        if (data.containsKey('partial')) {
          expectSync(
            await File('${directory!.path}/${data['partial']}').length(),
            data['size'],
          );
          cached = valid;
        }
        return cached as T;
      case 'installUpdate':
        installs.add(args as Json);
        return response as T;
      case 'updateStore':
        stores++;
        return true as T;
      default:
        throw UnsupportedError(method);
    }
  }
}

class UpdateFixture {
  UpdateFixture([Directory? directory])
    : device = UpdateDevice(directory: directory) {
    server.reply = (_) => [release('v3.0.1-1225')];
  }
  final UpdateServer server = UpdateServer();
  final UpdateDevice device;
  late final session = server.open();
  late final prefs = server.prefs;
  DateTime now = DateTime(2026, 12, 22, 22);
  int saved = 0;
  UpdateController open() => UpdateController(
    prefs,
    () => saved++,
    device,
    session,
    () => now,
    transport: (_) => server,
  );
}
