import 'dart:async';
import '../../data/updates/controller.dart';
import '../../data/updates/release.dart';
import '../card_overlay.dart';
import '../kit.dart';
import 'updates.dart';

/// Recheck on resume, using the persisted local day. The delay belongs to
/// this visible session, so backgrounding cancels the pending prompt.
class UpdateReminder {
  Timer? _timer;
  String? _prompted;
  void pause() {
    _timer?.cancel();
    _timer = null;
  }

  void resume(
    BuildContext context,
    UpdateController updates, {
    Future<void>? after,
  }) {
    pause();
    if (!updates.active || !updates.automatic) return;
    final check = updates.check();
    _timer = Timer(const Duration(milliseconds: 2200), () async {
      final current = _timer;
      await check;
      await after;
      if (current != _timer ||
          !updates.needsPrompt ||
          !context.mounted ||
          ModalRoute.isCurrentOf(context) == false) {
        return;
      }
      final latest = updates.release!;
      if (_prompted == latest.version.tag) return;
      _prompted = latest.version.tag;
      final go = await showCardOverlay<bool>(
        context,
        (c) => DialogPanel(
          title: c.tr('发现新版本'),
          summary: c.fmt('最新版本：%s', [latest.version.tag]),
          children: [
            if (latest.body.isNotEmpty)
              Text(
                releaseNotes(latest.body).join('\n'),
                style: TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  color: c.summaryColor,
                ),
              ),
            SheetActions(
              () => Navigator.pop(c, true),
              ok: '前往更新',
              cancel: '忽略本次',
              onCancel: () {
                if (updates.release == latest) updates.ignore();
                Navigator.pop(c, false);
              },
            ),
          ],
        ),
        nested: true,
      );
      if (go == true && context.mounted && updates.active) {
        await context.push(UpdatesPage(updates));
      }
    });
  }
}
