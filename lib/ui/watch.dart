import 'dart:async';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import '../data/watch.dart';
import '../domain/schedule.dart';
import '../platform/device.dart';
import 'kit.dart';
import 'operation.dart';

class WatchPage extends StatefulWidget {
  const WatchPage(this.schedule, {this.band = false, super.key});
  final Schedule schedule;
  final bool band;
  @override
  State<WatchPage> createState() => _WatchState();
}

class _WatchState extends State<WatchPage> with Operation {
  late final Device device;
  List<Json>? devices;
  String? result;
  String? activity;
  ({int sent, int total})? progress;
  int selection = 0;

  String get title => widget.band ? '导出到手环' : '发送到手表';

  String get searchLabel {
    if (busy) return '取消';
    if (devices != null) return '重新查找';
    return widget.band ? '查找手环' : '查找手表';
  }

  Future<void> cancel() async {
    if (devices == null && !busy) return;
    selection++;
    devices = null;
    activity = null;
    progress = null;
    try {
      await device.call('watchCancel', {'band': widget.band});
    } on PlatformException {
      // The activity also closes its pending GATT and scan on destruction.
    } on MissingPluginException {
      return;
    }
  }

  @override
  void initState() {
    super.initState();
    device = context.read.device;
  }

  @override
  void dispose() {
    unawaited(cancel());
    super.dispose();
  }

  void discover() => perform(() async {
    setState(() {
      result = null;
      devices = null;
      activity = widget.band ? '正在查找手环…' : '正在查找手表…';
      progress = null;
    });
    final ticket = ++selection;
    final list = await device.call('watchDiscover', {'band': widget.band});
    if (!mounted || ticket != selection) return;
    setState(() => devices = objects(list));
  });

  void send(Json target) => perform(() async {
    setState(() {
      result = null;
      activity = '正在生成课表…';
      progress = null;
    });
    final m = context.read;
    final s = widget.schedule;
    final minutes = object(m.prefs['reminders']).integer('before', 20);
    final data = (s, m.clock(), minutes);
    final ticket = ++selection;
    final small =
        s.courses.length <= 30 &&
        s.holidays.length < 8 &&
        s.rules.isEmpty &&
        s.routine.seasons.length < 2 &&
        s.routine.customDays.isEmpty;
    final packet = small
        ? WatchPacket.build(data)
        : await compute(WatchPacket.build, data);
    if (!mounted || selection != ticket) return;
    final extra = packet.omitted > 0
        ? context.fmt('\n有 %s 天将由手表按作息和假期自行推算。', [packet.omitted])
        : '';
    final large = !widget.band && packet.bytes.length > WatchPacket.budget
        ? context.tr('\n本课表较大，部分手表可能无法接收。')
        : '';
    setState(() => activity = null);
    final proceed = await confirm(
      context,
      title,
      context.fmt('将用「%s」替换 %s 的课表。发送 %s 门课程的名称、时间、地点、教师及作息与调休。%s%s', [
        s.name,
        target.str('name'),
        s.courses.length,
        extra,
        large,
      ]),
      ok: '发送',
    );
    if (!mounted || !proceed || selection != ticket) return;
    setState(() => activity = '正在发送课表…');
    if (widget.band) {
      try {
        await device.sendBand(target.str('id'), packet.bytes, (sent, total) {
          if (!mounted || selection != ticket) return;
          setState(() => progress = (sent: sent, total: total));
        });
        if (mounted && selection == ticket) {
          setState(() => result = '已提交给小米运动健康，请在手环上核对课表。');
        }
      } on Exception catch (error) {
        if (mounted && selection == ticket) {
          setState(() => result = messageFor(error));
        }
      }
      return;
    }
    final reply = await device.call('watchSend', {
      'band': false,
      'id': target.str('id'),
      'data': packet.bytes,
    });
    if (!mounted || selection != ticket) return;
    final status = object(reply);
    if (status.integer('bytes') != packet.bytes.length ||
        status.integer('packets') <= 0) {
      throw const FormatException('未收到完整的写入确认');
    }
    setState(
      () => result = context.fmt('手表已确认写入 %s 字节，共 %s 包，MTU %s。请在手表上核对课表。', [
        status.integer('bytes'),
        status.integer('packets'),
        status.integer('mtu'),
      ]),
    );
  });

  @override
  Widget build(BuildContext context) => PageShell(
    title,
    bottom: NexioButton(
      context.tr(searchLabel),
      onPressed: busy ? cancel : discover,
      primary: !busy,
    ),
    children: [
      NexioCard(
        children: [
          NexioTile(
            widget.schedule.name,
            subtitle: context.fmt('%s 门课程 %s 周', [
              widget.schedule.courses.length,
              widget.schedule.weeks,
            ]),
            leading: Icon(Icons.watch_rounded, color: context.accent),
          ),
        ],
      ),
      if (widget.band)
        const Note('请先在小米运动健康中连接手环，确认发送后会打开手环上的配套课程表。')
      else
        const Note('在手表上打开支持 Nexio 蓝牙传输的课程表，停留在首页。Android 11 及以下需先在系统中配对。'),
      if (busy && activity != null) ...[
        if (progress case final p?) ...[
          LinearProgressIndicator(value: p.sent / p.total),
          Note(
            context.fmt('已发送 %s/%s 片（%s%）', [
              p.sent,
              p.total,
              p.sent * 100 ~/ p.total,
            ]),
          ),
        ] else ...[
          const LinearProgressIndicator(),
          Note(activity!),
        ],
      ],
      if (devices?.isEmpty == true)
        Note(widget.band ? '请先安装小米运动健康并连接手环' : '未发现可用手表，请确认蓝牙已打开并靠近手机。'),
      if (devices?.isNotEmpty == true) ...[
        NexioSection(context.tr('可用设备')),
        NexioCard(
          children: [
            for (final target in devices!)
              NexioTile(
                target.str('name'),
                enabled: !busy,
                onTap: () => send(target),
              ),
          ],
        ),
      ],
      if (result != null) Note(result!),
    ],
  );
}
