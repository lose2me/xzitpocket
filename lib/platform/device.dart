import 'dart:convert';
import 'dart:io';

import 'package:characters/characters.dart';
import 'package:flutter/services.dart';

enum Haptic { tap, confirm, longPress, selection, keyboard }

/// The platform boundary carries serialized data and system actions only.
/// Scheduling, recovery and validation stay in shared Dart code.
class Device {
  const Device();
  static const _channel = MethodChannel('live.xuda.xzitpocket/device');
  static bool get android => Platform.isAndroid;
  static bool get ios => Platform.isIOS;
  static bool get harmony => Platform.operatingSystem == 'ohos';

  Future<T?> call<T>(String method, [Object? args]) =>
      _channel.invokeMethod<T>(method, args);

  Future<void> haptic(Haptic effect) => switch (effect) {
    Haptic.tap => HapticFeedback.lightImpact(),
    Haptic.keyboard => HapticFeedback.mediumImpact(),
    Haptic.longPress =>
      android ? HapticFeedback.vibrate() : HapticFeedback.mediumImpact(),
    Haptic.confirm when android => call<void>('confirmHaptic'),
    Haptic.confirm || Haptic.selection => HapticFeedback.selectionClick(),
  };

  Future<void> toast(String message, {bool longDuration = false}) =>
      call<void>('toast', {'message': message, 'longDuration': longDuration});

  Future<List<int>> chineseRanks(List<String> words) async =>
      (await call<List>('chineseRanks', words))!.cast<int>();

  Future<List<int>?> windowCorners() => call<List<int>>('windowCorners');

  Future<String?> load({bool previous = false}) =>
      call<String>('load', previous);
  Future<void> save(String contents) => call<void>('save', contents);
  Future<bool> openLink(Uri link) async {
    if (link.scheme != 'https' ||
        link.host.isEmpty ||
        link.userInfo.isNotEmpty) {
      return false;
    }
    try {
      return await call<bool>('openLink', link.toString()) ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<String?> pickText() => call<String>('readText');
  Future<String?> takeScheduleDocument() =>
      call<String>('takeScheduleDocument');
  Future<bool> exportText(String file, String text) =>
      exportFile(file, utf8.encode(text));
  Future<bool> exportFile(String file, Uint8List bytes) async {
    final name = exportName(file);
    return await call<bool>('exportFile', {'name': name, 'bytes': bytes}) ??
        false;
  }

  Future<Uint8List?> pickImage({bool fromFiles = false}) =>
      call<Uint8List>('pickImage', fromFiles);
  Future<Directory> files() async {
    final path = await call<String>('files');
    if (path == null || path.isEmpty) {
      throw const FileSystemException('应用目录不可用');
    }
    return Directory(path);
  }

  Future<void> shareLog(Uint8List bytes) => call<void>('shareLog', bytes);

  Future<void> share(String text, Uint8List png) =>
      call<void>('share', {'text': text, 'image': png});

  Future<void> sendBand(
    String id,
    Uint8List data,
    void Function(int sent, int total) onProgress,
  ) async {
    const events = MethodChannel('live.xuda.xzitpocket/band');
    events.setMethodCallHandler((event) async {
      final [int sent, int total] = event.arguments as List;
      onProgress(sent, total);
    });
    try {
      final accepted = await call<bool>('watchSend', {
        'band': true,
        'id': id,
        'data': data,
      });
      if (accepted != true) throw const FormatException('发送已取消');
    } finally {
      events.setMethodCallHandler(null);
    }
  }

  Future<void> refresh(String payload) => call<void>('refresh', payload);
  Future<bool> calendarPermission() async {
    try {
      return await call<bool>('calendarPermission') ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> syncAgenda(String raw) async {
    final count = await call<int>('calendarSync', raw);
    if (count == null || count < 0) throw const FormatException('系统日历没有确认写入日程');
  }

  Future<int> syncCalendar(String raw) async {
    try {
      final count = await call<int>('calendarSync', raw);
      if (count != null && count > 0) return count;
    } on PlatformException {
      throw const FormatException('无法更新系统日历，请检查日历权限和可用空间');
    }
    throw const FormatException('系统日历没有确认写入课程');
  }

  Future<bool> notifications() async =>
      await call<bool>('notifications') ?? false;
  void onEvent(Future<dynamic> Function(MethodCall)? handler) =>
      _channel.setMethodCallHandler(handler);
}

/// Document providers receive one visible file name, never a path. Count
/// UTF-8 bytes because the same timetable can be exported on all three hosts.
String exportName(String file) {
  final safe = file
      .replaceAll(
        RegExp(r'[/\\:*?"<>|\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]'),
        '_',
      )
      .trim();
  final extension = RegExp(r'\.[A-Za-z0-9]{1,12}$').firstMatch(safe)?[0] ?? '';
  final stem = safe
      .substring(0, safe.length - extension.length)
      .replaceFirst(RegExp(r'^[.\s]+'), '');
  final out = StringBuffer();
  var remaining = 255 - extension.length;
  for (final char in stem.characters) {
    remaining -= utf8.encode(char).length;
    if (remaining < 0) break;
    out.write(char);
  }
  final name = out.toString().replaceFirst(RegExp(r'[.\s]+$'), '');
  return '${name.isEmpty ? 'Nexio' : name}$extension';
}
