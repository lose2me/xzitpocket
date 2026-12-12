import 'dart:async';
import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xzitpocket/models/academic.dart';
import 'package:xzitpocket/pages/tools/exam_query_page.dart';
import 'package:xzitpocket/pages/tools/tools_page.dart';
import 'package:xzitpocket/providers/config_provider.dart';
import 'package:xzitpocket/services/preferences_storage.dart';
import 'package:xzitpocket/services/tools_data_manager.dart';
import 'package:xzitpocket/ui/app_page.dart';
import 'package:xzitpocket/ui/app_skeleton.dart';
import 'package:xzitpocket/utils/snackbar_helper.dart';

import 'tool_test_app.dart';

ExamResult _exams(String title) => ExamResult(
  studentId: '123',
  exams: [
    ExamItem(
      courseId: '1',
      title: title,
      time: '待定',
      location: '教学楼',
      campus: '',
      seat: '',
      examName: '',
      teacher: '',
      className: '',
      college: '',
      credit: '',
      examType: '',
      note: '',
      isResit: false,
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('long exam titles stay on one line beside the location', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    const title = '工程数学与计算机程序设计基础综合实践课程期末考试';
    final result = _exams(title);
    await tester.pumpWidget(
      toolTestApp(
        home: ExamQueryPage(result: result, onRefresh: () async => result),
      ),
    );
    await tester.pumpAndSettle();

    final subject = find.text(title);
    final text = tester.widget<Text>(subject);
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);
    expect(
      tester.renderObject<RenderParagraph>(subject).didExceedMaxLines,
      isTrue,
    );
    expect(
      tester.getRect(subject).right,
      lessThan(tester.getRect(find.text('教学楼')).left),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'opens cached exams while a refresh is pending and keeps them offline',
    (tester) async {
      final raw = jsonEncode(_exams('高等数学').toJson());
      SharedPreferences.setMockInitialValues({
        'student_id': '123',
        'exam_cache': raw,
        'exam_cache_time': 1,
      });
      final prefs = PreferencesStorage();
      await prefs.init();
      final manager = ToolsDataManager.instance;
      manager.clear();
      addTearDown(manager.clear);
      const connectivity = MethodChannel(
        'dev.fluttercommunity.plus/connectivity',
      );
      final messenger = tester.binding.defaultBinaryMessenger;
      final connection = Completer<List<String>>();
      var probes = 0;
      messenger.setMockMethodCallHandler(connectivity, (call) {
        probes++;
        return connection.future;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(connectivity, null));

      // Simulate a service-tab refresh still in progress. The route must work
      // even when only the persisted copy has been restored.
      final pending = manager.refreshExam('123', prefs);
      manager.examLoading = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [preferencesStorageProvider.overrideWithValue(prefs)],
          child: toolTestApp(home: const ToolsPage()),
        ),
      );
      await tester.tap(find.text('考试安排'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(ExamQueryPage), findsOneWidget);
      expect(find.text('高等数学'), findsOneWidget);
      expect(find.byType(AppSkeleton), findsNothing);
      expect(probes, 1);

      manager.examLoading = false;
      connection.complete(['none']);
      await tester.pumpAndSettle();
      expect(await pending, isNull);
      expect(find.text('高等数学'), findsOneWidget);
      expect(find.text('刷新失败，当前显示缓存'), findsOneWidget);
      expect(prefs.getExamCache(), raw);
    },
  );

  testWidgets(
    'new data replaces cached results only after the refresh completes',
    (tester) async {
      final response = Completer<ExamResult?>();
      await tester.pumpWidget(
        toolTestApp(
          home: ExamQueryPage(
            result: _exams('高等数学'),
            onRefresh: () => response.future,
          ),
        ),
      );
      expect(find.text('高等数学'), findsOneWidget);
      expect(find.byType(AppSkeleton), findsNothing);
      response.complete(_exams('大学英语'));
      await tester.pumpAndSettle();
      expect(find.text('高等数学'), findsNothing);
      expect(find.text('大学英语'), findsOneWidget);
    },
  );

  testWidgets('an empty cache is a result, not a loading placeholder', (
    tester,
  ) async {
    final response = Completer<ExamResult?>();
    await tester.pumpWidget(
      toolTestApp(
        home: ExamQueryPage(
          result: ExamResult(exams: []),
          onRefresh: () => response.future,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('暂无考试安排'), findsOneWidget);
    expect(find.byType(AppSkeleton), findsNothing);
    response.complete(_exams('大学英语'));
    await tester.pumpAndSettle();
    expect(find.text('大学英语'), findsOneWidget);
  });

  testWidgets('no cache shows loading then offers retry on failure', (
    tester,
  ) async {
    final response = Completer<ExamResult?>();
    var calls = 0;
    await tester.pumpWidget(
      toolTestApp(
        home: ExamQueryPage(
          result: null,
          onRefresh: () async =>
              ++calls == 1 ? await response.future : _exams('大学英语'),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(AppSkeleton), findsOneWidget);
    response.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('考试安排加载失败'), findsOneWidget);
    expect(find.text('暂无考试安排'), findsNothing);
    await tester.drag(
      find.byType(AppRefreshIndicator).last,
      const Offset(0, 350),
    );
    await tester.pumpAndSettle();
    expect(find.text('大学英语'), findsOneWidget);
    expect(calls, 2);
    dismissAppSnackBar();
  });

  test('does not restore a previous account’s exam cache', () async {
    SharedPreferences.setMockInitialValues({
      'student_id': '456',
      'exam_cache': jsonEncode(_exams('高等数学').toJson()),
    });
    final prefs = PreferencesStorage();
    await prefs.init();
    final manager = ToolsDataManager.instance;
    manager.clear();
    addTearDown(manager.clear);
    expect(manager.cachedExams(prefs), isNull);
    manager.exams = _exams('大学英语');
    expect(manager.cachedExams(prefs), isNull);
  });
}
