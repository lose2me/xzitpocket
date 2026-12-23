import 'dart:math';
import 'day.dart';
import 'schedule.dart';
import 'values.dart';

/// Pick once per time band. Rebuilding for a clock tick, theme change or
/// screen rotation must not shuffle the text under the reader.
class DayPhrases {
  DayPhrases(Json data, {int? seed})
    : salt = seed ?? Random().nextInt(1 << 30),
      pools = {
        for (final e in data.entries)
          e.key: (e.value as List).map(strings).toList(growable: false),
      };

  final int salt;
  final Map<String, List<List<String>>> pools;
  static final _field = RegExp(r'\{([a-z]+)\}');

  String _pick(String name, int seed, int language, [Json args = const {}]) {
    final lines = pools[name]!;
    final choices = lines[seed % lines.length];
    final singular = language == 4 && args['count'] == 1 && choices.length == 6;
    final text = choices[singular ? 5 : language.clamp(0, 4)];
    return args.isEmpty
        ? text
        : text.replaceAllMapped(_field, (m) => args[m[1]].toString());
  }

  String quote(DayPlan plan, int language) {
    final hour = plan.now.hour;
    final active = plan.active.firstOrNull;
    final next = plan.next;
    final scene = switch (plan) {
      _ when !plan.current =>
        plan.date.isBefore(plan.now.date) ? 'PastDay' : 'FutureDay',
      _ when plan.events.isEmpty => 'NoClass',
      _ when active != null => switch (_minutes(plan, active.end)) {
        <= 10 => 'InClassEnd',
        <= 30 => 'InClassMid',
        _ => 'InClassJust',
      },
      _ when hour < 5 || hour >= 23 => 'DeepNight',
      _ when next == null => 'AfterAll',
      _ when next == plan.events.first => 'BeforeFirst',
      _ when _minutes(plan, next.start) <= 15 => 'ShortBreak',
      _ => 'LongBreak',
    };
    final extra = switch (scene) {
      'ShortBreak' || 'LongBreak' => 'Break',
      'InClassEnd' || 'InClassMid' || 'InClassJust' => 'Class',
      'BeforeFirst' || 'NoClass' || 'AfterAll' => 'Free',
      _ => '',
    };
    final band = switch (hour) {
      < 5 || >= 23 => '',
      < 8 => 'Dawn',
      < 12 => 'Morning',
      < 14 => 'Noon',
      < 18 => 'Afternoon',
      < 21 => 'Evening',
      _ => 'Night',
    };
    final name = 'quotes$scene';
    final additional = 'extras$extra$band';
    final base = pools[name]!.length;
    final total = base + (pools[additional]?.length ?? 0);
    final index = (salt ^ scene.hashCode ^ (hour * 17)) % total;
    return index < base
        ? _pick(name, index, language)
        : _pick(additional, index - base, language);
  }

  int _minutes(DayPlan plan, DateTime until) =>
      (until.difference(plan.now).inMilliseconds / 60000).ceil();

  String tip(
    DayPlan plan,
    int language, {
    required bool showRoom,
    List<Occurrence>? tomorrow,
  }) {
    final hour = plan.now.hour;
    final seed = salt + plan.date.daysFrom(DateTime(2000)) * 7919 + hour * 31;
    String pick(String name, [Json values = const {}, int slot = 0]) =>
        _pick(name, seed + slot, language, values);
    final count = plan.events.length;
    final current = plan.active.firstOrNull;
    final next = plan.next;
    if (current != null) {
      final left = _minutes(plan, current.end);
      final message = pick(
        switch (left) {
          <= 1 => 'ongoing1',
          <= 5 => 'ongoing5',
          <= 15 => 'ongoing15',
          <= 45 => 'ongoing45',
          _ => 'ongoing',
        },
        const {},
        left ~/ 15,
      );
      final boundary = plan.active.last.end;
      final after = plan.events
          .where((e) => !e.start.isBefore(boundary))
          .firstOrNull;
      if (after == null) return message;
      final gap = switch (after.start.difference(boundary).inMinutes) {
        <= 3 => 'gapBackToBack',
        <= 10 => 'gapQuickRefuel',
        <= 15 => 'gapCatchBreath',
        <= 30 => 'gapLeaveRoom',
        _ => null,
      };
      return gap == null ? message : '$message ${pick(gap)}';
    }
    if (next == null) {
      final line = count > 0
          ? pick('finish', {'count': count})
          : pick(switch (hour) {
              < 5 => 'late',
              < 9 => 'early',
              < 12 => 'morning',
              < 14 => 'noon',
              < 18 => 'afternoon',
              < 22 => 'evening',
              _ => 'night',
            });
      if (tomorrow == null) return line;
      final note = tomorrow.isEmpty
          ? pick('tomorrowFree')
          : pick('tomorrow', {
              'count': tomorrow.length,
              'first': pick('firstLesson', {'name': tomorrow.first.title}),
            });
      return '$line $note';
    }
    final left = _minutes(plan, next.start);
    final fields = <String, dynamic>{
      'name': next.title,
      'room': showRoom && next.room.isNotEmpty ? next.room : pick('roomTbd'),
    };
    if (next != plan.events.first) {
      return pick(
        switch (left) {
          <= 1 => 'break1',
          <= 5 => 'break5',
          <= 10 => 'break10',
          <= 20 => 'break20',
          <= 45 => 'break45',
          _ => 'break',
        },
        fields,
        left ~/ 10,
      );
    }
    fields['plan'] = pick(
      count >= 5
          ? 'many'
          : count >= 3
          ? 'regular'
          : 'few',
      {'count': count},
      1,
    );
    final line = pick(
      switch (left) {
        <= 1 => 'first1',
        <= 5 => 'first5',
        <= 15 => 'first15',
        <= 30 => 'first30',
        <= 90 => 'first90',
        <= 180 => 'first180',
        _ => 'first',
      },
      fields,
      left ~/ 15,
    );
    if (left > 20 && hour >= 12 && hour < 18) {
      final more = plan.groups[hour < 14 ? 2 : 3].length;
      if (more > 0) {
        final period = pick(
          hour < 14 ? 'hintAfternoonMore' : 'hintEveningMore',
          {'count': more},
        );
        return '$line $period';
      }
    }
    return line;
  }
}
