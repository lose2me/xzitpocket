import 'dart:async';
import 'dart:convert';
import 'dart:ui' show DisplayFeature, DisplayFeatureType, DisplayFeatureState;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/data/transfer.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/course_groups.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/course_group_card.dart';
import 'package:xzitpocket/ui/course_group_detail.dart';
import 'package:xzitpocket/ui/course_manager.dart';
import 'package:xzitpocket/ui/course_palette.dart';
import 'package:xzitpocket/ui/editor.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

class _DelayedSort extends Device {
  final requests = <Completer<List<int>>>[];
  @override
  Future<List<int>> chineseRanks(List<String> words) {
    final reply = Completer<List<int>>();
    requests.add(reply);
    return reply.future;
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final pending = <String, dynamic>{
    'id': 'pending',
    'name': 'Draft',
    'teacher': 'A',
    'classroom': '101',
    'startWeek': 0,
    'endWeek': 0,
    'dayOfWeek': 0,
    'startSection': 0,
    'endSection': 0,
    'colorRes': 0xff42c66d,
    'weekType': 0,
    'lastModified': 42,
  };
  test(
    'the all-zero CMP record roundtrips privately, shares without IDs and creates no occurrence',
    () {
      final lib = Archive.decode(
        jsonEncode({
          'schedule_names': '["Test"]',
          'current_schedule_id': 'Test',
          'schedule_Test_courses': jsonEncode([pending]),
          'schedule_Test_class_start_time': '2026/12/21',
        }),
      ).library;
      final s = lib.active;
      expect(s.courses, isEmpty);
      expect(s.drafts.single.id, 'pending');
      expect(s.drafts.single.teacher, 'A');
      expect(s.drafts.single.room, '101');
      expect(s.on(monday), isEmpty);
      for (final single in [true, false]) {
        final restored = Archive.decode(
          Archive(lib, single: single).encode(),
        ).library.active;
        expect(restored.toJson(), s.toJson());
      }
      final text = FileFormat.json.encode(s);
      expect(text, isNot(contains('pending')));
      expect(text, isNot(contains('lastModified')));
      final copy = Transfer.decode(text, s);
      expect(copy.drafts.single.name, 'Draft');
      expect(copy.drafts.single.color, 0xff42c66d);
      Transfer.apply(lib, copy, ImportMode.append);
      expect(s.drafts.map((d) => d.id).toSet(), hasLength(2));
      for (final f in [FileFormat.calendar, FileFormat.text]) {
        expect(() => f.encode(s), throwsFormatException);
      }
    },
  );

  test(
    'draft recognition rejects partial zero tuples, active weeks and custom times',
    () {
      for (final patch in <Json>[
        {'dayOfWeek': 2},
        {'startWeek': 1},
        {'endSection': 1},
        {'startSection': null},
        {'weekType': 1},
        {'name': '  '},
        {
          'selectedWeeks': [1],
        },
        {
          'weeks': [2],
        },
        {'isCustomTime': true},
        {'customStartTime': '10:30'},
        {'startTotalMinutes': 25},
      ]) {
        final item = {...pending, ...patch};
        expect(
          () => Schedule.fromJson({
            'courses': [item],
          }),
          throwsFormatException,
          reason: '$patch',
        );
        expect(
          () => Transfer.decode(
            jsonEncode({
              'courses': [item],
            }),
            Schedule(),
          ),
          throwsFormatException,
          reason: '$patch',
        );
      }
    },
  );

  test(
    'one collation request ranks complete words, numbers keep their magnitude',
    () async {
      final large = '8' * 110;
      final sorted = await sortCourseNames(
        ['高数$large', '高数003', '重庆地理', '高数3', '高数12', '高数', '高数3a', '高数3A'],
        (words) async {
          final order = ['003', '12', '3', large, '重庆地理', '高数', 'a', 'A'];
          expect(words, unorderedEquals(order));
          return [for (final word in words) order.indexOf(word.toLowerCase())];
        },
      );
      expect(sorted, [
        '重庆地理',
        '高数',
        '高数003',
        '高数3',
        '高数3a',
        '高数3A',
        '高数12',
        '高数$large',
      ]);
    },
  );

  test(
    'phonetic and natural order, scheduled clock times, teacher deduplication, group mutation',
    () async {
      final s = Schedule(start: monday.date);
      for (final name in ['物理实验', '高等数学', '英语口语', '体育10', '体育2', 'Draft']) {
        s.saveGroup(name: name, color: palette.first);
      }
      final early = Course(
        name: '体育2',
        day: 2,
        weeks: [1],
        teacher: 'A',
        room: 'B',
        custom: const Span(432, 475),
        note: '全班',
        weekNotes: {1: '练习'},
      );
      final late = Course(
        name: '体育2',
        day: 2,
        weeks: [2, 4],
        teacher: 'A',
        room: 'C',
        first: 3,
        last: 4,
      );
      s.addAll([late, early]);
      final byName = s.groupedCourses();
      final names = await sortCourseNames(byName.keys.toList(), (words) async {
        const order = ['2', '10', '高等数学', '体育', '物理实验', '英语口语', 'Draft'];
        expect(words.toSet(), order.toSet());
        return words.map(order.indexOf).toList();
      });
      final groups = [for (final name in names) byName[name]!];
      expect(groups.map((g) => g.name), [
        '高等数学',
        '体育2',
        '体育10',
        '物理实验',
        '英语口语',
        'Draft',
      ]);
      final group = groups[1];
      expect(group.records, [early, late, isA<CourseDraft>()]);
      expect(group.teachers, 'A');
      expect(group.rooms, 'B/C');
      expect(group.matches('c'), isTrue);
      expect(
        () => s.saveGroup(original: '体育2', name: '体育10', color: palette.last),
        throwsFormatException,
      );
      s.saveGroup(original: '体育2', name: '运动', color: palette.last);
      final changed = s.allCourses.where((r) => r.name == '运动');
      expect(changed, hasLength(3));
      expect(changed.every((r) => r.color == palette.last), isTrue);
      final preserved = s.courses.singleWhere((e) => e.id == early.id);
      expect(preserved.weekNotes, {1: '练习'});
      expect(preserved.note, '全班');
      expect(preserved.custom, early.custom);
      s.removeRecords({late.id});
      expect(s.courses.single.id, early.id);
      expect(s.drafts, hasLength(6));
    },
  );

  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  testWidgets('course detail opens and returns on the same scrolled card', (
    t,
  ) async {
    setup(t, const Size(360, 530));
    final m = fixture();
    addTearDown(m.dispose);
    for (var i = 1; i <= 20; i++) {
      m.schedule.saveGroup(name: 'Art $i', color: palette.first);
    }
    await show(t, m, const CourseManager());
    final card = find.widgetWithText(CourseGroupCard, 'Art 15');
    await t.scrollUntilVisible(
      card,
      155,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    final source = t.getRect(card);
    await t.tap(card);
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    final reveal = find.byType(NexioMorphTransition);
    final page = find.byType(CourseGroupDetail);
    final motion = t.widget<NexioMorphTransition>(reveal);
    expect(motion.anchor, source);
    expect(motion.animation.value, inExclusiveRange(0, 1));
    expect(t.getRect(page).width, inExclusiveRange(source.width, 360));
    expect(card.hitTestable(), findsNothing);
    await t.pumpAndSettle();
    expect(t.getRect(page), const Rect.fromLTWH(0, 0, 360, 530));
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(milliseconds: 85));
    expect(
      t.widget<NexioMorphTransition>(reveal).animation.status,
      AnimationStatus.reverse,
    );
    expect(t.getRect(page).width, lessThan(360));
    await t.pumpAndSettle();
    expect(page, findsNothing);
    expect(t.getRect(card), source);
    await close(t);
  });

  testWidgets('a second card can open while the first is returning', (t) async {
    setup(t, const Size(360, 840));
    final m = fixture();
    addTearDown(m.dispose);
    await show(t, m, const CourseManager());
    await tap(t, find.text('早读'));
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(milliseconds: 140));
    await t.tap(find.text('同节课'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 70));
    final anchors = t
        .widgetList<NexioMorphTransition>(find.byType(NexioMorphTransition))
        .map((w) => w.anchor);
    expect(anchors.toSet(), hasLength(2));
    await t.pumpAndSettle();
    expect(
      t.widget<CourseGroupDetail>(find.byType(CourseGroupDetail)).group.name,
      '同节课',
    );
    await close(t);
  });

  testWidgets(
    'reduced motion changes from a card to the full page immediately',
    (t) async {
      setup(t, const Size(360, 840));
      final m = fixture();
      addTearDown(m.dispose);
      t.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        t.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await show(t, m, const CourseManager());
      await t.tap(find.text('早读'));
      await t.pump();
      await t.pump();
      expect(
        t.getRect(find.byType(CourseGroupDetail)),
        const Rect.fromLTWH(0, 0, 360, 840),
      );
      expect(find.byType(CourseGroupCard), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(CourseGroupDetail), findsNothing);
      await close(t);
    },
  );

  testWidgets('a pending sort cannot open the manager over a new route', (
    t,
  ) async {
    setup(t, const Size(390, 844));
    final device = _DelayedSort();
    final model = fixture(device: device);
    addTearDown(model.dispose);
    await show(t, model, const SizedBox(key: ValueKey('home')));
    final context = t.element(find.byKey(const ValueKey('home')));
    final opening = CourseManager.open(context);
    context.push(const Text('other page'));
    await t.pumpAndSettle();
    device.requests.single.complete([2, 1, 0]);
    await opening;
    await t.pumpAndSettle();
    expect(find.text('other page'), findsOneWidget);
    expect(find.byType(CourseManager), findsNothing);
    await close(t);
  });

  for (final drag in [false, true]) {
    testWidgets(
      'a delayed sort preserves the pressed course and respects drag=$drag',
      (t) async {
        setup(t, const Size(360, 840));
        final device = _DelayedSort();
        final model = fixture(device: device);
        addTearDown(model.dispose);
        await show(t, model, const CourseManager());
        final card = find.widgetWithText(CourseGroupCard, '早读');
        final before = t.getRect(card);
        final touch = await t.startGesture(before.center);
        await t.pump(const Duration(milliseconds: 32));
        device.requests.single.complete([2, 1, 0]);
        await t.pump();
        await t.pump(const Duration(milliseconds: 48));
        expect(t.getRect(card).center, isNot(before.center));
        if (drag) await touch.moveBy(const Offset(0, -56));
        await touch.up();
        await t.pumpAndSettle();
        final detail = find.byType(CourseGroupDetail);
        if (drag) {
          expect(detail, findsNothing);
        } else {
          expect(detail, findsOneWidget);
          expect(t.widget<CourseGroupDetail>(detail).group.name, '早读');
        }
        await close(t);
      },
    );
  }

  testWidgets('grid uses the shared page inset once below the title', (
    t,
  ) async {
    setup(t, const Size(360, 780));
    final m = fixture();
    addTearDown(m.dispose);
    await show(t, m, const CourseManager());
    final bar = t.getBottomLeft(find.byType(AppBar)).dy;
    final first = t.getTopLeft(find.byType(CourseGroupCard).first).dy;
    expect(first - bar, 12);
  });

  testWidgets(
    'the custom end time stays readable as the two-column grid narrows',
    (t) async {
      setup(t, const Size(360, 840));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const CourseManager(), scale: 1.35);
      final first = find.byType(CourseGroupCard).first;
      final time = find.textContaining('07:25');
      expect(t.getSize(first).width, 158);
      expect(t.renderObject<RenderParagraph>(time).didExceedMaxLines, isFalse);
      t.view.physicalSize = const Size(320, 840);
      await t.pumpAndSettle();
      expect(t.getSize(first).width, 288);
      expect(t.renderObject<RenderParagraph>(time).didExceedMaxLines, isFalse);
    },
  );

  testWidgets('wide phones keep two columns before tablet layout', (t) async {
    setup(t, const Size(430, 932));
    final m = fixture();
    addTearDown(m.dispose);
    await show(t, m, const CourseManager());
    final first = find.byType(CourseGroupCard).first;
    expect(t.getSize(first).width, 193);
    t.view.physicalSize = const Size(600, 900);
    await t.pumpAndSettle();
    expect(t.getSize(first).width, 131);
  });

  testWidgets('only the latest name order applies and edits reuse it', (
    t,
  ) async {
    setup(t, const Size(800, 1024));
    final device = _DelayedSort();
    final model = fixture(device: device);
    addTearDown(model.dispose);
    await show(t, model, const CourseManager());
    model.schedule.saveGroup(name: '历史', color: palette.first);
    model.changed();
    await t.pump();
    expect(device.requests, hasLength(2));
    device.requests[1].complete([2, 1, 3, 0]);
    await t.pumpAndSettle();
    device.requests[0].complete([0, 1, 2]);
    await t.pumpAndSettle();
    model.schedule.saveGroup(original: '历史', name: '历史', color: palette.last);
    model.changed();
    await t.pumpAndSettle();
    expect(device.requests, hasLength(2));
    expect(
      t
          .widgetList<CourseGroupCard>(find.byType(CourseGroupCard))
          .map((c) => c.group.name),
      ['历史', '同节课', '多元微积分与线性代数基础', '早读'],
    );
    await close(t);
  });

  testWidgets('adding and removing commit before the grid animation finishes', (
    t,
  ) async {
    setup(t, const Size(360, 840));
    final m = fixture();
    addTearDown(m.dispose);
    await show(t, m, const CourseManager());
    final s = m.schedule;
    final card = find.widgetWithText(CourseGroupCard, '声乐');
    final fade = find
        .ancestor(of: card, matching: find.byType(FadeTransition))
        .first;
    s.saveGroup(name: '声乐', color: palette.first);
    m.changed();
    await t.pump();
    await t.pump(const Duration(milliseconds: 110));
    expect(s.containsCourse('声乐'), isTrue);
    expect(
      t.widget<FadeTransition>(fade).opacity.value,
      inExclusiveRange(0, 1),
    );
    await t.pumpAndSettle();
    final fullSize = t.getRect(card).width;
    s.removeRecords({s.drafts.single.id});
    m.changed();
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    expect(s.containsCourse('声乐'), isFalse);
    expect(t.getRect(card).width, inExclusiveRange(fullSize * .79, fullSize));
    expect(
      t.widget<FadeTransition>(fade).opacity.value,
      inExclusiveRange(0, 1),
    );
    expect(card.hitTestable(), findsNothing);
    await t.pumpAndSettle();
    expect(card, findsNothing);
    await close(t);
  });

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets(
      'schedule badges leave a readable title at 320 dp and $scale text',
      (t) async {
        setup(t, const Size(320, 810));
        final m = fixture(language: 4);
        addTearDown(m.dispose);
        final course = m.schedule.courses.first;
        for (var i = 0; i < 13; i++) {
          m.schedule.courses.add(course.copy(id: 'lesson$i'));
        }
        await show(t, m, const CourseManager(), scale: scale);
        final text = find.text(course.name);
        expect(t.getSize(text).width, greaterThan(26));
        expect(t.takeException(), isNull);
        await close(t);
      },
    );
  }

  testWidgets(
    'name only, cancel, add the first lesson, reuse a subject and delete one slot',
    (t) async {
      setup(t, const Size(360, 900));
      final m = fixture()..schedule.courses.clear();
      addTearDown(m.dispose);
      await show(t, m, const CourseManager());
      await tap(t, find.text('新建课程'));
      await t.enterText(find.byType(TextField), '物理');
      await t.pumpAndSettle();
      await tap(t, find.text('确定'));
      final draft = m.schedule.drafts.single;
      expect(find.text('点击设置时间'), findsOneWidget);
      await tap(t, find.text('物理'));
      await tap(t, find.text('上课时间'));
      expect(find.byType(EntryEditor), findsOneWidget);
      await tap(t, find.byTooltip('取消'));
      expect(m.schedule.drafts.single, draft);
      await tap(t, find.byTooltip('添加课程'));
      Finder inSheet(Finder target) =>
          find.descendant(of: find.byType(EntryEditor), matching: target);
      expect(inSheet(find.text('课程名称')), findsNothing);
      expect(inSheet(find.text('课程颜色')), findsNothing);
      expect(inSheet(find.byType(TextField)), findsNWidgets(3));
      Finder choice(String group, String text) => find.descendant(
        of: find.byKey(ValueKey('course-$group')),
        matching: find.text(text),
      );
      final daysGrid = find.byKey(const ValueKey('course-days'));
      final weekGrid = find.byKey(const ValueKey('course-weeks'));
      expect(t.widget<NexioRangeGrid>(daysGrid).selection, isEmpty);
      await t.tap(choice('weeks', '3'), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(t.widget<NexioRangeGrid>(weekGrid).selection, isEmpty);
      await tap(t, choice('days', '一'));
      await tap(t, find.text('上课节次'));
      await tap(t, find.text('确定'));
      await tap(t, choice('weeks', '3'));
      await tap(t, find.byTooltip('保存'));
      expect(m.schedule.drafts, isEmpty);
      expect(m.schedule.courses.single.id, draft.id);
      expect(m.schedule.courses.single.weeks, {3});
      await tap(t, find.byTooltip('添加课程'));
      expect(t.widget<NexioRangeGrid>(daysGrid).selection, isEmpty);
      await tap(t, choice('days', '三'));
      await tap(t, choice('weeks', '3'));
      await tap(t, find.byTooltip('保存'));
      final courses = m.schedule.courses;
      expect(courses.map((c) => c.day), [1, 3]);
      expect(courses.last.id, isNot(draft.id));
      expect(courses.every((c) => c.weeks.single == 3), isTrue);
      await tap(t, find.byTooltip('添加课程'));
      await tap(t, choice('days', '三'));
      await tap(t, choice('weeks', '4'));
      await tap(t, find.byTooltip('保存'));
      expect(m.schedule.courses, hasLength(3));
      await tap(t, find.text('删除').first);
      await tap(
        t,
        find.descendant(
          of: find.byType(SheetActions),
          matching: find.text('删除'),
        ),
      );
      expect(m.schedule.courses, hasLength(2));
      expect(m.schedule.courses.any((c) => c.id == draft.id), isFalse);
      await tap(t, find.byTooltip('返回'));
      expect(find.text('2 节'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'custom color preview commits on confirm, keeps twelve slots and supports cancellation',
    (t) async {
      setup(t, const Size(360, 800));
      final m = fixture();
      addTearDown(m.dispose);
      int color = palette.first;
      await show(
        t,
        m,
        Scaffold(
          body: StatefulBuilder(
            builder: (c, set) => CoursePalette(
              color,
              onChanged: (value) => set(() => color = value),
            ),
          ),
        ),
      );
      final slots = find.descendant(
        of: find.byType(CoursePalette),
        matching: find.byType(NexioPress),
      );
      expect(slots, findsNWidgets(12));
      Future<void> pick() async {
        await tap(t, slots.last);
        final area = t.getRect(find.byType(NexioColorPalette));
        await t.tapAt(area.topLeft + Offset(area.width / 2, 128));
        await t.pump();
        await t.tapAt(area.bottomCenter - const Offset(0, 13));
        await t.pump();
      }

      await pick();
      expect(color, palette.first);
      await tap(t, find.text('取消'));
      expect(color, palette.first);
      await pick();
      await tap(t, find.text('确定'));
      expect(color, 0x8000d9d9);
      expect(slots, findsNWidgets(12));
      await tap(t, slots.last);
      expect(
        t.widget<NexioColorPalette>(find.byType(NexioColorPalette)).color,
        Color(color),
      );
      await tap(t, find.text('取消'));
      await close(t);
    },
  );

  testWidgets(
    'long press renames only the selected subject, duplicates blocked, group deletion confirmed',
    (t) async {
      setup(t, const Size(360, 800));
      final m = fixture();
      addTearDown(m.dispose);
      final s = m.schedule;
      s.courses.add(Course(name: '早读', day: 3, weeks: [1]));
      await show(t, m, const CourseManager());
      await t.longPress(find.text('早读'));
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('编辑'));
      await t.enterText(find.byType(TextField), '同节课');
      await t.pumpAndSettle();
      expect(find.text('已存在同名课程'), findsOneWidget);
      await t.enterText(find.byType(TextField), '听力');
      await t.pumpAndSettle();
      await tap(t, find.text('确定'));
      expect(s.courses.where((c) => c.name == '听力'), hasLength(2));
      await t.longPress(find.text('听力'));
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('删除'));
      await tap(
        t,
        find.descendant(
          of: find.byType(SheetActions),
          matching: find.text('删除'),
        ),
      );
      expect(s.courseCount, 2);
      expect(s.containsCourse('听力'), isFalse);
      await close(t);
    },
  );

  testWidgets(
    'fold, rotate, preserve selected subject, search teacher and agenda',
    (t) async {
      setup(t, const Size(390, 844));
      final m = fixture();
      addTearDown(m.dispose);
      await show(t, m, const CourseManager());
      await tap(t, find.text('早读'));
      for (final size in const [
        Size(1140, 780),
        Size(724, 540),
        Size(320, 650),
      ]) {
        t.view.physicalSize = size;
        final fold = size.width == 724;
        await show(
          t,
          m,
          const CourseManager(),
          scale: 1.3,
          features: [
            if (fold)
              const DisplayFeature(
                bounds: Rect.fromLTWH(352, 0, 20, 540),
                type: DisplayFeatureType.hinge,
                state: DisplayFeatureState.postureFlat,
              ),
          ],
        );
        await t.pumpAndSettle();
        expect(
          t
              .widget<CourseGroupDetail>(find.byType(CourseGroupDetail))
              .group
              .name,
          '早读',
        );
        if (fold) {
          expect(find.byType(NexioMorphTransition), findsNothing);
          expect(t.getTopLeft(find.byType(CourseGroupDetail)).dx, 372);
          expect(
            t.getTopRight(find.byType(CourseGroupCard).first).dx,
            lessThan(352),
          );
        }
      }
      await tap(t, find.byTooltip('返回'));
      await tap(t, find.byTooltip('搜索课程'));
      await t.enterText(find.byType(TextField), 'example');
      await t.pumpAndSettle();
      expect(find.byType(CourseGroupCard), findsOneWidget);
      await t.enterText(find.byType(TextField), '考试');
      await t.pumpAndSettle();
      expect(find.byType(CourseGroupCard), findsNothing);
      expect(find.text('期中考试'), findsOneWidget);
      await close(t);
    },
  );
}
