import 'package:characters/characters.dart';

import 'reminder_sections.dart';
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

/// Shared by automatic delivery, manual reposts and the isolated Android demo.
Json notificationLabels(String Function(String) tr) => {
  'alertChannel': tr('课程与日程提醒'),
  'liveChannel': tr('课中提醒'),
  'view': tr('查看课表'),
  'focus': tr('上课勿扰'),
  'focusPermission': tr('请先在「课程提醒」中授予勿扰权限'),
  'focusDisabled': tr('已关闭上课勿扰'),
  'focusEnabled': tr('已开启上课勿扰，下课后恢复'),
  'focusReminder': tr('请先在「课程提醒」中开启课程提醒'),
  'focusFailure': tr('开启失败，请检查勿扰权限'),
  'lead': tr('%d分钟后上课｜%s'),
  'minutes': tr('%d分钟'),
  'now': tr('现在上课'),
  'progress': tr('%s下课｜还剩%d分钟'),
};

/// Run the same notification phases as a real course without inserting one
/// into the timetable, the widget or a calendar.
Json reminderDemo(Json settings, DateTime now, String Function(String) tr) {
  final appearance = LiveAppearance(settings);
  final title = tr('大学英语Ⅱ');
  final room = tr('博A201');
  final begins = now.add(const Duration(seconds: 70));
  final end = begins.add(const Duration(minutes: 2));
  final timing = InClassTiming.read(settings);
  final live = settings.flag('enabled') && settings.flag('live', true);
  final progress = timing.beforeEnd && timing.minutes < 2
      ? end.subtract(Duration(minutes: timing.minutes))
      : begins;
  return {
    'labels': notificationLabels(tr),
    'activity': settings.flag('activity', true),
    'superIsland': ?appearance.xiaomi(tr),
    'inClass': live,
    'progress': progress.millisecondsSinceEpoch,
    'phaseStart': begins.millisecondsSinceEpoch,
    'kind': 'next',
    'title': title,
    'courseTitle': title,
    'room': room,
    'criticalText': ?appearance.android.criticalText(title, room),
    'time': now.millisecondsSinceEpoch,
    'begins': begins.millisecondsSinceEpoch,
    'end': end.millisecondsSinceEpoch,
    'target': 'today',
    'body':
        '${hm(begins.hour * 60 + begins.minute)} - ${hm(end.hour * 60 + end.minute)} $room',
  };
}
