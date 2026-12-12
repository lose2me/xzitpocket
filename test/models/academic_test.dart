import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/models/academic.dart';

void main() {
  test(
    'semester choices come from grades, including legacy cached records',
    () {
      final result = GradeResult.fromJson({
        'grades': [
          {'name': 'A', 'year': '2024-2025', 'term': '第一学期'},
          {'name': 'B', 'year': '2025-2026', 'term': '3'},
          {'name': 'C', 'year': '2024-2025', 'term': '12'},
          {'name': 'D', 'year': '2024', 'term': '2'},
          {'year': '2023', 'term': '1'},
          {'year': '2025', 'term': ''},
        ],
        'years': ['2026'],
      });
      for (final student in ['20240001', '240001']) {
        final terms = result.semestersFor(student);
        expect(terms.map((s) => s.label), ['大二上学期', '大一下学期', '大一上学期']);
        expect(terms[1].grades.map((g) => g.name), ['C', 'D']);
      }
      expect(result.semestersFor('20260001'), isEmpty);
    },
  );

  test('academic cache accepts the current format', () {
    const status = AcademicStatus(
      gpa: 3.2,
      totalRequired: 160,
      totalEarned: 80,
      categories: [],
    );

    final restored = AcademicStatus.fromJson(
      jsonDecode(jsonEncode(status.toJson())) as Map<String, dynamic>,
    );

    expect(restored.gpa, 3.2);
    expect(restored.parserVersion, AcademicStatus.currentParserVersion);
  });

  test('academic cache rejects a payload without the current version', () {
    expect(
      () => AcademicStatus.fromJson({
        'gpa': 3.2,
        'totalRequired': 160,
        'totalEarned': 80,
        'categories': const [],
      }),
      throwsFormatException,
    );
  });
}
