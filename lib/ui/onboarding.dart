import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import 'adaptive.dart';
import 'kit.dart';
import 'welcome/backdrop.dart';
import 'welcome_paint.dart';

part 'welcome/activation.dart';
part 'welcome/setup.dart';
part 'welcome/finish.dart';

const glassLabels = ['柔光玻璃', '清透磨砂', '无材质'];
const homeStyles = ['默认模式', '沉浸模式'];
const tabLabels = ['今日', '课程表'];

enum _Step { welcome, language, terms, settings, done }

class Welcome extends StatefulWidget {
  const Welcome({super.key});
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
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
    model.put('onboarded', true, sync: true);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final footer = _SetupFooter(
      step: step,
      agreed: agreed,
      toggle: () => setState(() => agreed = !agreed),
      advance: canContinue ? advance : null,
    );
    final content = switch (step) {
      _Step.welcome || _Step.language => _Activation(
        open: step == _Step.language,
        back: back,
        advance: advance,
        footer: footer,
      ),
      _Step.terms || _Step.settings => _Setup(
        key: ValueKey(step),
        step: step,
        back: back,
        footer: footer,
      ),
      _Step.done => _Completion(footer: footer),
    };

    return PopScope(
      canPop: step == _Step.welcome,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) back();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Theme(
          data: nexioTheme(),
          child: Scaffold(
            backgroundColor: Colors.white,
            body: singlePanel(
              context,
              DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xffe3efff), Color(0xfff9fcff)],
                  ),
                ),
                child: AnimatedSwitcher(
                  duration: reduce
                      ? Duration.zero
                      : const Duration(milliseconds: 300),
                  transitionBuilder: (child, a) => AnimatedBuilder(
                    animation: a,
                    child: child,
                    builder: (context, content) => IgnorePointer(
                      ignoring: a.status == AnimationStatus.reverse,
                      child: Opacity(
                        opacity: a.value,
                        child: Transform.translate(
                          offset: Offset(
                            22 * (1 - Curves.easeOut.transform(a.value)),
                            0,
                          ),
                          child: content,
                        ),
                      ),
                    ),
                  ),
                  child: content,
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
          diameter: 0,
          buttonBottom: 0,
        ),
        SafeArea(
          top: false,
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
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
                          color: Color(0xff666675),
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  footer,
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});
  @override
  Widget build(BuildContext context) => PageShell(
    '隐私政策',
    children: [
      for (final item in const [
        ('本机数据', '课程、日程、课表外观及设置保存在设备的应用目录。卸载前请先导出需要保留的数据。'),
        ('文件与分享', '仅在你选择文件、导出或分享时使用系统选择器。分享的内容可能包括课程、教师、地点和备注，请检查后再发送。'),
        (
          '网络服务',
          '天气查询会向 Open-Meteo 发送所选城市或经你同意获取的大致位置。使用分享口令时会向对应服务发送口令或你选择的课表。WebDAV 和 CalDAV 只连接你配置的地址。AI 文本导入在本机解析。仅在你确认测试或精简名称时联系你选择的模型服务商，密钥不写入备份。',
        ),
        ('本机助手', '开启 MCP 服务后，持有令牌的本机客户端可以按授权访问当前课表。每次修改都需要确认，离开服务页后关闭连接。'),
        (
          '系统功能',
          '通知、小部件与日历功能按需申请系统授权。查找手表时申请附近设备权限，确认后才传输所选课表。你可随时在系统设置中撤销权限。',
        ),
      ]) ...[
        NexioSection(context.tr(item.$1)),
        NexioCard(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              context.tr(item.$2),
              style: const TextStyle(fontSize: 16, height: 1.6),
            ),
          ],
        ),
      ],
    ],
  );
}
