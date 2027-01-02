import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/data/local_snapshot.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/data/backups.dart';
import 'package:xzitpocket/data/backup_folder.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/course_groups.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/main.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/webdav.dart';
import 'package:xzitpocket/ui/editor.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/schedule_card.dart';
import 'package:xzitpocket/ui/settings.dart';
import 'package:xzitpocket/ui/welcome/backdrop.dart';

void prepareInput(WidgetTester tester) {
  // An unconfigured Harmony emulator can present its IME consent UI
  // on focus. Keep text injection inside Flutter during the test.
  if (Platform.operatingSystem == 'ohos' &&
      !tester.testTextInput.isRegistered) {
    tester.testTextInput.register();
    addTearDown(tester.testTextInput.unregister);
  }
}

/// Use an isolated library and a temporary directory. This test may also run
/// on a developer's own phone and must not mutate any existing timetable.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the host accepts short and multiline status messages', (
    _,
  ) async {
    const device = Device();
    await device.toast('短提示');
    await device.toast('第一行\n第二行', longDuration: true);
  });
  testWidgets('course names use Chinese collation and stable numeric runs', (
    tester,
  ) async {
    final names = ['体育10', '英语口语', 'Draft', '高等数学', '体育02', '物理实验', '体育2'];
    expect(await sortCourseNames(names, const Device().chineseRanks), [
      '高等数学',
      '体育02',
      '体育2',
      '体育10',
      '物理实验',
      '英语口语',
      'Draft',
    ]);
    final ranks = await const Device().chineseRanks([
      'Physics',
      'physics',
      '体育',
    ]);
    expect(ranks[0], ranks[1]);
    expect(ranks[2], lessThan(ranks[0]));
  });

  testWidgets(
    'PR 136 settings search retains input after opening a result and supports clearing',
    (tester) async {
      prepareInput(tester);
      await Strings.load();
      final model = AppModel(
        persistent: false,
        preferences: {
          'language': 0,
          'onboarded': true,
          'weather': false,
          'haptic': false,
        },
      );
      addTearDown(model.dispose);
      await tester.pumpWidget(NexioApp(model: model));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate((w) => w is NexioPress && w.label == '设置').first,
      );
      await tester.pumpAndSettle();
      final search = find.descendant(
        of: find.byType(NexioSearch),
        matching: find.byType(TextField),
      );
      final split = find.byType(ScheduleSettings).evaluate().isNotEmpty;
      expect(search, findsOneWidget);
      Future<void> typeQuery(String value) async {
        // A native IME may leave the test binding's last editable cached.
        // Tap again after returning, just as a user does to reopen the keyboard.
        await tester.tap(search);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(search).focusNode!.hasFocus, isTrue);
        await tester.enterText(search, value);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(search).controller!.text, value);
      }

      await typeQuery(' WebDaV ');
      expect(find.text('课程提醒'), findsNothing);
      expect(find.text('备份与同步/备份/WebDAV 云同步'), findsOneWidget);
      await tester.tap(find.text('WebDAV 云同步'));
      await tester.pumpAndSettle();
      final editor = find.byType(WebDavPage);
      expect(editor, findsOneWidget);
      final address = find
          .descendant(of: editor, matching: find.byType(TextField))
          .first;
      expect(address.hitTestable(), findsOneWidget);
      if (split) {
        expect(
          tester.getTopLeft(editor).dx,
          greaterThan(tester.getTopRight(search).dx),
        );
      }
      if (!split) {
        expect(search.hitTestable(), findsNothing);
        if (Platform.isIOS) {
          final size = tester.getSize(find.byType(SettingsPage));
          // Use the edge recognizer on iPhone. The iPad keeps both panes.
          await tester.dragFrom(
            Offset(2, size.height * .45),
            Offset(size.width * .85, 0),
            touchSlopX: 24,
          );
        } else {
          await tester.binding.handlePopRoute();
        }
        await tester.pumpAndSettle();
      }
      expect(tester.widget<TextField>(search).controller!.text, ' WebDaV ');
      await tester.tap(find.byTooltip('清除搜索内容'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(tester.widget<TextField>(search).focusNode!.hasFocus, isTrue);
      await typeQuery('not-a-setting');
      expect(find.text('未找到相关设置'), findsOneWidget);
      await tester.tap(find.byTooltip('取消').first);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(find.text('课表管理'), findsWidgets);
      expect(find.text('课程提醒'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    '#139 course details reopen the editor after cancelling and saving in each material',
    (t) async {
      prepareInput(t);
      await Strings.load();
      final date = DateTime(2026, 12, 21);
      final course = Course(name: '高等数学', day: 1, weeks: [1, 2]);
      final m = AppModel(
        persistent: false,
        clock: () => date.add(const Duration(hours: 7)),
        preferences: {
          'language': 0,
          'onboarded': true,
          'weather': false,
          'haptic': false,
        },
        data: Library(
          schedules: [
            Schedule(start: date, courses: [course]),
          ],
        ),
      );
      addTearDown(m.dispose);
      await t.pumpWidget(NexioApp(model: m));
      Future<void> tap(Finder finder) async {
        await t.tap(finder.hitTestable().first);
        await t.pumpAndSettle();
      }

      final editor = find.byType(EntryEditor);
      final name = find
          .descendant(of: editor, matching: find.byType(TextField))
          .first;
      for (final material in GlassMaterial.values) {
        m.put('material', material.index);
        await t.pumpAndSettle();
        for (final save in [false, true]) {
          final previous = m.schedule.courses.single.name;
          await tap(
            find.byWidgetPredicate(
              (w) => w is ScheduleCard && w.block.first.title == previous,
            ),
          );
          await tap(find.text('编辑'));
          expect(editor, findsOneWidget);
          expect(t.widget<TextField>(name).controller!.text, previous);
          final next = '高等数学 ${material.index + 1}';
          await t.enterText(name, save ? next : '草稿');
          await t.pump();
          await tap(find.byTooltip(save ? '保存' : '取消'));
          expect(editor, findsNothing);
          expect(m.schedule.courses.single.id, course.id);
          expect(m.schedule.courses.single.name, save ? next : previous);
          expect(t.takeException(), isNull);
        }
      }
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('a background save captures the library before the next edit', (
    t,
  ) async {
    final monday = DateTime(2026, 12, 21);
    final data = Library(
      agenda: [
        for (int i = 0; i < 1200; i++)
          Agenda(
            id: 'id-$i',
            title: '日程 $i',
            date: monday.addDays(i),
            span: const Span(600, 680),
          ),
      ],
    );
    final prefs = <String, dynamic>{'dayTimeline': true};
    final snapshot = LocalSnapshot(data, prefs, {'widget-old.png'});
    final pending = snapshot.encode();
    data.agenda.removeLast();
    prefs['dayTimeline'] = false;
    final saved = LocalSnapshot.decode(await pending);
    expect(saved.library.agenda.last.id, 'id-1199');
    expect(saved.prefs['dayTimeline'], isTrue);
    expect(saved.previousImages, {'widget-old.png'});
    final next = LocalSnapshot.decode(await snapshot.encode());
    expect(next.library.agenda.last.id, 'id-1198');
    expect(next.prefs['dayTimeline'], isFalse);
  });

  testWidgets('native channel, local backup and onboarding through settings', (
    tester,
  ) async {
    prepareInput(tester);
    const device = Device();
    final dir = await (await device.files()).createTemp('verification-');
    addTearDown(() => dir.delete(recursive: true));
    await device.load();
    // Query capability only. Do not list or modify any previously granted folder.
    final access = await FolderBackups.status(device);
    if (Platform.isAndroid || Platform.isIOS) expect(access.supported, isTrue);
    if (access.folder != null) expect(access.folder!.label, isNotEmpty);
    final now = DateTime(2026, 12, 21, 8, 30);
    final data = Library(
      schedules: [
        Schedule(
          start: now.date,
          courses: [
            Course(
              name: '高等数学',
              room: 'A101',
              teacher: '王老师',
              day: 1,
              first: 1,
              last: 2,
              weeks: [1, 3],
            ),
            Course(
              name: '计算机基础',
              room: 'B202',
              day: 3,
              first: 3,
              last: 4,
              weeks: [1, 2],
            ),
            Course(
              name: '英语口语',
              room: 'C105',
              day: 4,
              first: 5,
              last: 6,
              weeks: [1, 4],
            ),
          ],
        ),
      ],
    );
    final repo = LocalBackups(dir);
    final key = await repo.create(Archive(data));
    final saved = await repo.read(key);
    expect(saved.library.active.courses, hasLength(3));
    final model = AppModel(
      data: saved.library,
      persistent: false,
      preferences: {'language': 0, 'weather': false},
      clock: () => now,
    )..files = dir;
    await Strings.load();
    await tester.pumpWidget(NexioApp(model: model));
    Future<void> settle() async {
      await tester.pump();
      // The two illuminated pages keep animating after the entrance.
      if (find.byType(WelcomeBackdrop).evaluate().isNotEmpty) {
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();
        if (find.byType(WelcomeBackdrop).evaluate().isNotEmpty) return;
      }
      await tester.pumpAndSettle(
        const Duration(milliseconds: 120),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 12),
      );
    }

    Future<void> tap(Finder target) async {
      await tester.tap(target.first);
      await settle();
    }

    Finder press(String label) =>
        find.byWidgetPredicate((w) => w is NexioPress && w.label == label);
    await settle();
    await tap(press('继续'));
    expect(find.text('设置语言'), findsOneWidget);
    await tap(find.text('继续'));
    expect(find.text('协议与声明'), findsOneWidget);
    await tap(find.textContaining('我已阅读'));
    await tap(find.text('继续'));
    expect(find.text('基础设置'), findsOneWidget);
    await tap(find.text('继续'));
    await tap(find.text('开始使用'));
    expect(find.byType(Home), findsOneWidget);
    expect(find.text('第1周'), findsOneWidget);
    final weekPages = find.descendant(
      of: find.byKey(const ValueKey('home-page-1')),
      matching: find.byType(PageView),
    );
    await tester.drag(weekPages, const Offset(-1000, 0));
    await settle();
    expect(find.text('第1周'), findsNothing);
    await tap(find.bySemanticsLabel('课程表'));
    expect(find.text('第1周'), findsOneWidget);
    final dock = find.byKey(const ValueKey('phone-navigation'));
    if (dock.evaluate().isNotEmpty) {
      await tester.drag(weekPages, const Offset(-1000, 0));
      await settle();
      final now = find.byTooltip('回到本周');
      final lens = find.ancestor(of: now, matching: find.byType(SoftGlass));
      expect(tester.getCenter(lens).dx, closeTo(tester.getCenter(dock).dx, .1));
      expect(tester.getTopLeft(dock).dy - tester.getBottomLeft(lens).dy, 12);
      expect(tester.widget<SoftGlass>(lens).shadow, isFalse);
      expect(
        find.descendant(of: lens, matching: find.byType(ImageFiltered)),
        findsNothing,
      );
      await tap(now);
      expect(find.text('第1周'), findsOneWidget);
      expect(now, findsNothing);
    }
    await tap(find.bySemanticsLabel('今日'));
    await tap(press('添加'));
    final editor = find.byType(EntryEditor);
    final name = find
        .descendant(of: editor, matching: find.byType(TextField))
        .first;
    Finder tab(String label) =>
        find.descendant(of: editor, matching: find.text(label));
    await tester.enterText(name, '选修课草稿');
    await tap(tab('日程'));
    expect(tester.widget<TextField>(name).controller!.text, isEmpty);
    await tester.enterText(name, '图书馆自习');
    await tap(tab('课程'));
    expect(tester.widget<TextField>(name).controller!.text, '选修课草稿');
    await tap(tab('日程'));
    expect(tester.widget<TextField>(name).controller!.text, '图书馆自习');
    await tap(find.byTooltip('保存'));
    expect(model.library.agenda.single.title, '图书馆自习');
    await tap(press('设置'));
    expect(find.byType(SettingsPage), findsOneWidget);
    await tap(find.text('课表管理'));
    final previousStart = model.schedule.start;
    await tap(find.text('开始上课日期'));
    expect(find.byType(NexioDatePicker), findsOneWidget);
    final wheel = find
        .descendant(
          of: find.byType(NexioDatePicker),
          matching: find.byType(ListWheelScrollView),
        )
        .last;
    await tester.drag(wheel, const Offset(0, -122));
    await settle();
    expect(
      tester
          .widget<NexioDatePicker>(find.byType(NexioDatePicker))
          .controller
          .value,
      isNot(previousStart),
    );
    await tap(find.text('取消'));
    expect(model.schedule.start, previousStart);
    await tap(find.text('课表节数'));
    expect(find.text('课表节数设置'), findsOneWidget);
    await tap(find.text('确定'));
    expect(model.schedule.routine.count, 12);
    await tester.pumpWidget(const SizedBox.shrink());
    model.dispose();
  });
}
