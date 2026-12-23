import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/short_label.dart';

void main() {
  test(
    'building numbers, literal hyphens and room qualifiers are distinct',
    () {
      final labels = ShortLabel({'scope': 3});
      expect(labels.room('东校区4号教学楼B114教室'), '4号楼B114');
      expect(labels.room('第一教学楼 Ａ２０６室'), '一教A206');
      expect(labels.room('06A0203(集毅楼A)'), '06A0203(集毅楼A)');
      expect(labels.room('B-206'), 'B-206');
      expect(labels.room('化工实验楼302'), '化工实验楼302');
    },
  );

  test('subject compression respects compound words and punctuation', () {
    final labels = ShortLabel({'scope': 3});
    expect(labels.course('概率论与数理统计'), '概率与数统');
    expect(labels.course('零基础日语听说'), '零基础日语听说');
    expect(labels.course('中国舞基本功训练'), '中国舞基本功训练');
    expect(labels.course('Visual Basic（必修）'), 'Visual Basic');
    expect(labels.course('中药药剂学(江西中医药大学)(网络公选)'), '中药药剂学');
  });

  test(
    'a saved override wins even outside scope until compression is disabled',
    () {
      final settings = {
        'scope': 1,
        'overrides': {'高等数学（1）': '高数', '第一教学楼301': '实验室'},
      };
      final labels = ShortLabel(settings);
      expect(labels.course('高等数学（1）'), '高数');
      expect(labels.course('大学物理（1）'), '大学物理（1）');
      expect(labels.room('第一教学楼301'), '实验室');
      expect(labels.room('第一教学楼301室'), '一教301');
      expect(labels.automatic('第一教学楼301', course: false), '一教301');
      final off = ShortLabel({...settings, 'scope': 0});
      expect(off.course('高等数学（1）'), '高等数学（1）');
      expect(off.room('第一教学楼301'), '第一教学楼301');
    },
  );

  test(
    'use only reviewed AI values in AI mode and never reapply replacements',
    () {
      final settings = {
        'scope': 3,
        'aliases': '第一=1\n第一教学楼=图书馆\n图书馆=2',
        'aiAliases': '第一教学楼：主楼\n主楼=主\nA-1=A1\n上:长一些\n课程=课',
      };
      expect(ShortLabel(settings).room('第一教学楼301'), '图301');
      final ai = ShortLabel({...settings, 'useAiAliases': true});
      expect(ai.room('第一教学楼301'), '主楼301');
      expect(ai.room('A-1'), 'A-1');
      expect(ai.course('上'), '上');
      expect(ai.course('大学课程（必修）'), '大学课');
      expect(ai.course('概率论与数理统计'), '概率论与数理统计');
    },
  );

  test('longest matching prefix wins even when an even longer one fails', () {
    final aliases = [
      for (int i = 0; i < 3000; i++) 'New Building $i Annex=N$i',
      'New Building=NB',
      'New=Other',
      'NB=Loop',
      '🏫Class=Room',
      '🏫Class=C',
    ];
    final labels = ShortLabel({'scope': 3, 'aliases': aliases.join('\n')});
    expect(labels.course('New Building 2451 Annex🏫Class'), 'N2451C');
    expect(labels.course('New Building 123 Wing🐾'), 'NB 123 Wing🐾');
    expect(labels.course('New School'), 'Other School');
    expect(labels.course('🐾🏫Class🏫Class'), '🐾CC');
  });

  final root = Platform.environment['XZ_NEXIO_SOURCE'] ?? '../NexioSchedule';
  final fixture = File(
    '$root/core/src/commonTest/kotlin/com/haooz/chedule/data/ClassroomLabelTest.kt',
  );
  test('known reference cases for labels in the sibling CMP project', () {
    final labels = ShortLabel({'scope': 3});
    final source = fixture.readAsStringSync();
    final rows = RegExp(
      r'assertEquals\("([^"]*)", (shorten|shortenCourse|ClassroomLabel\.applyCourse)\("([^"]*)"(?:, regexRule)?\)\)',
    ).allMatches(source);
    final courseCases = source
        .substring(source.indexOf('真实课表里的长课程名'))
        .split('@Test')
        .first;
    final subjects = RegExp(r'"([^"]+)" to "([^"]+)"').allMatches(courseCases);
    final diff = <String>[];
    int checked = 0;
    void compare(String raw, String expected, {bool room = false}) {
      final value = room ? labels.room(raw) : labels.course(raw);
      if (value != expected) diff.add('$raw -> $value (expected $expected)');
      checked++;
    }

    for (final row in rows) {
      compare(row[3]!, row[1]!, room: row[2] == 'shorten');
    }
    for (final item in subjects) {
      compare(item[1]!, item[2]!);
    }
    expect(diff, isEmpty, reason: '$checked cases');
    expect(checked, greaterThanOrEqualTo(65));
  }, skip: !fixture.existsSync());
}
