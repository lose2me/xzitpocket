// SettingsScreen and drawable paths adapted from NexioSchedule by
// HaoZai000 and contributors. GNU AGPL v3. Geometry uses a 24-unit canvas.
import 'kit.dart';

enum SettingsSymbol {
  schedule(0xff3482ff, NexioSymbol.months),
  reminders(0xfffa382e),
  widgets(0xff1dcd3a, NexioSymbol.all),
  assistant(0xffff8a00),
  personalization(0xff7767f9),
  transfer(0xffff8a00),
  backup(0xff3482ff, NexioSymbol.cloudFill),
  support(0xfffa382e, NexioSymbol.favoritesFill),
  feedback(0xff3482ff),
  update(0xff1dcd3a),
  about(0xff8c9db0);

  const SettingsSymbol(this.color, [this.glyph]);
  final int color;
  final NexioSymbol? glyph;

  LogAction get action => switch (this) {
    SettingsSymbol.schedule => LogAction.schedule,
    SettingsSymbol.reminders => LogAction.reminders,
    SettingsSymbol.widgets => LogAction.widgets,
    SettingsSymbol.assistant => LogAction.ai,
    SettingsSymbol.personalization => LogAction.preferences,
    SettingsSymbol.transfer => LogAction.importExport,
    SettingsSymbol.backup => LogAction.backup,
    SettingsSymbol.about => LogAction.about,
    SettingsSymbol.update => LogAction.updates,
    SettingsSymbol.support => LogAction.support,
    SettingsSymbol.feedback => LogAction.feedback,
  };
}

class SettingsIcon extends StatelessWidget {
  const SettingsIcon(this.symbol, {super.key});

  final SettingsSymbol symbol;

  @override
  Widget build(BuildContext context) {
    final monet = context.model.prefs.flag('monet');
    final brand = symbol == SettingsSymbol.assistant && !monet;
    final foreground = monet
        ? Theme.of(context).colorScheme.onPrimary
        : Colors.white;
    final fill = monet
        ? context.accent
        : brand
        ? Colors.white
        : Color(symbol.color);
    return Container(
      height: 28,
      width: 28,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: fill,
        shape: RoundedSuperellipseBorder(
          side: brand
              ? BorderSide(
                  width: .5,
                  color: context.ink.withValues(
                    alpha: context.dark ? .16 : .10,
                  ),
                )
              : BorderSide.none,
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      child: symbol.glyph == null
          ? CustomPaint(
              size: Size.square(symbol == SettingsSymbol.assistant ? 24 : 22),
              painter: _SettingsMark(symbol, foreground, brand),
            )
          : NexioIcon(symbol.glyph!, size: 22, color: foreground),
    );
  }
}

class _SettingsMark extends CustomPainter {
  const _SettingsMark(this.symbol, this.tint, this.brand);
  final SettingsSymbol symbol;
  final Color tint;
  final bool brand;
  static final _paths = <SettingsSymbol, Path>{};

  @override
  void paint(Canvas canvas, Size size) {
    final path = _paths.putIfAbsent(symbol, () => _shape(symbol));
    final ink = Paint()..color = tint;
    if (brand) {
      ink.shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xffff6a00),
          Color(0xffffaa40),
          Color(0xff7fb6de),
          Color(0xff008cff),
        ],
      ).createShader(const Rect.fromLTRB(2.27, 2.27, 21.7, 21.7));
    }
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(path, ink);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SettingsMark oldDelegate) =>
      oldDelegate.symbol != symbol ||
      oldDelegate.tint != tint ||
      oldDelegate.brand != brand;

  static Path _shape(SettingsSymbol symbol) => switch (symbol) {
    SettingsSymbol.assistant =>
      Path()
        ..fillType = PathFillType.evenOdd
        ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 9.7143))
        ..moveTo(11.7143, 6.2857)
        ..cubicTo(11.2617, 6.2857, 10.87, 7.098, 10.659, 7.49)
        ..lineTo(10.098, 8.831)
        ..arcToPoint(
          const Offset(8.259, 10.669),
          radius: const Radius.circular(3.42857),
        )
        ..lineTo(6.919, 11.23)
        ..cubicTo(6.527, 11.44, 5.7143, 11.833, 5.7143, 12.2857)
        ..cubicTo(5.7143, 12.738, 6.527, 13.131, 6.919, 13.341)
        ..lineTo(8.259, 13.903)
        ..arcToPoint(
          const Offset(10.098, 15.741),
          radius: const Radius.circular(3.42857),
        )
        ..lineTo(10.659, 17.081)
        ..cubicTo(10.87, 17.473, 11.2617, 18.286, 11.7143, 18.286)
        ..cubicTo(12.167, 18.286, 12.56, 17.473, 12.77, 17.081)
        ..lineTo(13.331, 15.741)
        ..arcToPoint(
          const Offset(15.169, 13.903),
          radius: const Radius.circular(3.42857),
        )
        ..lineTo(16.51, 13.341)
        ..cubicTo(16.902, 13.131, 17.7143, 12.738, 17.7143, 12.2857)
        ..cubicTo(17.7143, 11.833, 16.902, 11.44, 16.51, 11.23)
        ..lineTo(15.169, 10.669)
        ..arcToPoint(
          const Offset(13.331, 8.831),
          radius: const Radius.circular(3.42857),
        )
        ..lineTo(12.77, 7.49)
        ..cubicTo(12.56, 7.098, 12.167, 6.2857, 11.7143, 6.2857)
        ..close(),
    SettingsSymbol.reminders =>
      Path()
        ..moveTo(14.972, 3.047)
        ..cubicTo(14.568, 3.707, 14.335, 4.484, 14.335, 5.314)
        ..cubicTo(14.335, 7.714, 16.281, 9.66, 18.681, 9.66)
        ..cubicTo(19.512, 9.66, 20.29, 9.424, 20.95, 9.02)
        ..lineTo(20.95, 15.706)
        ..cubicTo(20.95, 17.558, 20.949, 18.485, 20.589, 19.192)
        ..cubicTo(20.271, 19.815, 19.767, 20.32, 19.144, 20.637)
        ..cubicTo(18.437, 20.997, 17.511, 20.997, 15.659, 20.997)
        ..lineTo(8.289, 20.997)
        ..cubicTo(6.439, 20.997, 5.512, 20.997, 4.806, 20.637)
        ..cubicTo(4.183, 20.32, 3.677, 19.815, 3.36, 19.192)
        ..cubicTo(3, 18.485, 3, 17.558, 3, 15.706)
        ..lineTo(3, 8.338)
        ..cubicTo(3, 6.486, 3, 5.56, 3.36, 4.853)
        ..cubicTo(3.677, 4.23, 4.183, 3.724, 4.806, 3.407)
        ..cubicTo(5.512, 3.047, 6.438, 3.047, 8.289, 3.047)
        ..lineTo(14.972, 3.047)
        ..close()
        ..moveTo(18.681, 2.48)
        ..cubicTo(20.245, 2.48, 21.515, 3.749, 21.515, 5.314)
        ..cubicTo(21.515, 6.335, 20.973, 7.228, 20.163, 7.726)
        ..cubicTo(20.138, 7.742, 20.113, 7.756, 20.088, 7.771)
        ..cubicTo(20.049, 7.792, 20.011, 7.814, 19.971, 7.834)
        ..cubicTo(19.944, 7.849, 19.915, 7.861, 19.886, 7.875)
        ..cubicTo(19.829, 7.903, 19.771, 7.928, 19.712, 7.951)
        ..cubicTo(19.671, 7.968, 19.628, 7.983, 19.585, 7.998)
        ..cubicTo(19.551, 8.01, 19.517, 8.021, 19.482, 8.032)
        ..cubicTo(19.42, 8.05, 19.358, 8.065, 19.296, 8.08)
        ..cubicTo(19.215, 8.097, 19.132, 8.113, 19.049, 8.124)
        ..cubicTo(19.032, 8.126, 19.014, 8.128, 18.997, 8.131)
        ..cubicTo(18.956, 8.135, 18.914, 8.139, 18.872, 8.141)
        ..cubicTo(18.864, 8.142, 18.856, 8.142, 18.848, 8.143)
        ..cubicTo(18.792, 8.147, 18.736, 8.149, 18.681, 8.149)
        ..cubicTo(18.582, 8.149, 18.485, 8.143, 18.391, 8.134)
        ..cubicTo(17.914, 8.086, 17.472, 7.919, 17.095, 7.665)
        ..cubicTo(16.793, 7.461, 16.534, 7.2, 16.33, 6.9)
        ..cubicTo(16.076, 6.523, 15.909, 6.081, 15.861, 5.604)
        ..cubicTo(15.851, 5.508, 15.846, 5.412, 15.846, 5.314)
        ..cubicTo(15.846, 5.203, 15.853, 5.095, 15.865, 4.987)
        ..cubicTo(15.868, 4.972, 15.869, 4.956, 15.871, 4.941)
        ..cubicTo(15.876, 4.902, 15.881, 4.865, 15.887, 4.827)
        ..cubicTo(15.889, 4.814, 15.893, 4.8, 15.895, 4.787)
        ..cubicTo(15.9, 4.758, 15.907, 4.731, 15.914, 4.703)
        ..cubicTo(15.93, 4.63, 15.948, 4.557, 15.97, 4.486)
        ..cubicTo(15.976, 4.465, 15.983, 4.446, 15.99, 4.425)
        ..cubicTo(16.009, 4.369, 16.029, 4.313, 16.051, 4.258)
        ..cubicTo(16.06, 4.235, 16.069, 4.212, 16.078, 4.189)
        ..cubicTo(16.108, 4.122, 16.139, 4.057, 16.174, 3.992)
        ..cubicTo(16.184, 3.973, 16.195, 3.953, 16.206, 3.934)
        ..cubicTo(16.24, 3.873, 16.277, 3.813, 16.316, 3.754)
        ..cubicTo(16.334, 3.727, 16.353, 3.699, 16.372, 3.672)
        ..cubicTo(16.397, 3.638, 16.421, 3.606, 16.446, 3.575)
        ..cubicTo(16.478, 3.532, 16.512, 3.491, 16.547, 3.451)
        ..cubicTo(16.577, 3.416, 16.608, 3.383, 16.639, 3.351)
        ..cubicTo(16.662, 3.326, 16.685, 3.302, 16.709, 3.279)
        ..cubicTo(16.753, 3.237, 16.799, 3.194, 16.846, 3.155)
        ..cubicTo(16.876, 3.129, 16.907, 3.105, 16.94, 3.08)
        ..cubicTo(16.95, 3.071, 16.96, 3.063, 16.972, 3.055)
        ..cubicTo(17.447, 2.695, 18.039, 2.48, 18.681, 2.48)
        ..close(),
    SettingsSymbol.personalization =>
      Path()
        ..moveTo(6.353, 12.971)
        ..cubicTo(6.656, 13.163, 7.05, 13.228, 7.839, 13.357)
        ..lineTo(8.551, 13.473)
        ..cubicTo(9.201, 13.58, 9.526, 13.633, 9.766, 13.797)
        ..cubicTo(9.978, 13.94, 10.143, 14.142, 10.241, 14.378)
        ..cubicTo(10.353, 14.647, 10.34, 14.976, 10.313, 15.634)
        ..lineTo(10.116, 20.495)
        ..cubicTo(10.077, 21.48, 10.932, 22.3, 12, 22.3)
        ..cubicTo(13.068, 22.3, 13.923, 21.48, 13.883, 20.495)
        ..lineTo(13.687, 15.634)
        ..cubicTo(13.66, 14.976, 13.646, 14.647, 13.758, 14.378)
        ..cubicTo(13.856, 14.142, 14.022, 13.94, 14.233, 13.797)
        ..cubicTo(14.473, 13.633, 14.799, 13.58, 15.448, 13.473)
        ..lineTo(16.16, 13.357)
        ..cubicTo(16.95, 13.228, 17.344, 13.163, 17.647, 12.971)
        ..cubicTo(17.914, 12.8, 18.131, 12.561, 18.273, 12.278)
        ..cubicTo(18.434, 11.957, 18.459, 11.558, 18.508, 10.76)
        ..lineTo(18.513, 10.667)
        ..lineTo(5.487, 10.667)
        ..lineTo(5.492, 10.76)
        ..cubicTo(5.541, 11.558, 5.565, 11.957, 5.727, 12.278)
        ..cubicTo(5.869, 12.561, 6.085, 12.8, 6.353, 12.971)
        ..close()
        ..moveTo(5.413, 9.463)
        ..lineTo(5.162, 5.354)
        ..cubicTo(5.157, 5.276, 5.155, 5.238, 5.154, 5.205)
        ..cubicTo(5.105, 3.825, 6.13, 2.642, 7.503, 2.496)
        ..cubicTo(7.536, 2.492, 7.575, 2.489, 7.653, 2.483)
        ..lineTo(7.767, 2.473)
        ..lineTo(7.819, 2.469)
        ..cubicTo(10.665, 2.241, 13.525, 2.244, 16.369, 2.478)
        ..lineTo(16.421, 2.483)
        ..lineTo(16.448, 2.485)
        ..cubicTo(17.863, 2.61, 18.924, 3.835, 18.844, 5.253)
        ..lineTo(18.842, 5.281)
        ..lineTo(18.587, 9.463)
        ..lineTo(5.413, 9.463)
        ..close(),
    SettingsSymbol.transfer =>
      Path()
        ..moveTo(20.631, 10.73)
        ..cubicTo(21.67, 11.19, 22.051, 11.41, 22.211, 11.71)
        ..cubicTo(22.35, 11.97, 22.331, 12.15, 22.331, 12.17)
        ..cubicTo(22.331, 12.31, 22.291, 12.43, 22.211, 12.55)
        ..cubicTo(22.051, 12.81, 21.79, 12.97, 20.591, 13.47)
        ..lineTo(13.771, 16.41)
        ..lineTo(13.451, 16.53)
        ..cubicTo(13.032, 16.709, 12.711, 16.83, 12.471, 16.871)
        ..cubicTo(12.331, 16.89, 12.17, 16.91, 12.011, 16.91)
        ..cubicTo(11.851, 16.91, 11.691, 16.89, 11.531, 16.871)
        ..cubicTo(11.291, 16.83, 10.97, 16.709, 10.551, 16.53)
        ..lineTo(10.23, 16.41)
        ..lineTo(3.411, 13.47)
        ..cubicTo(2.292, 12.991, 1.931, 12.81, 1.791, 12.55)
        ..cubicTo(1.731, 12.41, 1.691, 12.25, 1.691, 12.11)
        ..cubicTo(1.691, 11.97, 1.731, 11.85, 1.791, 11.71)
        ..cubicTo(1.891, 11.41, 2.271, 11.21, 3.371, 10.73)
        ..cubicTo(3.589, 10.627, 3.842, 10.623, 4.063, 10.72)
        ..lineTo(9.446, 13.076)
        ..cubicTo(9.73, 13.222, 10.021, 13.364, 10.302, 13.475)
        ..cubicTo(10.568, 13.581, 10.928, 13.701, 11.322, 13.739)
        ..cubicTo(11.322, 13.739, 11.322, 13.739, 11.322, 13.739)
        ..cubicTo(11.322, 13.739, 11.322, 13.74, 11.323, 13.74)
        ..cubicTo(11.46, 13.755, 11.733, 13.79, 12.01, 13.79)
        ..lineTo(12.011, 13.79)
        ..cubicTo(12.287, 13.79, 12.546, 13.756, 12.69, 13.738)
        ..cubicTo(13.08, 13.699, 13.435, 13.58, 13.699, 13.475)
        ..cubicTo(13.98, 13.364, 14.27, 13.222, 14.554, 13.076)
        ..lineTo(19.935, 10.72)
        ..cubicTo(20.157, 10.623, 20.411, 10.626, 20.631, 10.73)
        ..close()
        ..moveTo(20.631, 15.569)
        ..cubicTo(21.67, 16.029, 22.051, 16.249, 22.211, 16.549)
        ..cubicTo(22.35, 16.808, 22.331, 16.988, 22.331, 17.009)
        ..cubicTo(22.331, 17.149, 22.291, 17.269, 22.211, 17.389)
        ..cubicTo(22.051, 17.649, 21.79, 17.809, 20.591, 18.309)
        ..lineTo(13.771, 21.25)
        ..lineTo(13.451, 21.369)
        ..cubicTo(13.032, 21.548, 12.711, 21.669, 12.471, 21.709)
        ..cubicTo(12.331, 21.729, 12.17, 21.749, 12.011, 21.75)
        ..cubicTo(11.851, 21.75, 11.691, 21.729, 11.531, 21.709)
        ..cubicTo(11.291, 21.67, 10.97, 21.549, 10.551, 21.369)
        ..lineTo(10.23, 21.25)
        ..lineTo(3.411, 18.309)
        ..cubicTo(2.292, 17.829, 1.931, 17.649, 1.791, 17.389)
        ..cubicTo(1.731, 17.249, 1.691, 17.089, 1.691, 16.949)
        ..cubicTo(1.691, 16.809, 1.731, 16.689, 1.791, 16.549)
        ..cubicTo(1.891, 16.25, 2.272, 16.049, 3.371, 15.569)
        ..cubicTo(3.589, 15.466, 3.842, 15.462, 4.063, 15.559)
        ..lineTo(9.446, 17.916)
        ..cubicTo(9.73, 18.061, 10.021, 18.203, 10.302, 18.314)
        ..cubicTo(10.569, 18.42, 10.928, 18.54, 11.322, 18.578)
        ..cubicTo(11.322, 18.578, 11.322, 18.578, 11.322, 18.578)
        ..cubicTo(11.322, 18.578, 11.322, 18.579, 11.323, 18.579)
        ..cubicTo(11.46, 18.594, 11.733, 18.629, 12.01, 18.629)
        ..lineTo(12.011, 18.629)
        ..cubicTo(12.287, 18.629, 12.546, 18.595, 12.69, 18.577)
        ..cubicTo(13.08, 18.538, 13.435, 18.419, 13.699, 18.314)
        ..cubicTo(13.98, 18.203, 14.27, 18.061, 14.554, 17.916)
        ..lineTo(19.935, 15.559)
        ..cubicTo(20.157, 15.462, 20.411, 15.465, 20.631, 15.569)
        ..close()
        ..moveTo(12.87, 16.805)
        ..cubicTo(12.847, 16.813, 12.823, 16.82, 12.801, 16.827)
        ..cubicTo(12.823, 16.82, 12.847, 16.813, 12.87, 16.805)
        ..close()
        ..moveTo(12.01, 2.25)
        ..cubicTo(12.17, 2.25, 12.331, 2.27, 12.491, 2.29)
        ..cubicTo(12.751, 2.35, 13.211, 2.51, 13.85, 2.81)
        ..lineTo(20.67, 5.81)
        ..cubicTo(20.77, 5.849, 20.85, 5.89, 20.93, 5.93)
        ..cubicTo(21.83, 6.349, 22.15, 6.51, 22.25, 6.77)
        ..cubicTo(22.39, 7.009, 22.39, 7.33, 22.25, 7.59)
        ..cubicTo(22.15, 7.83, 21.85, 8.01, 20.97, 8.41)
        ..lineTo(13.85, 11.529)
        ..cubicTo(13.271, 11.829, 12.811, 12.03, 12.491, 12.05)
        ..cubicTo(12.331, 12.07, 12.17, 12.09, 12.01, 12.09)
        ..cubicTo(11.85, 12.09, 11.69, 12.07, 11.51, 12.05)
        ..cubicTo(11.19, 12.03, 10.731, 11.829, 10.151, 11.529)
        ..lineTo(3.031, 8.41)
        ..cubicTo(2.151, 8.01, 1.851, 7.83, 1.75, 7.59)
        ..cubicTo(1.61, 7.33, 1.61, 7.01, 1.75, 6.77)
        ..cubicTo(1.851, 6.51, 2.171, 6.349, 3.071, 5.93)
        ..cubicTo(3.17, 5.89, 3.251, 5.849, 3.331, 5.81)
        ..lineTo(10.151, 2.81)
        ..cubicTo(10.79, 2.51, 11.25, 2.35, 11.51, 2.29)
        ..cubicTo(11.69, 2.27, 11.85, 2.25, 12.01, 2.25)
        ..close(),
    SettingsSymbol.feedback =>
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(22, 12.0098)
        ..quadraticBezierTo(22, 9.287, 20.6582, 6.9951)
        ..quadraticBezierTo(19.3164, 4.7032, 17.0245, 3.3516)
        ..quadraticBezierTo(14.7326, 2, 12.0098, 2)
        ..quadraticBezierTo(9.287, 2, 6.9951, 3.3516)
        ..quadraticBezierTo(4.7032, 4.7032, 3.3516, 6.9951)
        ..quadraticBezierTo(2, 9.287, 2, 12.0098)
        ..quadraticBezierTo(2, 14.7326, 3.3516, 17.0245)
        ..quadraticBezierTo(4.7032, 19.3164, 6.9951, 20.6582)
        ..quadraticBezierTo(9.287, 22, 12.0098, 22)
        ..quadraticBezierTo(14.7326, 22, 17.0245, 20.6582)
        ..quadraticBezierTo(19.3164, 19.3164, 20.6582, 17.0245)
        ..quadraticBezierTo(22, 14.7326, 22, 12.0098)
        ..close()
        ..moveTo(11.951, 17.4946)
        ..quadraticBezierTo(12.382, 17.4946, 12.6954, 17.1812)
        ..quadraticBezierTo(13.0088, 16.8678, 13.0088, 16.4172)
        ..quadraticBezierTo(13.0088, 15.9667, 12.6954, 15.6533)
        ..quadraticBezierTo(12.382, 15.3399, 11.951, 15.3399)
        ..quadraticBezierTo(11.5005, 15.3399, 11.1871, 15.6533)
        ..quadraticBezierTo(10.8737, 15.9667, 10.8737, 16.4172)
        ..quadraticBezierTo(10.8737, 16.8678, 11.1871, 17.1812)
        ..quadraticBezierTo(11.5005, 17.4946, 11.951, 17.4946)
        ..close()
        ..moveTo(12.7933, 13.9099)
        ..quadraticBezierTo(12.95, 13.3614, 13.2047, 12.9403)
        ..quadraticBezierTo(13.4594, 12.5191, 13.7924, 12.2253)
        ..lineTo(14.3604, 11.716)
        ..quadraticBezierTo(15.3595, 10.7757, 15.3595, 9.4437)
        ..quadraticBezierTo(15.3595, 8.4643, 14.8697, 7.7395)
        ..quadraticBezierTo(14.38, 7.0147, 13.6259, 6.6327)
        ..quadraticBezierTo(12.8717, 6.2507, 12.0881, 6.2507)
        ..quadraticBezierTo(11.1479, 6.2507, 10.3741, 6.6915)
        ..quadraticBezierTo(9.6004, 7.1322, 9.1694, 7.8276)
        ..quadraticBezierTo(8.7385, 8.523, 8.7385, 9.287)
        ..quadraticBezierTo(8.7385, 9.5416, 8.8364, 9.6592)
        ..quadraticBezierTo(8.9344, 9.7767, 9.1499, 9.7767)
        ..lineTo(9.9138, 9.7767)
        ..quadraticBezierTo(10.1881, 9.7767, 10.3056, 9.6298)
        ..quadraticBezierTo(10.4231, 9.4829, 10.4623, 9.2086)
        ..quadraticBezierTo(10.5406, 8.5622, 11.0206, 8.239)
        ..quadraticBezierTo(11.5005, 7.9158, 12.049, 7.9158)
        ..quadraticBezierTo(12.6366, 7.9158, 13.1557, 8.3075)
        ..quadraticBezierTo(13.6748, 8.6993, 13.6748, 9.4045)
        ..quadraticBezierTo(13.6748, 9.9922, 13.2635, 10.3839)
        ..lineTo(12.4603, 11.1871)
        ..quadraticBezierTo(11.4025, 12.2449, 11.1087, 13.8315)
        ..quadraticBezierTo(11.0695, 14.0274, 11.1871, 14.1645)
        ..quadraticBezierTo(11.3046, 14.3017, 11.5201, 14.3017)
        ..lineTo(12.2253, 14.3017)
        ..quadraticBezierTo(12.4603, 14.3017, 12.5975, 14.2135)
        ..quadraticBezierTo(12.7346, 14.1254, 12.7933, 13.9099)
        ..close(),
    SettingsSymbol.update =>
      Path()
        ..moveTo(12.01, 1.81)
        ..cubicTo(13.87, 1.81, 15.57, 2.27, 17.13, 3.189)
        ..cubicTo(18.69, 4.109, 19.93, 5.35, 20.85, 6.91)
        ..cubicTo(21.75, 8.47, 22.21, 10.17, 22.21, 12.029)
        ..cubicTo(22.21, 13.889, 21.75, 15.589, 20.85, 17.149)
        ..cubicTo(19.93, 18.709, 18.69, 19.95, 17.13, 20.87)
        ..cubicTo(15.57, 21.77, 13.87, 22.229, 12.01, 22.229)
        ..cubicTo(10.15, 22.229, 8.45, 21.77, 6.89, 20.87)
        ..cubicTo(5.33, 19.95, 4.09, 18.709, 3.17, 17.149)
        ..cubicTo(2.25, 15.59, 1.79, 13.889, 1.79, 12.029)
        ..cubicTo(1.79, 10.17, 2.25, 8.47, 3.17, 6.91)
        ..cubicTo(4.09, 5.35, 5.33, 4.109, 6.89, 3.189)
        ..cubicTo(8.45, 2.269, 10.15, 1.81, 12.01, 1.81)
        ..close()
        ..moveTo(11.988, 6.021)
        ..cubicTo(11.719, 6.021, 11.471, 6.133, 11.269, 6.335)
        ..lineTo(6.853, 10.775)
        ..cubicTo(6.606, 11.022, 6.649, 11.18, 6.649, 11.202)
        ..cubicTo(6.65, 11.337, 6.718, 11.47, 6.853, 11.604)
        ..lineTo(7.3, 12.099)
        ..cubicTo(7.434, 12.256, 7.571, 12.323, 7.728, 12.323)
        ..cubicTo(7.754, 12.324, 7.954, 12.364, 8.22, 12.099)
        ..lineTo(11.046, 9.272)
        ..lineTo(11.046, 17.347)
        ..cubicTo(11.046, 17.773, 11.293, 18.02, 11.674, 18.02)
        ..lineTo(12.301, 18.02)
        ..cubicTo(12.749, 18.02, 12.974, 17.773, 12.975, 17.347)
        ..lineTo(12.975, 9.272)
        ..lineTo(15.8, 12.099)
        ..cubicTo(16.044, 12.343, 16.244, 12.324, 16.271, 12.323)
        ..cubicTo(16.405, 12.323, 16.54, 12.255, 16.675, 12.121)
        ..lineTo(17.169, 11.628)
        ..cubicTo(17.303, 11.493, 17.37, 11.358, 17.37, 11.224)
        ..cubicTo(17.37, 11.199, 17.369, 10.976, 17.169, 10.775)
        ..lineTo(12.795, 6.38)
        ..cubicTo(12.35, 5.935, 12.015, 6.02, 11.988, 6.021)
        ..close(),
    SettingsSymbol.about =>
      Path()
        ..moveTo(12.01, 1.79)
        ..cubicTo(13.87, 1.79, 15.57, 2.25, 17.13, 3.17)
        ..cubicTo(18.69, 4.09, 19.93, 5.33, 20.85, 6.89)
        ..cubicTo(21.75, 8.45, 22.21, 10.15, 22.21, 12.01)
        ..cubicTo(22.21, 13.87, 21.75, 15.57, 20.85, 17.13)
        ..cubicTo(19.93, 18.69, 18.69, 19.93, 17.13, 20.85)
        ..cubicTo(15.57, 21.75, 13.87, 22.21, 12.01, 22.21)
        ..cubicTo(10.15, 22.21, 8.45, 21.75, 6.89, 20.85)
        ..cubicTo(5.33, 19.93, 4.09, 18.69, 3.17, 17.13)
        ..cubicTo(2.25, 15.57, 1.79, 13.87, 1.79, 12.01)
        ..cubicTo(1.79, 10.15, 2.25, 8.45, 3.17, 6.89)
        ..cubicTo(4.09, 5.33, 5.33, 4.09, 6.89, 3.17)
        ..cubicTo(8.45, 2.25, 10.15, 1.79, 12.01, 1.79)
        ..close()
        ..moveTo(11.69, 9.199)
        ..cubicTo(11.328, 9.199, 11.093, 9.472, 11.093, 9.812)
        ..lineTo(11.093, 17.951)
        ..cubicTo(11.093, 18.336, 11.348, 18.563, 11.711, 18.563)
        ..lineTo(12.31, 18.563)
        ..cubicTo(12.673, 18.563, 12.907, 18.336, 12.907, 17.951)
        ..lineTo(12.907, 9.812)
        ..cubicTo(12.907, 9.449, 12.715, 9.199, 12.288, 9.199)
        ..lineTo(11.69, 9.199)
        ..close()
        ..moveTo(12.011, 5.437)
        ..cubicTo(11.349, 5.437, 10.836, 6.004, 10.836, 6.661)
        ..cubicTo(10.836, 7.318, 11.392, 7.907, 12.011, 7.907)
        ..cubicTo(12.63, 7.907, 13.164, 7.364, 13.164, 6.661)
        ..cubicTo(13.164, 5.958, 12.673, 5.437, 12.011, 5.437)
        ..close(),
    _ => throw StateError('Use NexioIcon for this symbol'),
  };
}
