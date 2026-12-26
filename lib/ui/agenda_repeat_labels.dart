import '../domain/agenda.dart';
import 'locale.dart';
import 'package:flutter/widgets.dart';

const repeatOrdinals = {
  1: '第一个',
  2: '第二个',
  3: '第三个',
  4: '第四个',
  5: '第五个',
  -1: '最后一个',
};

extension RepeatLabels on BuildContext {
  String get _separator => Strings.of(this) == 4 ? ', ' : ' ';

  String repeatWeekdays(List<int> days) => switch (days) {
    [1, 2, 3, 4, 5, 6, 7] => tr('整周'),
    [1, 2, 3, 4, 5] => tr('周一至周五'),
    [6, 7] => tr('周末'),
    _ => days.map(weekday).join(_separator),
  };

  String repeatMonth(int month) => Strings.of(this) == 4
      ? const [
          'Jan',
          'Feb',
          'Mar',
          'Apr',
          'May',
          'Jun',
          'Jul',
          'Aug',
          'Sep',
          'Oct',
          'Nov',
          'Dec',
        ][month - 1]
      : '$month月';

  String repeatSummary(AgendaPattern pattern) {
    final n = pattern.interval;
    switch (pattern.unit) {
      case 1:
        return n == 1 ? tr('每天') : fmt('每 %d 天', [n]);
      case 2:
        final days = repeatWeekdays(pattern.days);
        return n == 1 ? fmt('每周 %s', [days]) : fmt('每 %d 周的 %s', [n, days]);
      case 3:
        final dates = pattern.monthDays.where((d) => d > 0).join(_separator);
        final last = pattern.monthDays.contains(-1);
        return [
          if (dates.isNotEmpty)
            n == 1 ? fmt('每月 %s 日', [dates]) : fmt('每 %d 月的 %s 日', [n, dates]),
          if (last) n == 1 ? tr('每月最后一天') : fmt('每 %d 月的最后一天', [n]),
        ].join(_separator);
      case 4:
        final ordinal = tr(repeatOrdinals[pattern.ordinal]!);
        final days = repeatWeekdays(pattern.days);
        return n == 1
            ? fmt('每月%s%s', [ordinal, days])
            : fmt('每 %d 月的%s%s', [n, ordinal, days]);
      case 5:
        final months = pattern.months.map(repeatMonth).join(_separator);
        final days = pattern.monthDays
            .map((d) => d == -1 ? tr('月末') : '$d')
            .join(_separator);
        return n == 1
            ? fmt('每年 %s %d 日', [months, days])
            : fmt('每 %d 年的 %s %d 日', [n, months, days]);
      default:
        return tr('不重复');
    }
  }

  String repeatEndOnDateLabel() => switch (Strings.of(this)) {
    4 => 'On a date',
    3 => '日付',
    _ => tr('时间'),
  };

  String repeatEndAfterCountLabel() => switch (Strings.of(this)) {
    4 => 'After a count',
    _ => tr('次数'),
  };

  String repeatEnding(AgendaPattern pattern) {
    if (pattern.until case final date?) {
      final day = dayLabel(date);
      if (date.year == pattern.anchor.year) return day;
      return Strings.of(this) == 4 ? '$day, ${date.year}' : '${date.year}年$day';
    }
    return pattern.count > 0 ? fmt('%d 次', [pattern.count]) : tr('永不');
  }
}
