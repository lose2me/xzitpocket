import 'values.dart';

/// The declaration order matches the Android pin request. The gallery groups
/// wide and square faces, independently of the provider order.
enum WidgetKind {
  schedule('课程提醒'),
  compact('小尺寸'),
  pair('今明课程'),
  upcoming('今日课程');

  const WidgetKind(this.title);
  final String title;
  static const pages = [schedule, pair, upcoming, compact];
  static const wideAspect = 2.15, previewWidth = 340.0;
  bool get square => this == compact || this == upcoming;

  Json appearance(Json settings) => {
    'theme': settings.integer('theme'),
    'scale': settings.real('scale', 1),
    'opacity': settings.real('opacity', .95),
    ...object(object(settings['faces'])[name]),
  };

  Json apply(Json settings, Json style) => {
    ...settings,
    'faces': {...object(settings['faces']), name: style},
  };
}

Set<String> widgetImages(Json settings) => {
  for (final style in object(settings['faces']).values.whereType<Json>())
    for (final key in ['wallpaper', 'image'])
      if (style.str(key).isNotEmpty) style.str(key),
};

/// Only the small, rendered image belongs in the native display snapshot.
/// Never send the original photo or the editor's crop coordinates.
Json widgetDisplay(Json settings) {
  final faces = object(settings['faces']);
  if (faces.isEmpty) return settings;
  return {
    ...settings,
    'faces': {
      for (final e in faces.entries)
        e.key: {
          for (final entry in object(e.value).entries)
            if (const {
              'theme',
              'scale',
              'opacity',
              'image',
              'hideDarkPhoto',
              'ink',
            }.contains(entry.key))
              entry.key: entry.value,
        },
    },
  };
}
