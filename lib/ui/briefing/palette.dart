part of 'art.dart';

class _Palette {
  const _Palette(
    this.wash,
    this.washAlpha,
    this.accent,
    this.accent2,
    this.dark,
  );
  final Color wash, accent, accent2;
  final double washAlpha;
  final bool dark;
  Color get overlay => dark ? _white : wash.mixWith(_white, .45);
}

// dart format off
_Palette _palette(DayMotif motif, bool dark) => switch (motif) {
  DayMotif.newYear || DayMotif.nationalDay => dark
      ? const _Palette(Color(0xFFC8322E), 0.28, Color(0xFFFF9A5B), Color(0xFFFFD166), true)
      : const _Palette(Color(0xFFE5484D), 0.22, Color(0xFFC62828), Color(0xFFD98A00), false),
  DayMotif.lunarEve || DayMotif.springFestival => dark
      ? const _Palette(Color(0xFFE5484D), 0.30, Color(0xFFE5484D), Color(0xFFF6C453), true)
      : const _Palette(Color(0xFFE5484D), 0.24, Color(0xFFD5343A), Color(0xFFE09400), false),
  DayMotif.newYearsEve => dark
      ? const _Palette(Color(0xFF3D4EDB), 0.34, Color(0xFFFFD98A), Color(0xFFFF8FA3), true)
      : const _Palette(Color(0xFF3D4EDB), 0.30, Color(0xFFE07A00), Color(0xFFD6336C), false),
  DayMotif.midAutumn => dark
      ? const _Palette(Color(0xFF3D4EDB), 0.32, Color(0xFFFFE7A3), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFF3D4EDB), 0.28, Color(0xFFF2B134), Color(0xFFFFFFFF), false),
  DayMotif.lantern => dark
      ? const _Palette(Color(0xFFFF8A3D), 0.28, Color(0xFFF2622E), Color(0xFFF6C453), true)
      : const _Palette(Color(0xFFFF8A3D), 0.22, Color(0xFFE0531B), Color(0xFFE09400), false),
  DayMotif.dragonBoat => dark
      ? const _Palette(Color(0xFF2E9E6B), 0.28, Color(0xFF3FAE74), Color(0xFF8FD694), true)
      : const _Palette(Color(0xFF2E9E6B), 0.22, Color(0xFF2A8F5E), Color(0xFF63B36B), false),
  DayMotif.doubleNinth => dark
      ? const _Palette(Color(0xFFF2A33A), 0.28, Color(0xFFFFC94D), Color(0xFFFFF0B8), true)
      : const _Palette(Color(0xFFF2A33A), 0.22, Color(0xFFE8920C), Color(0xFFFFE08A), false),
  DayMotif.laba => dark
      ? const _Palette(Color(0xFFC8553D), 0.30, Color(0xFFD9644A), Color(0xFFFFE8CC), true)
      : const _Palette(Color(0xFFC8553D), 0.24, Color(0xFFC24A32), Color(0xFFB8703C), false),
  DayMotif.qingming => dark
      ? const _Palette(Color(0xFF4CAF7D), 0.28, Color(0xFF5FBF8A), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFF4CAF7D), 0.22, Color(0xFF3A9A68), Color(0xFFFFFFFF), false),
  DayMotif.holiday => dark
      ? const _Palette(Color(0xFFFF7A59), 0.26, Color(0xFFFF7A59), Color(0xFFFFC2A8), true)
      : const _Palette(Color(0xFFFF7A59), 0.20, Color(0xFFEE5A36), Color(0xFFFFB59B), false),
  DayMotif.termXiaohan => dark
      ? const _Palette(Color(0xFF4C8DF6), 0.26, Color(0xFFA9CCFF), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFF4C8DF6), 0.20, Color(0xFF2F6FE0), Color(0xFFFFFFFF), false),
  DayMotif.termDahan => dark
      ? const _Palette(Color(0xFF3F6FD0), 0.30, Color(0xFF9FC3FF), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFF3F6FD0), 0.24, Color(0xFF2558C8), Color(0xFFFFFFFF), false),
  DayMotif.termLichun => dark
      ? const _Palette(Color(0xFF7BB53A), 0.26, Color(0xFF9BD34E), Color(0xFFE6F4B0), true)
      : const _Palette(Color(0xFF7BB53A), 0.20, Color(0xFF5C9622), Color(0xFFC9E07A), false),
  DayMotif.termYushui => dark
      ? const _Palette(Color(0xFF3A8FB7), 0.28, Color(0xFF7FC8E8), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFF3A8FB7), 0.22, Color(0xFF23749C), Color(0xFFFFFFFF), false),
  DayMotif.termJingzhe => dark
      ? const _Palette(Color(0xFF6B5BD6), 0.30, Color(0xFFFFC93C), Color(0xFFB9B2F5), true)
      : const _Palette(Color(0xFF6B5BD6), 0.24, Color(0xFFE89A00), Color(0xFF8E86E8), false),
  DayMotif.termChunfen => dark
      ? const _Palette(Color(0xFF5BAE7B), 0.26, Color(0xFFF2B01E), Color(0xFFE8F6C8), true)
      : const _Palette(Color(0xFF5BAE7B), 0.20, Color(0xFFD98A00), Color(0xFF3F9A63), false),
  DayMotif.termGuyu => dark
      ? const _Palette(Color(0xFF3E9E8F), 0.28, Color(0xFF6FD0BC), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFF3E9E8F), 0.22, Color(0xFF23806F), Color(0xFFFFFFFF), false),
  DayMotif.termLixia => dark
      ? const _Palette(Color(0xFFE86A92), 0.26, Color(0xFFFF8FB1), Color(0xFF4CAF7D), true)
      : const _Palette(Color(0xFFE86A92), 0.20, Color(0xFFD63F6F), Color(0xFF2F9E6B), false),
  DayMotif.termXiaoman => dark
      ? const _Palette(Color(0xFFA8B62E), 0.26, Color(0xFFE6C94A), Color(0xFF9BD34E), true)
      : const _Palette(Color(0xFFA8B62E), 0.20, Color(0xFFB88A00), Color(0xFF5C9622), false),
  DayMotif.termMangzhong => dark
      ? const _Palette(Color(0xFFB99A2E), 0.28, Color(0xFFF0C24A), Color(0xFF9BD34E), true)
      : const _Palette(Color(0xFFB99A2E), 0.22, Color(0xFFA87600), Color(0xFF5C9622), false),
  DayMotif.termXiazhi => dark
      ? const _Palette(Color(0xFFF2811D), 0.28, Color(0xFFFFB13D), Color(0xFFFFE08A), true)
      : const _Palette(Color(0xFFF2811D), 0.22, Color(0xFFE0600A), Color(0xFFFFB13D), false),
  DayMotif.termXiaoshu => dark
      ? const _Palette(Color(0xFFE5484D), 0.28, Color(0xFFFF6B6B), Color(0xFF3FAE74), true)
      : const _Palette(Color(0xFFE5484D), 0.22, Color(0xFFD5343A), Color(0xFF2A8F5E), false),
  DayMotif.termDashu => dark
      ? const _Palette(Color(0xFFE53E1F), 0.30, Color(0xFFFF7A3D), Color(0xFFFFC24A), true)
      : const _Palette(Color(0xFFE53E1F), 0.24, Color(0xFFD2300F), Color(0xFFF59E0B), false),
  DayMotif.termLiqiu => dark
      ? const _Palette(Color(0xFFD98B2B), 0.28, Color(0xFFF0B85A), Color(0xFFFFE0A8), true)
      : const _Palette(Color(0xFFD98B2B), 0.22, Color(0xFFB96A0B), Color(0xFFE8A93A), false),
  DayMotif.termChushu => dark
      ? const _Palette(Color(0xFF2E9E9E), 0.28, Color(0xFFE9A66B), Color(0xFF7FD1D1), true)
      : const _Palette(Color(0xFF2E9E9E), 0.22, Color(0xFFC97B32), Color(0xFF2A8C8C), false),
  DayMotif.termBailu => dark
      ? const _Palette(Color(0xFF3FA89B), 0.28, Color(0xFF6FD0C0), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFF3FA89B), 0.22, Color(0xFF23806F), Color(0xFFFFFFFF), false),
  DayMotif.termQiufen => dark
      ? const _Palette(Color(0xFFC98A2B), 0.28, Color(0xFFFFC93C), Color(0xFF6B7BE8), true)
      : const _Palette(Color(0xFFC98A2B), 0.22, Color(0xFFE09600), Color(0xFF3D4EDB), false),
  DayMotif.termHanlu => dark
      ? const _Palette(Color(0xFF4C6FB8), 0.28, Color(0xFFB8CCF5), Color(0xFFF2A93B), true)
      : const _Palette(Color(0xFF4C6FB8), 0.22, Color(0xFF2F4F9E), Color(0xFFE08A1B), false),
  DayMotif.termShuangjiang => dark
      ? const _Palette(Color(0xFFB4543A), 0.30, Color(0xFFE07A5F), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFFB4543A), 0.24, Color(0xFFA8432B), Color(0xFFFFFFFF), false),
  DayMotif.termLidong => dark
      ? const _Palette(Color(0xFF5B7DB8), 0.28, Color(0xFFA9C4F0), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFF5B7DB8), 0.22, Color(0xFF3F5F9E), Color(0xFFFFFFFF), false),
  DayMotif.termXiaoxue => dark
      ? const _Palette(Color(0xFF6C9BE0), 0.24, Color(0xFFBBD7FB), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFF6C9BE0), 0.18, Color(0xFF3F7FD8), Color(0xFFFFFFFF), false),
  DayMotif.termDaxue => dark
      ? const _Palette(Color(0xFF3F6FD0), 0.30, Color(0xFF9FC3FF), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFF3F6FD0), 0.24, Color(0xFF2558C8), Color(0xFFFFFFFF), false),
  DayMotif.termDongzhi => dark
      ? const _Palette(Color(0xFFC8553D), 0.30, Color(0xFFD9644A), Color(0xFFFFE8CC), true)
      : const _Palette(Color(0xFFC8553D), 0.24, Color(0xFFC24A32), Color(0xFFB8703C), false),
  DayMotif.laborDay => dark
      ? const _Palette(Color(0xFFE5484D), 0.28, Color(0xFFFFB13D), Color(0xFF7BC96F), true)
      : const _Palette(Color(0xFFE5484D), 0.22, Color(0xFFC62828), Color(0xFF2F8F4E), false),
  DayMotif.treePlantingDay => dark
      ? const _Palette(Color(0xFF4CAF7D), 0.28, Color(0xFF7BD88F), Color(0xFFB5651D), true)
      : const _Palette(Color(0xFF4CAF7D), 0.22, Color(0xFF2F9E5B), Color(0xFF8B5A2B), false),
  DayMotif.youthDay => dark
      ? const _Palette(Color(0xFFE5484D), 0.28, Color(0xFFFF7A3D), Color(0xFFFFD166), true)
      : const _Palette(Color(0xFFE5484D), 0.22, Color(0xFFD9480F), Color(0xFFD98A00), false),
  DayMotif.childrensDay => dark
      ? const _Palette(Color(0xFF4C8DF6), 0.26, Color(0xFFFF8FA3), Color(0xFFFFD166), true)
      : const _Palette(Color(0xFF4C8DF6), 0.20, Color(0xFFD6336C), Color(0xFFE09600), false),
  DayMotif.teachersDay => dark
      ? const _Palette(Color(0xFF2E9E9E), 0.26, Color(0xFFE9A66B), Color(0xFFF2B01E), true)
      : const _Palette(Color(0xFF2E9E9E), 0.20, Color(0xFFC97B32), Color(0xFFD98A00), false),
  DayMotif.christmas => dark
      ? const _Palette(Color(0xFFC8322E), 0.28, Color(0xFF3FAE74), Color(0xFFFFD166), true)
      : const _Palette(Color(0xFFE5484D), 0.22, Color(0xFF2A8F5E), Color(0xFFD98A00), false),
  DayMotif.valentinesDay => dark
      ? const _Palette(Color(0xFFE86A92), 0.26, Color(0xFFFF6B8E), Color(0xFFFFC2D1), true)
      : const _Palette(Color(0xFFE86A92), 0.20, Color(0xFFD63F6F), Color(0xFFE0457B), false),
  DayMotif.aprilFoolsDay => dark
      ? const _Palette(Color(0xFF8B5BD6), 0.26, Color(0xFFFFC93C), Color(0xFFFF6B6B), true)
      : const _Palette(Color(0xFF8B5BD6), 0.20, Color(0xFFD98A00), Color(0xFFD5343A), false),
  DayMotif.mothersDay => dark
      ? const _Palette(Color(0xFFE86A92), 0.26, Color(0xFFFF8FB1), Color(0xFF4CAF7D), true)
      : const _Palette(Color(0xFFE86A92), 0.20, Color(0xFFD63F6F), Color(0xFF2F9E6B), false),
  DayMotif.fathersDay => dark
      ? const _Palette(Color(0xFF4C6FB8), 0.28, Color(0xFF9FC3FF), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFF4C6FB8), 0.22, Color(0xFF2F4F9E), Color(0xFF8E9BE8), false),
  DayMotif.qixi => dark
      ? const _Palette(Color(0xFF5B5BD6), 0.28, Color(0xFFB8C4F5), Color(0xFFFFE7A3), true)
      : const _Palette(Color(0xFF5B5BD6), 0.22, Color(0xFF3D4EDB), Color(0xFFE09600), false),
  DayMotif.xiaonian => dark
      ? const _Palette(Color(0xFFC8553D), 0.28, Color(0xFFE9A66B), Color(0xFFFFE8CC), true)
      : const _Palette(Color(0xFFC8553D), 0.22, Color(0xFFB96A0B), Color(0xFFC97B32), false),
  DayMotif.longtaitou => dark
      ? const _Palette(Color(0xFF2E9E9E), 0.28, Color(0xFFA9E4E4), Color(0xFFFFB13D), true)
      : const _Palette(Color(0xFF2E9E9E), 0.22, Color(0xFF1F7F7F), Color(0xFFD98A00), false),
  DayMotif.doubleEleven => dark
      ? const _Palette(Color(0xFFE5484D), 0.28, Color(0xFFFF7A59), Color(0xFFFFD166), true)
      : const _Palette(Color(0xFFE5484D), 0.22, Color(0xFFD5343A), Color(0xFFD98A00), false),
  DayMotif.halloween => dark
      ? const _Palette(Color(0xFFF2811D), 0.28, Color(0xFFFF9A3D), Color(0xFF3B2A20), true)
      : const _Palette(Color(0xFFF2811D), 0.22, Color(0xFFE0600A), Color(0xFF5B3A1F), false),
  DayMotif.womensDay => dark
      ? const _Palette(Color(0xFFE86A92), 0.24, Color(0xFFFF8FB1), Color(0xFFFFD166), true)
      : const _Palette(Color(0xFFE86A92), 0.18, Color(0xFFD63F6F), Color(0xFFD98A00), false),
  DayMotif.nursesDay => dark
      ? const _Palette(Color(0xFF4C9BE8), 0.24, Color(0xFFFFFFFF), Color(0xFFFF6B6B), true)
      : const _Palette(Color(0xFF4C9BE8), 0.18, Color(0xFF8FB4E8), Color(0xFFD5343A), false),
  DayMotif.cpcFoundingDay => dark
      ? const _Palette(Color(0xFFE5484D), 0.28, Color(0xFFE5484D), Color(0xFFFFD166), true)
      : const _Palette(Color(0xFFE5484D), 0.22, Color(0xFFD5343A), Color(0xFFD98A00), false),
  DayMotif.armyDay => dark
      ? const _Palette(Color(0xFF5C8A3C), 0.26, Color(0xFFFFD166), Color(0xFF9BD34E), true)
      : const _Palette(Color(0xFF5C8A3C), 0.20, Color(0xFFD98A00), Color(0xFF5C9622), false),
  DayMotif.fireSafetyDay => dark
      ? const _Palette(Color(0xFFE5484D), 0.26, Color(0xFFFF6B6B), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFFE5484D), 0.20, Color(0xFFD5343A), Color(0xFF4A4A4A), false),
  DayMotif.martyrsDay => dark
      ? const _Palette(Color(0xFF5B7DB8), 0.24, Color(0xFFB8CCF5), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFF5B7DB8), 0.18, Color(0xFF3F5F9E), Color(0xFF8E9BE8), false),
  DayMotif.nationalMemorialDay => dark
      ? const _Palette(Color(0xFF6B5BD6), 0.26, Color(0xFFFFFFFF), Color(0xFFFFC93C), true)
      : const _Palette(Color(0xFF6B5BD6), 0.20, Color(0xFF8E86E8), Color(0xFFE89A00), false),
  DayMotif.worldBookDay => dark
      ? const _Palette(Color(0xFF3E9E8F), 0.24, Color(0xFF6FD0BC), Color(0xFFFFD166), true)
      : const _Palette(Color(0xFF3E9E8F), 0.18, Color(0xFF23806F), Color(0xFFD98A00), false),
  DayMotif.museumDay => dark
      ? const _Palette(Color(0xFFB99A2E), 0.24, Color(0xFFF0C24A), Color(0xFFFFFFFF), true)
      : const _Palette(Color(0xFFB99A2E), 0.18, Color(0xFFA87600), Color(0xFF6B5B3B), false),
  DayMotif.zhongyuan => dark
      ? const _Palette(Color(0xFF3A8FB7), 0.26, Color(0xFFFFB13D), Color(0xFF7FC8E8), true)
      : const _Palette(Color(0xFF3A8FB7), 0.20, Color(0xFFD98A00), Color(0xFF23749C), false),
  DayMotif.hanyi => dark
      ? const _Palette(Color(0xFF6B5BD6), 0.24, Color(0xFFB9B2F5), Color(0xFFFFE7A3), true)
      : const _Palette(Color(0xFF6B5BD6), 0.18, Color(0xFF6B5BD6), Color(0xFFD98A00), false),
  DayMotif.xiayuan => dark
      ? const _Palette(Color(0xFFE53E1F), 0.26, Color(0xFFFF9A3D), Color(0xFFFFE08A), true)
      : const _Palette(Color(0xFFE53E1F), 0.20, Color(0xFFD2300F), Color(0xFFE09600), false),
  DayMotif.shangsi => dark
      ? const _Palette(Color(0xFF4CAF7D), 0.24, Color(0xFF7BD88F), Color(0xFF7FC8E8), true)
      : const _Palette(Color(0xFF4CAF7D), 0.18, Color(0xFF2F9E5B), Color(0xFF23749C), false),
  DayMotif.hanshi => dark
      ? const _Palette(Color(0xFF7BB53A), 0.24, Color(0xFF9BD34E), Color(0xFFE6F4B0), true)
      : const _Palette(Color(0xFF7BB53A), 0.18, Color(0xFF5C9622), Color(0xFF8E9B5B), false),
  DayMotif.thanksgiving => dark
      ? const _Palette(Color(0xFFF2811D), 0.26, Color(0xFFFF9A3D), Color(0xFF9BD34E), true)
      : const _Palette(Color(0xFFF2811D), 0.20, Color(0xFFE0600A), Color(0xFF5C9622), false),
};
// dart format on
