/// A value object that can also be passed to the reminder planning isolate.
/// Only look up templates. Values supplied by the user are inserted verbatim.
class Messages {
  const Messages([this.translations = const {}]);

  final Map<String, String> translations;
  static final _placeholder = RegExp(r'%(?:(\d+)\$)?[ds]');
  String tr(String key) => translations[key] ?? key;
  List<String> get weekdays => [
    tr('周一'),
    tr('周二'),
    tr('周三'),
    tr('周四'),
    tr('周五'),
    tr('周六'),
    tr('周日'),
  ];

  String fmt(String key, List<Object> values) {
    var index = 0;
    return tr(key).replaceAllMapped(_placeholder, (match) {
      final position = match[1];
      final i = position == null ? index++ : int.parse(position) - 1;
      return i >= 0 && i < values.length ? values[i].toString() : match[0]!;
    });
  }
}
