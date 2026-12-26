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
    final library = Library.fromJson(object(value['data']), local: true);
    final ids = value['scheduleIds'];
    if (ids is Json) {
      for (final (index, term) in library.schedules.indexed) {
        final id = ids.str('$index');
        if (id.isNotEmpty) term.localId = id;
      }
    }
    return LocalSnapshot(library, object(value['prefs']), {
      if (oldImage.isNotEmpty) oldImage,
      ...strings(value['previousImages']),
    });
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
    if (library.schedules.any((s) => s.localId != null))
      'scheduleIds': {
        for (final (index, term) in library.schedules.indexed)
          if (term.localId != null) '$index': term.localId,
      },
    if (previousImages.isNotEmpty) 'previousImages': previousImages.toList(),
  });
}
