import 'dart:ui' show DisplayFeature;
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/platform/device.dart';

Finder get weekdayRow => find.byKey(const ValueKey('weekday-row'));

Finder get weekPages => find.descendant(
  of: find.byKey(const ValueKey('home-page-1')),
  matching: find.byType(PageView),
);

class _TestDevice extends Device {
  const _TestDevice();
  @override
  Future<List<int>> chineseRanks(List<String> words) async {
    final sorted = [...words]..sort();
    return words.map(sorted.indexOf).toList();
  }
}

final monday = DateTime(2026, 12, 21, 9);
AppModel fixture({
  int language = 0,
  bool dark = false,
  Device device = const _TestDevice(),
}) => AppModel(
  device: device,
  clock: () => monday,
  persistent: false,
  preferences: {
    'onboarded': true,
    'language': language,
    'theme': dark ? 2 : 1,
    'weather': false,
  },
  data: Library(
    schedules: [
      Schedule(
        start: monday.date,
        courses: [
          Course(
            id: 'math-front',
            name: '多元微积分与线性代数基础',
            room: '教学楼 A 101',
            teacher: 'Teacher Example',
            day: 1,
            weeks: [1, 2, 3],
          ),
          Course(
            id: 'math-back',
            name: '同节课',
            day: 1,
            weeks: [1],
            custom: const Span(480, 525),
          ),
          Course(name: '早读', day: 2, weeks: [1], custom: const Span(420, 445)),
        ],
      ),
    ],
    agenda: [
      Agenda(
        title: '期中考试',
        date: monday.date,
        span: const Span(600, 690),
        seat: '15',
      ),
    ],
  ),
);

void setup(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

Future<void> show(
  WidgetTester tester,
  AppModel model,
  Widget page, {
  double scale = 1,
  double keyboard = 0,
  List<DisplayFeature> features = const [],
}) async {
  await tester.pumpWidget(
    ModelScope(
      model: model,
      child: Strings(
        index: model.prefs.integer('language'),
        child: MaterialApp(
          theme: nexioTheme(
            brightness: model.prefs.integer('theme') == 2
                ? Brightness.dark
                : Brightness.light,
          ),
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(c).copyWith(
              textScaler: TextScaler.linear(scale),
              viewInsets: EdgeInsets.only(bottom: keyboard),
              displayFeatures: features,
            ),
            child: w!,
          ),
          home: page,
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 450));
}

Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

// 22 December is the winter solstice. Its illustration keeps moving after
// the pager has finished, so pump the transition for a bounded duration.
Future<void> finishDaySwipe(WidgetTester t) async {
  await t.pump();
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}
