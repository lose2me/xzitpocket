import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../models/app_settings.dart';
import '../../providers/app_settings_provider.dart';
import '../../ui/app_components.dart';
import 'profile_components.dart';

class AppearanceSettingsPage extends ConsumerWidget {
  const AppearanceSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    return AppPage(
      title: '功能启用',
      child: AppPageListView(
        maxWidth: AppLayout.resultMaxWidth,
        topPadding: AppSpacing.lg,
        bottomPadding: AppSpacing.xxl,
        children: [
          ProfileSettingsGroup(
            children: [
              for (final feature in AppServiceFeature.values)
                ProfileSettingsSwitchTile(
                  icon: _featureIcon(feature),
                  title: feature.title,
                  value: !settings.hiddenServiceFeatures.contains(feature),
                  onChange: (visible) => ref
                      .read(appSettingsProvider.notifier)
                      .setServiceFeatureVisible(feature, visible),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static IconData _featureIcon(AppServiceFeature feature) => switch (feature) {
    AppServiceFeature.campusCard => LucideIcons.creditCard,
    AppServiceFeature.power => LucideIcons.zap,
    AppServiceFeature.exams => LucideIcons.fileQuestion,
    AppServiceFeature.academic => LucideIcons.graduationCap,
    AppServiceFeature.network => LucideIcons.wifi,
    AppServiceFeature.repair => LucideIcons.wrench,
    AppServiceFeature.calendar => LucideIcons.calendarDays,
    AppServiceFeature.teacherEvaluation => LucideIcons.messageSquareMore,
  };
}
