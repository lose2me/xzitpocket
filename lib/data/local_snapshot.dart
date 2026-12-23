import 'dart:convert';
import 'dart:isolate';

import '../domain/values.dart';
import 'archive.dart';

/// Local preferences and image references stay out of exported backups.
class LocalSnapshot {
  const LocalSnapshot(this.library, this.prefs, this.previousImages);

  final Library library;
  final Json prefs;
  final Set<String> previousImages;

  factory LocalSnapshot.decode(String raw) {
    final value = jsonDecode(raw) as Json;
    final oldImage = value.str('previousImage');
    return LocalSnapshot(
      Library.fromJson(object(value['data']), local: true),
      object(value['prefs']),
      {if (oldImage.isNotEmpty) oldImage, ...strings(value['previousImages'])},
    );
  }

  Future<String> encode() async {
    final count = library.schedules.fold(
      library.agenda.length,
      (total, term) => total + term.courseCount,
    );
    // Around 1 ms per 1,000 records in AOT. Only copy large libraries to a
    // worker, keeping the write queue and native I/O on their existing paths.
    if (count < 1000) return _encode();
    return Isolate.run(_encode, debugName: 'encode timetable');
  }

  String _encode() => jsonEncode({
    'data': library.toJson(),
    'prefs': prefs,
    if (previousImages.isNotEmpty) 'previousImages': previousImages.toList(),
  });
}
