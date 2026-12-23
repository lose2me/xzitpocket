import 'package:flutter/widgets.dart';
import '../data/translations.dart';
import '../domain/course.dart';
import '../domain/values.dart';

const languages = ['简体中文', '繁體中文（台灣）', '繁體中文（香港）', '日本語', 'English'];
const codes = ['zh', 'tw', 'hk', 'jp', 'en'];
const locales = [
  Locale('zh', 'CN'),
  Locale('zh', 'TW'),
  Locale('zh', 'HK'),
  Locale('ja'),
  Locale('en'),
];
int languageFor(Locale locale) => switch (locale.languageCode) {
  'zh' => switch (locale.countryCode) {
    'TW' => 1,
    'HK' || 'MO' => 2,
    _ => 0,
  },
  'ja' => 3,
  'en' => 4,
  _ => 0,
};

class Strings extends InheritedWidget {
  const Strings({super.key, required this.index, required super.child});
  final int index;
  static Future<void> load() => Translations.load();
  static int of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Strings>()?.index ?? 0;
  static String translate(int index, String text) =>
      Translations.language(index).tr(text);

  @override
  bool updateShouldNotify(Strings oldWidget) => index != oldWidget.index;
}

extension LocalStrings on BuildContext {
  String weekday(int day, {bool short = false}) {
    final i = day - 1;
    return switch (Strings.of(this)) {
      4 => const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][i],
      3 =>
        '${const ['月', '火', '水', '木', '金', '土', '日'][i]}${short ? '' : '曜日'}',
      final language =>
        '${short
            ? ''
            : language == 0
            ? '周'
            : '週'}${days[i]}',
    };
  }

  String dayLabel(DateTime date) {
    final day = weekday(date.weekday);
    return switch (Strings.of(this)) {
      4 =>
        '$day, ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][date.month - 1]} ${date.day}',
      3 => '${date.month}月${date.day}日（${weekday(date.weekday, short: true)}）',
      _ => '${date.month}月${date.day}日 $day',
    };
  }

  String week(int value) => fmt('第%d周', [value]);
  String timeSpan(Span value) => fmt(
    value.overnight ? '%s - 次日%s' : '%s - %s',
    [hm(value.start), hm(value.end)],
  );
  String section(Course course) => switch (course.custom) {
    final time? => timeSpan(time),
    _ when course.first == course.last => fmt('第%d节', [course.first]),
    _ => fmt('第%d-%d节', [course.first, course.last]),
  };

  String weeks(Iterable<int> values) => weekLabel(
    values,
    format: fmt,
    separator: Strings.of(this) == 4 ? ', ' : '、',
  );
  String courseTimes(CourseRecord course, {bool twoLines = false}) =>
      course is! Course
      ? tr('未设置时间')
      : '${weekday(course.day)} ${section(course)}${twoLines ? '\n' : ' '}${weeks(course.weeks)}';

  String fmt(String source, List<Object> args) =>
      Translations.language(Strings.of(this)).fmt(source, args);
  String tr(String source) => Strings.translate(Strings.of(this), source);
}
