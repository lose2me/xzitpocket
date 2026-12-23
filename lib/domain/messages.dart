/// A value object that can also be passed to the reminder planning isolate.
/// Only look up templates. Values supplied by the user are inserted verbatim.
class Messages {
  const Messages([this.translations = const {}]);

  final Map<String, String> translations;
  static final _placeholder = RegExp(r'%(?:(\d+)\$)?[ds]');
  String tr(String key) => translations[key] ?? key;
  String fmt(String key, List<Object> values) {
    var index = 0;
    return tr(key).replaceAllMapped(_placeholder, (match) {
      final position = match[1];
      final i = position == null ? index++ : int.parse(position) - 1;
      return i >= 0 && i < values.length ? values[i].toString() : match[0]!;
    });
  }
}
