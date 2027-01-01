import 'dart:ui' show DisplayFeature, DisplayFeatureType, DisplayFeatureState;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/details.dart';
import 'package:xzitpocket/ui/quick_actions.dart';
import 'package:xzitpocket/ui/kit.dart';

import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final day = monday.date;
  const fold = [
    DisplayFeature(
      bounds: Rect.fromLTWH(390, 0, 20, 720),
      type: DisplayFeatureType.hinge,
      state: DisplayFeatureState.postureFlat,
    ),
  ];
  const right = Rect.fromLTWH(480, 186, 104, 92);

  test(
    'a hidden alternative follows its overlap chain but not a touching lesson',
    () {
      Occurrence entry(
        String title,
        int start,
        int end, {
        bool inactive = false,
        bool cancelled = false,
      }) => Occurrence(
        date: day,
        span: Span(start, end),
        week: 1,
        title: title,
        inactive: inactive,
        cancelled: cancelled,
      );
      final input = [
        entry('晚自习', 680, 725),
        entry('另周', 480, 540, inactive: true),
        entry('停课', 480, 540, cancelled: true),
        entry('实验', 570, 680),
        entry('课程', 480, 540),
        entry('讨论', 535, 585),
      ];
      final layout = GridAxis(const [], input, timeline: true);
      final layers = layout.layers(input).toList();
      final first = layers.last;
      expect(first.first.title, '课程');
      expect(first.activeCount, 1);
      expect(first.alternatives, isTrue);
      expect(first.items.map((e) => e.title), ['课程', '停课']);
      expect(first.details.map((e) => e.title), ['课程', '停课', '另周', '讨论', '实验']);
      final last = layers.firstWhere((b) => b.first.title == '实验');
      expect(last.details.first.title, '实验');
      expect(last.details.map((e) => e.title), contains('另周'));
      expect(last.alternatives, isFalse);
      final separate = layers.first;
      expect(separate.details.single.title, '晚自习');
      expect(separate.visibleHeight, separate.height);
      final cancelled = layout.layers([input[2]]).single;
      expect(cancelled.muted, isTrue);
      expect(cancelled.activeCount, 0);
      expect(cancelled.alternatives, isFalse);
    },
  );

  test(
    'inactive alternatives remain reachable without counting as active conflicts',
    () {
      final m = fixture();
      m.schedule.courses[1] = m.schedule.courses[1].copy(weeks: [2]);
      final events = m.entries(day, preview: true);
      final block = GridAxis(m.schedule.lessonsOn(day), events)
          .blocks(events)
          .singleWhere((b) => b.first.id == m.schedule.courses.first.id);
      expect(block.activeCount, 1);
      expect(block.items, hasLength(1));
      expect(block.alternatives, isTrue);
      expect(block.details.map((e) => e.inactive), [false, true]);
    },
  );

  test(
    'the list flags conflicts in another week but the spread only shows this week',
    () {
      final m = fixture();
      addTearDown(m.dispose);
      final first = m.schedule.courses.first;
      final other = m.schedule.courses[1];
      m.schedule.courses[1] = other.copy(weeks: [2]);
      m.schedule.courses.add(other.copy(id: 'no-overlap', weeks: [4]));
      final events = m
          .entries(day, preview: true)
          .where((e) => e.span.start == 480)
          .toList();
      final group = CardGroup(events.reversed.toList());
      expect(group.thisWeek, isEmpty);
      expect(group.ordered.first.id, first.id);
      expect(
        group.semesterConflicts.map((e) => e.id),
        unorderedEquals([first.id, other.id]),
      );
    },
  );

  testWidgets(
    'toolbar uses the source fold panel and accepts touch inside it',
    (t) async {
      setup(t, const Size(800, 720));
      final m = fixture();
      EntryAction? result;
      await show(
        t,
        m,
        Builder(
          builder: (c) => TextButton(
            onPressed: () async {
              result = await quickActions(
                c,
                anchor: right,
                canCopy: true,
                preview: const ColoredBox(
                  key: ValueKey('preview'),
                  color: Colors.green,
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
        features: fold,
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      final preview = t.getRect(find.byKey(const ValueKey('preview')));
      expect(preview.center.dx, closeTo(right.center.dx, 3));
      expect(t.getCenter(find.byTooltip('编辑')).dx, greaterThan(410));
      expect(t.getCenter(find.byTooltip('删除')).dx, lessThan(790));
      await t.tap(find.byTooltip('复制课程'));
      await t.pumpAndSettle();
      expect(result, EntryAction.copy);
      await close(t);
    },
  );

  Widget entry(List<Occurrence> entries, {Rect? anchor}) => Builder(
    builder: (c) => Center(
      child: TextButton(
        child: const Text('enter'),
        onPressed: () =>
            showDetails(c, entries, longPress: false, anchor: anchor),
      ),
    ),
  );
  Future<void> press(WidgetTester t, Finder finder) async {
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  testWidgets(
    'folded overlap uses the touched pane and keeps a draft through both back paths',
    (t) async {
      setup(t, const Size(800, 720));
      final m = fixture();
      final entries = m.entries(day).where((e) => e.span.start == 480).toList();
      await show(t, m, entry(entries, anchor: right), features: fold);
      await press(t, find.text('enter'));
      expect(t.getCenter(find.text('2门重叠课程')).dx, greaterThan(410));
      await press(t, find.byTooltip('更多'));
      expect(t.getTopLeft(find.byType(TextField).first).dx, greaterThan(410));
      await t.enterText(find.byType(TextField).first, '替换一周的备注');
      await t.pumpAndSettle();
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      await press(t, find.byTooltip('返回'));
      expect(find.text('2门重叠课程'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await press(t, find.byTooltip('更多'));
      expect(find.text('替换一周的备注'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('2门重叠课程'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('2门重叠课程'), findsNothing);
      expect(m.schedule.courses.first.noteAt(1), '替换一周的备注');
      expect(m.schedule.courses[1].noteAt(1), isEmpty);
      await close(t);
    },
  );

  testWidgets(
    'hour mode includes midnight at the final tick and marks an overnight finish',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      m.style['timeline'] = true;
      m.schedule.courses = [
        Course(
          name: 'Late',
          day: 1,
          weeks: [1],
          custom: const Span(1385, 1440),
        ),
        Course(
          name: 'Early',
          day: 1,
          weeks: [1],
          custom: const Span(1380, 1420),
        ),
      ];
      m.library.agenda.clear();
      await show(t, m, entry(m.entries(day)));
      await press(t, find.text('enter'));
      expect(find.text('次日00:00'), findsOneWidget);
      expect(find.text('00:00'), findsOneWidget);
      expect(t.getCenter(find.text('00:00')).dx, lessThan(60));
      expect(
        t.getCenter(find.text('Early')).dx,
        lessThan(t.getCenter(find.text('Late')).dx),
      );
      await close(t);
    },
  );

  for (final (width, height, scale) in [
    (320.0, 580.0, 1.65),
    (720.0, 340.0, 1.2),
    (1280.0, 820.0, 1.0),
  ]) {
    testWidgets(
      'many partially overlapping courses stay operable at $width x $height',
      (t) async {
        setup(t, Size(width, height));
        final m = fixture(language: 4)..library.agenda.clear();
        m.schedule.courses = List.generate(
          8,
          (i) => Course(
            day: 1,
            weeks: [1, 2, 3],
            name: '${i + 1} Independent Study and Engineering',
            custom: Span(460 + i * 25, 570 + i * 25),
            room: 'Laboratory 12103',
            teacher: 'A professor',
          ),
        );
        await show(
          t,
          m,
          entry(m.entries(day), anchor: const Rect.fromLTWH(52, 122, 46, 120)),
          scale: scale,
        );
        await press(t, find.text('enter'));
        expect(find.text('8 overlapping courses'), findsOneWidget);
        await press(t, find.byTooltip(Strings.translate(4, '更多')));
        expect(find.byType(TextField), findsNWidgets(8));
        await press(t, find.byTooltip(Strings.translate(4, '返回')));
        expect(find.text('8 overlapping courses'), findsOneWidget);
        expect(t.takeException(), isNull);
        await close(t);
      },
    );
  }
}
