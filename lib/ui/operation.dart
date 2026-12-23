import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'kit.dart';

/// Avoid exposing request URLs, passwords, and imported text in error banners.
String messageFor(Object error) => switch (error) {
  FormatException(:final message, :final source) =>
    source == null ? message : '文件内容不符合格式，请检查后重试',
  HttpException(:final message) => message,
  SocketException() || TimeoutException() => '无法连接，请检查网络和服务地址',
  HandshakeException() => '无法验证服务证书',
  PlatformException(:final code, :final message) when code == 'WATCH' =>
    message ?? '蓝牙不可用',
  PlatformException(:final code) when code == 'BUSY' => '请先完成上一次操作',
  FileSystemException() || PlatformException() => '无法读写文件，请检查权限和可用空间',
  _ => '操作失败，请检查数据后重试',
};

mixin Operation<T extends StatefulWidget> on State<T> {
  bool busy = false;
  Future<void> perform(Future<void> Function() run) async {
    if (!mounted || busy) return;
    setState(() => busy = true);
    try {
      await run();
    } on Exception catch (e) {
      if (mounted) context.toast(messageFor(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

class Note extends StatelessWidget {
  const Note(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
    child: Text(
      context.tr(text),
      style: TextStyle(color: context.secondary, height: 1.55, fontSize: 14),
    ),
  );
}
