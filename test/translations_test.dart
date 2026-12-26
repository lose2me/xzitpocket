import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/translations.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/reminders.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/lesson_time.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  test(
    'translation variants keep the format arguments in every locale',
    () async {
      final table = object(
        jsonDecode(
          await rootBundle.loadString('assets/data/translations.json'),
        ),
      );
      final token = RegExp(r'%(?:(\d+)\$)?([ds])');
      List<String> tokens(String v) {
        var next = 0;
        return [
          for (final match in token.allMatches(v))
            '${match[1] ?? ++next}:${match[2]}',
        ]..sort();
      }

      for (final entry in table.entries) {
        final variants = strings(entry.value);
        expect(variants.length, locales.length - 1, reason: entry.key);
        for (final text in variants) {
          expect(tokens(text), tokens(entry.key), reason: entry.key);
          expect(text, isNotEmpty);
        }
        expect(
          variants.last,
          isNot(matches(RegExp(r'[\u3400-\u9fff]'))),
          reason: entry.key,
        );
        for (final value in [entry.key, ...variants]) {
          expect(value, isNot(contains('  ')), reason: value);
          expect(
            value.runes.any(const {183, 8226, 8231, 8901, 12539}.contains),
            isFalse,
            reason: value,
          );
        }
      }
    },
  );

  test('ambiguous agenda labels keep their context in English', () {
    expect(Translations.language(4).tr('时间'), 'Time');
    expect(Translations.language(4).tr('次数'), 'After a count');
  });

  test(
    'alerts format only app-owned placeholders, including a delayed lead time',
    () {
      const name = '今日 100% %s %d';
      final event = Course(name: name, day: 1, weeks: [1]);
      final s = Schedule(start: monday.date, courses: [event]);
      for (int language = 0; language < locales.length; language++) {
        final messages = Translations.language(language);
        final payload = ReminderPlan(
          schedule: s,
          messages: messages,
          now: monday.date,
          settings: const {'enabled': true},
          widget: const {},
        ).build(daysAhead: 3);
        final lead = objects(
          payload['alarms'],
        ).firstWhere((e) => e['kind'] == 'next');
        expect(lead.str('title'), endsWith(name));
        expect(lead.str('leadTitle').replaceFirst('%d', '20'), lead['title']);
        expect(lead.str('startsTitle'), endsWith(name));
        if (language == 4) {
          expect(lead.str('title'), 'In 20 min $name');
        }
      }
    },
  );

  testWidgets('localized week ranges, overnight labels and unmodified names', (
    t,
  ) async {
    setup(t, const Size(360, 720));
    final m = fixture(language: 4);
    await show(
      t,
      m,
      Scaffold(
        body: Builder(
          builder: (c) => NexioButton(
            'open',
            onPressed: () => choose(
              c,
              '今日',
              {0: '设置'},
              literalTitle: true,
              literalOptions: true,
            ),
          ),
        ),
      ),
    );
    final c = t.element(find.text('open'));
    expect(c.weeks([1, 3, 5, 8, 9, 10]), 'Weeks 1-5 (odd), Weeks 8-10');
    expect(c.dayLabel(monday), 'Mon, Dec 21');
    expect(c.timeSpan(const Span(1410, 1460)), '23:30 - 00:20 next day');
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('今日'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await close(t);
    m.dispose();
  });

  for (final enabled in [true, false]) {
    testWidgets('clock wheels obey the haptics preference ($enabled)', (
      t,
    ) async {
      setup(t, const Size(360, 760));
      final m = fixture(language: 3)..prefs['haptic'] = enabled;
      final calls = <MethodCall>[];
      final binary = t.binding.defaultBinaryMessenger;
      binary.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') calls.add(call);
        return null;
      });
      addTearDown(
        () => binary.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await show(
        t,
        m,
        const Scaffold(body: LessonSheet(Lesson(1, 0, 1, Span(480, 530), ''))),
      );
      await t.drag(
        find.byType(ListWheelScrollView).first,
        const Offset(0, -75),
      );
      await t.pumpAndSettle();
      expect(calls.isNotEmpty, enabled);
      await close(t);
      m.dispose();
    });
  }
}
