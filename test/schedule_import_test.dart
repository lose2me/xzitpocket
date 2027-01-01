import 'dart:async';
import 'dart:convert';
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/data/schedule_document.dart';
import 'package:xzitpocket/data/share.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/schedule_import.dart';
import 'package:xzitpocket/ui/transfer.dart';

import 'support.dart';

class _Service extends Network {
  final calls = <Uri>[];
  final responses = <Future<String> Function()>[];

  @override
  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 0,
    Duration timeout = Duration.zero,
  }) {
    calls.add(url);
    return responses.removeAt(0)();
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  Schedule incoming() => Schedule(
    name: '交换课表',
    start: monday,
    courses: [
      Course(name: '音乐鉴赏', day: 4, weeks: [1, 2, 3]),
    ],
  );

  Future<void> open(
    WidgetTester t,
    AppModel m,
    Future<void> Function(BuildContext) run, {
    bool folded = false,
  }) async {
    setup(t, folded ? const Size(750, 640) : const Size(390, 810));
    await show(
      t,
      m,
      Scaffold(
        body: Builder(
          builder: (c) =>
              TextButton(onPressed: () => run(c), child: const Text('open')),
        ),
      ),
      keyboard: folded ? 248 : 0,
      scale: folded ? 1.6 : 1,
      features: folded
          ? const [
              DisplayFeature(
                bounds: Rect.fromLTWH(364, 0, 22, 640),
                type: DisplayFeatureType.hinge,
                state: DisplayFeatureState.postureFlat,
              ),
            ]
          : const [],
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String text) async {
    final item = find.text(text).last;
    await t.ensureVisible(item);
    await t.pumpAndSettle();
    await t.tap(item);
    await t.pumpAndSettle();
  }

  Future<void> until(WidgetTester t, bool Function() ready) async {
    for (var i = 0; i < 120 && !ready(); i++) {
      await t.pump(const Duration(milliseconds: 16));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await t.pumpAndSettle();
    expect(ready(), isTrue);
  }

  testWidgets('WakeUp between the two code providers only opens a local file', (
    t,
  ) async {
    setup(t, const Size(390, 844));
    final model = fixture();
    addTearDown(model.dispose);
    final active = model.schedule;
    const device = MethodChannel('live.xuda.xzitpocket/device');
    final messenger = t.binding.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(device, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(device, null));
    await show(t, model, const TransferPage());
    final local = find.text('WakeUp 课表文件导入');
    final y = t.getCenter(local).dy;
    expect(t.getCenter(find.text('分享口令导入')).dy, lessThan(y));
    expect(t.getCenter(find.text('星链课表分享码导入')).dy, greaterThan(y));
    await t.ensureVisible(local);
    await t.pumpAndSettle();
    calls.clear();
    await t.tap(local);
    await t.pumpAndSettle();
    expect(calls, contains('readText'));
    expect(model.schedule, same(active));
    expect(find.byType(Dialog), findsNothing);
    await close(t);
  });

  testWidgets(
    'rename selects another existing schedule, cancellation and empty name never write',
    (t) async {
      final m = fixture();
      final active = m.schedule;
      final target = Schedule(name: '副课表', folder: '归档', smartWeekend: true);
      m.library.schedules.add(target);
      Future<void> present(BuildContext c) => confirmScheduleImport(
        c,
        ScheduleDocument.parse(
          jsonEncode(ShareFormat.encode(incoming())),
          active,
        ),
      );
      await open(t, m, present);
      expect(find.text('确定导入'), findsOneWidget);
      await t.enterText(find.byType(TextField), '   ');
      await t.pumpAndSettle();
      expect(
        t.widget<SheetActions>(find.byType(SheetActions)).onAccept,
        isNull,
      );
      await t.enterText(find.byType(TextField), '副课表');
      await t.pumpAndSettle();
      expect(find.textContaining('已存在同名课表「副课表」'), findsOneWidget);
      await tap(t, '取消');
      expect(m.schedule, same(active));
      expect(m.library.schedules.last, same(target));
      await tap(t, 'open');
      await t.enterText(find.byType(TextField), ' 副课表 ');
      await t.pumpAndSettle();
      await tap(t, '覆盖导入');
      await until(t, () => m.schedule != active);
      expect(m.library.schedules, hasLength(2));
      expect(m.library.schedules.first, same(active));
      expect(m.schedule.name, '副课表');
      expect(m.schedule.folder, '归档');
      expect(m.schedule.courses.single.name, '音乐鉴赏');
      await close(t);
    },
  );

  testWidgets('a hinge, keyboard and large text leave the action reachable', (
    t,
  ) async {
    final m = fixture();
    await open(
      t,
      m,
      (c) => confirmScheduleImport(c, ScheduleDocument(incoming())),
      folded: true,
    );
    expect(t.getRect(find.byType(TextField)).right, lessThanOrEqualTo(364));
    await tap(t, '确定导入');
    expect(m.library.schedules, hasLength(2));
    expect(m.schedule.name, '交换课表');
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets(
    'caption sends the code only, retries an expired share and waits for confirmation',
    (t) async {
      final m = fixture();
      final net = _Service();
      net.responses.addAll([
        () async => throw NetworkStatus(404),
        () async => jsonEncode({
          'schedule_name': '秋季',
          'schedule_data': ShareFormat.encode(incoming()),
        }),
      ]);
      await open(t, m, (c) => importByCode(c, star: false, transport: net));
      await t.enterText(find.byType(TextField), '私密课表名称\n口令：晴日\n有效期 30 分钟');
      await tap(t, '获取课表');
      expect(find.text('口令不存在或已过期'), findsOneWidget);
      expect(net.calls.single.queryParameters, {'code': '晴日'});
      await t.enterText(find.byType(TextField), '  雪天  ');
      await tap(t, '获取课表');
      await until(t, () => find.text('确定导入').evaluate().isNotEmpty);
      expect(find.text('秋季'), findsOneWidget);
      expect(net.calls.last.queryParameters, {'code': '雪天'});
      expect(m.library.schedules, hasLength(1));
      await tap(t, '确定导入');
      expect(m.schedule.name, '秋季');
      await close(t);
    },
  );

  testWidgets('a dismissed StarLink request cannot open a late dialog', (
    t,
  ) async {
    final m = fixture();
    final net = _Service();
    final response = Completer<String>();
    net.responses.add(() => response.future);
    await open(t, m, (c) => importByCode(c, star: true, transport: net));
    await t.enterText(find.byType(TextField), 'StarLink 应用名 输入：Ab-345（分享课表）');
    await tap(t, '获取课表');
    expect(net.calls.single.pathSegments.last, 'Ab-345');
    await tap(t, '取消');
    response.complete('{"data":{"courses":[]}}');
    await t.pumpAndSettle();
    expect(find.byType(DialogPanel), findsNothing);
    expect(m.library.schedules, hasLength(1));
    await close(t);
  });
}
