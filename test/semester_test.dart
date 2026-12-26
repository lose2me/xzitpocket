import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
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
      expect(layout.days.last.map((e) => e.start), [1, 2]);
      expect(layout.sections.first, isNull);
      expect(layout.sections.last, 14);
      expect(layout.sections.length, 15);
      expect(layout.breaks, {1, 5, 9, 13});
      expect(layout.maxLanes, 2);
    },
  );
  test(
    'custom times remain in chronological order across breaks and midnight',
    () {
      final s = Schedule(
        start: monday.date,
        courses: [
          for (final (name, span) in [
            ('Overnight', const Span(1360, 1490)),
            ('Short', const Span(525, 535)),
            ('Early', const Span(275, 334)),
            ('Lunch', const Span(760, 800)),
          ])
            Course(name: name, day: 2, weeks: [2], custom: span),
          Course(name: 'Normal', day: 2, weeks: [1], first: 2, last: 4),
          Course(name: 'Workshop', day: 3, weeks: [1], first: 1, last: 5),
        ],
      );
      final layout = Semester(s);
      expect(layout.sections, [
        null,
        1,
        null,
        2,
        3,
        4,
        null,
        5,
        6,
        7,
        8,
        9,
        10,
        11,
        12,
        null,
      ]);
      expect(layout.days[1].map((l) => (l.item.name, l.start, l.end)), [
        ('Early', 1, 2),
        ('Short', 3, 4),
        ('Normal', 4, 7),
        ('Lunch', 7, 8),
        ('Overnight', 16, 17),
      ]);
      final workshop = layout.days[2].single;
      expect((workshop.start, workshop.end), (2, 9));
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
    'preview keeps room codes, wraps long locations and reserves both times',
    (t) async {
      setup(t, const Size(440, 850));
      final m = fixture();
      addTearDown(m.dispose);
      const lab = '实验教学楼计算机工程实验中心 308';
      m.schedule.courses = [
        Course(
          name: '早读',
          room: 'B202',
          day: 1,
          weeks: [1, 2, 3],
          custom: const Span(275, 375),
        ),
        Course(
          name: '实验',
          room: lab,
          day: 2,
          weeks: [1, 3, 5, 7, 9, 11],
          first: 1,
          last: 4,
        ),
        Course(
          name: '测验',
          room: '测试楼 203',
          day: 3,
          weeks: [1],
          custom: const Span(490, 505),
        ),
      ];
      await show(t, m, SemesterPreview(m.schedule));
      final short = t.renderObject<RenderParagraph>(find.text('@B202'));
      expect(short.didExceedMaxLines, isFalse);
      final long = t.renderObject<RenderParagraph>(find.text('@$lab'));
      expect(long.maxLines, greaterThanOrEqualTo(3));
      expect(t.getSize(find.text('@$lab')).height, greaterThan(25));
      expect(find.text('04:35\n06:15'), findsOneWidget);
      expect(find.text('08:10\n08:25'), findsOneWidget);
      expect(find.text('@测试楼 203'), findsOneWidget);
      expect(find.text('1周'), findsOneWidget);
      expect(Semester(m.schedule).timedRows, {1});

      t.view.physicalSize = const Size(320, 700);
      await show(t, m, SemesterPreview(m.schedule), scale: 1.7);
      final location = find.text('@测试楼 203');
      final measured = t.getTopRight(location).dx - t.getTopLeft(location).dx;
      expect(measured / t.getSize(location).width, greaterThanOrEqualTo(.799));
      expect(t.takeException(), isNull);
      await tap(t, find.text('早读'));
      expect(find.text('B202'), findsOneWidget);
      expect(find.textContaining('04:35 - 06:15'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'a phone preview slides a full width, can reverse in flight and preserves the list',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const CatalogPage());
      final eye = find.byTooltip('预览');
      final preview = find.byType(SemesterPreview);
      final header = find.text('全部课表');
      final x = t.getTopLeft(header).dx;
      await t.tap(eye);
      await t.pump();
      expect(t.getTopLeft(preview).dx, closeTo(360, 1));
      await t.pump(const Duration(milliseconds: 120));
      final partial = t.getTopLeft(preview).dx;
      expect(partial, inExclusiveRange(100, 300));
      expect(t.getTopLeft(header).dx, closeTo(x - .24 * (360 - partial), .1));
      await t.binding.handlePopRoute();
      await t.pump();
      expect(t.getTopLeft(preview).dx, closeTo(partial, .5));
      await t.pump(const Duration(milliseconds: 80));
      expect(t.getTopLeft(preview).dx, greaterThan(partial));
      await t.pumpAndSettle();
      expect(preview, findsNothing);
      expect(t.getTopLeft(header).dx, x);
      await tap(t, eye);
      expect(eye, findsNothing);
      expect(t.getTopLeft(preview).dx, 0);
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump(const Duration(milliseconds: 140));
      expect(t.getTopLeft(preview).dx, inExclusiveRange(40, 320));
      await t.pumpAndSettle();
      expect(preview, findsNothing);
      await close(t);
    },
  );

  testWidgets(
    'preview can rotate into the tablet pane and back without switching the active schedule',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      final initial = Schedule(name: 'Another', folder: '');
      m.library.add(initial);
      await show(t, m, const CatalogPage());
      expect(find.text('共3周，3节课'), findsNothing);
      await tap(t, find.text('默认文件夹'));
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
    'only the active folder starts open, its contents move with the arrow and can reverse',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      m.library.folders.addAll(['Other', 'New']);
      m.library.schedules.add(Schedule(name: 'Archived', folder: 'Other'));
      await show(t, m, const CatalogPage());
      expect(find.text('默认课表'), findsOneWidget);
      expect(find.text('Archived'), findsNothing);
      final folder = find.text('Other');
      double y() => t.getTopLeft(find.text('New')).dy;
      final closed = y();
      await t.tap(folder);
      await t.pump();
      await t.pump(const Duration(milliseconds: 90));
      final partial = y();
      expect(partial, greaterThan(closed));
      expect(
        t.widget<AnimatedRotation>(find.byType(AnimatedRotation).at(1)).turns,
        .25,
      );
      await t.pumpAndSettle();
      expect(y(), greaterThan(partial));
      expect(find.text('Archived'), findsOneWidget);
      await t.tap(folder);
      await t.pump();
      await t.pump(const Duration(milliseconds: 65));
      await tap(t, folder);
      expect(find.text('Archived'), findsOneWidget);
      await tap(t, find.text('New'));
      expect(find.text('文件夹内暂无课表'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'catalog action bar slides, ignores disabled items and exits in place',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      m.library.folders.add('Other');
      await show(t, m, const CatalogPage());
      final first = find.text('默认课表');
      final before = t.getTopLeft(first);
      final hold = await t.startGesture(t.getCenter(first));
      await t.pump(const Duration(milliseconds: 600));
      await hold.up();
      await t.pump(const Duration(milliseconds: 90));
      final bar = find.byType(NexioShortcutBar);
      double width() => t.getTopRight(bar).dx - t.getTopLeft(bar).dx;
      expect(width(), inExclusiveRange(155, 259.2));
      await t.pumpAndSettle();
      expect(width(), closeTo(259.2, .01));
      expect(t.getTopLeft(first), before);
      await tap(t, find.text('Other'));
      await tap(t, find.text('编辑'));
      expect(find.byType(TextFormField), findsNothing);
      await tap(t, find.text('Other'));
      final drag = await t.startGesture(t.getCenter(find.text('删除')));
      await drag.moveTo(t.getCenter(find.text('移动')));
      await t.pump();
      expect(find.text('移动到'), findsNothing);
      await drag.up();
      await t.pumpAndSettle();
      expect(find.text('移动到'), findsOneWidget);
      await t.tap(find.text('Other').last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 70));
      expect(width(), lessThan(259.2));
      await t.pumpAndSettle();
      expect(bar, findsNothing);
      expect(m.schedule.folder, 'Other');
      expect(first, findsOneWidget);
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
