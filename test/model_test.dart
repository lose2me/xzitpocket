import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/data/local_images.dart';
import 'package:xzitpocket/data/model.dart';
import 'package:xzitpocket/data/transfer.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/platform/device.dart';

class MemoryStore extends Device {
  String? latest, previous;
  bool readOnly = false;
  int writers = 0, writes = 0;
  final updates = <Json>[];
  Completer<void>? pause;
  final firstWrite = Completer<void>();
  bool denied = false;
  @override
  Future<Directory> files() async => directory ?? Directory.systemTemp;
  Directory? directory;
  @override
  Future<String?> load({bool previous = false}) async =>
      previous ? this.previous : latest;
  @override
  Future<void> save(String contents) async {
    writers++;
    writes++;
    try {
      expect(writers, 1);
      if (!firstWrite.isCompleted) firstWrite.complete();
      await pause?.future;
      if (readOnly) throw const FileSystemException('full');
      previous = latest;
      latest = contents;
    } finally {
      writers--;
    }
  }

  @override
  Future<void> refresh(String payload) async {
    if (denied) throw PlatformException(code: 'DENIED', message: '无法发送提醒');
    updates.add(jsonDecode(payload) as Json);
  }
}

class _OpeningStore extends MemoryStore {
  final directoryReady = Completer<Directory>();
  final reads = <bool>[];

  @override
  Future<Directory> files() => directoryReady.future;

  @override
  Future<String?> load({bool previous = false}) {
    reads.add(previous);
    return super.load(previous: previous);
  }
}

void main() {
  final monday = DateTime(2026, 12, 21);
  late MemoryStore store;
  late AppModel model;
  setUp(() {
    store = MemoryStore();
    model = AppModel(
      device: store,
      clock: () => monday,
      data: Library(schedules: [Schedule(start: monday)]),
    );
  });
  tearDown(() => model.dispose());
  test('cold open starts one snapshot read while resolving files', () async {
    final device = _OpeningStore();
    final opening = AppModel.open(device: device);
    expect(device.reads, [false]);
    device.directoryReady.complete(Directory.systemTemp);
    final loaded = await opening;
    addTearDown(loaded.dispose);
    expect(loaded.files!.path, Directory.systemTemp.path);
    expect(device.reads, [false]);
  });

  test(
    'edits are serialized, burst writes coalesce, and the last edit wins',
    () async {
      store.pause = Completer<void>();
      model.put('theme', 2);
      await store.firstWrite.future;
      for (int i = 0; i < 100; i++) {
        model.put('revision', i);
      }
      store.pause!.complete();
      await model.saved;
      expect(store.writes, 2);
      final loaded = await AppModel.open(device: store);
      addTearDown(loaded.dispose);
      expect(loaded.prefs.integer('theme'), 2);
      expect(loaded.prefs.integer('revision'), 99);
      expect(loaded.schedule.start, monday);
      expect(loaded.recovered, isFalse);
    },
  );
  test(
    'a large timetable saves in order without racing a later edit',
    () async {
      model.library.agenda.addAll([
        for (int i = 0; i < 1200; i++)
          Agenda(
            id: 'a$i',
            title: '活动 $i',
            date: monday.addDays(i),
            span: const Span(480, 525),
            repeat: i.isEven ? const {'unit': 2, 'count': 2} : const {},
          ),
      ]);
      // The library may already have lazily evaluated recurrence rules.
      expect(model.entries(monday).single.title, '活动 0');
      store.pause = Completer<void>();
      model.put('revision', 1);
      await store.firstWrite.future;
      model.library.agenda.removeLast();
      model.put('revision', 2);
      store.pause!.complete();
      await model.saved;
      expect(model.saveError, isNull);
      expect(store.writes, 2);
      expect(jsonDecode(store.previous!)['data']['agenda'], hasLength(1200));
      final loaded = await AppModel.open(device: store);
      addTearDown(loaded.dispose);
      expect(loaded.library.agenda.last.title, '活动 1198');
      expect(loaded.prefs.integer('revision'), 2);
      expect(loaded.entries(monday.addDays(7)), hasLength(2));
    },
  );

  test(
    'course alpha survives reopening, backups, and signed JSON color fields',
    () async {
      const colors = [0x006699cc, 0x80443229, 0xee0066ab];
      for (final (i, color) in colors.indexed) {
        model.upsert(
          Course(name: 'color $i', day: i + 1, weeks: [1], color: color),
        );
      }
      await model.saved;
      final loaded = await AppModel.open(device: store);
      addTearDown(loaded.dispose);
      final backup = Archive.decode(
        Archive(loaded.library).encode(),
      ).library.active;
      final imported = Transfer.decode(
        FileFormat.json.encode(loaded.schedule),
        loaded.schedule,
      );
      for (final s in [loaded.schedule, backup, imported]) {
        expect(s.courses.map((c) => c.color), colors);
      }
    },
  );

  test(
    'corrupted most recent value never replaces the previous valid revision',
    () async {
      model.put('theme', 2);
      await model.saved;
      store.previous = store.latest;
      for (final broken in [
        '{',
        'null',
        '{"data":{}}',
        '{"data":{"version":3,"schedules":[null]}}',
      ]) {
        store.latest = broken;
        final restored = await AppModel.open(device: store);
        expect(restored.prefs.integer('theme'), 2);
        expect(restored.recovered, isTrue);
        restored.dispose();
        expect(store.latest, broken);
      }
      store.previous = '[]';
      await expectLater(AppModel.open(device: store), throwsFormatException);
      expect(store.writes, 1);
    },
  );
  test(
    'a failed save is visible and does not poison subsequent writes',
    () async {
      store.readOnly = true;
      model.put('language', 1);
      await model.saved;
      expect(model.saveError, isNotNull);
      expect(store.latest, isNull);
      store.readOnly = false;
      model.changed();
      await model.saved;
      expect(model.saveError, isNull);
      expect((jsonDecode(store.latest!) as Json)['prefs']['language'], 1);
    },
  );
  test(
    'wallpapers survive failed writes and a restart until both snapshots expire',
    () async {
      final dir = await Directory.systemTemp.createTemp('nexio-wallpaper');
      addTearDown(() => dir.delete(recursive: true));
      store.directory = model.files = dir;
      final old = 'wallpaper-${newId()}.img';
      final next = 'wallpaper-${newId()}.img';
      File photo(String name) => File('${dir.path}/$name');
      await photo(old).writeAsString('a');
      await photo(next).writeAsString('b');
      final cache = LocalImages.pixels(photo(old));
      await LocalImages.cache(photo(old), Uint8List(4));
      addTearDown(() async {
        if (await cache.exists()) await cache.delete();
      });
      model.style['wallpaper'] = old;
      model.changed();
      await model.saved;
      model.style['wallpaper'] = next;
      model.changed();
      await model.saved;
      expect(await photo(old).exists(), isTrue);
      final reopened = await AppModel.open(device: store);
      addTearDown(reopened.dispose);
      store.readOnly = true;
      reopened.put('theme', 2);
      await reopened.saved;
      expect(reopened.saveError, isNotNull);
      expect(await photo(old).exists(), isTrue);
      expect(await cache.exists(), isTrue);
      store.readOnly = false;
      reopened.changed();
      await reopened.saved;
      expect(await photo(old).exists(), isFalse);
      expect(await cache.exists(), isFalse);
      expect(await photo(next).exists(), isTrue);
      reopened.style.remove('wallpaper');
      reopened.changed();
      await reopened.saved;
      expect(await photo(next).exists(), isTrue);
      reopened.changed();
      await reopened.saved;
      expect(await photo(next).exists(), isFalse);
    },
  );
  test(
    'widget photos and small previews expire after both snapshots and the last referencing face',
    () async {
      final dir = await Directory.systemTemp.createTemp('nexio-widget');
      addTearDown(() => dir.delete(recursive: true));
      store.directory = model.files = dir;
      final source = 'wallpaper-${newId()}.img';
      final pair = 'widget-${newId()}.png';
      final square = 'widget-${newId()}.png';
      File file(String name) => File('${dir.path}/$name');
      for (final name in [source, pair, square]) {
        await file(name).writeAsString(name);
      }
      final compact = {'wallpaper': source, 'image': square};
      model.put('widget', {
        'faces': {
          'pair': {'wallpaper': source, 'image': pair},
          'compact': compact,
        },
      });
      await model.saved;
      model.put('widget', {
        'faces': {'compact': compact},
      });
      await model.saved;
      expect(await file(pair).exists(), isTrue);
      final reopened = await AppModel.open(device: store);
      addTearDown(reopened.dispose);
      reopened.put('theme', 1);
      await reopened.saved;
      expect(await file(pair).exists(), isFalse);
      expect(await file(source).exists(), isTrue);
      expect(await file(square).exists(), isTrue);
      reopened.put('widget', {});
      await reopened.saved;
      expect(await file(source).exists(), isTrue);
      expect(await file(square).exists(), isTrue);
      reopened.changed();
      await reopened.saved;
      expect(await dir.list().toList(), isEmpty);
    },
  );
  test('image housekeeping ignores names not issued by the app', () async {
    final dir = await Directory.systemTemp.createTemp('nexio-wallpaper');
    addTearDown(() => dir.delete(recursive: true));
    store.directory = dir;
    final file = File('${dir.path}/wallpaper-other.img');
    await file.writeAsString('unrelated');
    store.latest = jsonEncode({
      'data': model.library.toJson(),
      'previousImage': 'wallpaper-other.img',
    });
    final reopened = await AppModel.open(device: store);
    addTearDown(reopened.dispose);
    reopened.changed();
    await reopened.saved;
    expect(await file.readAsString(), 'unrelated');
    expect(reopened.saveError, isNull);
  });
  test('removing one occurrence in compare mode only edits its source', () {
    final first = model.schedule;
    final c = Course(name: '高数', day: 1, weeks: [1, 2]);
    first.courses.add(c);
    final other = Schedule(name: '第二张', start: monday, courses: [c]);
    model.library.add(other);
    model.library.shifts = {first.name, other.name};
    model.put('shift', true);
    final events = model.comparison(1).days.first.single.events;
    expect(events, hasLength(2));
    model.remove(
      events.firstWhere((e) => e.source == first.name),
      weekOnly: true,
    );
    expect(first.courses.single.weeks, {2});
    expect(other.courses.single.weeks, {1, 2});
  });
  test(
    'only the latest saved snapshot reaches the notification bridge',
    () async {
      model.put('onboarded', true);
      model.upsert(Course(name: '物理', day: 1, weeks: [1]));
      model.put('reminders', {'enabled': true}, sync: true);
      model.put('reminders', {'enabled': false}, sync: true);
      await model.saved;
      await waitUntil(() => store.updates.isNotEmpty);
      expect(store.updates, hasLength(1));
      expect(store.updates.single['alarms'], isEmpty);
      expect(
        objects(store.updates.single['events']).single['compactTitle'],
        '物理',
      );
      store.denied = true;
      model.refreshSystem();
      await waitUntil(() => model.systemError != null);
      expect(model.systemError, '无法发送提醒');
      store.denied = false;
      model.refreshSystem();
      await waitUntil(() => store.updates.length == 2);
      expect(model.systemError, isNull);
    },
  );
  test(
    'onboarding and transient previews never schedule notifications',
    () async {
      final temp = AppModel(
        device: store,
        persistent: false,
        preferences: {'onboarded': true},
      );
      model.refreshSystem();
      temp.changed();
      await Future<void>.delayed(const Duration(milliseconds: 450));
      expect(store.updates, isEmpty);
      expect(store.writes, 0);
      temp.dispose();
    },
  );
}

Future<void> waitUntil(bool Function() completed) async {
  final stopwatch = Stopwatch()..start();
  while (!completed() && stopwatch.elapsed < const Duration(seconds: 5)) {
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
  expect(completed(), isTrue);
}
