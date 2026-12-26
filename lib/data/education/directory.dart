import 'dart:convert';
import 'dart:typed_data';
import '../../domain/values.dart';

part 'protobuf.dart';

enum SchoolSource { warehouse, dock }

enum EducationLevel {
  other('其他'),
  tool('通用工具'),
  undergraduate('本科'),
  graduate('研究生');

  const EducationLevel(this.label);
  final String label;

  static EducationLevel from(Object? value) => switch (value) {
    1 || 'GENERAL_TOOL' => tool,
    2 || 'BACHELOR_AND_ASSOCIATE' => undergraduate,
    3 || 'POSTGRADUATE' => graduate,
    _ => other,
  };
}

final _separator = RegExp(r' *[\u00b7\u2022\u2027\u22c5\u30fb] *');
String catalogText(String value) => value.trim().replaceAll(_separator, ' ');

class SchoolAdapter {
  const SchoolAdapter({
    required this.id,
    required this.name,
    required this.level,
    required this.source,
    required this.path,
    this.url = '',
    this.description = '',
    this.maintainer = '',
  });
  final String id, name, path, url, description, maintainer;
  final EducationLevel level;
  final SchoolSource source;

  bool get separate => id == 'WakeUp' || id == 'StarLink';

  // Both repositories publish relative paths. Never resolve arbitrary remote
  // strings as URLs or file names.
  static final _resource = RegExp(
    r'^resources/(?:[A-Za-z0-9_-][\w.-]*/)+[A-Za-z0-9_-][\w.-]*\.js$',
  );
  bool get valid =>
      id.isNotEmpty && !path.contains('..') && _resource.hasMatch(path);
}

class School {
  School(this.id, this.name, String initial, this.adapters)
    : initial =
          (initial.isEmpty ? String.fromCharCode(name.runes.first) : initial)
              .toUpperCase();
  final String id, name, initial;
  final List<SchoolAdapter> adapters;

  late final _search = [
    name,
    initial,
    for (final item in adapters) item.name,
  ].join('\n').toLowerCase();
  late final graduate = adapters.any((a) => a.level == EducationLevel.graduate);
  late final hasCourses =
      graduate || adapters.any((a) => a.level == EducationLevel.undergraduate);
  late final hasTools = adapters.any(
    (a) => a.level == EducationLevel.tool && !a.separate,
  );
}

class SchoolIndex {
  const SchoolIndex(this.version, this.schools);
  final String version;
  final List<School> schools;

  static SchoolIndex decode(SchoolSource source, Uint8List bytes) =>
      switch (source) {
        SchoolSource.warehouse => _Proto(bytes).index(),
        SchoolSource.dock => _dock(jsonDecode(utf8.decode(bytes))),
      };

  static SchoolIndex _dock(Object? root) {
    if (root is! Json ||
        root.integer('protocol_version', 1) != 1 ||
        root['schools'] is! List) {
      throw const FormatException('教务索引格式不兼容');
    }
    final schools = <School>[];
    for (final item in objects(root['schools'])) {
      final id = item.str('id').trim();
      final name = catalogText(item.str('name'));
      if (id.isEmpty || name.isEmpty) continue;
      final entries = <SchoolAdapter>[];
      for (final row in objects(item['adapters'])) {
        final aid = row.str('adapter_id').trim();
        final label = catalogText(row.str('adapter_name'));
        final adapter = SchoolAdapter(
          id: aid,
          name: label.isEmpty ? aid : label,
          path: row.str('asset_js_path'),
          level: EducationLevel.from(row['category']),
          source: SchoolSource.dock,
          url: row.str('import_url').trim(),
          description: catalogText(row.str('description')),
          maintainer: catalogText(row.str('maintainer')),
        );
        if (adapter.valid) entries.add(adapter);
      }
      schools.add(School(id, name, item.str('initial').trim(), entries));
    }
    final version = root.str('version_id').trim();
    if (schools.isEmpty && version.isEmpty) {
      throw const FormatException('教务索引为空');
    }
    return SchoolIndex(version, schools);
  }
}

/// Merge by id or displayed name, preserving the first source's identity and
/// adapters from both repositories. Build once per revision, never per row.
class SchoolDirectory {
  SchoolDirectory(Iterable<SchoolIndex> indexes) {
    final byId = <String, School>{}, byName = <String, School>{};
    final seen = <(String, SchoolSource, String)>{};
    for (final index in indexes) {
      for (final entry in index.schools) {
        final school =
            byId[entry.id] ??
            byName[entry.name] ??
            School(entry.id, entry.name, entry.initial, []);
        byId[entry.id] = school;
        byName[entry.name] = school;
        for (final a in entry.adapters) {
          if (!a.separate && seen.add((school.id, a.source, a.id))) {
            school.adapters.add(a);
          }
        }
      }
    }
    schools =
        byId.values.toSet().where((s) => s.hasCourses || s.hasTools).toList()
          ..sort((a, b) {
            final order = a.initial.compareTo(b.initial);
            return order != 0 ? order : a.name.compareTo(b.name);
          });
  }
  late final List<School> schools;
  List<School> search(String text, {bool tools = false}) {
    final query = text.trim().toLowerCase();
    return [
      for (final school in schools)
        if ((tools ? school.hasTools : school.hasCourses) &&
            (query.isEmpty || school._search.contains(query)))
          school,
    ];
  }
}
