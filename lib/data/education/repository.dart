import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../../domain/values.dart';
import 'directory.dart';
import 'resources.dart';

enum CatalogUpdate { failed, current, updated }

extension _Source on SchoolSource {
  bool get primary => this == SchoolSource.warehouse;
  String get file => primary ? 'schools.pb' : 'schools-ai.json';
  int get limit => (primary ? 8 : 4) * 1024 * 1024;
  EducationRepo get repo =>
      primary ? EducationRepo.warehouse : EducationRepo.dock;
  String get path => primary ? 'school_index.pb' : 'index/school_index.json';
  String get ref => primary ? 'index-pb-release' : 'main';
}

class SchoolRepository {
  SchoolRepository(this.resources, this.clock, this._persist);
  final EducationResources resources;
  final DateTime Function() clock;
  final void Function() _persist;
  final _indexes = <SchoolSource, SchoolIndex>{};
  Future<SchoolDirectory>? _opening;
  SchoolDirectory? current;
  Future<CatalogUpdate>? _checking;

  Future<SchoolDirectory> load() => _opening ??= _load();

  Future<SchoolDirectory> _load() async {
    await Future.wait(
      SchoolSource.values.map((source) async {
        final cached = await resources.read(source.file, source.limit);
        final bundled = await EducationResources.bundled(source.file);
        _indexes[source] = await _read(source, bundled, cached);
      }),
    );
    return _rebuild();
  }

  static Future<SchoolIndex> _read(
    SchoolSource source,
    Uint8List bundled,
    Uint8List? cached,
  ) => Isolate.run(() {
    final shipped = SchoolIndex.decode(
      source,
      Uint8List.fromList(gzip.decode(bundled)),
    );
    if (cached != null) {
      try {
        final index = SchoolIndex.decode(source, cached);
        if (index.version.compareTo(shipped.version) >= 0) return index;
      } on FormatException {
        // Interrupted upgrades and corrupt files fall back per source.
      }
    }
    return shipped;
  }, debugName: 'school index');

  SchoolDirectory _rebuild() => current = SchoolDirectory([
    for (final source in SchoolSource.values) _indexes[source]!,
  ]);

  bool get due {
    final previous = resources.prefs.integer('schoolIndexTime');
    final age = clock().millisecondsSinceEpoch - previous;
    return resources.session.active &&
        (previous == 0 ||
            age < 0 ||
            age >= const Duration(days: 7).inMilliseconds);
  }

  Future<CatalogUpdate> refresh() =>
      _checking ??= _refresh().whenComplete(() => _checking = null);

  Future<CatalogUpdate> _refresh() async {
    await load();
    final results = await Future.wait(SchoolSource.values.map(_update));
    if (!resources.session.active) return CatalogUpdate.failed;
    final changed = results.contains(CatalogUpdate.updated);
    if (changed) {
      _opening = Future.value(_rebuild());
    }
    if (results.every((r) => r == CatalogUpdate.failed)) {
      return CatalogUpdate.failed;
    }
    resources.prefs['schoolIndexTime'] = clock().millisecondsSinceEpoch;
    _persist();
    return changed ? CatalogUpdate.updated : CatalogUpdate.current;
  }

  Future<CatalogUpdate> _update(SchoolSource source) async {
    final old = _indexes[source]!;
    try {
      final (index, bytes) = await resources.fetch(
        source.repo,
        source.path,
        (data) async {
          final fresh = await _parse(source, data);
          if (fresh.version.compareTo(old.version) < 0) {
            throw const FormatException('教务索引版本过旧');
          }
          return (fresh, data);
        },
        ref: source.ref,
        limit: source.limit,
      );
      if (index.version == old.version) return CatalogUpdate.current;
      await resources.save(source.file, bytes);
      _indexes[source] = index;
      return CatalogUpdate.updated;
    } on Exception {
      return CatalogUpdate.failed;
    }
  }

  static Future<SchoolIndex> _parse(SchoolSource source, Uint8List bytes) =>
      Isolate.run(
        () => SchoolIndex.decode(source, bytes),
        debugName: 'school update',
      );
}
