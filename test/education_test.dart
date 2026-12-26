import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/education/repository.dart';
import 'package:xzitpocket/data/education/directory.dart';
import 'package:xzitpocket/data/education/resources.dart';
import 'support_education.dart';

Uint8List dock({
  String version = '2026-12-27T01:02:03Z',
  int protocol = 1,
  List<String> paths = const ['resources/ABC/abc.js'],
}) => utf8.encode(
  jsonEncode({
    'protocol_version': protocol,
    'version_id': version,
    'schools': [
      {
        'id': 'ABC',
        'name': '测试大学',
        'initial': 'C',
        'adapters': [
          for (final path in paths)
            {
              'adapter_id': 'abc',
              'adapter_name': '教务系统',
              'category': 'BACHELOR_AND_ASSOCIATE',
              'asset_js_path': path,
            },
        ],
      },
    ],
  }),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late EducationDouble server;
  late SchoolRepository repo;
  late Uint8List pb;
  setUpAll(() async {
    pb = Uint8List.fromList(
      gzip.decode(await EducationResources.bundled('schools.pb')),
    );
  });
  setUp(() {
    server = EducationDouble();
    repo = server.repo();
  });
  tearDown(() => server.dispose());

  test(
    'offline reference catalog merges two releases, keeps adapter identity and extracted shares separate',
    () async {
      expect(repo.current, isNull);
      final dir = await repo.load();
      expect(await repo.load(), same(dir));
      final index = SchoolIndex.decode(SchoolSource.warehouse, pb);
      expect(index.version, 'TIME_20261226103625_382');
      expect(index.schools, hasLength(293));
      expect(index.schools.expand((s) => s.adapters), hasLength(324));
      expect(dir.schools, hasLength(431));
      expect(dir.search(''), hasLength(426));
      expect(dir.search('').first.name, '安徽中医药高等专科学校');
      expect(dir.search('  ah ').map((s) => s.name), contains('安徽科技工程大学'));
      final both = dir.search('三峡大学').single;
      expect(both.graduate, isTrue);
      expect(
        both.adapters.map((a) => a.source).toSet(),
        SchoolSource.values.toSet(),
      );
      expect(dir.search('', tools: true).map((s) => s.initial), [
        'C',
        'Q',
        'T',
        'U',
        'Z',
      ]);
      expect(dir.schools.expand((s) => s.adapters), hasLength(499));
      expect(
        dir.schools
            .expand((s) => s.adapters)
            .any((a) => a.separate || a.name.contains('\u00b7')),
        isFalse,
      );
      expect(server.urls, isEmpty);
      expect(server.device.reads, 0);
    },
  );

  final root = Platform.environment['XZ_NEXIO_SOURCE'] ?? '../NexioSchedule';
  final old = File('$root/core/src/jvmTest/resources/school_index.pb');
  test(
    'reads the older 248-school JVM fixture without losing repeated fields',
    () {
      final index = SchoolIndex.decode(
        SchoolSource.warehouse,
        old.readAsBytesSync(),
      );
      expect(index.version, 'TIME_20261008145522_344');
      expect(index.schools, hasLength(248));
      expect(index.schools.expand((s) => s.adapters), hasLength(273));
    },
    skip: !old.existsSync(),
  );

  test(
    'protobuf skips unknown wire fields and rejects truncation or invalid nesting',
    () {
      SchoolIndex read(List<int> data) =>
          SchoolIndex.decode(SchoolSource.warehouse, Uint8List.fromList(data));
      expect(
        read([
          ...pb,
          32,
          255,
          1,
          41,
          ...List.filled(8, 1),
          50,
          1,
          2,
          61,
          1,
          2,
          3,
          4,
        ]).schools,
        hasLength(293),
      );
      for (final bytes in <List<int>>[
        [],
        [8, 3, ...pb.skip(2)],
        [...pb, 0],
        [...pb, 55],
        pb.sublist(0, pb.length - 1),
        [...pb, 26, 2, 10, 5, 18, 3, 97, 98, 99],
        [...pb, 26, 255, 255, 255, 127],
        [...pb, 32, ...List.filled(10, 255), 1],
      ]) {
        expect(() => read(bytes), throwsFormatException);
      }
    },
  );

  test('remote paths stay inside resources and category strings work', () {
    final index = SchoolIndex.decode(
      SchoolSource.dock,
      dock(
        paths: [
          'resources/ABC/test.js',
          '../x.js',
          'resources/a/../a.js',
          'resources/%2e%2e/a.js',
          'resources/a\\b.js',
          'resources/a.js?x',
          'https://example.org/b.js',
          'resources//b.js',
          'resources/x/a.txt',
        ],
      ),
    );
    expect(
      index.schools.single.adapters.single.level,
      EducationLevel.undergraduate,
    );
    expect(
      () => SchoolIndex.decode(SchoolSource.dock, dock(protocol: 9)),
      throwsFormatException,
    );
  });

  test(
    'refreshes in parallel once, falls back to bundled data per source and remembers successful dates',
    () async {
      expect(repo.due, isTrue);
      server.serve = (uri) => uri.path.endsWith('.pb') ? Uint8List(0) : dock();
      final first = repo.refresh();
      expect(repo.refresh(), same(first));
      expect(await first, CatalogUpdate.updated);
      expect(
        server.urls.map((url) => url.host),
        containsAll(['gitee.com', 'raw.githubusercontent.com']),
      );
      expect(server.urls, hasLength(3));
      expect(server.device.reads, 0);
      expect(server.saves, 1);
      expect(repo.due, isFalse);
      final dir = await server.repo().load();
      expect(dir.search('测试大学').single.id, 'ABC');
      // Six warehouse rows are tools or have no adapters. The synthetic
      // secondary catalog adds one new school.
      expect(dir.search(''), hasLength(288));
      expect((await repo.load()).schools.length, dir.schools.length);
      server.now = server.now.add(const Duration(days: 7));
      expect(repo.due, isTrue);
      server.serve = (uri) => uri.path.endsWith('.pb') ? pb : dock();
      expect(await repo.refresh(), CatalogUpdate.current);
      await server.resources.save(
        'schools-ai.json',
        Uint8List.fromList([0xff]),
      );
      expect((await server.repo().load()).schools, hasLength(431));
    },
  );

  test('an old or incomplete mirror cannot erase a working catalog', () async {
    server.prefs['eduGithub'] = true;
    server.serve = (uri) =>
        uri.path.endsWith('.pb') ? Uint8List(0) : dock(version: '2025');
    expect(await repo.refresh(), CatalogUpdate.failed);
    expect(repo.due, isTrue);
    expect(server.urls.first.host, 'raw.githubusercontent.com');
    expect(server.saves, 0);
    expect((await repo.load()).schools, hasLength(431));
  });

  test('a Gitee landing page cannot redirect to arbitrary hosts', () async {
    for (final dest in [
      'https://raw.giteeusercontent.com.bad.invalid',
      'https://a@raw.giteeusercontent.com',
      'http://raw.giteeusercontent.com',
      'https://raw.giteeusercontent.com:444',
    ]) {
      server.serve = (_) => utf8.encode('<a href="$dest/a">');
      expect(await repo.refresh(), CatalogUpdate.failed);
    }
    expect(server.urls.map((u) => u.host).toSet(), {
      'gitee.com',
      'raw.githubusercontent.com',
    });
    server.serve = (u) => u.host == 'gitee.com'
        ? utf8.encode(
            '<a href="https://raw.giteeusercontent.com${u.path}?a=1&amp;b=2">',
          )
        : u.path.endsWith('.pb')
        ? pb
        : dock();
    expect(await repo.refresh(), CatalogUpdate.updated);
    expect(server.urls.last.query, 'a=1&b=2');
  });

  test(
    'an index cannot authorize new script paths, cache pollution or a modified script',
    () async {
      final adapter = (await repo.load()).search('').first.adapters.first;
      server.serve = (_) => utf8.encode('fake');
      await expectLater(
        server.resources.script(adapter),
        throwsFormatException,
      );
      expect(server.urls, hasLength(2));
      expect(server.urls.last.path, contains(EducationRepo.warehouse.revision));
      await expectLater(
        server.resources.verified(
          EducationRepo.warehouse,
          'resources/evil/test.js',
        ),
        throwsFormatException,
      );
      expect(server.urls, hasLength(2));
      expect(server.files.listSync(recursive: true), isEmpty);
    },
  );

  test('revocation never issues or persists a late network result', () async {
    final pending = Completer<Uint8List>(), began = Completer<void>();
    server.serve = (_) {
      if (!began.isCompleted) began.complete();
      return pending.future;
    };
    final fetch = repo.refresh();
    await began.future;
    server.session.close();
    pending.complete(dock());
    expect(await fetch, CatalogUpdate.failed);
    expect(repo.due, isFalse);
    expect(server.saves, 0);
    expect(server.files.listSync(recursive: true), isEmpty);
    expect((await repo.load()).schools, hasLength(431));
  });
}
