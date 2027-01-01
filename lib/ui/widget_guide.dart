import 'package:flutter/services.dart';
import '../domain/widget_appearance.dart';
import '../platform/device.dart';
import 'card_overlay.dart';
import 'kit.dart';
import 'operation.dart';

enum WidgetGuide {
  android('1. 长按桌面空白处\n2. 选择「全部应用」内的「安卓小部件」\n3. 找到「Nexio课程表」并添加'),
  ios('1. 长按主屏幕空白处\n2. 点击「编辑」→「添加小组件」\n3. 搜索「Nexio课程表」\n4. 添加「课程表」，调整大小切换课程视图'),
  harmony('1. 长按桌面上的「Nexio课程表」图标\n2. 选择「服务卡片」\n3. 选择卡片样式，点击「添加到桌面」');

  const WidgetGuide(this.steps);
  final String steps;

  static WidgetGuide get current => Device.harmony
      ? harmony
      : Device.ios
      ? ios
      : android;

  Future<void> open(BuildContext context, {bool unavailable = false}) {
    final source = BackdropGroup.of(context)?.backdropKey;
    return showCardOverlay<void>(context, (c) {
      final style = TextStyle(
        fontSize: 14,
        height: 24 / 14,
        letterSpacing: 0,
        color: c.actionColor,
      );
      return BackdropGroup(
        backdropKey: source,
        child: DialogPanel(
          title: c.tr('添加桌面小部件'),
          children: [
            if (unavailable) ...[
              Text(c.tr('当前桌面不支持直接添加，请按以下步骤操作。'), style: style),
              gap,
            ],
            Center(child: Text(c.tr(steps), style: style)),
            const SizedBox(height: 20),
            NexioButton(
              c.tr('完成'),
              flat: true,
              primary: false,
              onPressed: c.withHaptic(Haptic.confirm, () => Navigator.pop(c)),
            ),
          ],
        ),
      );
    });
  }
}

class WidgetPinTile extends StatefulWidget {
  const WidgetPinTile(this.kind, {super.key});
  final WidgetKind kind;
  @override
  State<WidgetPinTile> createState() => _PinState();
}

class _PinState extends State<WidgetPinTile> with Operation {
  void add() => perform(() async {
    final route = ModalRoute.of(context)!;
    final device = context.read.device;
    try {
      if (await device.call<bool>('addWidget', widget.kind.index) == true) {
        return;
      }
    } on PlatformException {
      // Some launchers throw instead of declining a pin request.
    }
    if (mounted && route.isCurrent) {
      await WidgetGuide.android.open(context, unavailable: true);
    }
  });

  @override
  Widget build(BuildContext context) => NexioTile(
    context.tr('直接添加'),
    detail: context.tr(widget.kind.title),
    onTap: context.withHaptic(Haptic.tap, busy ? null : add),
  );
}
