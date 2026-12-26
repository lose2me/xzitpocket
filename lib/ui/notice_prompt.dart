import 'package:flutter/services.dart';
import '../data/notice.dart';
import '../data/services.dart';
import 'card_overlay.dart';
import 'kit.dart';

/// One request per launch. A response arriving under another route waits
/// for Home. Dismissing it without Done only hides it for this launch.
class NoticePrompt {
  Future<Notice?>? _notice;
  Future<void>? _showing;
  bool _paused = false, _shown = false;
  bool get pending => !_shown && _showing == null;

  void pause() => _paused = true;
  Future<void> resume(BuildContext context, NexioSession session) {
    _paused = false;
    return _showing ??= _present(
      context,
      session,
    ).whenComplete(() => _showing = null);
  }

  Future<void> _present(BuildContext context, NexioSession session) async {
    if (_shown || !session.active) return;
    final notice = await (_notice ??= Notice.fetch(session));
    if (notice == null) {
      _shown = true;
      return;
    }
    if (_paused ||
        !session.active ||
        !context.mounted ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    _shown = true;
    final model = context.read;
    if (model.prefs.str('seenNotice') == notice.id) return;
    late final RawDialogRoute<bool> route;
    final done = await showCardOverlay<bool>(
      context,
      (c) => DialogPanel(
        title: notice.title,
        summary: notice.content.isEmpty ? null : notice.content,
        children: [
          const SizedBox(height: 16),
          NexioButton(
            c.tr('完成'),
            flat: true,
            primary: false,
            onPressed: () {
              if (model.prefs.flag('haptic', true)) {
                HapticFeedback.selectionClick();
              }
              Navigator.pop(c, true);
            },
          ),
        ],
      ),
      nested: true,
      onPushed: (r) => route = r,
    );
    if (done == true && session.active && context.mounted) {
      model.put('seenNotice', notice.id);
    }
    await route.completed;
  }
}
