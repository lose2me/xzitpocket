import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/network.dart';
import 'package:xzitpocket/domain/values.dart';

class TestCloud extends Network {
  final requests = <Json>[];
  final sent = <Map<String, String>>[];
  Iterable<Json> get calls => requests
      .where((r) => r['method'] == 'tools/call')
      .map((r) => object(r['params']));
  int revision = 0, commits = 0;
  int? pending;
  bool mismatch = false, structured = false;
  String version = '2025-06-18';
  String? response;
  int? code;
  Json overrides = {};

  @override
  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 0,
    Duration timeout = Duration.zero,
  }) async {
    expect(method, 'POST');
    expect(url.toString(), 'https://cloud.example/mcp');
    expect(limit, 1024 * 1024);
    sent.add(headers);
    final request = object(jsonDecode(body!));
    requests.add(request);
    if (code != null) {
      throw NetworkStatus(code!, location: 'https://other.example/mcp');
    }
    if (response != null) return response!;
    final params = object(request['params']);
    Json status() => {'hasSchedule': revision > 0, 'revision': revision};
    final Json result;
    switch (request['method']) {
      case 'initialize':
        result = {'protocolVersion': version};
      case 'notifications/initialized':
        expect(request.containsKey('id'), isFalse);
        return '';
      case 'tools/list':
        result = {
          'tools': [
            {'name': 'get_sync_status'},
          ],
        };
      case 'tools/call':
        final args = object(params['arguments']);
        final Json value;
        var error = false;
        if (params['name'] == 'get_sync_status') {
          value = status();
        } else if (args['confirm'] == true) {
          if (revision != pending) {
            error = true;
            value = {'detail': 'private server text'};
          } else {
            commits++;
            revision++;
            value = {'ok': true, ...status()};
          }
        } else {
          expect(args['expected_revision'], revision);
          pending = revision;
          value = {
            'requiresConfirmation': true,
            'pendingId': 'pending-preview',
            'baseRevision': revision,
            ...overrides,
          };
        }
        result = {
          'isError': error,
          if (structured)
            'structuredContent': value
          else
            'content': [
              {'type': 'text', 'text': jsonEncode(value)},
            ],
        };
      default:
        fail('Unexpected request');
    }
    return jsonEncode({
      'jsonrpc': '2.0',
      'id': mismatch ? -1 : request['id'],
      'result': result,
    });
  }
}
