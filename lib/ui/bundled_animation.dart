import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:lottie/lottie.dart';

/// Loads self-contained JSON vectors through the bundle's composition cache.
/// These animations have no external fonts, images or ZIP containers.
class BundledAnimation extends AssetLottie {
  BundledAnimation(String name) : super('assets/lottie/$name.json');

  @override
  Future<LottieComposition> load({BuildContext? context}) {
    final assets = context == null
        ? rootBundle
        : DefaultAssetBundle.of(context);
    return assets.loadStructuredBinaryData(
      assetName,
      (data) => LottieComposition.parseJsonBytes(Uint8List.sublistView(data)),
    );
  }
}
