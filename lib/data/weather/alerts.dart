import '../../domain/values.dart';

/// Providers publish the same signal with different location prefixes.
/// Keep the issue date when both sources specify it. Today's 08:30 notice
/// must not erase a different one issued yesterday at the same time.
abstract final class WeatherAlerts {
  static const _levels = ['白色', '蓝色', '黄色', '橙色', '红色'];
  static final _issued = RegExp(
    r'(\d{4})年(\d{1,2})月(\d{1,2})日\s*(\d{1,2})时(\d{1,2})分',
  );
  static final _source = RegExp(r'[（(](?:预警)?信息来源[：:]\s*([^）)]+)[）)]?\s*$');
  static final _kind = RegExp(r'发布([^\s，。]{1,16}?)预警信号');
  static final _clock = RegExp(r'(\d{1,2}):(\d{2})');
  static String _time(String text) {
    final match = _clock.firstMatch(text);
    return match == null ? '' : '${match[1]!.padLeft(2, '0')}:${match[2]}';
  }

  static Json _normal(Json entry) {
    final detail = entry.str('detail').trim();
    final title = entry.str('title').trim();
    final description = _kind.firstMatch(detail)?[1];
    final type = entry.str('type').trim();
    final combined = "${entry.str('level')}$title$type${description ?? ''}";
    final level = _levels.reversed.where(combined.contains).firstOrNull ?? '';
    final kind = (description ?? type)
        .replaceFirst(RegExp(r'预警(?:信号)?$'), '')
        .replaceAll(level, '')
        .trim();
    final publisher = _source.firstMatch(detail);
    final body = publisher == null
        ? detail
        : detail.substring(0, publisher.start).trim();
    final issued = _issued.firstMatch(detail);
    final time = entry.str('pubTime');
    final stamp = issued == null
        ? time.replaceAll(RegExp(r'\D'), '')
        : [for (var i = 1; i <= 5; i++) issued[i]!.padLeft(2, '0')].join();
    final clock = issued == null && stamp.length < 12
        ? _time(time)
        : '${stamp.substring(8, 10)}:${stamp.substring(10, 12)}';
    return {
      'title': kind.isEmpty ? title : '$kind$level预警',
      'kind': kind,
      'level': level,
      'detail': body,
      'time': clock,
      if (stamp.length >= 12) 'date': stamp.substring(0, 8),
      if (publisher != null)
        'publisher': publisher[1]!.trim().replaceFirst(RegExp(r'[！!。]+$'), ''),
    };
  }

  static List<Json> merge(Iterable<Json> input) {
    final result = <Json>[];
    for (final entry in input) {
      final alert = _normal(entry);
      if (alert.str('title').isEmpty) continue;
      final match = result
          .where(
            (other) =>
                other['title'] == alert['title'] &&
                (other['date'] == null ||
                    alert['date'] == null ||
                    other['date'] == alert['date']) &&
                (other['time'] == '' ||
                    alert['time'] == '' ||
                    other['time'] == alert['time']),
          )
          .firstOrNull;
      if (match == null) {
        result.add(alert);
      } else {
        for (final field in alert.keys) {
          if (match.str(field).isEmpty) match[field] = alert[field];
        }
      }
    }
    int rank(Json alert) => _levels.indexOf(alert.str('level'));
    return result..sort((a, b) => rank(b).compareTo(rank(a)));
  }
}
