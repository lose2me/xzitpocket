import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/services.dart';
import 'package:xzitpocket/ui/about/license.dart';
import 'package:xzitpocket/ui/about/privacy.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  test('lazy sections retain the entire license and all 18 clauses', () async {
    final source = await rootBundle.loadString('LICENSE', cache: false);
    final sections = licenseSections(source);
    final reconstructed = [
      sections.first.$2,
      for (final (title, body) in sections.skip(1)) ...[title, body],
    ].join('\n');
    String normalize(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
    expect(normalize(reconstructed), normalize(source));
    expect(sections[1].$1, 'Preamble');
    expect(sections[1].$2, contains('free, copyleft license for software'));
    expect(sections[2].$1, 'TERMS AND CONDITIONS');
    expect(sections[2].$2, startsWith('0. Definitions.'));
    for (var number = 1; number <= 17; number++) {
      expect(sections[2 + number].$1, startsWith('$number. '));
    }
    expect(
      sections.last.$2,
      contains('Copyright (C) <year>  <name of author>'),
    );
    expect(sections.last.$1, 'How to Apply These Terms to Your New Programs');
  });

  testWidgets('the license text and dependency notices remain reachable', (
    t,
  ) async {
    setup(t, const Size(320, 640));
    final m = fixture(language: 4);
    addTearDown(m.dispose);
    await show(t, m, const OpenSourcePage(), scale: 1.5);
    await t.pumpAndSettle();
    expect(find.text('Nexio Schedule Open Source License'), findsOneWidget);
    final list = find.byType(CustomScrollView);
    for (final target in ['Third-party licenses', '3. Preamble']) {
      final label = find.text(target);
      await t.dragUntilVisible(label, list, const Offset(0, -240));
      await Scrollable.ensureVisible(t.element(label), alignment: .5);
      await t.pumpAndSettle();
      expect(label.hitTestable(), findsOneWidget);
    }
    await close(t);
  });

  for (var i = 0; i < languages.length; i++) {
    testWidgets('reading the ${codes[i]} policy does not grant consent', (
      t,
    ) async {
      setup(t, i.isEven ? const Size(320, 640) : const Size(1080, 740));
      final m = fixture(language: i, dark: i.isOdd);
      addTearDown(m.dispose);
      expect(m.session.active, isFalse);
      await show(t, m, const PrivacyPage(), scale: 1.5);
      String tr(String key) => Strings.translate(i, key);
      expect(find.text(tr('Nexio 课程表 隐私政策')), findsOneWidget);
      expect(
        find.textContaining('${NexioSession.policyVersion}\n'),
        findsOneWidget,
      );
      final list = find.byType(CustomScrollView);
      for (final key in [
        '备份文件是可读的 JSON 数据，请保存在可信的位置。壁纸文件和设备权限不会迁移。',
        '设备标识',
        'WebDAV 云同步',
        'WebDAV 地址、目录、用户名和应用密码由系统在本机加密保存，不写入课表备份。验证后，打开备份页会读取云端备份列表。只有你主动备份时才会上传课表。修改地址会清空密码。断开连接可删除本机配置。',
        '问题反馈与日志',
      ]) {
        final heading = find.text(tr(key));
        await t.dragUntilVisible(heading, list, const Offset(0, -340));
        await t.pumpAndSettle();
        expect(heading, findsOneWidget);
      }
      expect(m.session.active, isFalse);
      await close(t);
    });
  }
}
