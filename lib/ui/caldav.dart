import 'package:flutter/foundation.dart' show compute;
import '../data/caldav.dart';
import 'kit.dart';
import 'operation.dart';

class CalDavPage extends StatefulWidget {
  const CalDavPage({super.key});
  @override
  State<CalDavPage> createState() => _CalDavState();
}

class _CalDavState extends State<CalDavPage> with Operation {
  final url = TextEditingController(),
      user = TextEditingController(),
      password = TextEditingController();
  late DateTime start = context.read.schedule.start;
  late DateTime end = context.read.schedule.dateOf(
    context.read.schedule.weeks,
    7,
  );

  @override
  void dispose() {
    for (final field in [url, user, password]) {
      field.dispose();
    }
    super.dispose();
  }

  void fetch() => perform(() async {
    final dav = CalDav(url.text, user.text.trim(), password.text);
    final schedule = context.read.schedule;
    final first = start, last = end;
    final raw = await dav.read(first, last);
    if (!mounted) return;
    final result = await compute(CalDav.parse, (raw, schedule, first, last));
    if (mounted) Navigator.pop(context, result);
  });

  @override
  Widget build(BuildContext context) => PageShell(
    'CalDAV 导入',
    bottom: NexioButton(
      context.tr(busy ? '正在读取…' : '读取日历'),
      onPressed: busy ? null : fetch,
    ),
    children: [
      NexioCard(
        children: [
          EntryField(
            '日历地址',
            url,
            hint: 'https://…/',
            keyboard: TextInputType.url,
            maxLength: 1024,
            onChanged: (_) => password.clear(),
          ),
          EntryField('用户名', user, hint: '请输入'),
          EntryField(
            '应用密码',
            password,
            hint: '请输入',
            obscure: true,
            maxLength: 512,
          ),
        ],
      ),
      const Note('请输入单个 CalDAV 日历的 HTTPS 地址。应用密码只用于本次连接。'),
      NexioSection(context.tr('日期范围')),
      NexioCard(
        children: [
          for (final begin in [true, false])
            NexioTile(
              context.tr(begin ? '开始日期' : '结束日期'),
              detail: (begin ? start : end).iso,
              enabled: !busy,
              onTap: () async {
                final day = await pickDate(context, begin ? start : end);
                if (!mounted || day == null) return;
                setState(() {
                  if (begin) {
                    start = day;
                  } else {
                    end = day;
                  }
                });
              },
            ),
        ],
      ),
      const Note('仅读取所选日期内的课程。可在导入前排除个人事件，不修改服务器上的内容。'),
    ],
  );
}
