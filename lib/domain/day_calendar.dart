import 'chinese_calendar.dart';

/// Visuals can coincide. A holiday, observance and solar term can share a card.
enum DayMotif {
  newYear('元旦'),
  newYearsEve('跨年夜'),
  lunarEve('除夕'),
  springFestival('春节'),
  lantern('元宵节'),
  dragonBoat('端午节'),
  midAutumn('中秋节'),
  doubleNinth('重阳节'),
  laba('腊八节'),
  nationalDay(),
  qingming('清明'),
  holiday(),
  termXiaohan('小寒'),
  termDahan('大寒'),
  termLichun('立春'),
  termYushui('雨水'),
  termJingzhe('惊蛰'),
  termChunfen('春分'),
  termGuyu('谷雨'),
  termLixia('立夏'),
  termXiaoman('小满'),
  termMangzhong('芒种'),
  termXiazhi('夏至'),
  termXiaoshu('小暑'),
  termDashu('大暑'),
  termLiqiu('立秋'),
  termChushu('处暑'),
  termBailu('白露'),
  termQiufen('秋分'),
  termHanlu('寒露'),
  termShuangjiang('霜降'),
  termLidong('立冬'),
  termXiaoxue('小雪'),
  termDaxue('大雪'),
  termDongzhi('冬至'),
  laborDay('劳动节'),
  treePlantingDay('植树节'),
  youthDay('青年节'),
  childrensDay('儿童节'),
  teachersDay('教师节'),
  christmas('圣诞节'),
  valentinesDay('情人节'),
  aprilFoolsDay('愚人节'),
  mothersDay('母亲节'),
  fathersDay('父亲节'),
  qixi('七夕'),
  xiaonian('小年'),
  longtaitou('龙抬头'),
  doubleEleven('双十一'),
  halloween('万圣夜'),
  womensDay('妇女节'),
  nursesDay('护士节'),
  cpcFoundingDay('建党节'),
  armyDay('建军节'),
  fireSafetyDay('消防日'),
  martyrsDay('烈士纪念日'),
  nationalMemorialDay('国家公祭日'),
  worldBookDay('读书日'),
  museumDay('博物馆日'),
  zhongyuan('中元节'),
  hanyi('寒衣节'),
  xiayuan('下元节'),
  shangsi('上巳节'),
  hanshi('寒食节'),
  thanksgiving('感恩节');

  const DayMotif([this.nameKey]);
  final String? nameKey;

  static const terms = [
    termXiaohan,
    termDahan,
    termLichun,
    termYushui,
    termJingzhe,
    termChunfen,
    qingming,
    termGuyu,
    termLixia,
    termXiaoman,
    termMangzhong,
    termXiazhi,
    termXiaoshu,
    termDashu,
    termLiqiu,
    termChushu,
    termBailu,
    termQiufen,
    termHanlu,
    termShuangjiang,
    termLidong,
    termXiaoxue,
    termDaxue,
    termDongzhi,
  ];
}

class DayCalendar {
  DayCalendar(this.date);

  final DateTime date;
  late final _lunar = ChineseCalendar.lunar(date);
  late final term = switch (ChineseCalendar.solarTerm(date)) {
    final i? => DayMotif.terms[i],
    null => null,
  };

  late final festival = switch ((date.month, date.day)) {
    (1, 1) => DayMotif.newYear,
    (12, 31) => DayMotif.newYearsEve,
    _ => switch (_lunar) {
      (month: 12, year: _, day: _, leap: _)
          when ChineseCalendar.lunarEve(date) =>
        DayMotif.lunarEve,
      (leap: false, month: final m, day: final d, year: _) => switch ((m, d)) {
        (1, 1) => DayMotif.springFestival,
        (1, 15) => DayMotif.lantern,
        (5, 5) => DayMotif.dragonBoat,
        (8, 15) => DayMotif.midAutumn,
        (9, 9) => DayMotif.doubleNinth,
        (12, 8) => DayMotif.laba,
        _ => null,
      },
      _ => null,
    },
  };

  static const _fixed = {
    (2, 14): DayMotif.valentinesDay,
    (3, 8): DayMotif.womensDay,
    (3, 12): DayMotif.treePlantingDay,
    (4, 1): DayMotif.aprilFoolsDay,
    (4, 23): DayMotif.worldBookDay,
    (5, 1): DayMotif.laborDay,
    (5, 4): DayMotif.youthDay,
    (5, 12): DayMotif.nursesDay,
    (5, 18): DayMotif.museumDay,
    (6, 1): DayMotif.childrensDay,
    (7, 1): DayMotif.cpcFoundingDay,
    (8, 1): DayMotif.armyDay,
    (9, 10): DayMotif.teachersDay,
    (9, 30): DayMotif.martyrsDay,
    (10, 1): DayMotif.nationalDay,
    (10, 31): DayMotif.halloween,
    (11, 9): DayMotif.fireSafetyDay,
    (11, 11): DayMotif.doubleEleven,
    (12, 13): DayMotif.nationalMemorialDay,
    (12, 25): DayMotif.christmas,
  };
  static const _traditional = {
    (2, 2): DayMotif.longtaitou,
    (3, 3): DayMotif.shangsi,
    (7, 7): DayMotif.qixi,
    (7, 15): DayMotif.zhongyuan,
    (10, 1): DayMotif.hanyi,
    (10, 15): DayMotif.xiayuan,
    (12, 23): DayMotif.xiaonian,
    (12, 24): DayMotif.xiaonian,
  };
  late final List<DayMotif> observances = _observances();

  List<DayMotif> _observances() {
    final lunar = _lunar;
    final nth = (date.day - 1) ~/ 7 + 1;
    return [
      ?_fixed[(date.month, date.day)],
      if (date.month == 5 && date.weekday == 7 && nth == 2) DayMotif.mothersDay,
      if (date.month == 6 && date.weekday == 7 && nth == 3) DayMotif.fathersDay,
      if (date.month == 11 && date.weekday == 4 && nth == 4)
        DayMotif.thanksgiving,
      if (lunar != null && !lunar.leap) ?_traditional[(lunar.month, lunar.day)],
      if (date.month == 4 &&
          ChineseCalendar.solarTerm(DateTime.utc(date.year, 4, date.day + 1)) ==
              6)
        DayMotif.hanshi,
    ];
  }
}
