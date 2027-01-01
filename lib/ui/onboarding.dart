import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import '../platform/device.dart';
import 'about/privacy.dart';
import 'adaptive.dart';
import 'bundled_animation.dart';
import 'chrome.dart' show systemBars;
import 'kit.dart';
import 'page_morph.dart';
import 'welcome/backdrop.dart';
import 'welcome/motion.dart';
import 'welcome_paint.dart';

part 'welcome/activation.dart';
part 'welcome/steps.dart';
part 'welcome/setup.dart';
part 'welcome/finish.dart';

enum _Step { welcome, language, terms, settings, done }

class Welcome extends StatefulWidget {
  const Welcome({super.key});
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  final _selection = GlobalKey();
  final _next = GlobalKey();
  _Step step = _Step.welcome;
  bool agreed = false;
  bool get canContinue => step != _Step.terms || agreed;

  void back() {
    if (step != _Step.welcome) {
      setState(() => step = _Step.values[step.index - 1]);
    }
  }

  void advance() {
    if (!canContinue || context.read.onboarded) return;
    if (step != _Step.done) {
      setState(() => step = _Step.values[step.index + 1]);
      return;
    }
    final model = context.read;
    // Name a pristine library in the chosen language once. Changing the
    // language later never renames schedules or folders.
    final lib = model.library;
    if (lib.schedules.length == 1 &&
        lib.active.courseCount == 0 &&
        lib.active.name == '默认课表' &&
        lib.folders.length == 1 &&
        lib.folders.single == '默认文件夹' &&
        lib.active.folder == lib.folders.single) {
      lib.active.name = context.tr('默认课表');
      lib.active.folder = context.tr('默认文件夹');
      lib.folders[0] = lib.active.folder;
      lib.active.routine.data.putIfAbsent('name', () => context.tr('默认作息'));
    }
    model.prefs['language'] = Strings.of(context);
    model.agree();
  }

  @override
  Widget build(BuildContext context) {
    final inSetup = step.index >= _Step.terms.index;
    final page = inSetup ? step : _Step.terms;
    Widget footer(_Step at) => _SetupFooter(
      step: at,
      agreed: agreed,
      toggle: () => setState(() => agreed = !agreed),
      advance: at == _Step.terms && !agreed ? null : advance,
    );
    return PopScope(
      canPop: step == _Step.welcome,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) back();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: systemBars(darkSurface: false),
        child: Theme(
          data: nexioTheme(),
          child: Scaffold(
            backgroundColor: Colors.white,
            body: singlePanel(
              context,
              _SetupReveal(
                open: inSetup,
                selection: _selection,
                next: _next,
                activation: _Activation(
                  open: step != _Step.welcome,
                  selection: _selection,
                  back: back,
                  advance: advance,
                  footer: KeyedSubtree(
                    key: _next,
                    child: footer(_Step.language),
                  ),
                ),
                child: _StepSwitch(
                  child: page == _Step.done
                      ? _Completion(footer: footer(page))
                      : _Setup(
                          key: ValueKey(page),
                          step: page,
                          back: back,
                          footer: footer(page),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Completion extends StatelessWidget {
  const _Completion({required this.footer});
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return Stack(
      fit: StackFit.expand,
      children: [
        WelcomeBackdrop(
          code: codes[Strings.of(context)],
          label: context.tr('Nexio课程表'),
          settled: true,
          diameter: 0,
          buttonBottom: 0,
        ),
        _SetupPanel(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    28,
                    height * .41 + math.min(87, height * .12),
                    28,
                    12,
                  ),
                  child: Text(
                    context.tr('设置已完成，开始安排你的课程吧。'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0x66000000),
                      letterSpacing: 0,
                      height: 20 / 14,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
              footer,
            ],
          ),
        ),
      ],
    );
  }
}
