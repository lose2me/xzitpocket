import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/plain.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/ai/import.dart';
import 'package:xzitpocket/ui/editor.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  const math = 'Math|A101|Teacher|1|1|2|1-6';
  test(
    'the five supplied prompts produce compatible period and course rows',
    () {
      for (var i = 0; i < 5; i++) {
        final prompt = Strings.translate(i, PlainSchedule.prompt);
        if (i > 0) expect(prompt, isNot(PlainSchedule.prompt));
        final example = prompt
            .split('\n\n')
            .reversed
            .elementAt(1)
            .split('\n')
            .skip(1)
            .join('\n');
        final parsed = PlainSchedule.preview(example, Schedule());
        expect(parsed.warnings, isEmpty, reason: example);
        expect(parsed.hasTimes, isTrue);
        expect(parsed.schedule.routine.counts, [4, 4, 2]);
        expect(parsed.schedule.courses.length, 3);
        expect(parsed.schedule.courses.first.weeks.length, 10);
        expect(parsed.schedule.courses.last.room, '');
      }
    },
  );

  test(
    'normalized rows merge by all five details and name, warning numbers include headers',
    () {
      final current = Schedule();
      const raw =
          'Course name|Classroom|Teacher|Weekday|Start period|End period|Weeks\n'
          '$math\nMath｜A101｜Teacher｜周一｜01｜02｜5，7\n'
          'Math|A101|T2|1|1|2|7\nMath|B202|Teacher|1|1|2|7\n'
          'bad\nD|||9|1|2|1\nS|||1|0|2|1\nE|||1|1|20|1\nW|||1|1|1|1-99999999';
      final result = PlainSchedule.preview(raw, current);
      expect(result.warnings.map((w) => w.values.first), [6, 7, 8, 9, 10]);
      expect(result.schedule.courses.length, 3);
      expect(result.schedule.courses.first.weeks, {1, 2, 3, 4, 5, 6, 7});
      expect(result.schedule.courses.first.color, courseColor('Math'));
      expect(result.schedule.courses[1].teacher, 'T2');
      expect(result.schedule.courses[2].room, 'B202');
      expect(() => PlainSchedule.decode(raw, current), throwsFormatException);
      expect(current.courses, isEmpty);
    },
  );

  test(
    'explicit bells override quick mode, invalid configs never partially apply',
    () {
      final current = Schedule()..routine.data['quickTimeEnabled'] = true;
      final before = jsonEncode(current.toJson());
      final invalid = PlainSchedule.preview(
        '上午节数=2\n上午时间=1:14:00-14:20,2:13:00-13:40\n$math',
        current,
      );
      expect(invalid.hasConfig, isFalse);
      expect(invalid.warnings, hasLength(1));
      final result = PlainSchedule.preview(
        '上午节数=2\n上午时间=1:07:25-08:10、2:08:25-09:10\n$math',
        current,
      );
      expect(result.hasConfig, isTrue);
      expect(result.schedule.routine.lessons().first.span.start, 445);
      expect(jsonEncode(current.toJson()), before);
      result.applyTo(current, append: false);
      expect(current.routine.counts, [2, 4, 4]);
      expect(current.routine.lessons()[1].span.end, 550);
      expect(current.courses.single.name, 'Math');
    },
  );

  test(
    'an incompatible append fails atomically, replacing preserves calendar and term',
    () {
      final current = Schedule(
        name: 'My schedule',
        start: monday.date,
        holidays: [Holiday(monday.date, monday.date, 'Holiday')],
        courses: [
          Course(name: 'Night', day: 5, first: 10, last: 11, weeks: [1]),
        ],
        smartWeekend: true,
      );
      final before = jsonEncode(current.toJson());
      final result = PlainSchedule.preview('晚上节数=1\n$math', current);
      expect(
        () => result.applyTo(current, append: true),
        throwsFormatException,
      );
      expect(jsonEncode(current.toJson()), before);
      result.applyTo(current, append: false);
      expect(current.courses.single.name, 'Math');
      expect(current.holidays.single.name, 'Holiday');
      expect(current.name, 'My schedule');
      expect(current.smartWeekend, isTrue);
      expect(current.start, monday.date);
    },
  );

  Future<AppModel> open(
    WidgetTester t, {
    Size size = const Size(390, 880),
    int language = 0,
    double scale = 1,
  }) async {
    setup(t, size);
    final m = fixture(language: language);
    addTearDown(m.dispose);
    await show(
      t,
      m,
      Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => c.push(const AiImportPage()),
            child: const Text('start'),
          ),
        ),
      ),
      scale: scale,
    );
    await t.tap(find.text('start'));
    await t.pumpAndSettle();
    return m;
  }

  Future<void> enter(WidgetTester t, String value) async {
    await t.enterText(find.byType(TextField).first, value);
    await t.pump(const Duration(milliseconds: 140));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String value) async {
    final text = find.text(value).last;
    await t.ensureVisible(text);
    await t.pumpAndSettle();
    await t.tap(text);
    await t.pumpAndSettle();
  }

  testWidgets(
    'live preview edits, cancelled overwrite and a confirmed append preserve unrelated data',
    (t) async {
      final m = await open(t);
      final before = jsonEncode(m.library.toJson());
      await enter(t, '$math\ninvalid');
      expect(find.text('提示 1 条'), findsOneWidget);
      expect(find.text('第2行：应有七列，已跳过'), findsOneWidget);
      await tap(t, 'Math');
      final editor = find.byType(EntryEditor);
      expect(editor, findsOneWidget);
      await t.enterText(
        find.descendant(of: editor, matching: find.byType(TextField)).first,
        'Edited',
      );
      await t.tap(find.byTooltip('保存').last);
      await t.pumpAndSettle();
      expect(find.text('Edited'), findsOneWidget);
      expect(jsonEncode(m.library.toJson()), before);
      await tap(t, '确定导入');
      expect(find.text('导入并覆盖当前课表？'), findsOneWidget);
      await tap(t, '取消');
      expect(jsonEncode(m.library.toJson()), before);
      await tap(t, '确定导入');
      await tap(t, '增量添加');
      await tap(t, '确认添加');
      expect(find.byType(AiImportPage), findsNothing);
      expect(m.schedule.courses, hasLength(4));
      expect(m.schedule.courses.last.name, 'Edited');
      expect(m.library.agenda.single.title, '期中考试');
      await close(t);
    },
  );

  testWidgets(
    'deleting a draft, clearing and repasting cannot import an obsolete row',
    (t) async {
      final m = await open(t);
      final before = jsonEncode(m.library.toJson());
      await enter(t, math);
      await tap(t, 'Math');
      await t.drag(
        find.byKey(const ValueKey('form-scroll')),
        const Offset(0, -610),
      );
      await t.pumpAndSettle();
      await tap(t, '删除');
      await tap(t, '删除');
      expect(find.text('确定导入'), findsNothing);
      expect(jsonEncode(m.library.toJson()), before);
      await enter(t, '');
      expect(find.text('解析预览'), findsNothing);
      await t.enterText(find.byType(TextField), math);
      await t.pump(const Duration(milliseconds: 40));
      await enter(t, math.replaceFirst('Math', 'Final'));
      expect(find.text('Math'), findsNothing);
      await tap(t, '确定导入');
      await tap(t, '确认导入');
      expect(m.schedule.courses.single.name, 'Final');
      expect(m.library.agenda, hasLength(1));
      await close(t);
    },
  );

  testWidgets(
    'a long import builds only the visible rows and retains an independent timetable',
    (t) async {
      final model = await open(t, size: const Size(320, 530), scale: 1.25);
      final before = model.schedule.routine.counts;
      final copy = PlainSchedule.decode(math, model.schedule);
      copy.routine.data['morningSections'] = 2;
      expect(model.schedule.routine.counts, before);
      final lines = List.generate(90, (i) => 'Course $i|||1|1|2|1').join('\n');
      await enter(t, lines);
      await t.dragFrom(const Offset(10, 475), const Offset(0, -350));
      await t.pumpAndSettle();
      expect(find.text('已识别 90 门课程'), findsOneWidget);
      expect(find.text('Course 89'), findsNothing);
      expect(find.byType(NexioTile).evaluate().length, lessThan(12));
      await close(t);
    },
  );
  testWidgets(
    'the localized guide copies the entire prompt on a narrow screen',
    (t) async {
      await open(t, size: const Size(320, 530), language: 4, scale: 1.5);
      String? content;
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          content = object(call.arguments).str('text');
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tap(t, 'Copy prompt');
      expect(content, Strings.translate(4, PlainSchedule.prompt));
      expect(content, contains('Morning sections=4'));
      expect(content, isNot(contains('Teacher Example')));
      await close(t);
    },
  );
}
