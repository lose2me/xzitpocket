import 'package:flutter/services.dart';
import '../../data/updates/controller.dart';
import '../kit.dart';

class UpdateAction extends StatelessWidget {
  const UpdateAction(this.updates, {super.key});
  final UpdateController updates;

  Future<void> act(BuildContext context) async {
    if (context.read.prefs.flag('haptic', true)) {
      HapticFeedback.selectionClick();
    }
    switch (updates.stage) {
      case UpdateStage.idle:
        final ok = await updates.check(manual: true);
        if (context.mounted && (!ok || updates.release == null)) {
          context.toast(ok ? '当前已是最新版本' : '检查更新失败，请检查网络连接');
        }
      case UpdateStage.available:
        if (updates.storeOnly) {
          await visitStore(context, updates);
          return;
        }
        if (updates.release!.package == null) {
          final ok = await updates.check(manual: true);
          if (!context.mounted) return;
          if (!ok || updates.release?.package == null) {
            context.toast(ok ? '没有适用于本设备的安装包' : '检查更新失败，请检查网络连接');
            return;
          }
        }
        await updates.download();
        if (context.mounted && updates.downloadFailed) {
          context.toast('下载或校验失败，请重试');
        }
      case UpdateStage.downloading:
        updates.cancelDownload();
      case UpdateStage.ready:
        final response = await updates.install();
        if (context.mounted && response != 'started') {
          context.toast(switch (response) {
            'permission' => '请允许此应用安装更新，然后返回重试',
            'invalid' => '安装包校验失败，请重新下载',
            _ => '无法启动系统安装程序',
          });
        }
      case UpdateStage.installing || UpdateStage.checking:
        break;
    }
  }

  static Future<void> visitStore(
    BuildContext context,
    UpdateController updates,
  ) async {
    if (!await updates.openStore() && context.mounted) {
      context.toast('无法打开应用商店，请检查是否安装应用商店');
    }
  }

  @override
  Widget build(BuildContext context) {
    final stage = updates.stage;
    final downloading = stage == UpdateStage.downloading;
    final disabled =
        stage == UpdateStage.checking || stage == UpdateStage.installing;
    final active =
        stage == UpdateStage.available ||
        stage == UpdateStage.ready ||
        stage == UpdateStage.installing;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: NexioPress(
          scale: .97,
          label: downloading ? context.tr('取消下载') : null,
          onTap: disabled ? null : () => act(context),
          child: SoftGlass(
            radius: 32,
            material: context.glass,
            blur: 12,
            tint: context.card.withValues(alpha: context.dark ? .46 : .52),
            child: ValueListenableBuilder(
              valueListenable: updates.progress,
              builder: (c, percent, _) {
                final label = switch (stage) {
                  UpdateStage.idle => c.tr('检查更新'),
                  UpdateStage.checking => c.tr('检查中…'),
                  UpdateStage.available => c.tr(
                    updates.storeOnly ? '前往应用商店更新' : '立即更新',
                  ),
                  UpdateStage.downloading =>
                    c.fmt('下载中 %d%%', [percent]).replaceAll('%%', '%'),
                  UpdateStage.installing || UpdateStage.ready => c.tr('立即安装'),
                };
                return TweenAnimationBuilder<double>(
                  key: ValueKey(downloading),
                  duration: MediaQuery.disableAnimationsOf(c)
                      ? Duration.zero
                      : Duration(
                          milliseconds: downloading
                              ? 200
                              : active
                              ? 420
                              : 320,
                        ),
                  curve: downloading ? Curves.linear : Curves.fastOutSlowIn,
                  tween: Tween(
                    end: active
                        ? 1.0
                        : downloading
                        ? percent / 100
                        : 0.0,
                  ),
                  builder: (c, fill, _) {
                    Widget face(Color color) => Container(
                      constraints: const BoxConstraints(minHeight: 50),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 8,
                        children: [
                          Flexible(
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w500,
                                height: 1.25,
                                color: color,
                              ),
                            ),
                          ),
                          if (downloading)
                            NexioIcon(
                              NexioSymbol.close,
                              size: 16,
                              color: color,
                            ),
                        ],
                      ),
                    );
                    return Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        face(c.ink),
                        if (fill > 0)
                          Positioned.fill(
                            child: ExcludeSemantics(
                              child: ClipRect(
                                clipper: _Fill(fill),
                                child: ColoredBox(
                                  color: c.accent,
                                  child: face(
                                    Theme.of(c).colorScheme.onPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Fill extends CustomClipper<Rect> {
  const _Fill(this.progress);
  final double progress;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * progress, size.height);
  @override
  bool shouldReclip(_Fill oldClipper) => progress != oldClipper.progress;
}
