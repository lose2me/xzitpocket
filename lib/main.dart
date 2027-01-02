import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'platform/device.dart' show Device;
import 'ui/kit.dart';
import 'ui/window_corners.dart';
import 'ui/app_theme.dart';
import 'ui/chrome.dart';
import 'ui/onboarding.dart';
import 'ui/home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  try {
    final startup = (AppModel.open(), Strings.load()).wait;
    unawaited(SoftGlass.preload());
    final (model, _) = await startup;
    final handler = FlutterError.onError;
    FlutterError.onError = (details) {
      model.recordCrash(details.stack);
      handler?.call(details);
    };
    final dispatcher = WidgetsBinding.instance.platformDispatcher;
    final onError = dispatcher.onError;
    dispatcher.onError = (error, stack) {
      model.recordCrash(stack);
      return onError?.call(error, stack) ?? false;
    };
    runApp(NexioApp(model: model));
    WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) {
      unawaited(GlassMelt.preload());
      unawaited(ProgressiveBlur.preload(style: ProgressiveBlurStyle.radial));
    });
  } catch (_) {
    final locale = languageFor(
      WidgetsBinding.instance.platformDispatcher.locale,
    );
    String tr(String key) => Strings.translate(locale, key);
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(tr('暂时无法读取课表'), style: barTitle),
                    gap,
                    Text(tr('已保留本地文件，请检查设备存储后重试。')),
                    gap,
                    NexioButton(tr('重新读取'), onPressed: main),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class NexioApp extends StatefulWidget {
  const NexioApp({super.key, required this.model});
  final AppModel model;
  @override
  State<NexioApp> createState() => _NexioAppState();
}

class _NexioAppState extends State<NexioApp> with WidgetsBindingObserver {
  final themes = AppThemes();
  late final bool _firstRun = !widget.model.onboarded;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.model.systemLanguage = languageFor(
      WidgetsBinding.instance.platformDispatcher.locale,
    );
    widget.model.refreshSystem();
    unawaited(widget.model.refreshAccent());
  }

  BorderRadius _corners = NexioPageSlide.defaultCorners;
  (Size, double)? _window;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!Device.android) return;
    final window = (
      MediaQuery.sizeOf(context),
      MediaQuery.devicePixelRatioOf(context),
    );
    if (_window == window) return;
    _window = window;
    final device = widget.model.device;
    // Keep the platform query out of first frame construction and navigation.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final px = await device.windowCorners();
      if (!mounted || window != _window) return;
      final next = WindowCorners.fromPixels(px, window.$2);
      if (_corners != next) setState(() => _corners = next);
    });
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    final m = widget.model;
    final previous = m.language;
    m.systemLanguage = languageFor(
      WidgetsBinding.instance.platformDispatcher.locale,
    );
    if (previous != m.language) {
      setState(() {});
      m.refreshSystem();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // ModelScope still updates each page. A course edit does not need to
  // rebuild the navigator, theme transitions or localization delegates.
  Object? _configuration;
  late Widget _app;

  @override
  Widget build(BuildContext context) => ModelScope(
    model: widget.model,
    child: WindowCorners(
      corners: _corners,
      child: Builder(builder: _application),
    ),
  );

  Widget _application(BuildContext context) {
    final m = context.model;
    final language = m.language;
    final mode = m.onboarded
        ? ThemeMode.values[m.prefs.integer('theme').clamp(0, 2)]
        : ThemeMode.light;
    themes.update(m.prefs);
    final config = (language, mode, m.onboarded, themes.light, themes.dark);
    if (_configuration == config) return _app;
    _configuration = config;
    return _app = Strings(
      index: language,
      child: MaterialApp(
        onGenerateTitle: (c) => c.tr('Nexio课程表'),
        debugShowCheckedModeBanner: false,
        locale: locales[language],
        supportedLocales: locales,
        // The shared Material SDK types require the matching delegate on Flutter OH.
        // ignore: deprecated_member_use
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: themes.light,
        darkTheme: themes.dark,
        themeMode: mode,
        builder: (c, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: systemBars(darkSurface: c.dark),
          child: Column(
            children: [
              const _SaveStatus(),
              Expanded(child: child!),
            ],
          ),
        ),
        home: _firstRun || !m.onboarded
            ? FirstLaunch(onboarded: m.onboarded, home: const Home())
            : const Home(),
      ),
    );
  }
}

class _SaveStatus extends StatelessWidget {
  const _SaveStatus();

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final message = model.saveError;
    if (message == null) return const SizedBox.shrink();
    return Material(
      color: Colors.red.shade900,
      child: SafeArea(
        bottom: false,
        child: TextButton(
          onPressed: () => model.changed(),
          child: Text(
            context.tr(message),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ),
    );
  }
}
