import 'package:timezone/data/latest.dart' as database;
import 'package:timezone/timezone.dart' as tz;

/// Calendar imports and weather snapshots share the same in-process database.
/// A local-only timetable doesn't need to initialize the database at startup.
abstract final class TimeZones {
  static bool _loaded = false;
  static tz.Location? find(String name) {
    if (name.isEmpty || name.length > 128) return null;
    if (const {
      'UTC',
      'GMT',
      'ETC/UTC',
      'ETC/GMT',
    }.contains(name.toUpperCase())) {
      return tz.UTC;
    }
    if (!_loaded) {
      database.initializeTimeZones();
      _loaded = true;
    }
    try {
      return tz.getLocation(name);
    } on tz.LocationNotFoundException {
      return null;
    }
  }
}
