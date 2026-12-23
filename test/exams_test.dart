import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/exams.dart';
import 'package:xzitpocket/ui/course_manager.dart';
import 'package:xzitpocket/ui/exams.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  test(
    'calendar semesters, live boundaries and nearest first within the term',
    () {
      Agenda exam(String name, DateTime day, int start) => Agenda(
        title: name,
        date: day.date,
        span: Span(start, start + 60),
        seat: '',
      );
      final exams = ExamSlot.schedule([
        exam('上学期', DateTime(2026, 7, 31), 440),
        exam('跨年', DateTime(2027, 1, 1), 480),
        exam('下一学期', DateTime(2027, 2, 1), 460),
        exam('早期', DateTime(2025, 8, 1), 450),
        exam('开学', DateTime(2026, 8, 1), 480),
        exam('已结束', monday, 480),
        exam('正在考试', monday, 540),
        exam('待考', monday, 600),
        Agenda(title: '普通日程', date: monday.date, span: const Span(540, 600)),
      ], monday);
      expect(exams.map((e) => e.item.title), [
        '正在考试',
        '待考',
        '跨年',
        '已结束',
        '开学',
        '下一学期',
        '上学期',
        '早期',
      ]);
      expect(exams.first.status, ExamStatus.ongoing);
      expect(exams[3].status, ExamStatus.ended);
      expect(exams[2].term, (year: 2026, semester: 1));
      expect(exams[5].term, (year: 2026, semester: 2));
      expect(exams.last.term, (year: 2025, semester: 1));
    },
  );
  testWidgets(
    'exam management opens direct editing and supports deleting and adding a manual exam',
    (t) async {
      setup(t, const Size(390, 844));
      final model = fixture();
      addTearDown(model.dispose);
      await show(t, model, const CourseManager());
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.byTooltip('考试安排'));
      expect(find.text('待考'), findsOneWidget);
      expect(find.text('座位 15'), findsOneWidget);
      await tap(find.text('期中考试'));
      expect(find.text('编辑考试'), findsOneWidget);
      expect(find.text('科目'), findsOneWidget);
      expect(find.text('考场'), findsOneWidget);
      expect(find.text('重复'), findsNothing);
      expect(find.text('考试'), findsNothing);
      await t.scrollUntilVisible(
        find.text('删除考试'),
        240,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tap(find.text('删除考试'));
      await tap(find.text('删除'));
      expect(model.library.agenda, isEmpty);
      await tap(find.text('添加第一场考试'));
      await t.enterText(find.byType(TextField).at(0), '英语听力');
      await t.enterText(find.byType(TextField).at(1), 'A102');
      await t.enterText(find.byType(TextField).at(2), '07');
      await tap(find.byTooltip('保存'));
      final saved = model.library.agenda.single;
      expect(saved.exam, isTrue);
      expect(saved.seat, '07');
      expect(saved.span.toString(), '09:00-10:00');
      expect(find.text('A102 座位 07'), findsOneWidget);
      expect(model.entries(monday.date).any((e) => e.agenda == saved), isTrue);
      await close(t);
    },
  );
  for (final size in const [Size(320, 512), Size(1024, 728)]) {
    testWidgets('exam rows wrap at $size with double text size', (t) async {
      setup(t, size);
      final m = fixture(language: 4, dark: true);
      addTearDown(m.dispose);
      m.setAgenda(
        Agenda(
          title: 'Long exam name with practical and oral components',
          date: monday.date,
          span: const Span(510, 600),
          room: 'Engineering Lab B302',
          seat: '24',
        ),
      );
      await show(t, m, const ExamSchedule(), scale: 2);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await close(t);
    });
  }
}
