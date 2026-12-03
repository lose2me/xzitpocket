import 'package:flutter/widgets.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Keep compact-window safe areas equal in the home shell and its layout probe.
MediaQueryData normalizeHomeMediaQuery(MediaQueryData query) {
  if (query.size.height >= 520) return query;
  return query.copyWith(
    padding: query.padding.copyWith(
      top: query.padding.top.clamp(0.0, 24.0).toDouble(),
      bottom: query.padding.bottom.clamp(0.0, 24.0).toDouble(),
    ),
    viewPadding: query.viewPadding.copyWith(
      top: query.viewPadding.top.clamp(0.0, 24.0).toDouble(),
      bottom: query.viewPadding.bottom.clamp(0.0, 24.0).toDouble(),
    ),
  );
}

MiuixNavigationBar buildHomeNavigationBar({
  Key? key,
  required bool showServices,
  required bool transparent,
  required int index,
  required ValueChanged<int> onChange,
}) {
  final destinations = [
    ('课表', LucideIcons.calendarDays),
    if (showServices) ('服务', LucideIcons.layoutGrid),
    ('我的', LucideIcons.circleUserRound),
  ];
  return MiuixNavigationBar(
    key: key,
    color: transparent ? const Color(0x00000000) : null,
    showDivider: !transparent,
    children: [
      for (var i = 0; i < destinations.length; i++)
        MiuixNavigationBarItem(
          label: destinations[i].$1,
          icon: Icon(destinations[i].$2),
          selected: index == i,
          onPressed: () => onChange(i),
        ),
    ],
  );
}
