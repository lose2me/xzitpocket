import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import '../data/services.dart';
import 'adaptive.dart';
import 'bundled_animation.dart';
import 'kit.dart';
import 'page_morph.dart';
import 'welcome/backdrop.dart';
import 'welcome/motion.dart';
import 'welcome_paint.dart';

part 'welcome/activation.dart';
part 'welcome/steps.dart';
part 'welcome/setup.dart';
part 'welcome/finish.dart';

const homeStyles = ['默认模式', '沉浸模式'];
const tabLabels = ['今日', '课程表'];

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
        value: SystemUiOverlayStyle.dark,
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
          '使用分享口令时会向对应服务发送口令或你选择的课表。WebDAV 和 CalDAV 只连接你配置的地址。查询公告时不发送设备标识或课表。',
        ),
        (
          '天气',
          '搜索城市时，Open-Meteo 会收到城市名。查询天气时，按所选来源向小米天气或 Open-Meteo 发送城市坐标或你同意提供的大致位置。中国天气网只接收小米天气返回的区县代码。多源融合会使用这三家服务。自动刷新沿用已选区域，你可以随时关闭或清除天气数据。',
        ),
        (
          'WebDAV 云同步',
          'WebDAV 地址、目录、用户名和应用密码由系统在本机加密保存，不写入课表备份。验证后，打开备份页会读取云端备份列表。只有你主动备份时才会上传课表。断开连接可删除本机配置。',
        ),
        (
          'CalDAV 导入',
          '日历地址、账号和密码由系统在本机加密保存，不写入课表备份。开启定时导入后，启动或回到前台时会按所选频率读取你指定的日历，只更新目标课表中由 CalDAV 导入的课程。你可以随时关闭定时导入或清除连接。',
        ),
        (
          'AI 功能',
          'AI 文本导入在本机解析。打开 AI 功能页时，会向 %s 发送设备标识以查询免费额度。精简通知时只发送你勾选的名称，使用免费服务时还会发送设备标识。自填密钥由系统在本机加密保存，仅在你确认测试或精简时发给所选服务商，不写入课表备份。',
        ),
        (
          '安装与活跃统计',
          '同意后，应用启动时会向 %s 发送安装和活跃事件、时间、应用版本、平台、机型、品牌、厂商、系统版本和设备标识。统计不含课表、位置或账号。',
        ),
        (
          '设备标识',
          'Android 在本机对应用范围内的 Android ID 做哈希处理，iOS 在钥匙串保存随机标识，鸿蒙在应用目录保存随机标识。可在关于应用中撤回同意，停止后续收集。',
        ),
        (
          '问题反馈与日志',
          '提交反馈时会向 %s 发送反馈正文、选填的标题和邮箱、设备标识、机型、平台、系统及应用版本和语言。查询和删除反馈时使用设备标识。功能和崩溃日志仅存本机，由你主动分享。',
        ),
        (
          '应用更新',
          '启用自动检查后，应用每天向所选发布仓库查询一次公开版本，失败后可重试。检查更新不发送设备标识或课表。下载和安装均需你主动操作。',
        ),
        (
          '本机助手',
          '开启 MCP 服务后，持有令牌的本机客户端可以按授权访问当前课表。离开设置页后仍可查询，修改需回到服务页确认。关闭服务或撤回同意可停止连接。',
        ),
        (
          '云端 MCP',
          '云端地址和令牌在本机加密保存。点「测试」只查询服务状态。点「上传」会将当前课表（含教师、地点和备注）发送给你配置的服务器生成预览，确认后才会保存到云端。',
        ),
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
              context.fmt(item.$2, [Uri.parse(serviceOrigin).host]),
              style: const TextStyle(fontSize: 16, height: 1.6),
            ),
          ],
        ),
      ],
    ],
  );
}
