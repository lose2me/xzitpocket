import '../domain/schedule.dart';
import '../domain/values.dart';
import 'archive.dart';
import 'network.dart';

class HolidayCalendar {
  const HolidayCalendar([this.client = const Network()]);
  final Network client;
  Future<List<Holiday>> load(int year, {bool alternate = false}) async {
    final url = alternate
        ? Uri.https('api.apihubs.cn', '/holiday/get', {
            'field':
                'date,holiday_recess,holiday_overtime,holiday_cn,holiday_overtime_cn',
            'year': '$year',
            'size': '366',
          })
        : Uri.https(
            'cdn.jsdelivr.net',
            '/npm/holiday-calendar@1/data/CN/$year.json',
          );
    final text = await client.request(url, limit: 512 * 1024);
    return parse(Archive.read(text), year);
  }

  static List<Holiday> parse(Json data, int year) {
    final alternative = !data.containsKey('dates');
    final rows = objects(
      alternative ? object(data['data'])['list'] : data['dates'],
    );
    final dates = <DateTime, Holiday>{};
    for (final e in rows) {
      String value = '${e['date']}';
      if (alternative && value.length == 8) {
        value =
            '${value.substring(0, 4)}-${value.substring(4, 6)}-${value.substring(6)}';
      }
      final date = parseDate(value);
      if (date == null || date.year != year) continue;
      final rest = alternative
          ? e.integer('holiday_recess', 2) == 1
          : e['type'] == 'public_holiday';
      final work = alternative
          ? e.integer('holiday_overtime', 10) != 10
          : e['type'] == 'transfer_workday';
      if (!rest && !work) continue;
      final key = alternative
          ? (rest ? 'holiday_cn' : 'holiday_overtime_cn')
          : 'name_cn';
      final name = limited(e.str(key, e.str('name')));
      dates[date] = Holiday(
        date,
        date,
        name.isNotEmpty
            ? name
            : rest
            ? '节假日'
            : '调休工作日',
        custom: false,
        additional: {'type': rest ? 0 : 1},
      );
    }
    if (dates.isEmpty) throw const FormatException('该年度暂无可用的节假日数据');
    final merged = <Holiday>[];
    for (final h
        in dates.values.toList()..sort((a, b) => a.start.compareTo(b.start))) {
      final last = merged.lastOrNull;
      if (last != null &&
          !last.workday &&
          !h.workday &&
          last.name == h.name &&
          h.start.daysFrom(last.end) == 1) {
        merged[merged.length - 1] = Holiday(
          last.start,
          h.end,
          h.name,
          custom: false,
        );
      } else {
        merged.add(h);
      }
    }
    return merged;
  }

  /// Offer a make-up day only in the editor. Opening the list or importing
  /// the official calendar must never assign courses to an unconfirmed date.
  static DateTime? suggestedDay(Holiday work, List<Holiday> entries) {
    if (work.follow != null) return work.follow;
    final year = entries.where((h) => h.start.year == work.start.year);
    final breaks = year.where((h) => !h.workday).toList();
    if (breaks.isEmpty) return null;

    Holiday closest(Holiday swap) {
      final name = swap.name.replaceFirst(RegExp(r'(补班|调休)+$'), '');
      int score(Holiday h) {
        if (name.isNotEmpty &&
            (name.startsWith(h.name) || h.name.startsWith(name))) {
          return -1;
        }
        return swap.start.isBefore(h.start)
            ? h.start.daysFrom(swap.start)
            : swap.start.daysFrom(h.end).abs();
      }

      return breaks.reduce((a, b) => score(a) <= score(b) ? a : b);
    }

    final target = closest(work).name;
    final busy = {
      for (final h in year)
        if (h.follow != null) h.follow,
    };
    final pending =
        year
            .where(
              (h) => h.workday && h.follow == null && closest(h).name == target,
            )
            .toList()
          ..sort((a, b) => b.start.compareTo(a.start));
    int index = pending.indexOf(work);
    if (index < 0) return null;
    final blocks = breaks.where((h) => h.name == target).toList()
      ..sort((a, b) => b.end.compareTo(a.end));
    for (final h in blocks) {
      for (var day = h.end; !day.isBefore(h.start); day = day.addDays(-1)) {
        if (day.weekday > 5 || busy.contains(day)) continue;
        if (index == 0) return day;
        index--;
      }
    }
    return null;
  }

  static List<Holiday> merge(
    List<Holiday> stored,
    int year,
    List<Holiday> incoming,
  ) {
    final retained = stored
        .where((h) => h.custom || h.start.year != year)
        .toList();
    return [
      ...retained,
      for (final h in incoming)
        if (!retained.any((v) => v.start == h.start && v.end == h.end)) h,
    ]..sort((a, b) => a.start.compareTo(b.start));
  }
}
