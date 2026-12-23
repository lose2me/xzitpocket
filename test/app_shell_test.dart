import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/main.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/schedule_card.dart';

import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  testWidgets(
    'course edits, preferences and write errors only rebuild their consumers',
    (t) async {
      setup(t, const Size(390, 840));
      final m = fixture();
      addTearDown(m.dispose);
      await t.pumpWidget(NexioApp(model: m));
      await t.pumpAndSettle();
      MaterialApp app() => t.widget(find.byType(MaterialApp));
      final root = app();
      final home = t.state(find.byType(Home));
      m.upsert(Course(name: '新课', day: 3, weeks: [1]));
      await t.pump();
      expect(
        find.byWidgetPredicate(
          (w) => w is ScheduleCard && w.block.first.title == '新课',
        ),
        findsOneWidget,
      );
      expect(app(), same(root));
      m.put('weather', true);
      await t.pump();
      expect(app(), same(root));
      m.saveError = '未能保存到本机，请检查存储空间后重试';
      m.changed();
      await t.pump();
      expect(find.text(m.saveError!), findsOneWidget);
      expect(app(), same(root));
      m.saveError = null;
      m.changed();
      await t.pump();
      expect(find.textContaining('未能保存到本机'), findsNothing);
      expect(app(), same(root));

      m.put('theme', 2);
      await t.pumpAndSettle();
      expect(app().themeMode, ThemeMode.dark);
      m.put('language', 4);
      await t.pumpAndSettle();
      expect(app().locale, locales[4]);
      expect(find.text('Today'), findsOneWidget);
      final theme = app().theme;
      m.put('predictive', false);
      await t.pump();
      expect(app().theme, isNot(same(theme)));
      expect(t.state(find.byType(Home)), same(home));
      await close(t);
    },
  );
}
