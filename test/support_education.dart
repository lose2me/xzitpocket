import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/education/repository.dart';
import 'package:xzitpocket/data/education/resources.dart';
import 'support_service.dart';

class EducationDouble extends ServiceDouble {
  final urls = <Uri>[];
  late final session = open();
  late final files = Directory.systemTemp.createTempSync('edu_');
  DateTime now = DateTime.utc(2026, 12, 26);
  late final resources = EducationResources(prefs, files, session);
  SchoolRepository repo() =>
      SchoolRepository(resources, () => now, () => saves++);
  FutureOr<Uint8List> Function(Uri) serve = (_) =>
      throw const SocketException('offline');

  @override
  Future<Uint8List> bytes(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 0,
    Duration timeout = Duration.zero,
  }) async {
    expectSync(url.scheme, 'https');
    expectSync(method, 'GET');
    expectSync(headers, isEmpty);
    expectSync(body, isNull);
    expectSync(limit, inInclusiveRange(1, 8 * 1024 * 1024));
    urls.add(url);
    return serve(url);
  }

  void dispose() {
    session.close();
    files.deleteSync(recursive: true);
  }
}
