import 'messages.dart';
import 'values.dart';

/// A rendering policy for reminders and widgets. Never write a shortened
/// label back to a course. Compute each distinct value once per plan.
class ShortLabel {
  ShortLabel(Json settings, [this.messages = const Messages()])
    : scope = settings.integer('scope').clamp(0, 3),
      useAi = settings.flag('useAiAliases'),
      overrides = object(settings['overrides']),
      _termsToReplace = _Aliases(
        settings.integer('scope') <= 0
            ? const {}
            : settings.flag('useAiAliases')
            ? parseAbbreviations(settings.str('aiAliases'))
            : parseAliases(settings.str('aliases')),
      );

  final Messages messages;
  final int scope;
  final bool useAi;
  final Json overrides;
  final _Aliases _termsToReplace;
  final _courses = <String, String>{}, _rooms = <String, String>{};

  String course(String raw) =>
      _courses.putIfAbsent(raw, () => _apply(raw, true));
  String room(String raw) => _rooms.putIfAbsent(raw, () => _apply(raw, false));

  String _apply(String raw, bool course) {
    if (scope == 0 || raw.trim().isEmpty) return raw;
    final manual = overrides.str(raw);
    if (manual.isNotEmpty) return manual;
    return automatic(raw, course: course);
  }

  /// Bypass only exact overrides when showing the reset value in the editor.
  String automatic(String raw, {required bool course}) {
    if (scope & (course ? 2 : 1) == 0 || raw.trim().isEmpty) return raw;
    final custom = _termsToReplace.apply(raw);
    if (useAi) return _annotations(custom, course);
    if (custom.isEmpty) return raw;
    if (course) return _subject(_annotations(custom, true));
    return _room(custom);
  }

  /// Manual dictionary entries accept names containing punctuation. Model
  /// replies may also use colons, but must make a meaningful reduction.
  static Map<String, String> parseAliases(String lines) => _parse(lines, false);
  static Map<String, String> parseAbbreviations(String lines) =>
      _parse(lines, true);
  static Map<String, String> _parse(String lines, bool strict) {
    final result = <String, String>{};
    for (final raw in lines.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      var cut = line.indexOf(RegExp('[=＝]'));
      if (strict && cut < 0) cut = line.indexOf(RegExp('[:：]'));
      if (cut <= 0) continue;
      final key = line.substring(0, cut).trim(),
          value = line.substring(cut + 1).trim();
      if (key.isEmpty || key.length > 200 || value.isEmpty) continue;
      if (strict &&
          (value.length >= key.length ||
              value == key.replaceAll(_punctuation, ''))) {
        continue;
      }
      result[key] = limited(value, 30);
    }
    return result;
  }

  // Older exports used this punctuation in building prefixes and aliases.
  static final _legacySeparator = String.fromCharCode(183);
  static final _punctuation = RegExp('[ －—、,，$_legacySeparator-]');
  static final _campus = RegExp(
    '^[（(【\\[]?[一-龥A-Za-z0-9—$_legacySeparator-]{0,8}(?:校区|校园|学区)[）)】\\]]?[—、,，:：$_legacySeparator-]?',
  );
  static final _full = RegExp('[Ａ-Ｚａ-ｚ０-９]');
  static final _numbered = RegExp(r'([0-9一二三四五六七八九十]+)号教学楼');
  static final _digit = RegExp(r'\d');
  static final _han = RegExp('[一-龥]');
  static final _latin = RegExp('[A-Za-z]');
  static final _bracket = RegExp(r'[（(【\[]([^）)】\]]{1,12})[）)】\]]');
  static final _note = RegExp(
    '大学|学院|联盟|平台|版|学时|学分|必修|选修|公选|限选|网络|课程|论文|设计|实习|实验|实践|理论|讲座|系列|双语|全英|翻转|慕课|校区|教室|班级|年级|学期|学年|册',
  );
  static final _quotes = [
    for (final pair in ['""', '“”', '「」', '『』'])
      RegExp('${pair[0]}([^${pair[1]}]*)${pair[1]}'),
  ];

  static String _annotations(String raw, bool course) {
    var value = raw.replaceAllMapped(_bracket, (m) {
      final t = m[1]!.trim();
      if (t.isEmpty || _note.hasMatch(t)) return '';
      if (_latin.hasMatch(t)) return m[0]!;
      if (course) return '';
      if (t.length == 1) {
        return _digit.hasMatch(t) || '新旧东西南北主老分本'.contains(t) ? '' : m[0]!;
      }
      return _digit.hasMatch(t) ? m[0]! : '';
    });
    if (course) {
      for (final pair in _quotes) {
        value = value.replaceAllMapped(pair, (match) => match[1]!);
      }
    }
    return value.trim().isEmpty ? raw : value.trim();
  }

  late final _buildings = <String, String>{
    '第一教学楼': messages.tr('一教'),
    '第二教学楼': messages.tr('二教'),
    '第三教学楼': messages.tr('三教'),
    '第四教学楼': messages.tr('四教'),
    '第五教学楼': messages.tr('五教'),
    '第六教学楼': messages.tr('六教'),
    '第七教学楼': messages.tr('七教'),
    '第八教学楼': messages.tr('八教'),
    '第九教学楼': messages.tr('九教'),
    '第十教学楼': messages.tr('十教'),
    '教学楼': messages.tr('教'),
    '综合楼': messages.tr('综'),
    '实验楼': messages.tr('实'),
    '图书馆': messages.tr('图'),
    '体育馆': messages.tr('体'),
    '办公楼': messages.tr('办'),
    '宿舍楼': messages.tr('宿'),
    '食堂': messages.tr('食'),
    '阶梯教室': messages.tr('阶'),
    '报告厅': messages.tr('报'),
  };

  String _room(String raw) {
    var label = raw
        .replaceAll(RegExp(r'\s+'), '')
        .replaceAllMapped(
          _full,
          (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0xfee0),
        );
    label = _annotations(label, false);
    for (int i = 0; i < 3; i++) {
      final next = label.replaceFirst(_campus, '');
      if (next == label || next.isEmpty) break;
      label = next;
    }
    label = label.replaceAllMapped(_numbered, (m) => '${m[1]}号楼');
    if (_digit.hasMatch(label)) {
      label = label
          .replaceFirst(RegExp(r'教室$'), '')
          .replaceFirstMapped(RegExp(r'(\d)室$'), (m) => m[1]!);
      final parts = label.split(RegExp('[-－]'));
      while (parts.length > 1 && !_digit.hasMatch(parts.last)) {
        parts.removeLast();
      }
      label = parts.join('-');
    }
    for (final e in _buildings.entries) {
      if (!label.contains(e.key)) continue;
      label = label.replaceAllMapped(e.key, (m) {
        if (m.start == 0) return e.value;
        final previous = label[m.start - 1];
        return previous == '号' || !_han.hasMatch(previous) ? e.value : e.key;
      });
    }
    return label.isEmpty ? raw : label;
  }

  static const _exact = {
    '毛泽东思想和中国特色社会主义理论体系概论': '毛泽东思想概论',
    '毛泽东思想与中国特色社会主义理论体系概论': '毛泽东思想概论',
    '习近平新时代中国特色社会主义思想概论': '习近平新时代思想',
    '大学生生涯发展与就业指导': '大学生就业指导',
    '大学生心理健康教育': '心理健康',
  };
  static const _terms = {
    '概率论': '概率',
    '数理统计': '数统',
    '基本原理': '原理',
    '理论体系': '',
    '重要思想': '',
    '概论': '',
    '导论': '',
    '纲要': '',
    '基础': '',
    '主义': '',
    '基本': '',
  };
  static const _trim = {
    '及应用': '',
    '及其应用': '',
    '优秀': '',
    '与': '',
    '技术': '',
    '教育': '',
    '软件': '',
    '作品': '',
    '鉴赏': '',
    '发展': '',
    '分析': '',
  };
  static bool _short(String s) {
    var width = 0;
    for (final c in s.runes) {
      final wide = switch (c) {
        >= 0x1100 && <= 0x115f ||
        >= 0x2e80 && <= 0xa4cf ||
        >= 0xac00 && <= 0xd7a3 ||
        >= 0xf900 && <= 0xfaff ||
        >= 0xfe30 && <= 0xfe6f ||
        >= 0xff00 && <= 0xff60 ||
        >= 0xffe0 && <= 0xffe6 ||
        > 0xffff => true,
        _ => false,
      };
      width += wide ? 2 : 1;
      if (width > 12) return false;
    }
    return true;
  }

  static String _subject(String name) {
    if (_exact.containsKey(name)) return _exact[name]!;
    var text = name;
    for (final pass in [_terms, _trim]) {
      if (_short(text)) break;
      for (final rule in pass.entries) {
        final word = rule.key;
        int from = 0;
        while (from < text.length) {
          final at = text.indexOf(word, from);
          if (at < 0) break;
          final end = at + word.length;
          final shorter = text.replaceRange(at, end, '');
          if (shorter.isEmpty ||
              word == '基础' && at > 0 && '零无'.contains(text[at - 1]) ||
              word == '基本' && text.startsWith('功', end) ||
              '"“”「」『』、，,。：:；;-—$_legacySeparator'.contains(
                shorter[shorter.length - 1],
              )) {
            from = end;
            continue;
          }
          text = text.replaceRange(at, end, rule.value);
          from = at + rule.value.length;
        }
      }
    }
    return text;
  }
}

/// A dictionary may contain an entire semester's reviewed labels. Walk only
/// matching prefixes and remember the longest one. Replacements are final.
class _Aliases {
  _Aliases(Map<String, String> entries) {
    for (final entry in entries.entries) {
      var node = root;
      for (final unit in entry.key.codeUnits) {
        node = node.children.putIfAbsent(unit, _Prefix.new);
      }
      node.value = entry.value;
    }
  }
  final root = _Prefix();

  String apply(String raw) {
    if (root.children.isEmpty) return raw;
    final out = StringBuffer();
    for (int at = 0; at < raw.length;) {
      var node = root;
      String? value;
      var next = at + 1;
      for (int i = at; i < raw.length; i++) {
        final child = node.children[raw.codeUnitAt(i)];
        if (child == null) break;
        node = child;
        if (node.value != null) {
          next = i + 1;
          value = node.value;
        }
      }
      if (value == null) {
        out.writeCharCode(raw.codeUnitAt(at));
      } else {
        out.write(value);
      }
      at = next;
    }
    return out.toString();
  }
}

class _Prefix {
  final children = <int, _Prefix>{};
  String? value;
}
