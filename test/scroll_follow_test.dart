import 'dart:ui' show GestureSettings;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/ui/board.dart';
import 'package:xzitpocket/ui/edit_sheet.dart';
import 'package:xzitpocket/ui/editor.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/schedule_card.dart';
import 'package:xzitpocket/ui/transfer.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  for (final timeline in [false, true]) {
    testWidgets(
      '${timeline ? 'timeline' : 'week'} reuses plain content while scrolling but releases it for wallpaper',
      (t) async {
        setup(t, const Size(360, 780));
        final m = fixture();
        addTearDown(m.dispose);
        m.style.addAll({'dayTimeline': timeline, 'rowHeight': 96.0});
        await show(t, m, const Home());
        if (timeline) await t.tap(find.text('今日').last);
        await t.pumpAndSettle();
        final view = timeline
            ? find.byKey(const ValueKey('day-timeline'))
            : find
                  .descendant(
                    of: find.byType(WeekBoard),
                    matching: find.byType(SingleChildScrollView),
                  )
                  .first;
        final scroll = t.widget<SingleChildScrollView>(view);
        final child = find.byWidget(scroll.child!);
        final layer = t.renderObject<RenderRepaintBoundary>(child);
        final card = find
            .descendant(of: child, matching: find.byType(ScheduleCard))
            .first;
        final before = t.getCenter(card);
        layer.debugResetMetrics();
        scroll.controller!.jumpTo(scroll.controller!.offset + 42);
        await t.pump();
        expect(t.getCenter(card), before - const Offset(0, 42));
        expect(layer.debugAsymmetricPaintCount, greaterThan(0));
        expect(layer.debugSymmetricPaintCount, 0);

        m.style['wallpaper'] = 'wallpaper-9.img';
        m.changed(sync: false);
        await t.pumpAndSettle();
        expect(
          t.widget<SingleChildScrollView>(view).child,
          isNot(isA<RepaintBoundary>()),
        );
        await close(t);
      },
    );
  }
  for (final view in [
    'week',
    'today',
    'timeline',
    'editor',
    'sheet',
    'settings',
    'tabs',
  ]) {
    testWidgets(
      '$view ignores touch jitter and follows a confirmed drag from the initial touch',
      (t) async {
        setup(t, const Size(360, 780));
        t.view.gestureSettings = const GestureSettings(physicalTouchSlop: 8);
        addTearDown(t.view.resetGestureSettings);
        final m = fixture();
        addTearDown(m.dispose);
        m.style['dayTimeline'] = view == 'timeline';
        if (view == 'today') {
          for (int i = 0; i < 10; i++) {
            m.library.agenda.add(
              Agenda(
                id: 'a-$i',
                title: '复习 $i',
                date: monday.date,
                span: Span(720 + i * 15, 735 + i * 15),
              ),
            );
          }
        }
        final content = List.generate(
          24,
          (i) => NexioTile('选项 $i', onTap: () {}),
        );
        final page = switch (view) {
          'editor' => Scaffold(body: EntryEditor(slot: Slot(monday.date))),
          'sheet' => Scaffold(body: EditForm(children: content)),
          'settings' => PageShell('设置', children: content),
          'tabs' => const TransferPage(),
          _ => const Home(),
        };
        await show(t, m, page);
        if (view == 'today' || view == 'timeline') {
          await t.tap(find.text('今日').last);
          await t.pumpAndSettle();
        }
        final viewport = switch (view) {
          'week' => find.descendant(
            of: find.byType(WeekBoard),
            matching: find.byType(SingleChildScrollView),
          ),
          'timeline' => find.byKey(const ValueKey('day-timeline')),
          'today' => find.byKey(ValueKey(monday.date)),
          'editor' => find.byKey(const ValueKey('form-scroll')),
          _ => find.byWidget(page),
        };
        final vertical = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        );
        final state = t.state<ScrollableState>(
          find.descendant(of: viewport, matching: vertical).first,
        );
        final origin = state.position.pixels;
        final finger = await t.startGesture(const Offset(315, 523));
        await finger.moveBy(const Offset(0, -6));
        await t.pump(const Duration(milliseconds: 16));
        expect(state.position.pixels, origin);
        await finger.moveBy(const Offset(0, -5));
        await t.pump(const Duration(milliseconds: 16));
        expect(state.position.pixels - origin, closeTo(11, .1));
        await finger.moveBy(const Offset(0, -19));
        await t.pump(const Duration(milliseconds: 16));
        expect(state.position.pixels - origin, closeTo(30, .1));
        await finger.cancel();
        await close(t);
      },
    );
  }
}
