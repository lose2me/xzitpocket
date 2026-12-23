import 'dart:async';

/// Re-align to the wall clock after every tick and on resume. A periodic
/// one-minute timer started at, for example, 08:59:53 would update too late.
class MinuteTimer {
  MinuteTimer(this.clock, this.tick);
  final DateTime Function() clock;
  final void Function() tick;
  Timer? _timer;

  void start() {
    stop();
    final now = clock();
    final millis = 60000 - now.second * 1000 - now.millisecond;
    _timer = Timer(Duration(milliseconds: millis), () {
      start();
      tick();
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}
