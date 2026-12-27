import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexio_ui/nexio_ui.dart' show NexioCardMotion;
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/ui/card_origins.dart';
import 'support.dart';

void main() {
  for (final repeated in [false, true]) {
    testWidgets(
      'reopening during a reverse keeps both sources hidden (same card $repeated)',
      (t) async {
        final first = Occurrence(
          source: 'Spring',
          date: monday,
          span: const Span(480, 525),
          week: 1,
          title: 'Math',
        );
        final second = Occurrence(
          source: 'Spring',
          date: monday,
          span: const Span(555, 600),
          week: 1,
          title: 'Reading',
        );
        final neighbour = Occurrence(
          source: 'Spring',
          date: monday.addDays(7),
          span: first.span,
          week: 2,
          title: first.title,
        );
        final shift = Occurrence(
          source: 'Other',
          date: monday,
          span: first.span,
          week: 1,
          title: first.title,
        );
        final items = [first, second, neighbour, shift];
        await t.pumpWidget(
          WidgetsApp(
            color: const Color(0xffffffff),
            onGenerateRoute: (_) => PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => CardOrigins(
                child: Column(
                  children: [
                    for (final e in items)
                      CardOrigin(
                        e,
                        key: ObjectKey(e),
                        child: const SizedBox.square(dimension: 40),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final c = t.element(find.byKey(ObjectKey(first)));
        final navigator = Navigator.of(c);
        void expand(Occurrence item) {
          final route = PageRouteBuilder<void>(
            opaque: false,
            transitionDuration: const Duration(milliseconds: 500),
            reverseTransitionDuration: const Duration(milliseconds: 500),
            pageBuilder: (_, _, _) => const SizedBox.shrink(),
          );
          navigator.push(route);
          CardOrigins.expand(c, [item], NexioCardMotion(route));
        }

        double? opacity(Occurrence item) {
          final fade = find.descendant(
            of: find.byKey(ObjectKey(item)),
            matching: find.byType(FadeTransition),
          );
          return t.widgetList<FadeTransition>(fade).singleOrNull?.opacity.value;
        }

        expand(first);
        await t.pumpAndSettle();
        expect(opacity(first), 0);
        expect(opacity(neighbour), isNull);
        expect(opacity(shift), isNull);
        navigator.pop();
        await t.pump();
        await t.pump(const Duration(milliseconds: 60));
        final next = repeated ? first : second;
        expand(next);
        await t.pump();
        expect(opacity(first), 0);
        await t.pump(const Duration(milliseconds: 110));
        expect(opacity(next), 0);
        expect(opacity(first), 0);
        await t.pumpAndSettle();
        if (!repeated) expect(opacity(first), isNull);
        expect(opacity(next), 0);
        navigator.pop();
        await t.pumpAndSettle();
        for (final item in items) {
          expect(opacity(item), isNull);
        }
        await close(t);
      },
    );
  }
}
