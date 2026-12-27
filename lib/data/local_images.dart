import 'dart:io';
import 'dart:typed_data';

/// Each photo gets a new name on import. Only originals belong in the
/// snapshots. The OS can discard the decoded copy at any time.
abstract final class LocalImages {
  static final _owned = RegExp(
    r'^(?:wallpaper|widget)-[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}\.(?:img|png)$',
  );

  static File pixels(File photo) =>
      File('${Directory.systemTemp.path}/${photo.uri.pathSegments.last}.rgba');

  static Future<void> cache(File photo, Uint8List data) async {
    final target = pixels(photo);
    final pending = File('${target.path}.tmp');
    try {
      await pending.writeAsBytes(data);
      await pending.rename(target.path);
      if (!await photo.exists()) await target.delete();
    } on FileSystemException {
      pending.delete().ignore();
    }
  }

  static Future<void> retire(Directory dir, Iterable<String> names) async {
    for (final name in names.where(_owned.hasMatch)) {
      final photo = File('${dir.path}/$name');
      // A failed cleanup must not turn a committed snapshot into a failed save.
      for (final file in [photo, if (name.endsWith('.img')) pixels(photo)]) {
        try {
          await file.delete();
        } on FileSystemException {
          continue;
        }
      }
    }
  }
}
