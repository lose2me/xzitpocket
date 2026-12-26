import 'package:flutter/services.dart';
import 'kit.dart';
import 'operation.dart';

/// Device-local Android consent never travels with a backup or a class.
class CourseAccess extends StatefulWidget {
  const CourseAccess({super.key});
  @override
  State<CourseAccess> createState() => _CourseAccessState();
}

class _CourseAccessState extends State<CourseAccess> with Operation {
  bool enabled = false;
  String package = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load([bool? value]) => perform(() async {
    if (value == true &&
        !await confirm(
          context,
          '允许其他应用读取课程？',
          '已获得系统读取权限的应用可以查询当前课表今天和明天的课程名称、时间、地点及可见的教师姓名。关闭后将停止提供数据。',
          ok: '允许',
        )) {
      return;
    }
    if (!mounted) return;
    final data = object(
      await context.read.device.call<Object>('courseAccess', value),
    );
    if (!mounted) return;
    setState(() {
      enabled = data.flag('enabled');
      package = data.str('package');
    });
  });

  Future<void> copy() => perform(() async {
    final base = 'content://$package.courses';
    await Clipboard.setData(
      ClipboardData(
        text: [
          '$package.permission.READ_COURSES',
          for (final path in ['today', 'tomorrow', 'display', 'state'])
            '$base/$path',
        ].join('\n'),
      ),
    );
    if (mounted) context.toast('已复制到剪贴板');
  });

  @override
  Widget build(BuildContext context) => NexioCard(
    children: [
      ToggleTile(
        '供其他应用读取课程',
        enabled,
        load,
        enabled: !busy && package.isNotEmpty,
        subtitle: '仅限已获授权的本机应用，不含日程、考试和备注',
      ),
      if (enabled)
        NexioTile(
          context.tr('复制查询地址和权限名'),
          subtitle: 'content://$package.courses',
          chevron: false,
          trailing: const NexioIcon(NexioSymbol.copy, size: 22),
          onTap: copy,
        ),
    ],
  );
}
