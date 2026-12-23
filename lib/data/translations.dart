import 'dart:convert';
import 'package:flutter/services.dart';
import '../domain/messages.dart';
import '../domain/day_phrases.dart';
import '../domain/values.dart';

class Translations {
  Translations._();
  static late final DayPhrases today;
  static Future<void>? _loading;
  static List<Messages> _languages = const [Messages()];
  static Future<void> load() => _loading ??= _load();

  static Future<Json> _read(String name) async {
    final data = await rootBundle.load('assets/data/$name.json');
    return utf8.decoder.fuse(json.decoder).convert(Uint8List.sublistView(data))
        as Json;
  }

  static Future<void> _load() async {
    final (table, phrases) = await (_read('translations'), _read('today')).wait;
    today = DayPhrases(phrases);
    _languages = [
      const Messages(),
      for (int i = 0; i < 4; i++)
        Messages(
          Map.unmodifiable({
            for (final entry in table.entries)
              if (entry.value[i] != '' && entry.value[i] != entry.key)
                entry.key: entry.value[i] as String,
          }),
        ),
    ];
  }

  static Messages language(int index) =>
      _languages[index.clamp(0, _languages.length - 1)];
}
