import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/services.dart';

/// Local history is deliberately separate from the live release feed and
/// from the localization table that is read at startup.
class ReleaseHistory {
  const ReleaseHistory(this.tag, this.date, this._changes);
  final String tag, date;
  final List<List<String>> _changes;
  int get count => _changes.length;
  Iterable<String> changes(int language) =>
      _changes.map((row) => row[language]);

  static List<ReleaseHistory>? _loaded;
  static List<ReleaseHistory>? get loaded => _loaded;
  static final entries = _load().then((value) => _loaded = value);
  static Future<List<ReleaseHistory>> _load() async {
    final data = await rootBundle.load('assets/data/changes.json.gz');
    return Isolate.run(
      () => decode(Uint8List.sublistView(data)),
      debugName: 'release history',
    );
  }

  static List<ReleaseHistory> decode(List<int> bytes) {
    final table = jsonDecode(utf8.decode(gzip.decode(bytes))) as List;
    return [
      for (final entry in table.cast<List>())
        ReleaseHistory(entry[0] as String, entry[1] as String, [
          for (final line in (entry[2] as List).cast<List>())
            List<String>.of(line.cast<String>()),
        ]),
    ];
  }
}
