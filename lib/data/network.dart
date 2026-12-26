import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class NetworkStatus extends HttpException {
  NetworkStatus(this.code) : super('服务返回 $code');
  final int code;
}

/// Requests in a session stop together when consent is withdrawn or a user
/// cancels a download. An old session cannot be reused after reauthorization.
class NetworkScope {
  final _clients = <HttpClient>{};
  bool _closed = false;

  void close() {
    _closed = true;
    for (final client in _clients) {
      client.close(force: true);
    }
    _clients.clear();
  }
}

/// Keep credentials on their selected HTTPS origin. Downloads that support
/// redirects validate each target separately and use no authentication.
class Network {
  const Network({this.scope});
  final NetworkScope? scope;

  Future<String> request(
    Uri url, {
    String method = 'GET',
    String? body,
    Map<String, String> headers = const {},
    int limit = 8 * 1024 * 1024,
    Duration timeout = const Duration(seconds: 20),
  }) async => utf8.decode(
    await bytes(
      url,
      method: method,
      body: body,
      headers: headers,
      limit: limit,
      timeout: timeout,
    ),
  );

  Future<Uint8List> bytes(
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
    if (scope?._closed == true) throw const HttpException('请求已取消');
    final client = HttpClient()..connectionTimeout = timeout;
    scope?._clients.add(client);
    Future<Uint8List> read() async {
      final request = await client.openUrl(method, url);
      request.followRedirects = false;
      headers.forEach(request.headers.set);
      if (body != null) request.add(utf8.encode(body));
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw NetworkStatus(response.statusCode);
      }
      if (response.contentLength > limit) throw const FormatException('文件过大');
      final data = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (chunk.length + data.length > limit) {
          throw const FormatException('文件过大');
        }
        data.add(chunk);
      }
      return data.takeBytes();
    }

    try {
      return await read().timeout(timeout);
    } finally {
      scope?._clients.remove(client);
      client.close(force: true);
    }
  }
}
