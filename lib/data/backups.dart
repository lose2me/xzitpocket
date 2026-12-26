import 'dart:convert';
import 'dart:io';
import 'package:xml/xml.dart';
import 'dav.dart';
import '../domain/values.dart';
import 'archive.dart';
import 'network.dart';

final _name = RegExp(
  r'^backup_(\d{4})(\d\d)(\d\d)_(\d\d)(\d\d)(\d\d)(?:_[\da-z-]{1,40})?\.json$',
);
// The Android CMP app used <schedule name>_yyyyMMdd_HHmmss.json locally.
// These names are accepted in user-selected folders only, never in a DAV URL.
final _legacy = RegExp(
  r'^[^./\\\x00-\x1f][^/\\\x00-\x1f]{0,199}_(\d{4})(\d\d)(\d\d)_(\d\d)(\d\d)(\d\d)\.json$',
);
bool isFolderBackup(String name) =>
    _name.hasMatch(name) || _legacy.hasMatch(name);
String backupName(DateTime t, [Archive? data, bool rollback = false]) {
  final hint = data == null
      ? ''
      : data.single
      ? 'single-'
      : '${rollback ? 'before' : 'full'}-${data.library.schedules.length}-';
  final time = '${digits(t.hour)}${digits(t.minute)}${digits(t.second)}';
  return 'backup_${t.iso.replaceAll('-', '')}_${time}_$hint${newId().substring(0, 8)}.json';
}

// Display hints avoid opening every cloud document to populate history.
// Restore always checks the content independently of the name.
bool isRollback(String name) =>
    name.startsWith('全部备份_恢复前_') ||
    name.startsWith('backup_') && name.contains('_before-');

typedef BackupHint = ({bool single, int? count, String? schedule});

BackupHint? backupHint(String name) {
  if (_name.hasMatch(name)) {
    final hint = RegExp(
      r'_(single|(?:before|full)-(\d{1,6}))-[a-f0-9]{8}\.json$',
    ).firstMatch(name);
    if (hint == null) return null;
    return (
      single: hint[1] == 'single',
      count: int.tryParse(hint[2] ?? ''),
      schedule: null,
    );
  }
  if (!_legacy.hasMatch(name)) return null;
  final prefix = name.substring(
    0,
    name.length - '_yyyyMMdd_HHmmss.json'.length,
  );
  final full = prefix.startsWith('全部备份');
  return (single: !full, count: null, schedule: full ? null : prefix);
}

String backupLabel(String name) {
  final m = _name.firstMatch(name) ?? _legacy.firstMatch(name);
  if (m == null) return name;
  return '${m[1]}/${m[2]}/${m[3]} ${m[4]}:${m[5]}:${m[6]}';
}

abstract class Backups {
  Future<List<String>> list();
  Future<Archive> read(String name);
  Future<String> create(Archive data);
  Future<void> remove(String name);

  static int newestFirst(String a, String b) {
    final byTime = backupLabel(b).compareTo(backupLabel(a));
    return byTime != 0 ? byTime : b.compareTo(a);
  }

  static String checked(String name) {
    if (!_name.hasMatch(name)) throw const FormatException('无效的备份文件名');
    return name;
  }
}

enum BackupDestination {
  local,
  cloud,
  both,
  other;

  bool get usesCloud => this == cloud || this == both;

  /// Start both writes against the same snapshot before yielding. A failed
  /// provider must not prevent the other one from saving a usable copy.
  Future<({String? local, String? cloud})> save(
    Archive data, {
    Backups? local,
    Backups? cloud,
  }) async {
    if (this == other || (usesCloud && data.single)) {
      throw ArgumentError('Invalid backup mode');
    }
    Exception? failure;
    Future<String?> write(Backups? store) async {
      try {
        if (store == null) throw const FormatException('无法读写文件，请检查权限和可用空间');
        return await store.create(data);
      } on Exception catch (e) {
        failure ??= e;
        return null;
      }
    }

    final disk = this != BackupDestination.cloud ? write(local) : null;
    final remote = usesCloud ? write(cloud) : null;
    final files = (local: await disk, cloud: await remote);
    if (files.local == null && files.cloud == null) throw failure!;
    return files;
  }
}

class LocalBackups implements Backups {
  LocalBackups(Directory home) : directory = Directory('${home.path}/backups');
  final Directory directory;
  File _file(String name) => File('${directory.path}/${Backups.checked(name)}');
  @override
  Future<List<String>> list() async {
    if (!await directory.exists()) return [];
    final names = <String>[];
    await for (final f in directory.list(followLinks: false)) {
      if (f is File && _name.hasMatch(f.uri.pathSegments.last)) {
        names.add(f.uri.pathSegments.last);
      }
    }
    return names..sort((a, b) => b.compareTo(a));
  }

  @override
  Future<Archive> read(String name) async {
    final f = _file(name);
    if (await FileSystemEntity.type(f.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw const FileSystemException('无法读写文件，请检查权限和可用空间');
    }
    final length = await f.length();
    if (length > Archive.limit) {
      throw const FormatException('文件不能超过 8 MB');
    }
    final input = await f.open();
    try {
      final bytes = await input.read(length + 1);
      if (bytes.length != length) {
        throw const FormatException('文件内容不符合格式，请检查后重试');
      }
      return Archive.decode(utf8.decode(bytes));
    } finally {
      await input.close();
    }
  }

  @override
  Future<String> create(Archive data, {bool rollback = false}) async {
    final raw = data.encode();
    Archive.decode(raw);
    final name = backupName(DateTime.now(), data, rollback);
    await directory.create(recursive: true);
    final output = _file(name);
    final temp = File('${output.path}.tmp');
    try {
      await temp.writeAsString(raw, flush: true);
      await temp.rename(output.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
    return name;
  }

  @override
  Future<void> remove(String name) async {
    await _file(name).delete();
  }
}

/// Only file names are accepted from DAV responses. Every authenticated
/// request uses the origin bound to this account.
class WebDavBackups implements Backups {
  WebDavBackups(
    String address,
    String user,
    String password, {
    String path = defaultPath,
    this.client = const Network(),
  }) : account = DavAccount(address, user, password),
       _parts = _segments(path);
  static const defaultPath = 'NexioSchedule/backups';
  final Network client;
  final DavAccount account;
  final List<String> _parts;
  Uri get base => account.base;
  static List<String> _segments(String value) {
    final parts = value.trim().split('/').where((p) => p.isNotEmpty).toList();
    if (parts.length > 12 ||
        parts.any(
          (v) => v == '.' || v == '..' || v.contains(RegExp(r'[:?#%\\]')),
        )) {
      throw const FormatException('备份目录无效');
    }
    return parts;
  }

  Uri _url(List<String> parts, {String? name}) => base.replace(
    pathSegments: [
      ...base.pathSegments.where((s) => s.isNotEmpty),
      ...parts,
      name == null ? '' : Backups.checked(name),
    ],
  );
  Map<String, String> get _headers => account.headers;
  static const _xml =
      '<?xml version="1.0" encoding="utf-8"?><d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/></d:prop></d:propfind>';
  Future<String> _inspect(Uri target, String depth) => client.request(
    target,
    method: 'PROPFIND',
    body: _xml,
    headers: {
      ..._headers,
      'Depth': depth,
      'Content-Type': 'application/xml; charset=utf-8',
    },
    limit: 1024 * 1024,
  );

  /// Tests the actual destination, including its access policy. A missing
  /// subdirectory is created only by an explicit backup.
  Future<bool> connect() async {
    try {
      await _probe(_url(_parts));
      return true;
    } on NetworkStatus catch (e) {
      if (e.code != 404 || _parts.isEmpty) rethrow;
      await _probe(_url([]));
      return false;
    }
  }

  Future<void> _probe(Uri url) async {
    final responses = DavAccount.responses(await _inspect(url, '0'));
    final entry = responses.firstOrNull;
    if (entry == null) throw const DavException('服务未返回 DAV 目录');
    final status = entry.childElements
        .where((e) => e.name.local == 'status')
        .firstOrNull
        ?.innerText
        .trim()
        .split(RegExp(r'\s+'));
    final code = status != null && status.length > 1
        ? int.tryParse(status[1])
        : null;
    if (code != null && code >= 400) throw NetworkStatus(code);
  }

  Iterable<String> _responses(String source) {
    return DavAccount.responses(source)
        .expand((r) => r.childElements.where((e) => e.name.local == 'href'))
        .map((e) => e.innerText);
  }

  @override
  Future<List<String>> list() async {
    final root = _url(_parts);
    final names = <String>{};
    try {
      for (final href in _responses(await _inspect(root, '1'))) {
        final uri = root.resolve(href);
        if (uri.scheme != 'https' ||
            uri.origin != root.origin ||
            uri.userInfo.isNotEmpty ||
            uri.hasQuery ||
            uri.hasFragment) {
          continue;
        }
        final filename = uri.pathSegments.lastOrNull;
        if (filename != null &&
            _name.hasMatch(filename) &&
            uri == _url(_parts, name: filename)) {
          names.add(filename);
        }
      }
    } on NetworkStatus catch (e) {
      if (e.code != 404) rethrow;
    }
    return names.toList()..sort((a, b) => b.compareTo(a));
  }

  @override
  Future<Archive> read(String name) async => Archive.decode(
    await client.request(_url(_parts, name: name), headers: _headers),
  );
  @override
  Future<String> create(Archive data) async {
    final text = data.encode();
    Archive.decode(text);
    final name = backupName(DateTime.now(), data);
    for (int i = 1; i <= _parts.length; i++) {
      final url = _url(_parts.sublist(0, i));
      try {
        await _probe(url);
      } on NetworkStatus catch (e) {
        if (e.code != 404) rethrow;
        await client.request(url, method: 'MKCOL', headers: _headers);
      }
    }
    await client.request(
      _url(_parts, name: name),
      method: 'PUT',
      headers: {
        ..._headers,
        'Content-Type': 'application/json; charset=utf-8',
        'If-None-Match': '*',
      },
      body: text,
    );
    return name;
  }

  @override
  Future<void> remove(String name) async {
    await client.request(
      _url(_parts, name: name),
      method: 'DELETE',
      headers: _headers,
    );
  }
}
