import 'values.dart';

typedef LunarDate = ({int year, int month, int day, bool leap});

/// NexioSchedule's 1900–2100 civil calendar. Use UTC day numbers throughout,
/// including for a device whose local time zone observes daylight saving.
abstract final class ChineseCalendar {
  static const _baseYear = 1900;
  // Bits 4..15 encode month lengths from December to January. The low
  // nibble selects a leap month, bit 16 its length.
  // dart format off
  static const _years = [
    0x04bd8, 0x04ae0, 0x0a570, 0x054d5, 0x0d260, 0x0d950, 0x16554, 0x056a0,
    0x09ad0, 0x055d2, 0x04ae0, 0x0a5b6, 0x0a4d0, 0x0d250, 0x1d255, 0x0b540,
    0x0d6a0, 0x0ada2, 0x095b0, 0x14977, 0x04970, 0x0a4b0, 0x0b4b5, 0x06a50,
    0x06d40, 0x1ab54, 0x02b60, 0x09570, 0x052f2, 0x04970, 0x06566, 0x0d4a0,
    0x0ea50, 0x16a95, 0x05ad0, 0x02b60, 0x186e3, 0x092e0, 0x1c8d7, 0x0c950,
    0x0d4a0, 0x1d8a6, 0x0b550, 0x056a0, 0x1a5b4, 0x025d0, 0x092d0, 0x0d2b2,
    0x0a950, 0x0b557, 0x06ca0, 0x0b550, 0x15355, 0x04da0, 0x0a5b0, 0x14573,
    0x052b0, 0x0a9a8, 0x0e950, 0x06aa0, 0x0aea6, 0x0ab50, 0x04b60, 0x0aae4,
    0x0a570, 0x05260, 0x0f263, 0x0d950, 0x05b57, 0x056a0, 0x096d0, 0x04dd5,
    0x04ad0, 0x0a4d0, 0x0d4d4, 0x0d250, 0x0d558, 0x0b540, 0x0b6a0, 0x195a6,
    0x095b0, 0x049b0, 0x0a974, 0x0a4b0, 0x0b27a, 0x06a50, 0x06d40, 0x0af46,
    0x0ab60, 0x09570, 0x04af5, 0x04970, 0x064b0, 0x074a3, 0x0ea50, 0x06b58,
    0x055c0, 0x0ab60, 0x096d5, 0x092e0, 0x0c960, 0x0d954, 0x0d4a0, 0x0da50,
    0x07552, 0x056a0, 0x0abb7, 0x025d0, 0x092d0, 0x0cab5, 0x0a950, 0x0b4a0,
    0x0baa4, 0x0ad50, 0x055d9, 0x04ba0, 0x0a5b0, 0x15176, 0x052b0, 0x0a930,
    0x07954, 0x06aa0, 0x0ad50, 0x05b52, 0x04b60, 0x0a6e6, 0x0a4e0, 0x0d260,
    0x0ea65, 0x0d530, 0x05aa0, 0x076a3, 0x096d0, 0x04afb, 0x04ad0, 0x0a4d0,
    0x1d0b6, 0x0d250, 0x0d520, 0x0dd45, 0x0b5a0, 0x056d0, 0x055b2, 0x049b0,
    0x0a577, 0x0a4b0, 0x0aa50, 0x1b255, 0x06d20, 0x0ada0, 0x14b63, 0x09370,
    0x049f8, 0x04970, 0x064b0, 0x168a6, 0x0ea50, 0x06aa0, 0x1a6c4, 0x0aae0,
    0x0a2e0, 0x0d2e3, 0x0c960, 0x0d557, 0x0d4a0, 0x0da50, 0x05d55, 0x056a0,
    0x0a6d0, 0x055d4, 0x052d0, 0x0a9b8, 0x0a950, 0x0b4a0, 0x0b6a6, 0x0ad50,
    0x055a0, 0x0aba4, 0x0a5b0, 0x052b0, 0x0b273, 0x06930, 0x07337, 0x06aa0,
    0x0ad50, 0x14b55, 0x04b60, 0x0a570, 0x054e4, 0x0d160, 0x0e968, 0x0d520,
    0x0daa0, 0x16aa6, 0x056d0, 0x04ae0, 0x0a9d4, 0x0a2d0, 0x0d150, 0x0f252,
    0x0d520,

  ];
  static const _offsetMinutes = [
    0, 21208, 42467, 63836, 85337, 107014, 128867, 150921,
    173149, 195551, 218072, 240693, 263343, 285989, 308563, 331033,
    353350, 375494, 397447, 419210, 440795, 462224, 483532, 504758,
  ];
  // dart format on

  static int _monthDays(int info, int month) =>
      29 + ((info >> (16 - month)) & 1);

  // Indexed once on first use. A date can only belong to the current
  // lunar year or the preceding one, so no scan from 1900 on each rebuild.
  static final _starts = _newYears();
  static List<int> _newYears() {
    var epoch =
        DateTime.utc(1900, 1, 31).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    final starts = <int>[];
    for (final info in _years) {
      starts.add(epoch);
      for (int m = (info & 15) == 0 ? 1 : 0; m <= 12; m++) {
        epoch += _monthDays(info, m);
      }
    }
    return starts;
  }

  static LunarDate? lunar(DateTime date) {
    var index = date.year - _baseYear;
    if (index < 0 || index >= _years.length) return null;
    final epoch = date.daysFrom(DateTime.utc(1970));
    if (epoch < _starts[index]) index--;
    if (index < 0) return null;
    var offset = epoch - _starts[index];
    final year = index + _baseYear;
    final info = _years[index];
    for (int month = 1; month <= 12; month++) {
      final days = _monthDays(info, month);
      if (offset < days) {
        return (year: year, month: month, day: offset + 1, leap: false);
      }
      offset -= days;
      if ((info & 15) == month) {
        final leapDays = _monthDays(info, 0);
        if (offset < leapDays) {
          return (year: year, month: month, day: offset + 1, leap: true);
        }
        offset -= leapDays;
      }
    }
    return null;
  }

  static bool lunarEve(DateTime date) {
    final index = date.year - _baseYear;
    return index >= 0 &&
        index < _years.length &&
        date.daysFrom(DateTime.utc(1970)) + 1 == _starts[index];
  }

  /// The two solar terms in each month, starting at Minor Cold.
  static int? solarTerm(DateTime date) {
    final year = date.year - _baseYear;
    if (year < 0 || year >= _years.length) return null;
    final epoch = date.daysFrom(DateTime.utc(1970));
    final base = 31556925974.7 * year;
    for (var i = (date.month - 1) * 2; i < date.month * 2; i++) {
      final ms = base + _offsetMinutes[i] * 60000 - 2208549300000.0;
      if ((ms / Duration.millisecondsPerDay).floor() == epoch) return i;
    }
    return null;
  }
}
