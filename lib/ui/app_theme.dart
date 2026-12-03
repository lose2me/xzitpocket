// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_miuix/miuix.dart';

import '../models/app_settings.dart';

extension AppThemeContext on BuildContext {
  MiuixThemeData get theme => MiuixTheme.of(this);
}

extension AppSystemBars on MiuixThemeData {
  SystemUiOverlayStyle get systemOverlayStyle {
    final style = brightness == Brightness.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return style.copyWith(
      statusBarColor: const Color(0x00000000),
      systemNavigationBarColor: const Color(0x00000000),
      systemNavigationBarDividerColor: const Color(0x00000000),
      systemNavigationBarContrastEnforced: false,
    );
  }
}

abstract final class AppTheme {
  static final light = MiuixThemeData.light();

  static MiuixThemeData fromSettings(
    AppSettings settings,
    Brightness brightness,
  ) {
    final dark = brightness == Brightness.dark;

    final base = dark ? MiuixThemeData.dark() : light;
    final seed =
        settings.customThemeColor ??
        (settings.themeColor == AppThemeColor.miuix
            ? null
            : settings.themeColor.resolve(brightness));
    var colors = seed == null
        ? base.colors
        : miuixColorsFromSeed(seed: seed, dark: dark);
    final surface = settings.customPageBackgroundColor == null
        ? settings.pageBackgroundColor?.resolve(brightness)
        : miuixColorsFromSeed(
            seed: settings.customPageBackgroundColor!,
            dark: dark,
          ).surface;
    if (surface != null) {
      colors = colors.copy(
        background: surface,
        surface: surface,
        surfaceContainer: Color.lerp(
          surface,
          colors.onSurface,
          dark ? 0.10 : 0.02,
        ),
        surfaceVariant: Color.lerp(
          surface,
          colors.onSurface,
          dark ? 0.14 : 0.04,
        ),
      );
    }
    final text = base.textStyles;
    TextStyle system(TextStyle style) =>
        style.copyWith(fontFamily: 'sans-serif');
    return base.copyWith(
      colors: colors,
      textStyles: settings.forceSystemFont
          ? text.copy(
              main: system(text.main),
              paragraph: system(text.paragraph),
              body1: system(text.body1),
              body2: system(text.body2),
              button: system(text.button),
              footnote1: system(text.footnote1),
              footnote2: system(text.footnote2),
              headline1: system(text.headline1),
              headline2: system(text.headline2),
              subtitle: system(text.subtitle),
              title1: system(text.title1),
              title2: system(text.title2),
              title3: system(text.title3),
              title4: system(text.title4),
            )
          : text,
    );
  }
}

class AppView extends StatelessWidget {
  const AppView({
    super.key,
    required this.home,
    this.settings,
    this.navigatorKey,
  });

  final Widget home;
  final AppSettings? settings;
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context) => CupertinoApp(
    title: '掌上徐工',
    navigatorKey: navigatorKey,
    debugShowCheckedModeBanner: false,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
    localizationsDelegates: const [
      // ignore: deprecated_member_use
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      // Miuix's upstream text field delegates editing to the Flutter SDK.
      // ignore: deprecated_member_use
      GlobalMaterialLocalizations.delegate,
    ],
    builder: (context, child) {
      final query = MediaQuery.of(context);
      final settings = this.settings;
      final brightness =
          settings?.themePreference.resolve(query.platformBrightness) ??
          query.platformBrightness;
      final theme =
          (settings == null
                  ? (brightness == Brightness.dark
                        ? MiuixThemeData.dark()
                        : AppTheme.light)
                  : AppTheme.fromSettings(settings, brightness))
              .copyWith(fontWeightAdjustment: query.boldText ? 100 : 0);
      return CupertinoTheme(
        data: CupertinoThemeData(
          brightness: brightness,
          primaryColor: theme.colors.primary,
        ),
        child: MiuixTheme(
          data: theme,
          child: DefaultTextStyle(
            style: theme.textStyles.main.copyWith(
              color: theme.colors.onSurface,
            ),
            child: IconTheme(
              data: IconThemeData(color: theme.colors.onSurface),
              child: ColoredBox(color: theme.colors.surface, child: child!),
            ),
          ),
        ),
      );
    },
    home: home,
  );
}
