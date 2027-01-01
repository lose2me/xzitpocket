import 'dart:async';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import '../data/watch.dart';
import '../domain/schedule.dart';
import '../platform/device.dart';
import 'kit.dart';
import 'operation.dart';
import 'watch_sheet.dart';

Future<void> showWatchSheet(BuildContext context, Schedule schedule) =>
    sheet<void>(context, WatchPage(schedule), full: true);

class WatchPage extends StatefulWidget {
  const WatchPage(this.schedule, {this.band = false, super.key});
  final Schedule schedule;
  final bool band;
  @override
  State<WatchPage> createState() => _WatchState();
}

class _WatchState extends State<WatchPage> {
  late final Device device;
  List<Json>? devices;
  final sent = <String>{};
  bool busy = false;
  String? error;
  String? result;
  String? activity;
  ({int sent, int total})? progress;
  int selection = 0;

  String get title => widget.band ? '导出到手环' : '导出到安卓手表';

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
    if (!widget.band) discover();
  }

  @override
  void dispose() {
    unawaited(cancel());
    super.dispose();
  }

  Future<void> request(Future<void> Function(int) run) async {
    if (busy) return;
    final ticket = ++selection;
    setState(() {
      busy = true;
      result = error = null;
      progress = null;
    });
    try {
      await run(ticket);
    } on Exception catch (e) {
      if (mounted && selection == ticket) error = messageFor(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void discover() => request((ticket) async {
    sent.clear();
    devices = null;
    activity = widget.band ? '正在查找手环…' : '正在搜索附近的安卓手表…';
    final list = await device.call('watchDiscover', {'band': widget.band});
    if (!mounted || ticket != selection) return;
    devices = objects(list);
  });

  void send(Json target) => request((ticket) async {
    activity = '正在生成课表…';
    final m = context.read;
    final s = widget.schedule;
    final id = target.str('id');
    final name = target.str('name');
    final minutes = object(m.prefs['reminders']).integer('before', 20);
    final data = (s, m.clock(), minutes);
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
        widget.band ? name : '$name ($id)',
        s.courses.length,
        extra,
        large,
      ]),
      ok: '发送',
    );
    if (!mounted || !proceed || selection != ticket) return;
    setState(
      () =>
          activity = widget.band ? '正在发送课表…' : context.fmt('正在发送到 %s…', [name]),
    );
    if (widget.band) {
      await device.sendBand(id, packet.bytes, (sent, total) {
        if (!mounted || selection != ticket) return;
        setState(() => progress = (sent: sent, total: total));
      });
      if (mounted && selection == ticket) {
        result = '已提交给小米运动健康，请在手环上核对课表。';
      }
      return;
    }
    final reply = await device.call('watchSend', {
      'band': false,
      'id': id,
      'data': packet.bytes,
    });
    if (!mounted || selection != ticket) return;
    final status = object(reply);
    if (status.integer('bytes') != packet.bytes.length ||
        status.integer('packets') <= 0) {
      throw const FormatException('未收到完整的写入确认');
    }
    sent.add(id);
    result = context.fmt('已发送到「%s」，手表端会自动刷新课表', [name]);
  });

  @override
  Widget build(BuildContext context) {
    if (!widget.band) {
      final sending = busy && devices != null;
      return PopScope(
        canPop: !sending,
        // BottomSheet calls Navigator.pop directly for a drag. Claim the
        // gesture during a transfer, but let a drag cancel discovery.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: sending ? (_) {} : null,
          child: WatchSheet(
            name: widget.schedule.name,
            targets: devices ?? const [],
            sent: sent,
            activity: busy ? activity : null,
            result: result,
            error: error,
            onSearch: busy ? null : discover,
            onSend: send,
          ),
        ),
      );
    }
    return PageShell(
      title,
      bottom: NexioButton(
        context.tr(
          busy
              ? '取消'
              : devices == null
              ? '查找手环'
              : '重新查找',
        ),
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
        const Note('请先在小米运动健康中连接手环，确认发送后会打开手环上的配套课程表。'),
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
        if (devices?.isEmpty == true) const Note('请先安装小米运动健康并连接手环'),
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
        if (error != null) Note(error!),
      ],
    );
  }
}
