import 'routine.dart';
import 'values.dart';

bool samePlanDate(Json a, Json b) =>
    a.integer('effectiveMonth', 1) == b.integer('effectiveMonth', 1) &&
    a.integer('effectiveDay', 1) == b.integer('effectiveDay', 1);

/// Every plan uses the same section numbers. An edit is staged independently
/// and validated across all periods before the schedule acquires it.
extension TimePlans on Routine {
  List<Json> get plans {
    if (seasons.isNotEmpty) return seasons;
    return [
      {
        ...data,
        'id': data.integer('id'),
        'name': data.str('name', '默认作息'),
        'effectiveMonth': 1,
        'effectiveDay': 1,
      }..remove('routines'),
    ];
  }

  Routine edit(Json plan) => Routine({
    ...data,
    ...plan,
    'weekdayTimes': object(plan['weekdayTimes']),
    'routines': [],
    for (int i = 0; i < 3; i++) '${periodKeys[i]}Sections': counts[i],
  });
  Routine withPlans(List<Json> next) {
    if (next.isEmpty) throw const FormatException('至少保留一个作息方案');
    final dates = <int>{};
    for (final p in next) {
      final m = p.integer('effectiveMonth', 1),
          d = p.integer('effectiveDay', 1);
      if (m < 1 || m > 12 || d < 1 || d > DateTime(2000, m + 1, 0).day) {
        throw const FormatException('生效日期无效');
      }
      if (!dates.add(m * 100 + d)) throw const FormatException('作息生效日不能重复');
    }
    final plans = [for (final p in next) edit(p).toJson()..remove('routines')];
    plans.sort(
      (a, b) => (a.integer('effectiveMonth') * 100 + a.integer('effectiveDay'))
          .compareTo(
            b.integer('effectiveMonth') * 100 + b.integer('effectiveDay'),
          ),
    );
    final r = Routine({...plans.first, 'routines': plans});
    r.validate();
    return r;
  }

  Routine withCounts(List<int> values, {int minimum = 1}) {
    if (values.length != 3 || values.any((v) => v < 0 || v > 6)) {
      throw const FormatException('每个时段可选 0 到 6 节课');
    }
    if (values.reduce((a, b) => a + b) < minimum) {
      throw FormatException('请至少保留 $minimum 节，以免隐藏已有课程');
    }
    final adjusted = <Json>[];
    for (final p in plans) {
      final props = edit(p).toJson();
      final slots = object(props['sectionTimes']);
      final names = object(props['sectionNames']);
      final custom = object(
        props['weekdayTimes'],
      ).map((d, v) => MapEntry(d, object(v)));
      for (int i = 0; i < 3; i++) {
        final key = periodKeys[i];
        props['${key}Sections'] = values[i];
        for (int n = values[i] + 1; n <= 6; n++) {
          slots.remove('${key}_$n');
          names.remove('${key}_$n');
          for (final changes in custom.values) {
            changes.remove('${key}_$n');
          }
        }
      }
      props['sectionTimes'] = slots;
      props['sectionNames'] = names;
      props['weekdayTimes'] = custom
        ..removeWhere((_, changes) => changes.isEmpty);
      adjusted.add(props);
    }
    final r = Routine(adjusted.first);
    return r.withPlans(adjusted);
  }
}
