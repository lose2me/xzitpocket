import 'dart:async';
import '../../data/diagnostics.dart';
import '../kit.dart';

class DiagnosticCard extends StatefulWidget {
  const DiagnosticCard(
    this.log, {
    super.key,
    required this.color,
    required this.identity,
  });
  final DiagnosticLog log;
  final Future<Json> identity;
  final Color color;
  @override
  State<DiagnosticCard> createState() => _DiagnosticCardState();
}

class _DiagnosticCardState extends State<DiagnosticCard> {
  bool busy = false;
  DiagnosticLog get log => widget.log;
  @override
  void initState() {
    super.initState();
    log.recover().catchError((Object _) {
      if (mounted) context.toast('操作失败，请重试');
    });
  }

  Future<void> toggle() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final wasActive = log.active;
      final bool ok;
      if (wasActive) {
        ok = await log.stop();
      } else {
        final p = await widget.identity;
        if (!mounted || !context.read.session.active) return;
        ok = await log.start(p.str('app_version'), p.integer('build'));
      }
      if (mounted) {
        context.toast(
          !ok
              ? '操作失败，请重试'
              : wasActive
              ? '录制已结束，可分享'
              : '已开始录制，最长 30 分钟',
        );
      }
    } on Exception {
      if (mounted) context.toast('操作失败，请重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> share() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final data = await log.read();
      if (!mounted || !context.read.session.active) return;
      await context.read.device.shareLog(data);
      if (mounted) context.toast('已打开分享，请把日志发给开发者');
    } on Exception {
      if (mounted) context.toast('分享失败，请重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: log,
    builder: (c, _) => NexioPreferenceFocus.mark(
      c,
      c.tr('功能日志录制'),
      NexioCard(
        color: widget.color,
        radius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        children: [
          Text(
            c.tr('功能日志录制'),
            style: heading.copyWith(fontWeight: FontWeight.w500),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 14),
            child: DefaultTextStyle(
              style: TextStyle(
                fontSize: 13,
                height: 1.23,
                color: c.actionColor,
              ),
              child: log.active
                  ? _Remaining(log)
                  : Text(
                      c.tr(switch (log.reason) {
                        RecordingEnd.crash => '检测到崩溃，日志已自动保存，可直接分享',
                        RecordingEnd.interrupted => '上次进程被杀，已自动结束录制，可分享',
                        RecordingEnd.timeout => '录制已达 30 分钟上限，可分享',
                        RecordingEnd.manual => '录制已结束，可分享给开发者',
                        null => '点击开始录制后请复现问题，结束后点分享。\n日志仅存本机，需你主动分享才会离开设备',
                      }),
                    ),
            ),
          ),
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: NexioButton(
                  c.tr(log.active ? '结束录制' : '开始录制'),
                  flat: true,
                  primary: false,
                  foregroundColor: log.active ? const Color(0xfff44336) : null,
                  onPressed: busy ? null : toggle,
                ),
              ),
              Expanded(
                child: NexioButton(
                  c.tr('分享'),
                  flat: true,
                  primary: log.canShare,
                  onPressed: busy || !log.canShare ? null : share,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Only the two-line status ticks. Neither the glass nor the list rebuilds.
class _Remaining extends StatefulWidget {
  const _Remaining(this.log);
  final DiagnosticLog log;
  @override
  State<_Remaining> createState() => _RemainingState();
}

class _RemainingState extends State<_Remaining> {
  Timer? _timer;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final live =
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false;
    _timer?.cancel();
    if (live) {
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = (widget.log.remaining.inMilliseconds / 1000).ceil();
    return Text(
      context.fmt('录制中… 剩余 %s \n正在记入日志，崩溃/被杀自动结束', [
        '${digits(seconds ~/ 60)}:${digits(seconds % 60)}',
      ]),
    );
  }
}
