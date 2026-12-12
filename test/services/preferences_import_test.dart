import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xzitpocket/services/preferences_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PreferencesStorage storage;

  Future<void> initStorage(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    storage = PreferencesStorage();
    await storage.init();
  }

  test('import replaces implicit defaults and preserves local data', () async {
    await initStorage({});
    await storage.setTimetableCourseInnerPadding(3.5);
    final snapshot = storage.getPersonalizationSnapshot();

    await initStorage({
      'theme_color': 'rose',
      'timetable_section_height': 99.0,
      'timetable_hide_date_under_day': true,
      'student_id': '20260001',
      'disclaimer_accepted': true,
      'timetable_background_path': '/local/image.jpg',
    });
    await storage.restorePersonalizationSnapshot(snapshot);

    expect(storage.getThemeColor(), isNull);
    expect(storage.hasTimetableSectionHeight(), isFalse);
    expect(storage.getTimetableHideDateUnderDay(), isFalse);
    expect(storage.getTimetableCourseInnerPadding(), 3.5);
    expect(storage.getStudentId(), '20260001');
    expect(storage.getDisclaimerAccepted(), isTrue);
    expect(storage.getTimetableBackgroundPath(), '/local/image.jpg');
  });

  test(
    'settings from both 2.2.1 formats stay editable after an upgrade',
    () async {
      const saved = {
        'timetable_course_text_legacy': true,
        'timetable_legacy_show_start_time': true,
        'timetable_legacy_hide_location': true,
        'timetable_legacy_course_text_scale': 1.5,
        'timetable_course_text_template': '{教室}',
      };
      const converted = r'[b][s18]{课程}[/s18][/b]\n[s16.5]{时间}[/s16.5]';
      await initStorage(saved);
      expect(storage.getTimetableCourseTextTemplate(), converted);
      expect(storage.getPersonalizationSnapshot(), {
        'timetable_course_text_template': converted,
      });
      await storage.setTimetableCourseTextTemplate('{课程}');
      await storage.init();
      expect(storage.getTimetableCourseTextTemplate(), '{课程}');
      await storage.restorePersonalizationSnapshot(saved);
      expect(storage.getTimetableCourseTextTemplate(), converted);
      await storage.restorePersonalizationSnapshot({
        'timetable_course_text_template': '{教室}',
      });
      expect(storage.getTimetableCourseTextTemplate(), '{教室}');
    },
  );

  test('validates all fields before applying a share code', () async {
    await initStorage({'theme_color': 'teal'});
    await expectLater(
      storage.restorePersonalizationSnapshot({
        'theme_color': 'rose',
        'timetable_section_height': 'invalid',
      }),
      throwsFormatException,
    );
    expect(storage.getThemeColor(), 'teal');
    await expectLater(
      storage.restorePersonalizationSnapshot({
        'timetable_course_text_template': '[b]{课程}',
      }),
      throwsFormatException,
    );
    expect(storage.getThemeColor(), 'teal');
  });

  test(
    'JSON integers are stored as doubles for dimension preferences',
    () async {
      await initStorage({});
      await storage.restorePersonalizationSnapshot({
        'timetable_section_height': 72,
      });
      expect(storage.getTimetableSectionHeight(), 72.0);
    },
  );
}
