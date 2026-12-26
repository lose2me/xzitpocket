import 'services.dart';
import '../domain/values.dart';

class Notice {
  const Notice(this.id, this.title, this.content);
  final String id, title, content;

  static final _separator = RegExp(r' *[\u00b7\u2022\u2027\u22c5\u30fb] *');
  static String _clean(String text) => text.replaceAll(_separator, ' ').trim();

  static Future<Notice?> fetch(NexioSession session) async {
    try {
      final item = await session.json(
        'notice',
        timeout: const Duration(seconds: 5),
        limit: 64 * 1024,
      );
      final id = switch (item['id']) {
        int value => value.toString(),
        String value => value.trim(),
        _ => '',
      };
      final title = _clean(item.str('title'));
      final content = _clean(item.str('content'));
      if (id.isEmpty || (title.isEmpty && content.isEmpty)) return null;
      return Notice(id, title, content);
    } on Exception {
      // An unavailable announcement must not interrupt opening a timetable.
      return null;
    }
  }
}
