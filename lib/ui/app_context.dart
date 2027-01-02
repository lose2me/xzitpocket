// Flutter OH 3.44 and our component libraries use the SDK widget types.
// Keep these imports together until both SDKs expose the same split packages.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:miuix_flutter/miuix_flutter.dart';
import 'package:nexio_ui/nexio_ui.dart'
    show NexioContentColors, NexioMenuPanel, nexioBlue;
import 'package:soft_glass/soft_glass.dart';
import '../data/model.dart';
import '../platform/device.dart';
import '../domain/values.dart';
import 'locale.dart';
import 'page_morph.dart';

// Flutter OH exposes this internal enum from Material. Upstream omits it.
// ignore: deprecated_member_use, undefined_hidden_name
export 'package:flutter/material.dart' hide TranslateAnimationSource;
export 'package:miuix_flutter/miuix_flutter.dart';
export 'package:nexio_ui/nexio_ui.dart';
export 'package:soft_glass/soft_glass.dart';
export '../data/model.dart';
export '../domain/values.dart';
export '../platform/device.dart' show Haptic;
export 'locale.dart';

Rect? entryAnchor(BuildContext? context, {RenderObject? ancestor}) {
  final box = context?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize || box.size.isEmpty) {
    return null;
  }
  final rect = box.localToGlobal(Offset.zero, ancestor: ancestor) & box.size;
  return rect.isFinite ? rect : null;
}

class ModelScope extends InheritedNotifier<AppModel> {
  const ModelScope({super.key, required AppModel model, required super.child})
    : super(notifier: model);
}

extension AppContext on BuildContext {
  AppModel get model =>
      dependOnInheritedWidgetOfExactType<ModelScope>()!.notifier!;
  AppModel get read => getInheritedWidgetOfExactType<ModelScope>()!.notifier!;

  void haptic(Haptic effect) {
    final app = read;
    if (app.prefs.flag('haptic', true)) app.device.haptic(effect);
  }

  VoidCallback? withHaptic(Haptic effect, VoidCallback? action) =>
      action == null
      ? null
      : () {
          haptic(effect);
          action();
        };

  bool get dark => Theme.of(this).brightness == Brightness.dark;
  Color get ink => Theme.of(this).colorScheme.onSurface;
  Color get accent => Theme.of(this).colorScheme.primary;
  // ScheduleColors.kt keeps the same highlight in both brightness modes.
  Color get scheduleAccent => model.prefs.flag('monet') ? accent : nexioBlue;
  Color get secondary => Theme.of(this).hintColor;
  Color get summaryColor => NexioContentColors.of(this).summary;
  Color get actionColor => NexioContentColors.of(this).actions;
  Color get card => Theme.of(this).cardColor;
  Color get sheetCard =>
      dark ? const Color(0x80484848) : const Color(0xa6ffffff);
  Color get bg => Theme.of(this).scaffoldBackgroundColor;
  Color get chip => ink.withValues(alpha: dark ? .12 : .055);
  GlassMaterial get glass =>
      GlassMaterial.values[model.prefs
          .integer('material')
          .clamp(0, GlassMaterial.values.length - 1)];
  bool usesWallpaperGlass(Json style) =>
      style.str('wallpaper').isNotEmpty &&
      style.flag('cardGlass', true) &&
      glass != GlassMaterial.solid;

  void toast(String message, {bool longDuration = false}) {
    if (!mounted) return;
    final text = tr(message);
    if (Device.android || Device.ios || Device.harmony) {
      read.device.toast(text, longDuration: longDuration);
      return;
    }
    ScaffoldMessenger.of(this)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(text),
          duration: Duration(milliseconds: longDuration ? 3500 : 2000),
        ),
      );
  }

  Future<void> openLink(String url) async {
    if (!await read.device.openLink(Uri.parse(url))) toast('无法打开链接');
  }

  Future<T?> push<T>(Widget page, {bool fullscreen = false}) =>
      Navigator.of(this, rootNavigator: fullscreen).push<T>(
        SlideRoute(
          animate: !MediaQuery.disableAnimationsOf(this),
          builder: (_) => page,
        ),
      );
}

const gap = SizedBox(height: 12);

Widget glassMenuSurface(
  BuildContext context,
  double radius,
  NexioMenuPanel panel,
) => SoftGlass(
  radius: radius,
  material: context.glass,
  control: GlassControl.menu,
  menuProgress: panel.progress,
  child: panel,
);

const smallGap = SizedBox(height: 8);
const heading = TextStyle(
  fontSize: 17,
  fontWeight: FontWeight.w600,
  height: 1.3,
);

/// Reduced motion skips the layout animation entirely. A zero-duration
/// AnimatedSize can invalidate its own layout when the child changes size.
Widget resizeContent(
  BuildContext context, {
  required Widget child,
  AlignmentGeometry alignment = Alignment.center,
  Curve curve = Curves.easeOutCubic,
}) => MediaQuery.disableAnimationsOf(context)
    ? child
    : AnimatedSize(
        duration: const Duration(milliseconds: 200),
        alignment: alignment,
        curve: curve,
        child: child,
      );

const pageTitle = TextStyle(
  fontSize: 30,
  height: 1.2,
  fontWeight: FontWeight.normal,
);
const barTitle = TextStyle(
  fontSize: 19,
  height: 1.2,
  fontWeight: FontWeight.w500,
);
const bounce = MiuixBounce(parent: AlwaysScrollableScrollPhysics());
