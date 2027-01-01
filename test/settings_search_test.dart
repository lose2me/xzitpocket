import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/ui/ai.dart';
import 'package:xzitpocket/ui/empty_state.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/settings.dart';
import 'package:xzitpocket/ui/settings_icon.dart';
import 'package:xzitpocket/ui/settings_search.dart';
import 'package:xzitpocket/ui/transfer.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  test(
    'model search only lists fields available for the selected provider',
    () {
      List<String> fields(String provider) => SettingTopic.forPage(
        SettingsSymbol.assistant,
        androidApi: 36,
        weather: false,
        aiProvider: provider,
      ).map((t) => t.title).toList();
      expect(fields('free'), contains('免费额度'));
      expect(fields('free'), isNot(contains('API key')));
      expect(fields('glm'), containsAll(['模型名', 'API key', '测试']));
      expect(fields('glm'), isNot(contains('接口地址')));
      expect(fields('custom'), contains('接口地址'));
    },
  );
  test(
    'scope omits platform features, disabled data sources and removed destinations',
    () {
      Set<String> index(int androidApi, bool weather) => {
        for (final icon in SettingsSymbol.values)
          for (final item in SettingTopic.forPage(
            icon,
            androidApi: androidApi,
            weather: weather,
          ))
            item.title,
      };
      final base = index(0, false);
      final full = index(36, true);
      for (final label in [
        '导出到手环',
        '导出到安卓手表',
        '自动开启勿扰',
        '预测性返回动画',
        '隐藏后台',
        '莫奈取色',
        '天气',
      ]) {
        expect(base, isNot(contains(label)));
        expect(full, contains(label));
      }
      expect(base, containsAll(['显示天气', '天气数据源', '浅色模式', '深色模式']));
      expect(base, isNot(contains('电池优化')));
      expect(index(28, true), contains('自启动权限'));
      expect(index(30, true), isNot(contains('精确闹钟权限')));
      expect(index(31, true), contains('精确闹钟权限'));
      expect(index(33, true), isNot(contains('预测性返回动画')));
      expect(index(35, true), isNot(contains('实况通知权限')));
      expect(full, contains('实况通知权限'));
      expect(
        full,
        containsAll(['应用内反馈', '前往GitHub反馈', '查看开发进度', '加入频道', '加入交流群']),
      );
      expect(full, containsAll(['自动检查更新', '更新通道', '下载源', '更新提醒', '更新日志']));
      for (final removed in ['AI 教务导入', '学校适配', '日志上报']) {
        expect(full, isNot(contains(removed)));
      }
    },
  );

  final field = find.descendant(
    of: find.byType(NexioSearch),
    matching: find.byType(TextField),
  );
  Future<void> start(WidgetTester t, Size size) async {
    setup(t, size);
    final model = fixture();
    addTearDown(model.dispose);
    await show(t, model, const SettingsPage());
    await t.pumpAndSettle();
  }

  Future<void> type(WidgetTester t, String text) async {
    await t.enterText(field, text);
    await t.pumpAndSettle();
  }

  testWidgets(
    'entering search folds the title smoothly and cancel leaves it folded',
    (t) async {
      await start(t, const Size(360, 780));
      final y = t.getCenter(field).dy;
      await t.tap(field);
      await t.pump();
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(y - t.getCenter(field).dy, inInclusiveRange(20, 33));
      expect(find.byType(AppProgressiveBlur), findsNothing);
      await t.pumpAndSettle();
      final top = t.getCenter(field).dy;
      expect(y - top, closeTo(43.5, .5));
      expect(find.byType(AppProgressiveBlur), findsNothing);
      await t.tap(find.byTooltip('取消'));
      await t.pumpAndSettle();
      expect(t.getCenter(field).dy, top);
      final header = find.byType(SettingsSearchHeader);
      expect(
        find.descendant(of: header, matching: find.byType(SoftGlass)),
        findsNothing,
      );
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, 140));
      await t.pumpAndSettle();
      expect(t.getCenter(field).dy, y);
      await close(t);
    },
  );

  testWidgets('paths, search gaps and empty state follow the visible header', (
    t,
  ) async {
    await start(t, const Size(360, 780));
    double gapToCard() =>
        t.getTopLeft(find.byType(NexioCard).first).dy -
        t.getBottomLeft(field).dy;
    expect(gapToCard(), closeTo(18, .1));
    await type(t, 'ICS');
    expect(gapToCard(), closeTo(22, .1));
    expect(find.text('导入导出/文件/ICS 文件导入'), findsOneWidget);
    await type(t, '口令');
    expect(find.text('导入导出/口令/分享口令导入'), findsOneWidget);
    expect(find.text('导入导出/导出课表/口令分享导出'), findsOneWidget);
    await type(t, 'qqqxyz');
    expect(t.getCenter(find.byType(PageEmptyState)).dy, closeTo(780 * .46, 1));
    await close(t);
  });

  testWidgets('search highlights every match and preserves original case', (
    t,
  ) async {
    setup(t, const Size(360, 780));
    final model = fixture();
    addTearDown(model.dispose);
    await show(
      t,
      model,
      Scaffold(
        body: SettingsResults(
          query: 'ai',
          androidApi: 0,
          pages: const {SettingsSymbol.about: 'AI and Ai'},
          onOpen: (_, _) {},
        ),
      ),
    );
    final label = t.widget<Text>(find.text('AI and Ai')).textSpan! as TextSpan;
    final spans = label.children!.whereType<TextSpan>();
    expect(spans.where((s) => s.style?.color == nexioBlue).map((s) => s.text), [
      'AI',
      'Ai',
    ]);
    await close(t);
  });

  testWidgets('quickly reversing the search keeps typing in the same field', (
    t,
  ) async {
    await start(t, const Size(350, 800));
    final width = t.getSize(field).width;
    final editor = t.state<EditableTextState>(find.byType(EditableText));
    await t.tap(field);
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(t.getSize(field).width, inExclusiveRange(width - 57, width));
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(milliseconds: 45));
    expect(find.byTooltip('取消').hitTestable(), findsNothing);
    await t.tap(field);
    await type(t, 'ICS');
    expect(t.state<EditableTextState>(find.byType(EditableText)), same(editor));
    expect(editor.widget.focusNode.hasFocus, isTrue);
    expect(t.getSize(field).width, closeTo(width - 57, .5));
    await t.tap(find.byTooltip('取消'));
    await t.pumpAndSettle();
    expect(t.getSize(field).width, width);
    expect(editor.widget.focusNode.hasFocus, isFalse);
    expect(editor.widget.controller.text, isEmpty);
    await close(t);
  });

  testWidgets('large type leaves room for cancel and clear on a narrow phone', (
    t,
  ) async {
    setup(t, const Size(320, 760));
    final model = fixture();
    addTearDown(model.dispose);
    await show(t, model, const SettingsPage(), scale: 1.8);
    await type(t, 'ICS');
    final cancel = find.byTooltip('取消');
    expect(cancel.hitTestable(), findsOneWidget);
    expect(find.byTooltip('清除搜索内容').hitTestable(), findsOneWidget);
    expect(t.getRect(field).right, lessThan(t.getRect(cancel).left));
    expect(t.getSize(cancel).height, closeTo(t.getSize(field).height, 2));
    await t.tap(cancel);
    await t.pumpAndSettle();
    expect(cancel, findsNothing);
    await close(t);
  });

  testWidgets(
    'grouped AI matches preserve both paths and restore the query on return',
    (t) async {
      await start(t, const Size(390, 910));
      await type(t, '  ai  ');
      expect(find.text('AI 文本导入'), findsNWidgets(2));
      expect(find.text('通知精简缩略语'), findsOneWidget);
      expect(find.text('MCP 服务'), findsOneWidget);
      expect(find.text('AI 教务导入'), findsNothing);
      final rich =
          t.widget<Text>(find.text('AI 文本导入').first).textSpan! as TextSpan;
      expect(rich.children![1].style?.color, nexioBlue);
      for (final (i, path) in [
        'AI 功能/功能入口/AI 文本导入',
        '导入导出/导入方式/AI 文本导入',
      ].indexed) {
        await t.tap(find.text(path));
        await t.pumpAndSettle();
        expect(
          i == 0 ? find.byType(AiPage) : find.byType(TransferPage),
          findsOneWidget,
        );
        expect(find.text('AI 文本导入').hitTestable(), findsOneWidget);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(t.widget<TextField>(field).controller!.text, '  ai  ');
      }
      await t.tap(find.byTooltip('清除搜索内容'));
      await t.pumpAndSettle();
      expect(find.byTooltip('取消').hitTestable(), findsOneWidget);
      expect(find.text('AI 文本导入'), findsNothing);
      expect(t.widget<TextField>(field).controller!.text, isEmpty);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byTooltip('取消'), findsNothing);
      expect(find.text('课表管理').hitTestable(), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'compact search stays pinned and opens a specific result on the export tab',
    (t) async {
      await start(t, const Size(320, 476));
      final scroll = find.byType(CustomScrollView).first;
      final lens = find.descendant(
        of: find.byType(SettingsSearchHeader),
        matching: find.byType(SoftGlass),
      );
      expect(lens, findsNothing);
      await t.drag(scroll, const Offset(0, -500));
      await t.pumpAndSettle();
      expect(field.hitTestable(), findsOneWidget);
      expect(t.widget<SoftGlass>(lens).control, GlassControl.bar);
      final offset = t.getTopLeft(find.text('关于应用')).dy;
      final searchTop = t.getTopLeft(field).dy;
      await type(t, 'ICS');
      expect(t.getTopLeft(field).dy, searchTop);
      final bar = t
          .widgetList<SoftGlass>(lens)
          .singleWhere((glass) => glass.control == GlassControl.bar);
      expect(bar.material, isNot(GlassMaterial.solid));
      expect(find.text('导入导出/导出格式/ICS 格式导出'), findsOneWidget);
      await t.tap(find.text('ICS 格式导出'));
      await t.pumpAndSettle();
      expect(find.text('ICS 格式导出').hitTestable(), findsOneWidget);
      expect(find.text('ICS 文件导入'), findsNothing);
      expect(t.getCenter(find.text('ICS 格式导出')).dy, inExclusiveRange(65, 430));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('取消'));
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.text('关于应用')).dy, closeTo(offset, 1));
      await close(t);
    },
  );

  testWidgets(
    'tablet keeps the search and switches between the two transfer tabs',
    (t) async {
      await start(t, const Size(1024, 670));
      await type(t, 'ICS');
      for (final label in ['ICS 格式导出', 'ICS 文件导入', 'ICS 格式导出']) {
        await t.tap(
          find.descendant(
            of: find.byType(SettingsResults),
            matching: find.text(label),
          ),
        );
        await t.pumpAndSettle();
        final hit = find.descendant(
          of: find.byType(TransferPage),
          matching: find.text(label),
        );
        expect(hit.hitTestable(), findsOneWidget);
        expect(t.getTopLeft(hit).dx, greaterThan(380));
        expect(t.widget<TextField>(field).controller!.text, 'ICS');
      }
      await close(t);
    },
  );
}
