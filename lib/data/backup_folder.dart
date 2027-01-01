import 'dart:convert';

import 'package:flutter/services.dart';

import '../platform/device.dart';
import 'archive.dart';
import 'backups.dart';

typedef BackupFolders = ({
  bool supported,
  FolderBackups? folder,
  FolderBackups? downloads,
});

/// The opaque grant stays on the host. Its generation prevents a stale
/// history row from acting on a same-named file after changing folders.
class FolderBackups implements Backups {
  FolderBackups._(this._device, this._id, this.label);
  final Device _device;
  final String _id;
  final String label;
  static const _downloads = 'downloads';
  bool get isDownloads => _id == _downloads;

  static FolderBackups _parse(Device device, Map info) {
    final id = info['id'], label = info['label'];
    if (id is! String ||
        id.isEmpty ||
        label is! String ||
        label.trim().isEmpty) {
      throw const FormatException('请重新选择备份文件夹');
    }
    return FolderBackups._(device, id, label);
  }

  static Future<BackupFolders> status(Device device) async {
    try {
      final info = await device.call<Map>('backupFolder', {'action': 'status'});
      final path = info?[_downloads];
      return (
        downloads: path is String
            ? FolderBackups._(device, _downloads, path)
            : null,
        supported: info != null,
        folder: info == null || info['id'] == null
            ? null
            : _parse(device, info),
      );
    } on MissingPluginException {
      return (supported: false, folder: null, downloads: null);
    }
  }

  static Future<FolderBackups?> choose(
    Device device, {
    Future<String?> Function(Map<String, String>)? chooseFrom,
  }) async {
    var info = await device.call<Map>('backupFolder', {'action': 'choose'});
    final options = info?['choices'];
    if (options is Map) {
      final named = Map<String, String>.from(options);
      final key = await chooseFrom?.call(named);
      info = await device.call<Map>('backupFolder', {
        'action': 'confirm',
        'choice': named.containsKey(key) ? key : '',
      });
      if (!named.containsKey(key)) return null;
    }
    return info == null ? null : _parse(device, info);
  }

  Future<T> _send<T>(String action, {String? name, Uint8List? bytes}) async {
    if (name != null && !isFolderBackup(name)) {
      throw const FormatException('无效的备份文件名');
    }
    final value = await _device.call<T>('backupFolder', {
      'id': _id,
      'action': action,
      'name': ?name,
      'bytes': ?bytes,
    });
    if (value == null || value == false) {
      throw const FormatException('请重新选择备份文件夹');
    }
    return value;
  }

  Future<void> forget() async {
    await _send<bool>('forget');
  }

  final _legacy = <String, BackupHint>{};
  BackupHint? hint(String name) => _legacy[name] ?? backupHint(name);

  @override
  Future<List<String>> list() async {
    final files = await _send<List>('list');
    final names = <String>[];
    _legacy.clear();
    for (final name
        in files.whereType<String>().where(isFolderBackup).toSet()) {
      // A CMP single backup can have any schedule name. Check its schema
      // before showing an unrelated timestamped document in history.
      final tag = backupHint(name);
      if (tag == null ||
          tag.schedule != null ||
          (!tag.single && tag.count == null)) {
        try {
          final data = await read(name);
          _legacy[name] = (
            single: data.single,
            schedule: data.single ? data.library.active.name : null,
            count: data.single ? null : data.library.schedules.length,
          );
        } on FormatException {
          continue;
        } on PlatformException {
          // An oversized or offline document must not hide valid siblings.
          continue;
        }
      }
      names.add(name);
    }
    return names..sort(Backups.newestFirst);
  }

  @override
  Future<Archive> read(String name) async {
    final bytes = await _send<Uint8List>('read', name: name);
    if (bytes.length > Archive.limit) {
      throw const FormatException('文件不能超过 8 MB');
    }
    return Archive.decode(utf8.decode(bytes));
  }

  @override
  Future<String> create(Archive data) async {
    final raw = data.encode();
    Archive.decode(raw);
    final name = backupName(DateTime.now(), data);
    await _send<bool>('write', name: name, bytes: utf8.encode(raw));
    return name;
  }

  @override
  Future<void> remove(String name) async {
    // A non-backup file in a shared folder could have a similar timestamp.
    await read(name);
    await _send<bool>('remove', name: name);
  }
}
