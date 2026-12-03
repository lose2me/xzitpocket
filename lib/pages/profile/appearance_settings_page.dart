import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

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
    AppServiceFeature.campusCard => PhosphorIconsRegular.creditCard,
    AppServiceFeature.power => PhosphorIconsRegular.lightning,
    AppServiceFeature.exams => PhosphorIconsRegular.fileMagnifyingGlass,
    AppServiceFeature.academic => PhosphorIconsRegular.graduationCap,
    AppServiceFeature.network => PhosphorIconsRegular.wifiHigh,
    AppServiceFeature.repair => PhosphorIconsRegular.wrench,
    AppServiceFeature.calendar => PhosphorIconsRegular.calendarDots,
    AppServiceFeature.teacherEvaluation =>
      PhosphorIconsRegular.chatTeardropDots,
  };
}
