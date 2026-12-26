import 'dart:convert';
import 'package:flutter/services.dart';
import '../domain/messages.dart';
import '../domain/day_phrases.dart';
import '../domain/values.dart';

class Translations {
  Translations._();
  static late final DayPhrases today;
  static Future<void>? _loading;
  static ByteData? _table;
  static final _languages = List<Messages?>.filled(4, null);

  static Future<void> load() => _loading ??= _load();

  static Json _decode(ByteData data) =>
      utf8.decoder.fuse(json.decoder).convert(Uint8List.sublistView(data))
          as Json;

  static Future<void> _load() async {
    final (table, phrases) = await (
      rootBundle.load('assets/data/translations.json'),
      rootBundle.load('assets/data/today.json'),
    ).wait;
    today = DayPhrases(_decode(phrases));
    _table = table;
  }

  // Simplified Chinese uses the keys directly. Keep the compact asset and
  // materialize a translation map only when the user chooses its language.
  static Messages language(int index) {
    final source = _table;
    if (index <= 0 || source == null) return const Messages();
    final column = (index - 1).clamp(0, _languages.length - 1);
    return _languages[column] ??= Messages(
      Map.unmodifiable({
        for (final entry in _decode(source).entries)
          if (entry.value[column] != '' && entry.value[column] != entry.key)
            entry.key: entry.value[column] as String,
      }),
    );
  }
}
