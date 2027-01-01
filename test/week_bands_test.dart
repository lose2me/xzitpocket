import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/grid.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/ui/week_tiles.dart';
import 'package:xzitpocket/ui/schedule_card.dart';
import 'package:xzitpocket/domain/routine.dart';
import 'package:xzitpocket/ui/board.dart';
import 'package:xzitpocket/ui/chrome.dart';
import 'package:xzitpocket/ui/home.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'package:xzitpocket/ui/special_band.dart';
import 'package:xzitpocket/ui/week_grid_layout.dart';
import 'package:xzitpocket/ui/week_labels.dart';
import 'support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });

  AppModel emptyWeek({bool dark = false}) {
    final model = fixture(dark: dark);
    model.schedule.courses.clear();
    model.library.agenda.clear();
    model.prefs['tab'] = 1;
    addTearDown(model.dispose);
    return model;
  }

  Finder paintOf(String title) => find
      .ancestor(
        of: find.text(title).first,
        matching: find.byWidgetPredicate(
          (w) => w is DecoratedBox && w.decoration is ShapeDecoration,
        ),
      )
      .first;

  for (final width in [300.0, 390.0, 800.0]) {
    testWidgets(
      'a long custom section name leaves both times legible at $width',
      (t) async {
        setup(t, Size(width, 1000));
        final m = emptyWeek();
        m.schedule.routine = Routine({
          'sectionNames': {'morning_1': '第一节高等数学实验课'},
        });
        await show(t, m, const Home());
        await t.pumpAndSettle();
        Finder label(String text) => find
            .descendant(
              of: find.byType(SectionGuides),
              matching: find.text(text),
            )
            .first;
        TextStyle style(String text) => t.widget<Text>(label(text)).style!;
        expect(style('第一节高等数学实验课').fontSize, 11);
        expect(style('第一节高等数学实验课').fontWeight, FontWeight.w500);
        expect(style('2').fontSize, 14);
        expect(style('08:00').fontSize, 10);
        expect(style('08:45').height, 1.2);
        double height(String text) =>
            t.getBottomLeft(label(text)).dy - t.getTopLeft(label(text)).dy;
        expect(height('08:00'), closeTo(height('08:55'), .1));
        expect(height('08:45'), closeTo(height('09:40'), .1));
        expect(t.takeException(), isNull);
        await close(t);
      },
    );
  }

  testWidgets('the visible week animates only its edits and can undo removal', (
    t,
  ) async {
    setup(t, const Size(390, 844));
    final model = emptyWeek();
    await show(t, model, const Home());
    await t.pumpAndSettle();
    final card = find.descendant(
      of: find.byType(WeekTiles),
      matching: find.byType(ScheduleCard),
    );
    final effects = find.descendant(
      of: find.byType(WeekTiles),
      matching: find.ancestor(of: card, matching: find.byType(Opacity)),
    );
    final course = Course(id: 'studio', name: '素描', day: 1, weeks: [1]);
    void replace(Course? entry) {
      model.schedule.courses.clear();
      if (entry != null) model.schedule.courses.add(entry);
      model.changed(sync: false);
    }

    expect(card, findsNothing);
    replace(course);
    await t.pump();
    expect(card, findsOneWidget);
    expect(t.widget<Opacity>(effects).opacity, 0);
    await t.pump(const Duration(milliseconds: 110));
    expect(t.widget<Opacity>(effects).opacity, inExclusiveRange(0, 1));
    await t.pumpAndSettle();
    replace(null);
    await t.pump();
    await t.pump(const Duration(milliseconds: 88));
    final during = t.widget<Opacity>(effects).opacity;
    expect(during, inExclusiveRange(0, 1));
    replace(course);
    await t.pump();
    expect(card, findsOneWidget);
    expect(t.widget<Opacity>(effects).opacity, closeTo(during, .001));
    await t.pumpAndSettle();
    await t.tap(card);
    await t.pumpAndSettle();
    expect(find.byType(NexioMorphTransition), findsWidgets);
    await close(t);
  });

  for (final dark in [false, true]) {
    testWidgets(
      'breaks keep an opaque base and a separate 12% film anchor (dark=$dark)',
      (t) async {
        setup(t, const Size(360, 780));
        final model = emptyWeek(dark: dark);
        await show(t, model, const Home());
        await t.pumpAndSettle();
        final lunch = paintOf('午休');
        final fill =
            t.widget<DecoratedBox>(lunch).decoration as ShapeDecoration;
        expect(fill.color, Color(dark ? 0xff121212 : 0xfff0f0f0));
        expect(t.getRect(lunch).left, 4);
        expect(t.getRect(lunch).right, 356);
        expect(t.getSize(lunch).height, 20);
        final ink = t.widget<Text>(find.text('午休').first).style?.color;
        expect(ink, (dark ? Colors.white : Colors.black).withValues(alpha: .4));
        final context = t.element(find.byType(SectionGuides).first);
        final style = <String, dynamic>{'wallpaper': 'picture', 'wallTheme': 1};
        final chrome = ScheduleChrome(context, style);
        Color color(double film) => chrome.breakSurface({
          ...style,
          'opacity': (film + .15) / (dark ? .8 : 1),
        }, null);
        final anchor = dark ? .64 : .50;
        expect(color(0).a, closeTo(0, .0001));
        expect(color(.06).a, closeTo(anchor / 2, .0001));
        expect(color(.12).a, closeTo(anchor, .0001));
        expect(color(.56).a, closeTo((1 + anchor) / 2, .0001));
        expect(
          color(.12).withValues(alpha: 1),
          dark ? const Color(0xff323232) : Colors.white,
        );
        const surface = Color(0xff435465);
        expect(chrome.breakSurface({}, surface), surface);
        expect(
          chrome.breakSurface(style, surface).withValues(alpha: 1),
          surface,
        );
        await close(t);
      },
    );
  }

  testWidgets(
    'tablet gutters keep date labels, lessons and special periods aligned',
    (t) async {
      setup(t, const Size(800, 1180));
      final model = emptyWeek();
      model.schedule.routine = Routine({
        'specialBlocks': [
          {'id': 3, 'name': '晨间锻炼', 'startTime': '06:10', 'endTime': '07:05'},
        ],
      });
      await show(t, model, const Home());
      await t.pumpAndSettle();
      final board = t.getRect(find.byType(WeekBoard).first);
      final grid = t.getRect(find.byType(SectionGuides).first);
      expect(grid.bottom, closeTo(board.bottom - 8, .5));
      final lunch = t.getRect(paintOf('午休'));
      expect(lunch.left, board.left + 24);
      expect(lunch.right, board.right - 24);
      final row = t.getRect(find.byType(SpecialBand).first);
      expect(row.left, board.left + 24 + 56);
      expect(row.right, board.right - 24);
      final date = t.getCenter(
        find.descendant(of: weekdayRow, matching: find.text('周一')).first,
      );
      expect(date.dx, closeTo(row.left + row.width / 14, .5));
      final band =
          t.widget<DecoratedBox>(paintOf('晨间锻炼')).decoration as ShapeDecoration;
      expect(band.color, Colors.black.withValues(alpha: .04));
      expect(
        (band.shape as RoundedSuperellipseBorder).borderRadius,
        BorderRadius.circular(13),
      );
      await close(t);
    },
  );

  testWidgets(
    'the tablet keeps a manual row height even with early activities',
    (t) async {
      setup(t, const Size(800, 1180));
      final model = emptyWeek();
      model.library.appearance = {'rowHeight': 88.0};
      model.schedule.routine = Routine({
        'specialBlocks': [
          {'id': 3, 'name': '晨间锻炼', 'startTime': '06:10', 'endTime': '07:05'},
        ],
      });
      await show(t, model, const Home());
      await t.pumpAndSettle();
      final guides = find.byType(SectionGuides).first;
      expect(t.widget<SectionGuides>(guides).axis.row, 88);
      expect(t.getRect(guides).bottom, greaterThan(1180));
      await close(t);
    },
  );

  testWidgets('ongoing special periods follow card color strength', (t) async {
    setup(t, const Size(360, 780));
    final model = emptyWeek();
    model.library.appearance = {'colorStrength': .24};
    model.schedule.routine = Routine({
      'specialBlocks': [
        {
          'id': 4,
          'name': '值班',
          'startTime': '08:50',
          'endTime': '09:15',
          'items': [
            {'id': 5, 'name': '图书馆', 'startDay': 1, 'endDay': 2},
          ],
        },
      ],
    });
    await show(t, model, const Home());
    await t.pumpAndSettle();
    final fills = t
        .widgetList<DecoratedBox>(
          find.ancestor(
            of: find.text('图书馆').first,
            matching: find.byType(DecoratedBox),
          ),
        )
        .map((box) => box.decoration)
        .whereType<ShapeDecoration>()
        .map((d) => d.color);
    expect(fills, contains(Colors.black.withValues(alpha: .12)));
    expect(fills, contains(nexioBlue.withValues(alpha: .32)));
    await close(t);
  });

  test('wide gutters never turn edge taps into an empty lesson', () {
    final dates = List.generate(7, monday.date.addDays);
    final layout = WeekGridLayout(
      width: 720,
      dates: dates,
      axes: List.generate(7, (i) => GridAxis(Routine().lessons(dates[i]), [])),
      entries: List.generate(7, (_) => []),
    );
    expect(layout.hit(const Offset(79.9, 15)), isNull);
    expect(layout.hit(const Offset(80, 15))?.date, dates.first);
    expect(layout.hit(const Offset(695.9, 15))?.date, dates.last);
    expect(layout.hit(const Offset(696, 15)), isNull);
  });
}
