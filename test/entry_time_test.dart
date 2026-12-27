import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/ui/editor.dart';
import 'package:xzitpocket/ui/edit_sheet.dart';
import 'package:xzitpocket/ui/card_reveal.dart';
import 'package:xzitpocket/ui/agenda_reminder.dart';
import 'package:xzitpocket/ui/course_palette.dart';
import 'package:xzitpocket/ui/entry_forms.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  Future<void> start(
    WidgetTester t,
    Slot target, {
    EntryKind kind = EntryKind.course,
  }) async {
    setup(t, const Size(390, 844));
    final model = fixture();
    addTearDown(model.dispose);
    await show(
      t,
      model,
      Material(
        child: EntryEditor(slot: target, kind: kind),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String value) async {
    await t.tap(find.text(value).last);
    await t.pumpAndSettle();
  }

  final wheels = find.byType(NexioNumberPicker);
  NexioPickerController controller(WidgetTester t, int index) =>
      t.widget<NexioNumberPicker>(wheels.at(index)).controller;

  testWidgets(
    'the course sheet keeps its top gap and grouped field spacing on resize',
    (t) async {
      await start(t, Slot(monday.date));
      for (final height in [780.0, 1180.0]) {
        t.view.physicalSize = Size(360, height);
        await t.pumpAndSettle();
        expect(t.getTopLeft(find.byType(EditSheet)).dy, 5);
        final fields = find.byType(EntryField);
        expect(fields, findsNWidgets(4));
        expect(t.getTopLeft(fields.first).dy, 136);
        for (var i = 1; i < 4; i++) {
          final previous = t.getCenter(fields.at(i - 1));
          expect(t.getCenter(fields.at(i)).dy - previous.dy, 53);
        }
      }
    },
  );

  test('section and timeline slots seed the two forms independently', () {
    final model = fixture();
    addTearDown(model.dispose);
    final lesson = model.schedule.lessonsOn(monday).first;
    for (final slot in [
      Slot(monday.date, lesson: lesson),
      Slot(monday.date, span: const Span(1382, 1474)),
    ]) {
      final course = LessonForm(model.schedule, slot, null);
      final agenda = AgendaForm(slot, null, EntryKind.course);
      addTearDown(course.dispose);
      addTearDown(agenda.dispose);
      expect(course.span.toString(), slot.range.toString());
      expect(agenda.span.toString(), slot.span?.toString() ?? '09:00-10:00');
      expect(course.color, palette.first);
      expect(agenda.color, palette[1]);
    }
  });

  testWidgets(
    'switching tabs preserves distinct titles, notes, times, colors and exam state',
    (t) async {
      setup(t, const Size(410, 1360));
      final m = fixture();
      addTearDown(m.dispose);
      await show(
        t,
        m,
        Scaffold(
          body: EntryEditor(
            slot: Slot(monday.date, span: const Span(585, 645)),
          ),
        ),
      );
      await t.pumpAndSettle();
      final fields = find.byType(TextField);
      final picker = find.byType(CoursePalette);
      Future<void> edit(int i, String text) async {
        await t.enterText(fields.at(i), text);
        await t.pumpAndSettle();
      }

      String field(int i) => t.widget<TextField>(fields.at(i)).controller!.text;
      await edit(0, '语文');
      await edit(3, '带讲义');
      await t.tap(
        find.byWidgetPredicate((w) => w is NexioPress && w.label == '颜色 5'),
      );
      await t.pumpAndSettle();
      await tap(t, '日程');
      expect(field(0), isEmpty);
      expect(field(2), isEmpty);
      expect(t.widget<CoursePalette>(picker).color, palette[1]);
      await edit(0, '答辩');
      await edit(2, '带电脑');
      await tap(t, '时间');
      controller(t, 1).jumpToValue(48);
      await t.pumpAndSettle();
      await tap(t, '确定');
      await tap(t, '考试');
      await edit(2, '12');
      await tap(t, '课程');
      expect(field(0), '语文');
      expect(field(3), '带讲义');
      expect(t.widget<CoursePalette>(picker).color, palette[4]);
      expect(find.text('09:45 - 10:45'), findsOneWidget);
      await tap(t, '日程');
      expect(field(0), '答辩');
      expect(field(2), '12');
      expect(field(3), '带电脑');
      expect(find.text('09:48 - 10:45'), findsOneWidget);
      expect(find.text('添加考试'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'tab drag reveals cards in order and stops ticking after the last entrance',
    (t) async {
      await start(t, Slot(monday.date));
      final selector = find.byType(NexioSegmentedControl);
      final original = t.getRect(selector);
      await t.dragFrom(t.getCenter(find.text('课程')), const Offset(160, 0));
      await t.pump();
      expect(find.text('添加日程'), findsOneWidget);
      final cards = find.byType(CardReveal);
      double progress(int index) =>
          t.widget<CardReveal>(cards.at(index)).progress;
      expect(progress(0), 0);
      await t.pump(const Duration(milliseconds: 160));
      expect(progress(0), inExclusiveRange(0, 1));
      expect(progress(1), 0);
      await t.pump(const Duration(milliseconds: 100));
      expect(progress(1), inExclusiveRange(0, progress(0)));
      await t.pumpAndSettle();
      expect(progress(0), 1);
      await t.drag(find.byType(ListView), const Offset(0, -310));
      await t.pumpAndSettle();
      expect(t.getRect(selector), original);
      expect(
        t.widgetList<CardReveal>(cards).every((c) => c.progress == 1),
        isTrue,
      );
      expect(t.binding.transientCallbackCount, 0);
      await close(t);
    },
  );

  testWidgets(
    'custom reminder clamps each wheel, restores days, and only saves on confirmation',
    (t) async {
      await start(t, Slot(monday.date), kind: EntryKind.agenda);
      final tile = find.byType(AgendaReminder);
      int? minutes() => t.widget<AgendaReminder>(tile).minutes;
      Future<void> open() async {
        await t.ensureVisible(tile);
        await t.pumpAndSettle();
        await t.tap(tile);
        await t.pumpAndSettle();
        await tap(t, '自定义');
      }

      await open();
      expect(controller(t, 0).value, 15);
      expect(controller(t, 1).value, 0);
      controller(t, 0).jumpToValue(59);
      await t.pumpAndSettle();
      controller(t, 1).jumpToValue(1);
      await t.pumpAndSettle();
      expect(controller(t, 0).value, 23);
      controller(t, 0).jumpToValue(0);
      await t.pumpAndSettle();
      controller(t, 1).jumpToValue(2);
      await t.pumpAndSettle();
      expect(controller(t, 0).value, 1);
      controller(t, 0).jumpToValue(30);
      await t.pumpAndSettle();
      expect(minutes(), isNull);
      await tap(t, '确定');
      expect(minutes(), 43200);
      expect(find.text('提前 30 天'), findsOneWidget);
      await open();
      expect(controller(t, 0).value, 30);
      expect(controller(t, 1).value, 2);
      controller(t, 1).jumpToValue(0);
      await t.pumpAndSettle();
      await tap(t, '取消');
      expect(minutes(), 43200);
      await t.tap(tile);
      await t.pumpAndSettle();
      await tap(t, '日程开始时');
      expect(minutes(), 0);
      await t.tap(tile);
      await t.pumpAndSettle();
      await tap(t, '不提醒');
      expect(minutes(), isNull);
      await close(t);
    },
  );

  testWidgets(
    'coasting section range confirms the latest visible pair, including a simultaneous end correction',
    (t) async {
      final day = monday.date;
      final m = fixture();
      addTearDown(m.dispose);
      final lessons = m.schedule.lessonsOn(day);
      await start(t, Slot(day, lesson: lessons[0], lastLesson: lessons[1]));
      await tap(t, '上课节次');
      expect(wheels, findsNWidgets(2));
      final begin = controller(t, 0), end = controller(t, 1);
      begin.jumpToValue(5);
      await t.pumpAndSettle();
      expect(end.value, 5);
      end.jumpToValue(3);
      await t.pumpAndSettle();
      expect(begin.value, 3);
      await t.fling(
        find.byType(ListWheelScrollView).at(1),
        const Offset(0, -96),
        1020,
      );
      await t.pump(const Duration(milliseconds: 30));
      expect(end.position.isScrollingNotifier.value, isTrue);
      final chosen = end.value;
      expect(chosen, greaterThan(3));
      await tap(t, '确定');
      expect(find.text('第3 - $chosen节'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'course picker preserves imported minutes, cancels edits and supports crossing midnight',
    (t) async {
      await start(t, Slot(monday.date, span: const Span(1382, 1474)));
      final text = find.text('23:02 - 次日00:34');
      expect(text, findsOneWidget);
      await tap(t, '上课时间');
      expect(wheels, findsNWidgets(4));
      expect(controller(t, 1).length, 13);
      expect(controller(t, 1).value, 1);
      controller(t, 1).jumpToValue(0);
      await t.pumpAndSettle();
      await tap(t, '取消');
      expect(text, findsOneWidget);
      await tap(t, '上课时间');
      controller(t, 1).jumpToValue(0);
      controller(t, 3).jumpToValue(0);
      controller(t, 2).jumpToValue(23);
      await t.pumpAndSettle();
      await tap(t, '确定');
      expect(find.text('开始和结束时间不能相同'), findsOneWidget);
      controller(t, 2).jumpToValue(0);
      await t.pumpAndSettle();
      await tap(t, '确定');
      expect(find.text('23:00 - 次日00:00'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'agenda keeps minute precision and exam switch rejects reverse time',
    (t) async {
      await start(
        t,
        Slot(monday.date, span: const Span(585, 623)),
        kind: EntryKind.agenda,
      );
      await tap(t, '时间');
      expect(controller(t, 1).length, 60);
      controller(t, 1).jumpToValue(46);
      controller(t, 3).jumpToValue(24);
      await t.pumpAndSettle();
      await tap(t, '确定');
      expect(find.text('09:46 - 10:24'), findsOneWidget);
      await tap(t, '考试');
      expect(find.text('添加考试'), findsOneWidget);
      expect(find.text('科目'), findsOneWidget);
      expect(find.text('考场'), findsOneWidget);
      expect(find.text('座位号'), findsOneWidget);
      await tap(t, '时间');
      controller(t, 2).jumpToValue(8);
      await t.pumpAndSettle();
      await tap(t, '确定');
      expect(find.text('结束时间须晚于开始时间，且不能跨天'), findsOneWidget);
      await close(t);
    },
  );
}
