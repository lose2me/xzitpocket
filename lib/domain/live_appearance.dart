import 'package:characters/characters.dart';

import 'values.dart';

/// Only a short, stable label is passed to Android. Omitting it gives the
/// platform chronometer priority, even while the app is suspended.
enum LiveSlot {
  course,
  location,
  countdown;

  static LiveSlot read(
    Json settings,
    String key, [
    LiveSlot fallback = course,
  ]) {
    final index = settings.integer(key, fallback.index);
    return index >= 0 && index < values.length ? values[index] : fallback;
  }

  String? criticalText(String title, String room) {
    if (this == countdown) return null;
    final caption = this == location && room.trim().isNotEmpty ? room : title;
    return caption.trim().characters.take(7).toString();
  }
}

class LiveAppearance {
  LiveAppearance(Json settings)
    : android = LiveSlot.read(settings, 'liveRight'),
      left = LiveSlot.read(
        settings,
        'islandLeft',
        settings.flag('compactRoom') ? LiveSlot.location : LiveSlot.course,
      ),
      right = LiveSlot.read(
        settings,
        'islandRight',
        settings.containsKey('compactRoom')
            ? LiveSlot.countdown
            : LiveSlot.location,
      ),
      aod = LiveSlot.read(settings, 'islandAod'),
      glow = settings.flag('islandGlow'),
      superIsland =
          settings.flag('activity', true) && settings.flag('superIsland'),
      inClass = LiveSlot.read(settings, 'islandInClass', LiveSlot.countdown);

  final LiveSlot android, left, right, inClass, aod;
  final bool superIsland, glow;

  // Serialized once per plan, not once per lesson. SystemUI owns the countdown.
  Json? xiaomi(String Function(String) tr) => superIsland
      ? {
          'left': left.index,
          'right': right.index,
          'aod': aod.index,
          'glow': glow,
          'minutes': tr('%d分钟'),
          'starts': tr('上课'),
          'ends': tr('下课'),
          'inClass': tr('正在上课'),
          'upcoming': tr('即将上课'),
          'untilEnd': tr('距离下课'),
          'location': tr('地点'),
          'schedule': tr('查看课表'),
        }
      : null;
}
