import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/lanes.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/semester.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/catalog.dart';
import 'package:xzitpocket/ui/kit.dart' hide Interval;
import 'package:xzitpocket/ui/semester_preview.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  test(
    'semester contains odd and even weeks, missing sections and classes outside the configured times',
    () {
      final s = Schedule(
        start: monday.date,
        courses: [
          Course(name: 'Odd', day: 1, weeks: [1, 3, 5], first: 1, last: 4),
          Course(name: 'Even', day: 1, weeks: [2, 4, 6], first: 1, last: 2),
          Course(name: 'Even lab', day: 1, weeks: [2, 4, 6], first: 3, last: 5),
          Course(name: 'Afternoon', day: 1, weeks: [1], first: 6, last: 7),
          Course(name: 'Extra', day: 6, weeks: [7], first: 13, last: 14),
          Course(
            name: 'Early',
            day: 7,
            weeks: [10],
            custom: const Span(360, 410),
          ),
          Course(
            name: 'Timed',
            day: 7,
            weeks: [8],
            custom: const Span(499, 514),
          ),
        ],
      );
      final layout = Semester(s);
      expect(
        layout.days.expand((d) => d).map((lane) => lane.item).toSet(),
        s.courses.toSet(),
      );
      expect(layout.days.first.map((e) => e.count), [2, 2, 2, 1]);
      expect(layout.days.first.map((e) => e.index), [0, 1, 1, 0]);
      expect(layout.days.last.map((e) => e.start), [1, 15]);
      expect(layout.labels.length, 15);
      expect(layout.breaks, {4, 8, 12, 14});
      expect(layout.maxLanes, 2);
    },
  );
  test(
    'overlap layout stays minimal on random weeks with simultaneous classes and tiny events',
    () {
      final rng = Random(42);
      for (int round = 0; round < 80; round++) {
        final intervals = <Interval<int>>[];
        for (int i = 0; i < 42; i++) {
          final start = rng.nextInt(140);
          intervals.add((
            item: i,
            start: start,
            end: start + 1 + rng.nextInt(17),
          ));
        }
        final minimum = round % 12;
        final lanes = partition(intervals, minimum: minimum);
        expect(lanes.length, intervals.length);
        int width = 0;
        for (final a in lanes) {
          final active = lanes.where(
            (b) =>
                b.start <= a.start && max(b.end, b.start + minimum) > a.start,
          );
          width = max(width, active.length);
          expect(active.map((b) => b.index).toSet().length, active.length);
          expect(a.index, lessThan(a.count));
        }
        expect(lanes.map((e) => e.count).reduce(max), width);
      }
    },
  );
  test(
    'selection removal validates before disbanding and keeps the selected schedule and unselected contents',
    () {
      final a = Schedule(name: 'A', folder: 'group');
      final b = Schedule(name: 'B', folder: 'group');
      final c = Schedule(name: 'C', folder: '');
      final lib = Library(
        schedules: [a, b, c],
        folders: ['group'],
        selected: 1,
        shifts: {'A', 'B', 'C'},
      );
      expect(() => lib.removeSelection({a, b, c}, {'group'}), throwsStateError);
      expect(lib.schedules, [a, b, c]);
      expect(lib.folders, ['group']);
      lib.renameFolder('group', 'year');
      expect(b.folder, 'year');
      lib.removeSelection({a}, {'year'});
      expect(lib.active, same(b));
      expect(lib.shifts, {'B', 'C'});
      expect(b.folder, '');
      lib.remove(b);
      expect(lib.active, same(c));
      expect(lib.shifts, {'C'});
    },
  );
  test('semester inks retain color and ensure readable contrast', () {
    for (final tint in [
      Colors.green,
      Colors.orange,
      Colors.blue,
      Colors.pink,
    ]) {
      for (final bg in [Colors.white, Colors.black]) {
        final surface = Color.alphaBlend(tint.withValues(alpha: .12), bg);
        final ink = previewInk(tint, surface);
        final luma = ink.computeLuminance() + .05;
        final base = surface.computeLuminance() + .05;
        expect(max(base / luma, luma / base), greaterThanOrEqualTo(4.5));
        expect(ink.r == ink.g && ink.g == ink.b, isFalse);
      }
    }
  });

  test(
    'document names keep the extension and full graphemes across platforms',
    () {
      expect(exportName('学期 1.2.ics'), '学期 1.2.ics');
      expect(exportName('... .json'), 'Nexio.json');
      expect(exportName('../A\\B\u0000\u202e.ics'), '_A_B__.ics');
      expect(exportName('   '), 'Nexio');
      const flag = '🏳️‍🌈';
      final result = exportName('${'学' * 80}$flag.png');
      expect(result, '${'学' * 80}.png');
      expect(utf8.encode(exportName('${'A' * 300}.json')), hasLength(255));
      expect(exportName('${'A' * 236}$flag.png'), '${'A' * 236}$flag.png');
    },
  );

  test(
    'document bridge preserves text and binary data, cancel returns false',
    () async {
      const channel = MethodChannel('live.xuda.xzitpocket/device');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final files = <String, Uint8List>{};
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'exportFile');
        final data = call.arguments as Map;
        files[data['name'] as String] = data['bytes'] as Uint8List;
        return files.length == 1 ? true : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      const device = Device();
      expect(await device.exportText('自定义/课表.ics', '事件\r\n课程 😊'), isTrue);
      expect(utf8.decode(files['自定义_课表.ics']!), '事件\r\n课程 😊');
      final bytes = Uint8List.fromList([
        137,
        80,
        78,
        71,
        13,
        10,
        26,
        10,
        0,
        0,
        1,
      ]);
      expect(await device.exportFile('a\\b.png', bytes), isFalse);
      expect(files['a_b.png'], bytes);
    },
  );

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets(
    'preview can rotate into the tablet pane and back without switching the active schedule',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      final initial = Schedule(name: 'Another', folder: '');
      m.library.add(initial);
      await show(t, m, const CatalogPage());
      expect(find.text('共3周，3节课'), findsOneWidget);
      await tap(t, find.byTooltip('预览').first);
      expect(find.byType(SemesterPreview), findsOneWidget);
      expect(find.text('早读'), findsOneWidget);
      expect(find.text('1-3周'), findsOneWidget);
      expect(m.schedule, same(initial));
      t.view.physicalSize = const Size(1140, 820);
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.byType(SemesterPreview)).dx, greaterThan(360));
      expect(find.text('切换课表'), findsOneWidget);
      expect(m.schedule, same(initial));
      t.view.physicalSize = const Size(360, 780);
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(SemesterPreview), findsNothing);
      expect(find.text('全部课表'), findsOneWidget);
      expect(m.schedule, same(initial));
      await close(t);
    },
  );

  testWidgets(
    'long press starts multi-selection, cancelling deletion and disbanding do not delete other courses',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      final kept = Schedule(name: 'Keep');
      m.library.add(kept);
      await show(t, m, const CatalogPage());
      await t.longPress(find.text('默认课表'));
      await t.pumpAndSettle();
      expect(find.text('编辑课表'), findsOneWidget);
      await tap(t, find.text('默认文件夹'));
      await tap(t, find.text('删除'));
      await tap(t, find.text('取消'));
      expect(m.library.schedules.length, 2);
      expect(m.library.folders.length, 1);
      await tap(t, find.text('删除'));
      await tap(t, find.text('删除').last);
      expect(m.library.schedules, [kept]);
      expect(kept.folder, '');
      expect(m.library.folders, isEmpty);
      await t.longPress(find.text('Keep'));
      await t.pumpAndSettle();
      await tap(t, find.text('删除'));
      expect(find.text('至少保留一张课表'), findsOneWidget);
      expect(m.schedule, same(kept));
      await tap(t, find.byTooltip('关闭'));
      expect(find.text('全部课表'), findsOneWidget);
      await close(t);
    },
  );
}
