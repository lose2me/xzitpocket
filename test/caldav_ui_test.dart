import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/caldav_settings.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/caldav.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';
import 'support_caldav.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  Future<void> open(
    WidgetTester t,
    DavFixture f, {
    Size size = const Size(390, 900),
    double scale = 1,
  }) async {
    setup(t, size);
    await show(t, f.app, CalDavPage(sync: f.sync), scale: scale);
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String name) async {
    final item = find.text(name).last;
    await t.ensureVisible(item);
    await t.pumpAndSettle();
    await t.tap(item);
    await t.pumpAndSettle();
  }

  testWidgets(
    'test connection selects a calendar, server changes erase the password, clear removes the saved login',
    (t) async {
      final f = DavFixture();
      await open(t, f);
      final fields = find.byType(TextField);
      expect(t.widget<TextField>(fields.at(2)).obscureText, isTrue);
      expect(t.widget<NexioButton>(find.byType(NexioButton)).onPressed, isNull);
      for (final (i, value) in [
        'dav.example',
        'test-user',
        'test-password',
      ].indexed) {
        await t.enterText(fields.at(i), value);
      }
      await t.tap(find.byTooltip('测试连接'));
      await t.pumpAndSettle();
      expect(f.network.methods, ['PROPFIND']);
      expect(find.text('同步日历'), findsOneWidget);
      expect(find.byTooltip('已连接'), findsOneWidget);
      expect(find.text('秋季课程'), findsOneWidget);
      expect(
        t.widget<NexioButton>(find.byType(NexioButton)).onPressed,
        isNotNull,
      );
      await t.enterText(fields.first, 'other.example');
      await t.pumpAndSettle();
      expect(t.widget<TextField>(fields.at(2)).controller!.text, isEmpty);
      expect(find.text('秋季课程'), findsNothing);
      expect(t.widget<NexioButton>(find.byType(NexioButton)).onPressed, isNull);
      await t.drag(find.byType(CustomScrollView), const Offset(0, -540));
      await t.pumpAndSettle();
      await tap(t, '清除连接');
      await tap(t, '取消');
      expect(f.vault.record, isNotNull);
      await tap(t, '清除连接');
      await tap(t, '清除');
      expect(f.vault.record, isNull);
      expect(find.text('清除连接'), findsNothing);
      await close(t);
    },
  );
  testWidgets(
    'scheduled frequency animates, chooses a new interval and pauses on close',
    (t) async {
      final f = DavFixture();
      f.app.schedule.courses = [
        Course(name: '测试', day: 1, weeks: [1]),
      ];
      await open(t, f, size: const Size(360, 780));
      expect(find.text('导入频率'), findsNothing);
      final row = find.text('定时导入');
      await t.tap(row);
      await t.pump();
      await t.pump(const Duration(milliseconds: 80));
      final mid = t.getTopLeft(find.text('上次导入')).dy;
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.text('上次导入')).dy, greaterThan(mid));
      expect(f.sync.history.hours, 24);
      await t.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await t.pumpAndSettle();
      await tap(t, '导入频率');
      await tap(t, '每 6 小时');
      expect(f.sync.history.hours, 6);
      await tap(t, '定时导入');
      expect(f.sync.history.hours, 0);
      expect(find.text('导入频率'), findsNothing);
      await close(t);
    },
  );
  testWidgets(
    'preview requires confirmation, cancellation writes nothing and repeating import does not duplicate courses',
    (t) async {
      final f = DavFixture();
      await f.activate(hours: 0);
      await open(t, f);
      for (final choice in ['取消', '导入', '导入']) {
        await t.tap(find.text('开始导入'));
        for (var i = 0; i < 100 && find.text('确认导入').evaluate().isEmpty; i++) {
          await t.pump(const Duration(milliseconds: 16));
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
        }
        await t.pumpAndSettle();
        expect(find.text('确认导入'), findsOneWidget);
        expect(find.textContaining('将写入 1 门课程（3 条日程）'), findsOneWidget);
        await tap(t, choice);
        expect(f.app.schedule.courseCount, choice == '取消' ? 0 : 1);
      }
      expect(f.sync.history.counts, [0, 0, 0]);
      expect(f.network.methods, hasLength(3));
      await close(t);
    },
  );
  testWidgets(
    'stored settings and long errors fit narrow landscape, phone and tablet with enlarged text',
    (t) async {
      for (final (size, language) in [
        (const Size(320, 640), 4),
        (const Size(780, 360), 3),
        (const Size(1024, 768), 0),
      ]) {
        final f = DavFixture();
        f.app.prefs['language'] = language;
        f.app.library.add(Schedule(name: '备用的很长课表名称用于确认窄屏换行'));
        await f.activate(hours: 168);
        f.sync.failed(calDavProblem(const FormatException()));
        await open(t, f, size: size, scale: 1.5);
        final clear = find.text(Strings.translate(language, '清除连接'));
        await t.scrollUntilVisible(
          clear,
          220,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(clear.hitTestable(), findsOneWidget);
        await close(t);
      }
    },
  );
}
