import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart'
    show Hct;
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/reminders.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/app_theme.dart';
import 'package:xzitpocket/ui/kit.dart';

class _Palette extends Device {
  Map<Object?, Object?>? colors;
  int saves = 0;

  @override
  Future<T?> call<T>(String method, [Object? args]) async =>
      method == 'monet' ? colors as T? : null;

  @override
  Future<void> save(String contents) async => saves++;
}

void main() {
  final date = DateTime(2026, 12, 21);
  final classes = [
    for (final name in ['高等数学', '英语口语', '课堂📚作业', 'C'])
      Course(name: name, day: 1, weeks: [1], color: 0xff123456),
  ];
  final schedule = Schedule(start: date, courses: classes);

  test(
    'Kotlin course groups stay stable across launches and widget abbreviations',
    () {
      expect(classes.map((c) => c.tone), [0, 2, 2, 1]);
      expect(Course.fromJson(classes.first.toJson()).tone, classes.first.tone);
      List<Json> events(bool monet) => objects(
        ReminderPlan(
          schedule: schedule,
          settings: {'scope': 2, 'aliases': '高等数学=代数'},
          widget: {'monet': monet},
          now: date,
        ).build(daysAhead: 2)['events'],
      );
      final withMonet = events(true);
      expect(
        withMonet.singleWhere((e) => e['compactTitle'] == '代数')['courseTone'],
        0,
      );
      expect(
        withMonet.map((e) => e['courseTone']),
        unorderedEquals([0, 2, 2, 1]),
      );
      for (final e in events(false)) {
        expect(e, isNot(contains('courseTone')));
        expect(e.integer('color'), 0xff123456);
      }
    },
  );

  testWidgets('Monet uses the three Android course seeds at tones 40 and 80', (
    tester,
  ) async {
    final model = AppModel(persistent: false);
    addTearDown(model.dispose);
    const colors = {
      'primary': 0xffae3b56,
      'secondary': 0xff6933f1,
      'tertiary': 0xffd67623,
      'secondaryContainer': 0xff408947,
      'tertiaryContainer': 0xff376ab1,
    };
    model.prefs.addAll({
      'monet': true,
      'systemColors': {'light': colors, 'dark': colors},
    });
    for (final brightness in Brightness.values) {
      final theme = AppThemes.build(model.prefs, brightness);
      final scheme = theme.colorScheme;
      await tester.pumpWidget(
        ModelScope(
          model: model,
          child: Theme(data: theme, child: const SizedBox.shrink()),
        ),
      );
      final context = tester.element(find.byType(SizedBox));
      for (final (course, role, ink) in [
        (classes.first, 'primary', scheme.onPrimaryContainer),
        (classes.last, 'secondaryContainer', scheme.onSecondaryContainer),
        (classes[1], 'tertiaryContainer', scheme.onTertiaryContainer),
      ]) {
        final pair = systemCourseColors(context, course)!;
        final result = Hct.fromInt(pair.tint.toARGB32());
        expect(result.hue, closeTo(Hct.fromInt(colors[role]!).hue, 2));
        expect(
          result.tone,
          closeTo(brightness == Brightness.dark ? 80 : 40, .5),
        );
        expect(pair.text, ink);
        expect(systemCourseColors(context, course)!.tint, same(pair.tint));
        expect(course.color, 0xff123456);
      }
    }
  });

  test(
    'both brightness modes change together without overwriting the timetable',
    () async {
      final device = _Palette();
      final model = AppModel(
        device: device,
        data: Library(schedules: [schedule]),
      );
      addTearDown(model.dispose);
      final before = Archive(model.library).encode();
      expect(await model.refreshAccent(enable: true), isFalse);
      device.colors = {
        'light': <Object?, Object?>{
          'primary': 0xff356375,
          'background': 0xffe7f8fd,
          'surface': 0xfff3fdfd,
        },
        'dark': <Object?, Object?>{
          'primary': 0xffabcdef,
          'background': 0xff101827,
          'surface': 0xff202837,
        },
      };
      expect(await model.refreshAccent(), isFalse);
      expect(await model.refreshAccent(enable: true), isTrue);
      await model.saved;
      final themes = AppThemes()..update(model.prefs);
      expect(themes.light.colorScheme.primary, const Color(0xff356375));
      expect(themes.dark.colorScheme.primary, const Color(0xffabcdef));
      expect(themes.light.scaffoldBackgroundColor, const Color(0xffe7f8fd));
      expect(themes.dark.cardColor, const Color(0xff202837));
      final unchanged = themes.dark;
      expect(await model.refreshAccent(), isTrue);
      await model.saved;
      themes.update(model.prefs);
      expect(themes.dark, same(unchanged));
      expect(device.saves, 1);
      device.colors!['dark'] = {'primary': 0xff8899aa};
      expect(await model.refreshAccent(), isTrue);
      await model.saved;
      themes.update(model.prefs);
      expect(themes.dark.colorScheme.primary, const Color(0xff8899aa));
      expect(device.saves, 2);
      model.put('monet', false);
      await model.saved;
      themes.update(model.prefs);
      expect(themes.light.colorScheme.primary, nexioBlue);
      expect(Archive(model.library).encode(), before);
      expect(classes.every((c) => c.color == 0xff123456), isTrue);
    },
  );

  test('a system tint with low contrast falls back to a readable ink', () {
    expect(readableCourseText(Colors.white, Colors.white), Colors.black);
    expect(readableCourseText(Colors.black, Colors.black), Colors.white);
    for (final seed in [
      Colors.red,
      Colors.amber,
      Colors.lightGreen,
      Colors.blueGrey,
    ]) {
      for (final brightness in Brightness.values) {
        final scheme = ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
        );
        for (int i = 0; i <= 100; i += 5) {
          final card = Color.alphaBlend(
            scheme.primary.withValues(alpha: i / 100),
            scheme.surface,
          );
          final text = readableCourseText(scheme.onPrimaryContainer, card);
          final a = text.computeLuminance() + .05,
              b = card.computeLuminance() + .05;
          expect(a > b ? a / b : b / a, greaterThanOrEqualTo(4.5));
        }
      }
    }
  });
}
