import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/page_switch.dart';
import 'package:xzitpocket/ui/day_pager.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  final built = <int>{}, events = <int>[];
  final keys = <int, GlobalKey>{};
  final pages = find.byType(PageView);
  setUp(() {
    built.clear();
    events.clear();
    keys.clear();
  });
  Future<void> showIndex(
    WidgetTester t,
    int index, {
    bool reduce = false,
    int count = 24,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduce),
          child: Scaffold(
            body: HorizontalPageSwitch(
              index: index,
              count: count,
              onChanged: events.add,
              builder: (context, i) {
                built.add(i);
                return Center(
                  key: keys.putIfAbsent(i, GlobalKey.new),
                  child: Text('Week $i'),
                );
              },
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  for (final pair in [(0, 16), (19, 0)]) {
    testWidgets(
      'distant jump $pair borrows one slot and returns it after landing',
      (t) async {
        final (from, to) = pair;
        await showIndex(t, from);
        final controller = t.widget<PageView>(pages).controller!;
        await showIndex(t, to);
        await t.pump(const Duration(milliseconds: 76));
        final page = controller.page!;
        expect((page - from).abs(), inExclusiveRange(0, 1));
        expect(find.text('Week $from'), findsOneWidget);
        expect(find.text('Week $to'), findsOneWidget);
        expect(built, {from, to});
        await t.pumpAndSettle();
        expect(controller.page, closeTo(to, .001));
        expect(events, isEmpty);
        await t.drag(pages, Offset(to > from ? 655 : -655, 0));
        await t.pumpAndSettle();
        expect(events, [to + (from - to).sign]);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'retarget in flight and shrink the semester without resurrecting the old destination',
    (t) async {
      await showIndex(t, 0);
      await showIndex(t, 20);
      await t.pump(const Duration(milliseconds: 55));
      await showIndex(t, 14);
      await t.pumpAndSettle();
      expect(find.text('Week 14'), findsOneWidget);
      expect(t.widget<PageView>(pages).controller!.page, 14);
      await showIndex(t, 2, count: 6);
      await t.pumpAndSettle();
      expect(t.widget<PageView>(pages).controller!.page, 2);
      expect(events, isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'a pointer taking control before half cancels the temporary destination',
    (t) async {
      await showIndex(t, 0);
      await showIndex(t, 14);
      await t.pump(const Duration(milliseconds: 28));
      final gesture = await t.startGesture(const Offset(80, 240));
      await t.pump();
      await gesture.up();
      await t.pumpAndSettle();
      expect(events, [0]);
      expect(t.widget<PageView>(pages).controller!.page, 0);
      expect(find.text('Week 14'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion lands in one frame without intermediate content',
    (t) async {
      await showIndex(t, 0, reduce: true);
      await showIndex(t, 17, reduce: true);
      expect(built, {0, 17});
      expect(t.widget<PageView>(pages).controller!.page, 17);
      expect(events, isEmpty);
    },
  );

  testWidgets('choosing a date outside the active window resets its origin', (
    t,
  ) async {
    Future<void> day(DateTime value) async {
      await t.pumpWidget(
        MaterialApp(
          home: DayPager(
            date: value,
            onChanged: (_) => fail('unexpected date change'),
            builder: (d) => Text(d.iso),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(value.iso), findsOneWidget);
    }

    await day(monday);
    await day(monday.addDays(-1600));
    await day(monday.addDays(-1250));
    await day(monday.addDays(1206));
    expect(t.takeException(), isNull);
  });
}
