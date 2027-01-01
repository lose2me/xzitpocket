import '../../data/services.dart';
import '../kit.dart';
import 'policy.dart';

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  @override
  Widget build(BuildContext context) {
    final host = Uri.parse(serviceOrigin).host;
    return PageShell(
      '隐私政策',
      contentBottom: 60,
      children: [
        PolicyHeader(
          'Nexio 课程表 隐私政策',
          context.fmt('政策版本 %d\n适用于 Android、iOS 和鸿蒙', [
            NexioSession.policyVersion,
          ]),
        ),
        PolicySection(
          '一、引言与适用范围',
          children: [
            Text(
              context.tr(
                '本政策适用于 Nexio 课程表 Flutter 版。这里说明课表和日程保存在何处，分享、同步、天气和 AI 等功能会向哪些服务发送数据，以及你可以如何管理授权。',
              ),
            ),
            const PolicyNote(
              '同意后，应用会发送安装与活跃统计，包括设备标识。你可以在“关于应用”中撤回同意，课表会保留在本机。',
            ),
          ],
        ),
        for (final (title, entries) in _sections)
          PolicySection(
            title,
            children: [
              for (final (name, text) in entries)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(name),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: context.ink,
                      ),
                    ),
                    smallGap,
                    Text(context.fmt(text, [host])),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}

const _sections = [
  (
    '二、设备上的数据和权限',
    [
      (
        '本机数据',
        '课表、日程和设置保存在应用目录。卸载前请备份。Android 10 及以上版本的手动本机备份默认保存在下载目录，卸载后仍会保留。你可以改选文件夹。',
      ),
      ('文件与分享', '仅在你选择文件、导出或分享时使用系统选择器。分享的内容可能包括课程、教师、地点和备注，请检查后再发送。'),
      ('系统功能', '通知、小部件与日历功能按需申请系统授权。查找手表时申请附近设备权限，确认后才传输所选课表。你可随时在系统设置中撤销权限。'),
    ],
  ),
  (
    '三、统计与设备标识',
    [
      (
        '安装与活跃统计',
        '同意后，应用启动时会向 %s 发送安装和活跃事件、时间、应用版本、平台、机型、品牌、厂商、系统版本和设备标识。统计不含课表、位置或账号。',
      ),
      (
        '设备标识',
        'Android 在本机对应用范围内的 Android ID 做哈希处理，iOS 在钥匙串保存随机标识，鸿蒙在应用目录保存随机标识。可在关于应用中撤回同意，停止后续收集。',
      ),
    ],
  ),
  (
    '四、分享与同步',
    [
      (
        '网络服务',
        '使用分享口令时会向对应服务发送口令或你选择的课表。WebDAV 和 CalDAV 只连接你配置的地址。查询公告时不发送设备标识或课表。',
      ),
      (
        'WebDAV 云同步',
        'WebDAV 地址、目录、用户名和应用密码由系统在本机加密保存，不写入课表备份。验证后，打开备份页会读取云端备份列表。只有你主动备份时才会上传课表。断开连接可删除本机配置。',
      ),
      (
        'CalDAV 导入',
        '日历地址、账号和密码由系统在本机加密保存，不写入课表备份。开启定时导入后，启动或回到前台时会按所选频率读取你指定的日历，只更新目标课表中由 CalDAV 导入的课程。你可以随时关闭定时导入或清除连接。',
      ),
    ],
  ),
  (
    '五、天气和智能服务',
    [
      (
        '天气',
        '搜索城市时，Open-Meteo 会收到城市名。查询天气时，按所选来源向小米天气或 Open-Meteo 发送城市坐标或你同意提供的大致位置。中国天气网只接收小米天气返回的区县代码。多源融合会使用这三家服务。自动刷新沿用已选区域，你可以随时关闭或清除天气数据。',
      ),
      (
        'AI 功能',
        'AI 文本导入在本机解析。打开 AI 功能页时，会向 %s 发送设备标识以查询免费额度。精简通知时只发送你勾选的名称，使用免费服务时还会发送设备标识。自填密钥由系统在本机加密保存，仅在你确认测试或精简时发给所选服务商，不写入课表备份。',
      ),
      (
        '本机助手',
        '开启 MCP 服务后，持有令牌的本机客户端可以按授权访问当前课表。离开设置页后仍可查询，修改需回到服务页确认。关闭服务或撤回同意可停止连接。',
      ),
      (
        '云端 MCP',
        '云端地址和令牌在本机加密保存。点「测试」只查询服务状态。点「上传」会将当前课表（含教师、地点和备注）发送给你配置的服务器生成预览，确认后才会保存到云端。',
      ),
    ],
  ),
  (
    '六、问题反馈与应用更新',
    [
      (
        '问题反馈与日志',
        '提交反馈时会向 %s 发送反馈正文、选填的标题和邮箱、设备标识、机型、平台、系统及应用版本和语言。查询和删除反馈时使用设备标识。功能和崩溃日志仅存本机，由你主动分享。',
      ),
      (
        '应用更新',
        '启用自动检查后，应用每天向所选发布仓库查询一次公开版本，失败后可重试。检查更新不发送设备标识或课表。下载和安装均需你主动操作。',
      ),
    ],
  ),
];
