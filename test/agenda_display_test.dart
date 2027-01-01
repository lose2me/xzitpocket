import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/day.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/ui/agenda_marks.dart';
import 'package:xzitpocket/ui/day_pager.dart';
import 'package:xzitpocket/ui/schedule_card.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/timeline_axis.dart';
import 'package:xzitpocket/ui/today.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  final day = monday.date;
  testWidgets('exam labels stay legible over pale tickets in high contrast', (
    t,
  ) async {
    final m = fixture();
    addTearDown(m.dispose);
    final dispatcher = t.platformDispatcher;
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    await show(t, m, const Center(child: ExamTicket(tint: Color(0xffffde50))));
    TextStyle label() => t.widget<Text>(find.text('考试')).style!;
    expect(label().foreground?.blendMode, BlendMode.dstOut);
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      highContrast: true,
    );
    await t.pump();
    expect(label().foreground, isNull);
    expect(label().color, Colors.black);
    await close(t);
  });
  const green = 0xff00b180;
  final reading = Agenda(
    title: '读书会',
    date: day,
    span: const Span(600, 660),
    room: '图书馆',
    note: '带笔记本',
    color: green,
  );
  final math = Agenda(
    title: '高等数学',
    date: day,
    span: const Span(670, 770),
    room: 'A101',
    seat: '15',
    color: 0xffff6248,
    reminder: 15,
  );
  final physics = Agenda(
    title: '大学物理',
    date: day,
    span: const Span(960, 1060),
    room: 'B101',
    seat: '',
  );
  AppModel data() {
    final m = fixture();
    m.schedule.courses.removeRange(1, m.schedule.courses.length);
    m.library.agenda
      ..clear()
      ..addAll([reading, math, physics]);
    m.style['teacher'] = false;
    addTearDown(m.dispose);
    return m;
  }

  test(
    'only classes count as lessons, and the assistant includes exams without seat numbers',
    () {
      final m = data();
      DayPlan plan(int minutes) => DayPlan(
        timetable: m.schedule.day(day),
        now: day.at(minutes),
        today: m.entries(day),
        yesterday: [],
      );
      final p = plan(605);
      expect(p.active.single.agenda, reading);
      expect(p.exams, 2);
      expect(p.lessons.events, hasLength(1));
      expect(p.assistant.single.agenda, math);
      expect(plan(1030).assistant.single.agenda, physics);
      expect(plan(1060).assistant, isEmpty);
    },
  );

  testWidgets('a replacement finger does not jump across hours mid-pinch', (
    t,
  ) async {
    setup(t, const Size(390, 844));
    final m = data()..style['dayTimeline'] = true;
    await show(t, m, TodayBody(date: day, now: day.at(700)));
    final axis = find.byType(TimelineAxis);
    final center = t.getCenter(find.byKey(const ValueKey('day-timeline')));
    double scale() => t.widget<TimelineAxis>(axis).hour;
    double at(double y) => (y - t.getTopLeft(axis).dy) / scale();
    final left = await t.startGesture(center - const Offset(50, 0));
    final right = await t.startGesture(center + const Offset(50, 0));
    await t.pump();
    await right.moveBy(const Offset(30, 0));
    await t.pump();
    final before = scale();
    expect(before, closeTo(93.6, .01));
    final third = await t.startGesture(center + const Offset(150, 60));
    await right.cancel();
    await t.pump();
    final focus = center.dy + 30;
    final expected = at(focus);
    await third.moveBy(const Offset(1, 0));
    await t.pump();
    expect(scale(), inExclusiveRange(before, before + 1));
    expect(at(focus), closeTo(expected, .01));
    await third.up();
    await left.up();
    await t.pumpAndSettle();
    expect(m.style['dayHourHeight'], scale());
    await close(t);
  });

  testWidgets('a two-finger pan does not save a zoom preference', (t) async {
    setup(t, const Size(390, 844));
    final m = data()..style['dayTimeline'] = true;
    await show(t, m, TodayBody(date: day, now: day.at(700)));
    final view = find.byKey(const ValueKey('day-timeline'));
    final scroll = t.widget<SingleChildScrollView>(view).controller!;
    final before = scroll.offset;
    final center = t.getCenter(view);
    final a = await t.startGesture(center - const Offset(75, 0));
    final b = await t.startGesture(center + const Offset(75, 0));
    await t.pump();
    await a.moveBy(const Offset(0, -36));
    await b.moveBy(const Offset(0, -36));
    await t.pump();
    await b.up();
    await a.up();
    await t.pumpAndSettle();
    expect(scroll.offset, closeTo(before + 36, .01));
    expect(m.style.containsKey('dayHourHeight'), isFalse);
    await close(t);
  });

  for (final size in const [Size(390, 844), Size(800, 1000)]) {
    testWidgets(
      'a late pinch keeps the focal time during zoom, release and re-entry at $size',
      (t) async {
        setup(t, size);
        final m = data()..style['dayTimeline'] = true;
        final position = DayPosition();
        Widget page() =>
            TodayBody(date: day, now: day.at(700), position: position);
        await show(t, m, page());
        final view = find.byKey(const ValueKey('day-timeline'));
        final axis = find.byType(TimelineAxis);
        final scroll = t.widget<SingleChildScrollView>(view).controller!;
        scroll.jumpTo(scroll.position.maxScrollExtent);
        await t.pump();
        final focus = t.getRect(axis).bottomCenter - const Offset(0, 72);
        double hour() =>
            (focus.dy - t.getTopLeft(axis).dy) /
            t.widget<TimelineAxis>(axis).hour;
        expect(hour(), closeTo(23, .01));

        Future<void> pinch(double from, double to, double height) async {
          final a = await t.startGesture(focus - Offset(from, 0));
          final b = await t.startGesture(focus + Offset(from, 0));
          await t.pump();
          // Both pointer updates can arrive before the next layout.
          await a.moveTo(focus - Offset(to, 0));
          await b.moveTo(focus + Offset(to, 0));
          await t.pump();
          expect(t.widget<TimelineAxis>(axis).hour, closeTo(height, .01));
          expect(hour(), closeTo(23, .01));
          await t.pump(const Duration(milliseconds: 32));
          expect(hour(), closeTo(23, .01));
          await b.up();
          await a.up();
          await t.pumpAndSettle();
          expect(hour(), closeTo(23, .01));
        }

        await pinch(50, 80, 115.2);
        await close(t);
        await show(t, m, page());
        expect(hour(), closeTo(23, .01));
        await pinch(80, 50, 72);
        await close(t);
      },
    );
  }

  testWidgets(
    'the briefing has its final height before the first timeline scroll',
    (t) async {
      setup(t, const Size(390, 844));
      final m = data()..style['dayTimeline'] = true;
      await show(t, m, TodayBody(date: day, now: day.at(700)));
      final title = find.byKey(const ValueKey('briefing-title'));
      final timeline = find.byKey(const ValueKey('day-timeline'));
      final scroll = t.widget<SingleChildScrollView>(timeline).controller!;
      final first = t.widget<ScheduleCard>(find.byType(ScheduleCard).first);
      final origin = scroll.offset;
      final y = t.getTopLeft(timeline).dy;
      expect(title, findsOneWidget);
      await t.pump(const Duration(milliseconds: 100));
      expect(scroll.offset, origin);
      scroll.jumpTo(origin + 80);
      await t.pump(const Duration(milliseconds: 200));
      expect(t.getTopLeft(timeline).dy, closeTo(y, .01));
      expect(scroll.offset, origin + 80);
      expect(t.widget(find.byType(ScheduleCard).first), same(first));
      await close(t);
    },
  );

  testWidgets(
    'reduced motion shows the exam end in the briefing on the first frame',
    (t) async {
      setup(t, const Size(390, 844));
      final m = data()..style['dayTimeline'] = true;
      await show(
        t,
        m,
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: TodayBody(date: day, now: day.at(700)),
        ),
      );
      expect(find.textContaining('《高等数学》12:50 结束'), findsOneWidget);
      final y = t.getTopLeft(find.byKey(const ValueKey('day-timeline'))).dy;
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.byKey(const ValueKey('day-timeline'))).dy, y);
      await close(t);
    },
  );

  for (final (size, count, inset) in [
    (const Size(360, 780), 2, 16.0),
    (const Size(800, 1000), 3, 24.0),
  ]) {
    testWidgets('timeline fits $count lanes and excludes the outer margin', (
      t,
    ) async {
      setup(t, size);
      final m = data()..style['dayTimeline'] = true;
      m.schedule.courses.clear();
      m.library.agenda
        ..clear()
        ..addAll([
          for (var i = 0; i < count; i++)
            Agenda(title: '日程$i', date: day, span: const Span(600, 660)),
        ]);
      await show(
        t,
        m,
        Scaffold(
          body: TodayBody(date: day, now: day.at(620)),
        ),
      );
      final area = t.getRect(find.byKey(const ValueKey('day-timeline')));
      final cards = find.byType(ScheduleCard);
      expect(cards, findsNWidgets(count));
      final boxes = [for (var i = 0; i < count; i++) t.getRect(cards.at(i))]
        ..sort((a, b) => a.left.compareTo(b.left));
      expect(boxes.first.left - area.left, closeTo(38, .01));
      for (var i = 1; i < count; i++) {
        expect(boxes[i].left - boxes[i - 1].right, closeTo(4, .01));
      }
      expect(area.right - boxes.last.right, closeTo(inset + 2, .01));
      final pending = find.byKey(const ValueKey('pending-slot'));
      await t.tapAt(Offset(area.right - 5, area.center.dy));
      await t.pumpAndSettle();
      expect(pending, findsNothing);
      await t.tapAt(Offset(area.right - inset - 1, area.center.dy));
      await t.pumpAndSettle();
      expect(pending, findsOneWidget);
      await close(t);
    });
  }

  for (final mode in GlassMaterial.values) {
    testWidgets('Today uses distinct header, period and event fills in $mode', (
      t,
    ) async {
      setup(t, const Size(390, 980));
      final m = data();
      m.prefs['material'] = mode.index;
      m.style['wallpaper'] = 'wallpaper-af.img';
      await show(
        t,
        m,
        Scaffold(
          body: TodayBody(date: day, now: day.at(700)),
        ),
      );

      final assistant = find.byKey(const ValueKey('assistant-tint'));
      final fill =
          t.widget<AnimatedContainer>(assistant).decoration as BoxDecoration;
      final gradient = fill.gradient as LinearGradient;
      final glass = mode != GlassMaterial.solid;
      expect(gradient.colors.last.a, closeTo(glass ? .24 : .1, .001));
      final period = find.text('上午课程');
      final item = find.text('读书会');
      Finder lenses(Finder child) =>
          find.ancestor(of: child, matching: find.byType(SoftGlass));
      if (glass) {
        double opacity(Finder child) =>
            t.widget<SoftGlass>(lenses(child).first).tint!.a;
        final base = mode == GlassMaterial.liquid ? .30 : .34;
        expect(opacity(assistant), closeTo(base + .15, .001));
        expect(opacity(period), closeTo(base, .001));
        expect(opacity(item), closeTo(base, .001));
      } else {
        for (final child in [assistant, period, item]) {
          expect(lenses(child), findsNothing);
        }
        expect(t.widget<Text>(period).style!.color, const Color(0xff8f9cae));
        final background = find.ancestor(
          of: period,
          matching: find.byType(ColoredBox),
        );
        expect(
          t.widget<ColoredBox>(background.first).color,
          Colors.white.withValues(alpha: .8),
        );
      }
      await close(t);
    });
  }

  testWidgets(
    'the assistant uses one ticket, exam metadata and tint during an exam',
    (t) async {
      setup(t, const Size(390, 844));
      final m = data();
      await show(
        t,
        m,
        Scaffold(
          body: TodayBody(date: day, now: day.at(700)),
        ),
      );
      final card = find.byKey(const ValueKey('assistant-tint'));
      Finder inside(Finder item) => find.descendant(of: card, matching: item);
      expect(inside(find.byType(ExamTicket)), findsOneWidget);
      expect(inside(find.text('正在上课')), findsNothing);
      expect(inside(find.text('高等数学')), findsOneWidget);
      expect(inside(find.text('A101 座位 15')), findsOneWidget);
      expect(inside(find.text('11:10 – 12:50')), findsNothing);
      final background =
          t.widget<AnimatedContainer>(card).decoration as BoxDecoration;
      final gradient = background.gradient as LinearGradient;
      expect(gradient.stops, [.4, 1]);
      expect(
        gradient.colors.last,
        Color.lerp(Color(math.color), Colors.white, .55)!.withValues(alpha: .1),
      );
      final rule = t.widget<NexioProgressBar>(
        inside(find.byType(NexioProgressBar)),
      );
      expect(rule.progress, closeTo(.30, .001));
      await close(t);
    },
  );

  test(
    'the last exam counts for the celebration and later ordinary events do not',
    () {
      final m = data();
      m.library.agenda.add(
        Agenda(title: '晚自习', date: day, span: const Span(1100, 1200)),
      );
      DayPlan plan(int minutes) => DayPlan(
        timetable: m.schedule.day(day),
        now: day.at(minutes),
        today: m.entries(day),
        yesterday: const [],
      );
      expect(plan(770).lastClassJustEnded(plan(769)), isFalse);
      expect(plan(1060).lastClassJustEnded(plan(1059)), isTrue);
      expect(plan(1200).lastClassJustEnded(plan(1199)), isFalse);
    },
  );

  testWidgets(
    'agendas and exams never create lesson conflicts, even if one spans two lessons',
    (t) async {
      setup(t, const Size(390, 844));
      final m = data();
      final meeting = m.schedule.courses.single;
      m.schedule.courses.add(
        meeting.copy(id: 'later', name: '听力', custom: const Span(574, 610)),
      );
      final note = '需要查看详情的长备注' * 11;
      m.library.agenda.addAll([
        Agenda(title: '练习', date: day, span: const Span(500, 600), note: note),
        Agenda(title: '期中', date: day, span: const Span(501, 592), seat: '1'),
      ]);
      await show(
        t,
        m,
        Scaffold(
          body: TodayBody(date: day, now: day.at(61)),
        ),
      );
      expect(find.textContaining('时间冲突'), findsNothing);
      final preview = t.widget<Text>(find.text(note));
      expect(preview.maxLines, 2);
      expect(preview.overflow, TextOverflow.ellipsis);
      expect(find.byType(AgendaStripe), findsWidgets);
      expect(find.byType(ExamTicket), findsWidgets);
      await close(t);
    },
  );

  test(
    'saved timetable seeds Today once and an explicit day mode survives reload',
    () {
      final m = data()..style['timeline'] = true;
      final old = Library.fromJson(m.library.toJson());
      expect(old.appearance.flag('dayTimeline'), true);
      old.appearance['dayTimeline'] = false;
      final reloaded = Library.fromJson(old.toJson());
      expect(reloaded.appearance.flag('dayTimeline'), false);
      expect(reloaded.appearance.flag('timeline'), true);
      expect(reloaded.agenda.last.color, 0);
      expect(reloaded.agenda.last.exam, isTrue);
    },
  );

  testWidgets(
    'list differentiates a lesson, striped event, exams and independently visible seat numbers',
    (t) async {
      setup(t, const Size(390, 1000));
      final m = data();
      await show(
        t,
        m,
        Scaffold(
          body: TodayBody(date: day, now: day.at(60)),
        ),
      );
      expect(find.text('今天还有 2 场考试，下一场 11:10《高等数学》'), findsOneWidget);
      expect(find.byType(AgendaStripe), findsOneWidget);
      expect(
        t.widget<AgendaStripe>(find.byType(AgendaStripe)).color,
        const Color(green),
      );
      expect(find.byType(ExamTicket), findsNWidgets(2));
      expect(find.text('A101 座位 15'), findsOneWidget);
      expect(find.textContaining('Teacher Example'), findsNothing);
      expect(find.textContaining('10:00 - 11:00｜图书馆'), findsOneWidget);
      expect(find.text('带笔记本'), findsOneWidget);
      await t.tap(find.text('高等数学'));
      await t.pumpAndSettle();
      expect(find.byType(ExamTicket), findsNWidgets(3));
      await t.enterText(find.byType(TextField), '  记得准考证  ');
      await t.pumpAndSettle();
      expect(find.text('所有周'), findsNothing);
      expect(find.textContaining('仅第'), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      final updated = m.library.agenda.singleWhere((a) => a.id == math.id);
      expect(updated.note, '记得准考证');
      expect(updated.seat, '15');
      expect(updated.reminder, 15);
      expect(updated.color, math.color);
      await close(t);
    },
  );

  testWidgets(
    'an existing agenda note opens in place and shows the new value on Done',
    (t) async {
      setup(t, const Size(390, 1000));
      final m = data();
      await show(
        t,
        m,
        Scaffold(
          body: TodayBody(date: day, now: day.at(60)),
        ),
      );
      await t.tap(find.text('读书会'));
      await t.pumpAndSettle();
      expect(find.text('备注'), findsOneWidget);
      final note = find.text('带笔记本').last;
      expect(t.getCenter(find.text('备注')).dx, lessThan(t.getTopLeft(note).dx));
      expect(find.text('10:00 - 11:00｜图书馆'), findsNWidgets(2));
      await t.tap(note);
      await t.pumpAndSettle();
      expect(t.testTextInput.isVisible, isTrue);
      expect(find.text('备注'), findsNothing);
      await t.enterText(find.byType(TextField), '带书和笔');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(find.text('备注'), findsOneWidget);
      expect(find.text('带书和笔'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(
        m.library.agenda.singleWhere((a) => a.id == reading.id).note,
        '带书和笔',
      );
      await close(t);
    },
  );

  testWidgets(
    'Today stays pinned above the timeline and the rail is not part of the tap target',
    (t) async {
      setup(t, const Size(390, 844));
      final m = data()..style['dayTimeline'] = true;
      await show(
        t,
        m,
        Scaffold(
          body: TodayBody(date: day, now: day.at(620)),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(TimelineAxis), findsOneWidget);
      expect(t.widget<TimelineAxis>(find.byType(TimelineAxis)).rail, 36);
      final tick = find.descendant(
        of: find.byType(TimelineAxis),
        matching: find.text('03:00'),
      );
      final label = t.widget<Text>(tick);
      expect(label.style!.color, const Color(0x66000000));
      expect(label.textAlign, TextAlign.end);
      expect(label.textScaler, TextScaler.noScaling);
      final axis = t.getTopLeft(find.byType(TimelineAxis));
      expect(t.getTopRight(tick) - axis, const Offset(33, 217));
      expect(find.byType(TimelineNow), findsOneWidget);
      expect(find.byType(AgendaStripe), findsOneWidget);
      expect(find.text('座位 15'), findsOneWidget);
      expect(find.text('带笔记本'), findsOneWidget);
      final header = find.text('今天还有 2 场考试，下一场 11:10《高等数学》');
      final material = t.widget<SoftGlass>(
        find.ancestor(of: header, matching: find.byType(SoftGlass)).first,
      );
      expect(material.useSharedBackdrop, isFalse);
      final origin = t.getTopLeft(header);
      await t.drag(
        find.byKey(const ValueKey('day-timeline')),
        const Offset(0, -156),
      );
      await t.pumpAndSettle();
      expect(t.getTopLeft(header), origin);
      expect(find.byTooltip('展开'), findsNothing);
      await t.tapAt(const Offset(20, 538));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('pending-slot')), findsNothing);
      await close(t);
    },
  );

  testWidgets(
    'short exams keep their ticket and title before times, notes get the available height',
    (t) async {
      setup(t, const Size(360, 780));
      final m = data();
      final all = m.entries(day);
      Widget card(Agenda item, double width, double height) => SizedBox(
        width: width,
        height: height,
        child: ScheduleCard(
          block: Block.single(
            all.singleWhere((e) => e.agenda == item),
            0,
            height,
          ),
          style: m.style,
          wallpaper: false,
        ),
      );
      await show(
        t,
        m,
        Scaffold(
          body: Column(
            children: [
              card(math, 42, 50),
              card(physics, 180, 28),
              card(reading, 280, 68),
            ],
          ),
        ),
      );
      expect(find.byType(ExamTicket), findsNWidgets(2));
      expect(find.text('11:10'), findsNothing);
      expect(find.text('16:00'), findsNothing);
      expect(find.text('高等数学'), findsOneWidget);
      expect(find.text('带笔记本'), findsOneWidget);
      expect(find.byType(AgendaStripe), findsOneWidget);
      await close(t);
    },
  );
}
