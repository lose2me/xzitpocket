import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/course_label.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/schedule_card.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final day = monday.date;
  final lesson = Course(
    id: 'lab',
    name: '化学实验',
    day: 1,
    first: 1,
    last: 2,
    weeks: [1],
    color: 0xff00bcd4,
  );
  final original = Schedule(start: day, courses: [lesson]);
  final event = original.on(day).single;

  testWidgets('frosted chrome keeps the wallpaper lens on course cards', (
    t,
  ) async {
    final m = fixture();
    addTearDown(m.dispose);
    m.prefs['material'] = GlassMaterial.frost.index;
    const style = {'wallpaper': 'wallpaper-ab.img', 'wallLuma': .9};
    await show(
      t,
      m,
      Builder(
        builder: (context) => ScheduleCardPaint.expanded(
          context,
          event,
          style,
        ).wrap(style, 10, const SizedBox.square(dimension: 100)),
      ),
    );
    expect(
      t.widget<SoftGlass>(find.byType(SoftGlass)).material,
      GlassMaterial.soft,
    );
    expect(m.prefs['material'], GlassMaterial.frost.index);
    await close(t);
  });

  testWidgets('solid course cards keep the page backing even over wallpaper', (
    t,
  ) async {
    final m = fixture();
    addTearDown(m.dispose);
    m.prefs['material'] = GlassMaterial.solid.index;
    await show(
      t,
      m,
      Builder(
        builder: (context) {
          for (final dark in [false, true]) {
            final style = {
              'wallpaper': 'wallpaper-ab.img',
              'wallLuma': dark ? .1 : .9,
              'opacity': .84,
            };
            final expected = Color.alphaBlend(
              Color(lesson.color).withValues(alpha: .12),
              dark ? Colors.black : const Color(0xfff7f7f7),
            );
            for (final paint in [
              ScheduleCardPaint(context, event, style, wallpaper: true),
              ScheduleCardPaint.expanded(context, event, style),
            ]) {
              expect(paint.surface, expected);
              expect(paint.glass, isFalse);
            }
          }
          return const SizedBox.shrink();
        },
      ),
    );
    await close(t);
  });

  testWidgets('contrast changes only affect the visible card palette', (
    t,
  ) async {
    final m = fixture();
    addTearDown(m.dispose);
    final dispatcher = t.platformDispatcher;
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    final faded = original.on(day.addDays(7), preview: true).single;
    final cards = <ScheduleCardPaint>[];
    await show(
      t,
      m,
      Builder(
        builder: (context) {
          cards.clear();
          for (final dark in [false, true]) {
            final style = {
              'wallpaper': 'background.img',
              'wallLuma': dark ? .1 : .9,
              'cardInk': dark ? 0xff121212 : 0xffeeeeee,
            };
            for (final item in [event, faded]) {
              cards.add(
                ScheduleCardPaint(context, item, style, wallpaper: true),
              );
              cards.add(ScheduleCardPaint.expanded(context, item, style));
            }
          }
          return const SizedBox.shrink();
        },
      ),
    );
    expect(cards.first.ink, const Color(0xffeeeeee));
    expect(cards.first.glass, isTrue);
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      highContrast: true,
    );
    await t.pump();
    for (final card in cards) {
      final ink = card.ink.computeLuminance() + .05;
      final surface = card.surface.computeLuminance() + .05;
      expect(card.ink.a, 1);
      expect(card.surface.a, 1);
      expect(
        ink > surface ? ink / surface : surface / ink,
        greaterThanOrEqualTo(4.5),
      );
      expect(card.tint, Color(lesson.color));
    }
    dispatcher.clearAccessibilityFeaturesTestValue();
    await t.pump();
    expect(cards.first.ink, const Color(0xffeeeeee));
    expect(cards.first.glass, isTrue);
    await close(t);
  });

  Widget card(
    Occurrence item, {
    bool active = false,
    Json style = const {},
    double width = 42,
  }) => SizedBox(
    width: width,
    height: 104,
    child: ScheduleCard(
      block: Block.single(item, 0, 104),
      style: style,
      wallpaper: false,
      active: active,
    ),
  );

  for (final width in [31.0, 37.0, 43.0, 140.0]) {
    testWidgets(
      'two visible subject characters in a ${width}px column at 200% text',
      (t) async {
        setup(t, const Size(360, 780));
        final m = fixture();
        addTearDown(m.dispose);
        final item = Occurrence(
          title: '大学物理',
          room: 'B202',
          teacher: '王老师',
          span: const Span(480, 580),
          week: 1,
          date: day,
          course: lesson,
        );
        await show(t, m, Scaffold(body: card(item, width: width)), scale: 2);
        final text = t.renderObject<RenderParagraph>(find.text(item.title));
        final first = text.getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 1),
        );
        expect(first, isNotEmpty);
        expect(first.single.toRect().width, greaterThan(9));
        expect(text.didExceedMaxLines, isFalse);
        if (width == 140) {
          expect(text.textScaler.scale(12.7), 25.4);
        }
        if (width == 43) {
          final code = t.renderObject<RenderParagraph>(find.text('@B202'));
          expect(code.didExceedMaxLines, isFalse);
        }
        await close(t);
      },
    );
  }

  testWidgets(
    'a compact classroom number stays on one line without dropping its last digit',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      final item = Occurrence(
        title: '英语口语',
        room: 'B202',
        teacher: '王老师',
        span: const Span(275, 375),
        week: 1,
        date: day,
        course: lesson,
      );
      await show(t, m, Scaffold(body: card(item, width: 43)));
      final code = t.renderObject<RenderParagraph>(find.text('@B202'));
      expect(code.didExceedMaxLines, isFalse);
      expect(
        code.getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 5),
        ),
        hasLength(1),
      );
      await close(t);
    },
  );

  testWidgets(
    'expanded courses stay centered above the add control and restore the source',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      m.schedule.courses
        ..clear()
        ..add(lesson);
      await show(t, m, const Home());
      final tile = find.byWidgetPredicate(
        (w) => w is ScheduleCard && w.block.first.title == lesson.name,
      );
      final initial = t.getRect(tile);
      final backdrop = find.byType(SnapshotWidget).first;
      bool mirrored() =>
          t.widget<SnapshotWidget>(backdrop).controller.allowSnapshotting;
      await t.tap(tile);
      await t.pump();
      await t.pump(const Duration(milliseconds: 40));
      expect(mirrored(), isFalse);
      await t.pump(const Duration(milliseconds: 90));
      expect(mirrored(), isTrue);
      await t.pumpAndSettle();
      expect(mirrored(), isTrue);
      final editor = find.byType(NexioMorphTransition);
      expect(t.getCenter(editor.first).dy, closeTo(780 / 2 - 30, .01));
      final add = find.byTooltip('添加');
      final lens = find.ancestor(of: add, matching: find.byType(SoftGlass));
      expect(t.widget<SoftGlass>(lens).control, GlassControl.button);
      expect(t.getCenter(add), const Offset(180, 696));
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(mirrored(), isTrue);
      await t.pump(const Duration(milliseconds: 140));
      expect(mirrored(), isFalse);
      final fade = find.descendant(
        of: tile,
        matching: find.byType(FadeTransition),
      );
      await t.pump();
      expect(editor, findsNothing);
      expect(fade, findsNothing);
      expect(tile.hitTestable(), findsOneWidget);
      await t.pumpAndSettle();
      expect(mirrored(), isFalse);
      expect(t.getRect(tile), initial);
      await close(t);
    },
  );

  AppModel overlappingExam() {
    final m = fixture();
    final speaking = lesson.copy(name: '英语口语', custom: const Span(275, 375));
    m.schedule.courses
      ..clear()
      ..add(speaking);
    m.library.agenda
      ..clear()
      ..add(
        Agenda(
          title: '高等数学',
          date: day,
          span: const Span(295, 405),
          seat: '15',
          color: 0xffff6248,
          room: 'A101',
        ),
      );
    return m;
  }

  Finder tile(String title) => find.byWidgetPredicate(
    (w) => w is ScheduleCard && w.block.first.title == title,
  );

  testWidgets('a partially covered exam keeps its seat at 135% in landscape', (
    t,
  ) async {
    setup(t, const Size(780, 360));
    final m = overlappingExam();
    addTearDown(m.dispose);
    await show(t, m, const Home(), scale: 1.35);
    final exam = tile('高等数学');
    final exposed = t.getBottomLeft(tile('英语口语')).dy;
    final finish = find.descendant(of: exam, matching: find.text('06:45'));
    final seat = find.descendant(of: exam, matching: find.text('座位 15'));
    expect(seat, findsOneWidget);
    expect(t.getTopLeft(seat).dy, greaterThanOrEqualTo(exposed));
    expect(t.getBottomLeft(seat).dy, lessThan(t.getTopLeft(finish).dy));
    await close(t);
  });

  testWidgets(
    'overlap preserves the exam seat and finish time below the earlier course',
    (t) async {
      setup(t, const Size(360, 780));
      final m = overlappingExam();
      addTearDown(m.dispose);
      await show(t, m, const Home());
      final exam = tile('高等数学');
      final exposed = t.getBottomLeft(tile('英语口语')).dy;
      final label = find.descendant(
        of: exam,
        matching: find.byType(CourseLabel),
      );
      expect(t.getRect(label), t.getRect(exam));
      final finish = find.descendant(of: exam, matching: find.text('06:45'));
      expect(t.getTopLeft(finish).dy, greaterThan(exposed));
      final seat = find.descendant(of: exam, matching: find.text('座位 15'));
      expect(t.getCenter(seat).dy, greaterThan(exposed + 4));
      expect(t.getBottomLeft(seat).dy, lessThan(t.getTopLeft(finish).dy));
      await t.tap(finish);
      await t.pumpAndSettle();
      expect(find.text('2门重叠课程'), findsOneWidget);
      Finder spread(Finder content) => find.descendant(
        of: find.byType(NexioMorphTransition),
        matching: content,
      );
      final spreadSeat = spread(find.text('座位 15'));
      expect(spreadSeat, findsOneWidget);
      expect(
        t.getTopLeft(spreadSeat).dy,
        greaterThan(t.getBottomLeft(spread(find.text('@A101'))).dy),
      );
      expect(
        t.getBottomLeft(spreadSeat).dy,
        lessThan(t.getTopLeft(spread(find.text('06:45'))).dy),
      );
      expect(spread(find.text('05:00')), findsNothing);
      expect(spread(find.text('06:00')), findsNothing);
      for (final tint in [const Color(0xffff6248), Color(lesson.color)]) {
        final surface = Color.alphaBlend(
          tint.withValues(alpha: .12),
          const Color(0xfff7f7f7),
        );
        expect(
          spread(
            find.byWidgetPredicate(
              (w) => w is ColoredBox && w.color == surface,
            ),
          ),
          findsOneWidget,
        );
      }
      await t.tap(find.byTooltip('更多').last);
      await t.pump();
      final turn = find.descendant(
        of: find.byTooltip('添加'),
        matching: find.byType(RotationTransition),
      );
      double angle() => t.widget<RotationTransition>(turn).turns.value;
      expect(angle(), 0);
      await t.pump(const Duration(milliseconds: 100));
      expect(angle(), inExclusiveRange(0, .25));
      await t.pumpAndSettle();
      expect(angle(), .25);
      final back = find.byTooltip('返回');
      expect(t.getCenter(find.byTooltip('添加')).dx - t.getCenter(back).dx, 68);
      final button = find.ancestor(of: back, matching: find.byType(SoftGlass));
      expect(t.widget<SoftGlass>(button).control, GlassControl.button);
      expect(find.text('编辑'), findsNWidgets(2));
      final examInfo = find.text('04:55 - 06:45｜A101｜座位 15');
      expect(examInfo, findsOneWidget);
      expect(
        t.getCenter(examInfo).dy,
        greaterThan(t.getCenter(find.text('04:35 - 06:15')).dy),
      );
      for (final id in ['lab', m.library.agenda.single.id]) {
        final outline = t.widget<DecoratedBox>(
          find.byKey(ValueKey('conflict-$id')),
        );
        final shape =
            (outline.decoration as ShapeDecoration).shape
                as RoundedSuperellipseBorder;
        expect(shape.side.color, const Color(0xfff44336));
        expect(shape.side.width, 2);
      }
      await close(t);
    },
  );

  for (final language in [0, 4]) {
    testWidgets(
      'a custom lesson crossing midnight names the next day in language $language',
      (t) async {
        setup(t, const Size(360, 780));
        final m = fixture(language: language);
        addTearDown(m.dispose);
        final late = lesson.copy(custom: const Span(1380, 1470));
        final event = Schedule(start: day, courses: [late]).on(day).single;
        await show(t, m, Scaffold(body: card(event)));
        expect(find.text('23:00'), findsOneWidget);
        expect(
          find.text(language == 0 ? '次日00:30' : 'Next day 00:30'),
          findsOneWidget,
        );
        await close(t);
      },
    );
  }

  testWidgets(
    'a makeup lesson spends its spare line on the end of the room number (#5 #15)',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      final item = Occurrence(
        title: '大学英语必修',
        room: '教三-204',
        teacher: '李老师',
        span: const Span(480, 580),
        week: 1,
        date: day,
        course: lesson,
        adjusted: true,
      );
      await show(t, m, Scaffold(body: card(item, width: 66)));
      final room = t.renderObject<RenderParagraph>(find.text('@教三-204'));
      expect(room.maxLines, 2);
      expect(room.didExceedMaxLines, isFalse);
      expect(
        t.getBottomLeft(find.text('调')).dy,
        lessThanOrEqualTo(t.getTopLeft(find.text('大学英语必修')).dy),
      );
      expect(
        t.getBottomLeft(find.text('@教三-204')).dy,
        lessThan(t.getTopLeft(find.text('李老师')).dy),
      );
      await close(t);
    },
  );
  for (final dark in [false, true]) {
    testWidgets(
      'holiday and replacement badges stay with the affected lesson, dark=$dark',
      (t) async {
        setup(t, const Size(320, 680));
        final m = fixture(dark: dark);
        addTearDown(m.dispose);
        final replacement = day.addDays(3);
        final visit = Agenda(
          title: '读书会',
          date: replacement,
          span: const Span(610, 680),
        );
        final s = Schedule(
          start: day,
          courses: [lesson],
          holidays: [
            Holiday(day, day, '休息'),
            Holiday(replacement, replacement, '调休', follow: day),
          ],
        );
        final cancelled = s.on(day, preview: true).single;
        final [adjusted, normal] = s.on(replacement, agenda: [visit]);
        expect(normal.adjusted, isFalse);
        expect(adjusted.adjusted, isTrue);
        await show(
          t,
          m,
          Scaffold(
            body: Row(
              children: [
                card(cancelled, style: const {'solidText': true}),
                card(adjusted),
                card(normal),
                card(event),
              ],
            ),
          ),
          scale: 1.35,
        );
        final labels = t
            .widgetList<CourseLabel>(find.byType(CourseLabel))
            .toList();
        expect(
          labels[0].foreground,
          const Color(0xff9e9e9e).withValues(alpha: dark ? .28 : .45),
        );
        expect(labels[1].foreground, Color(lesson.color));
        expect(labels.last.foreground, Color(lesson.color));
        for (final (i, mark) in ['假', '调'].indexed) {
          final label = find.byType(CourseLabel).at(i);
          final badge = find.text(mark);
          expect(badge, findsOneWidget);
          final name = find.descendant(
            of: label,
            matching: find.text(lesson.name),
          );
          expect(t.getRect(label).contains(t.getCenter(badge)), isTrue);
          expect(
            t.getBottomRight(badge).dy,
            lessThanOrEqualTo(t.getTopLeft(name).dy),
          );
        }
        await close(t);
      },
    );
  }

  testWidgets(
    'the live outline fades outside the card, with no flash at first paint',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      final active = ValueNotifier(true);
      addTearDown(active.dispose);
      await show(
        t,
        m,
        Scaffold(
          body: ValueListenableBuilder(
            valueListenable: active,
            builder: (_, value, child) => card(event, active: value),
          ),
        ),
      );
      final outline = find.byKey(const ValueKey('live-lab'));
      BorderSide stroke() {
        final deco =
            t.widget<DecoratedBox>(outline).decoration as ShapeDecoration;
        return (deco.shape as RoundedSuperellipseBorder).side;
      }

      expect(stroke().strokeOutset, 2);
      expect(stroke().color.a, 1);
      active.value = false;
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(stroke().color.a, inExclusiveRange(0, 1));
      await t.pump(const Duration(milliseconds: 100));
      expect(outline, findsNothing);
      active.value = true;
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(stroke().color.a, inExclusiveRange(0, 1));
      await t.pump(const Duration(milliseconds: 60));
      expect(stroke().color.a, 1);
      await close(t);
    },
  );
}
