import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/values.dart';

void main() {
  test('split clocks and range text have the same validation and rollover', () {
    const examples = <(String, String, bool, (int, int)?)>[
      (' 8:04 ', '09:05', false, (484, 545)),
      ('09:05', '9:05', false, null),
      ('09:05', '9:05', true, (545, 1985)),
      ('23:59', '00:01 ', true, (1439, 1441)),
      ('23:59', '0:01', false, null),
      ('0:00', '23:59', false, (0, 1439)),
      ('+1:03', '10:11', false, null),
      ('08:03', '10:+1', false, null),
      (' 1:3', '10:11', false, null),
      ('08:03', '10:60', false, null),
      ('09:00', '24:00', true, null),
      ('23:30-', '1:00', true, null),
      ('2b:04', '11:00', false, null),
      ('', '11:12', true, null),
    ];
    for (final (start, end, overnight, expected) in examples) {
      final range = '$start-$end';
      for (final span in [
        Span.parse(range, overnight: overnight),
        Span.fromClocks(start, end, overnight: overnight),
      ]) {
        expect(
          span == null ? null : (span.start, span.end),
          expected,
          reason: '$range overnight=$overnight',
        );
      }
    }
  });

  test('calendar date parsing accepts legacy dates but rejects rollover', () {
    expect(parseDate(' 2024/2/29 '), DateTime(2024, 2, 29));
    expect(parseDate('2026-01-01'), DateTime(2026, 1, 1));
    expect(parseDate('2026-1/11'), DateTime(2026, 1, 11));
    expect(parseDate('2000/02/29'), DateTime(2000, 2, 29));
    for (final invalid in [
      '2025-02-29',
      '2026/13/1',
      '2026-01-01x',
      '2026-+1-02',
      '0999-12-31',
      '1900-2-29',
      '2026-01-0',
      '2026-001-2',
      '2026-3-002',
      '2026-０1-01',
      null,
    ]) {
      expect(parseDate(invalid), isNull, reason: '$invalid');
    }
  });
}
