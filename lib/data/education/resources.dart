import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import '../../domain/values.dart';
import '../services.dart';
import 'directory.dart';

/// External data published alongside NexioSchedule e0733a6. Index refreshes
/// can change metadata, never the trusted hashes for executable resources.
enum EducationRepo {
  warehouse(
    'XingHeYuZhuan/shiguang_warehouse',
    'XingHeYuZhuan-gh/shiguang_warehouse',
    '5dfe2f4a9819e88e3cb382e1fc2319fa7e0521b5',
  ),
  dock(
    'HaoZai000/edu-ai-dock',
    'com_haooz_account/edu-ai-dock',
    '1fda83fba5d2c92572d7c6aa4f2d8f03e2876b48',
  );

  const EducationRepo(this.github, this.gitee, this.revision);
  final String github, gitee, revision;

  Uri uri(String path, {required bool useGithub, required String ref}) =>
      useGithub
      ? Uri.https('raw.githubusercontent.com', '/$github/$ref/$path')
      : Uri.https('gitee.com', '/$gitee/raw/$ref/$path');
}

class EducationResources {
  EducationResources(this.prefs, Directory? files, this.session)
    : _cache = files == null ? null : Directory('${files.path}/education');

  final Json prefs;
  final Directory? _cache;
  final NexioSession session;
  bool get github => prefs.flag('eduGithub');
  static Future<Uint8List> bundled(String name) async =>
      Uint8List.sublistView(await rootBundle.load('assets/data/$name.gz'));

  static final _hashes = bundled('education-integrity.json').then(
    (bytes) =>
        Isolate.run(() => jsonDecode(utf8.decode(gzip.decode(bytes))) as Json),
  );

  File? _file(String key) =>
      _cache == null ? null : File('${_cache.path}/$key');

  Future<Uint8List?> read(String key, int limit) async {
    final f = _file(key);
    if (f == null) return null;
    try {
      if (await f.length() <= limit) return await f.readAsBytes();
    } on FileSystemException {
      // A missing cache is the normal case on first use.
    }
    return null;
  }

  Future<void> save(String key, Uint8List bytes) async {
    final target = _file(key);
    if (target == null || !session.active) return;
    await target.parent.create(recursive: true);
    final pending = File('${target.path}.${newId()}.part');
    await pending.writeAsBytes(bytes, flush: true);
    await pending.rename(target.path);
  }

  Future<Uint8List> _get(Uri url, int limit) async {
    var bytes = await session.publicBytes(url, limit: limit);
    if (url.host == 'gitee.com' && bytes.length <= 1024) {
      final page = utf8.decode(bytes, allowMalformed: true).trimLeft();
      if (page.startsWith('<')) {
        final href = RegExp(r'href="([^"]+)"').firstMatch(page)?.group(1);
        final target = Uri.tryParse(href?.replaceAll('&amp;', '&') ?? '');
        if (target == null ||
            target.scheme != 'https' ||
            target.host != 'raw.giteeusercontent.com' ||
            target.userInfo.isNotEmpty ||
            target.port != 443) {
          throw const FormatException('下载地址无效');
        }
        bytes = await session.publicBytes(target, limit: limit);
      }
    }
    if (bytes.isEmpty || bytes.first == 60) {
      throw const FormatException('下载内容无效');
    }
    return bytes;
  }

  /// Try each mirror independently, including validation in the retry boundary.
  Future<T> fetch<T>(
    EducationRepo repo,
    String path,
    Future<T> Function(Uint8List) validate, {
    String ref = 'main',
    int limit = 4 * 1024 * 1024,
  }) async {
    final preferred = github;
    try {
      return await validate(
        await _get(repo.uri(path, useGithub: preferred, ref: ref), limit),
      );
    } on Exception {
      if (!session.active) rethrow;
      return validate(
        await _get(repo.uri(path, useGithub: !preferred, ref: ref), limit),
      );
    }
  }

  Future<Uint8List> verified(
    EducationRepo repo,
    String path, {
    String? pack,
  }) async {
    final section = pack != null ? 'campus' : repo.name;
    final digest = (await _hashes)[section][pack ?? path] as String?;
    if (digest == null ||
        (pack != null && path != 'campus-packs/packs/$pack.json')) {
      throw const FormatException('该适配尚未通过校验');
    }
    const limit = 1024 * 1024;
    final cached = await read(digest, limit);
    if (cached != null && await _verify(cached, digest)) return cached;
    final bytes = await fetch(
      repo,
      path,
      (data) async {
        if (!await _verify(data, digest)) {
          throw const FormatException('适配文件校验失败');
        }
        return data;
      },
      ref: repo.revision,
      limit: limit,
    );
    await save(digest, bytes);
    return bytes;
  }

  Future<String> script(SchoolAdapter adapter) async => utf8.decode(
    await verified(
      adapter.source == SchoolSource.warehouse
          ? EducationRepo.warehouse
          : EducationRepo.dock,
      adapter.path,
    ),
  );

  static Future<bool> _verify(Uint8List bytes, String digest) =>
      Isolate.run(() => sha256.convert(bytes).toString() == digest);
}
