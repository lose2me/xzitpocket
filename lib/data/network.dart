import 'dart:async';
import 'dart:convert';
import 'dart:io';

class NetworkStatus extends HttpException {
  NetworkStatus(this.code) : super('服务返回 $code');
  final int code;
}

/// Bounded streaming reads. Credentials stay on the explicitly selected HTTPS
/// origin; redirects are surfaced instead of replaying an authenticated PUT.
class Network {
  const Network();
  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 8 * 1024 * 1024,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    if (url.scheme != 'https' || url.host.isEmpty || url.userInfo.isNotEmpty) {
      throw const FormatException('请使用 HTTPS 地址');
    }
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.openUrl(method, url).timeout(timeout);
      request.followRedirects = false;
      headers.forEach(request.headers.set);
      if (body != null) request.add(utf8.encode(body));
      final response = await request.close().timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw NetworkStatus(response.statusCode);
      }
      final data = <int>[];
      if (response.contentLength > limit) throw const FormatException('文件过大');
      await for (final chunk in response.timeout(timeout)) {
        if (chunk.length + data.length > limit) {
          throw const FormatException('文件过大');
        }
        data.addAll(chunk);
      }
      return utf8.decode(data);
    } finally {
      client.close(force: true);
    }
  }
}
