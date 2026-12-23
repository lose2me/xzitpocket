import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:qr/qr.dart';

import '../data/translations.dart';
import '../data/share.dart';
import '../domain/schedule.dart';
import 'kit.dart';

Future<void> shareSchedule(
  BuildContext context,
  Schedule schedule, {
  ShareCodes service = const ShareCodes(),
}) async {
  if (schedule.courseCount == 0) throw const FormatException('当前课表没有课程');
  final details = context.fmt(
    '将「%s」的课程、教师、地点、备注、作息与调休日上传到 nexioschedule.icu。持有口令的人可以在有效期内导入这张课表。',
    [schedule.name],
  );
  if (!await confirm(
        context,
        '口令分享导出',
        '$details\n\n${context.tr('生成后将复制口令并打开系统分享面板。')}',
        ok: '生成口令',
      ) ||
      !context.mounted) {
    return;
  }
  final device = context.read.device;
  final locale = Strings.of(context);
  final name = schedule.name;
  final result = await service.create(schedule);
  if (!context.mounted) return;
  final image = await shareCard(result.code, result.minutes, language: locale);
  if (!context.mounted) return;
  final caption = context.fmt(
    '我分享了课表「%s」\n口令：%s\n打开 Nexio课程表，用口令导入即可（%s 分钟内有效）',
    [name, result.code, result.minutes],
  );
  await Clipboard.setData(ClipboardData(text: result.code));
  await device.share(caption, image);
  if (context.mounted) {
    context.toast(
      context.fmt('口令已复制：「%s」%s 分钟内有效', [result.code, result.minutes]),
    );
  }
}

/// Android's 1417px share layout, with a localized expiry and a QR for the
/// actual code. It contains neither course data nor a link to another app.
Future<Uint8List> shareCard(
  String code,
  int minutes, {
  int language = 0,
}) async {
  final messages = Translations.language(language);
  const size = 1417;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(const Color(0xfffff5e7), BlendMode.src);
  const white = Color(0xffffffff);
  const ink = Color(0xff1c1c1e);
  void text(
    String value,
    double x,
    double centerY,
    double font,
    double width, {
    Color color = ink,
    ui.Shader? shader,
    bool center = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontSize: font,
          fontWeight: FontWeight.bold,
          foreground: Paint()
            ..color = color
            ..shader = shader,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final scale = math.min(1.0, width / painter.width);
    canvas.save();
    canvas.translate(
      center ? x - painter.width * scale / 2 : x,
      centerY - painter.height * scale / 2,
    );
    canvas.scale(scale);
    painter.paint(canvas, Offset.zero);
    canvas.restore();
    painter.dispose();
  }

  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromAsset('assets/images/about_app_icon.webp'),
    getTargetSize: (_, _) => ui.TargetImageSize(width: 150, height: 150),
  );
  final frame = await codec.getNextFrame();
  codec.dispose();
  canvas.save();
  canvas.clipRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(90, 70, 150, 150),
      const Radius.circular(34),
    ),
  );
  canvas.drawImage(frame.image, const Offset(90, 70), Paint());
  canvas.restore();
  frame.image.dispose();

  text(
    messages.tr('Nexio课程表'),
    280,
    147,
    80,
    1020,
    shader: ui.Gradient.linear(
      Offset.zero,
      const Offset(520, 0),
      const [Color(0xffff71a5), Color(0xffdc44fa), Color(0xff367bff)],
      const [0, .55, 1],
    ),
  );
  text(messages.tr('分享口令为'), 120, 520, 70, 1176);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTRB(121, 605, 1296, 779),
      const Radius.circular(43),
    ),
    Paint()..color = white,
  );
  text(code, 708.5, 688, 91, 1110, center: true);
  text(
    messages.fmt('（口令%d分钟内有效哦）', [minutes]),
    112,
    842,
    50,
    1180,
    color: const Color(0xff777777),
  );
  text(messages.tr('把每一天的课程'), 120, 1209, 67, 665);
  text(
    messages.tr('安排得井井有条'),
    120,
    1296,
    67,
    664,
    color: const Color(0xff008cff),
  );

  final qr = QrImage(
    QrCode(
      payload: QrPayload.fromString(code),
      errorCorrectLevel: QrErrorCorrectLevel.medium,
    ),
  );
  final cell = 458 ~/ (qr.moduleCount + 8);
  final side = cell * qr.moduleCount;
  final x = (1068 - side / 2).roundToDouble(),
      y = (1122 - side / 2).roundToDouble();
  canvas.drawRect(
    Rect.fromLTWH(x, y, side.toDouble(), side.toDouble()).inflate(4.0 * cell),
    Paint()..color = white,
  );
  final dots = Paint()
    ..color = const Color(0xff182a52)
    ..isAntiAlias = false;
  for (int row = 0; row < qr.moduleCount; row++) {
    for (int col = 0; col < qr.moduleCount; col++) {
      if (qr.isDark(row, col)) {
        canvas.drawRect(
          Rect.fromLTWH(
            x + col * cell,
            y + row * cell,
            cell.toDouble(),
            cell.toDouble(),
          ),
          dots,
        );
      }
    }
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (data == null) throw const FormatException('导出失败');
  return Uint8List.sublistView(data);
}
