import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class NetworkStatus extends HttpException {
  NetworkStatus(this.code, {this.location, this.digestOnly = false})
    : super('服务返回 $code');
  final int code;
  final String? location;
  final bool digestOnly;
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
  }) => _withClient(url, timeout, (client) async {
    final request = await client.openUrl(method, url);
    request.followRedirects = false;
    headers.forEach(request.headers.set);
    if (body != null) request.add(utf8.encode(body));
    final response = await request.close();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final challenge =
          response.headers[HttpHeaders.wwwAuthenticateHeader]
              ?.join(',')
              .toLowerCase() ??
          '';
      throw NetworkStatus(
        response.statusCode,
        location: response.isRedirect
            ? response.headers[HttpHeaders.locationHeader]?.firstOrNull
            : null,
        digestOnly:
            challenge.contains('digest') && !challenge.contains('basic'),
      );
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
  });

  /// Stream to a private temporary file with backpressure. Each redirect is
  /// checked before opening the connection, without forwarding any headers.
  Future<void> download(
    Uri url,
    File partial, {
    required bool Function(Uri) allowed,
    required int bytes,
    required void Function(int received) progress,
  }) => _withClient(url, const Duration(minutes: 10), (client) async {
    client.autoUncompress = false;
    for (var hop = 0; hop < 6; hop++) {
      _requireHttps(url);
      if (!allowed(url)) throw const FormatException('下载地址无效');
      final req = await client.getUrl(url);
      req.followRedirects = false;
      final res = await req.close();
      if (res.isRedirect) {
        final location = res.headers.value(HttpHeaders.locationHeader);
        if (location == null) break;
        url = url.resolve(location);
        await res.drain<void>();
        continue;
      }
      if (res.statusCode != HttpStatus.ok) throw NetworkStatus(res.statusCode);
      if (res.contentLength >= 0 && res.contentLength != bytes) {
        throw const FormatException('安装包大小不匹配');
      }
      final sink = partial.openWrite();
      var received = 0;
      try {
        await sink.addStream(
          res.timeout(const Duration(seconds: 30)).map((chunk) {
            received += chunk.length;
            if (received > bytes) throw const FormatException('安装包大小不匹配');
            progress(received);
            return chunk;
          }),
        );
      } finally {
        await sink.close();
      }
      if (received != bytes) throw const FormatException('安装包大小不匹配');
      return;
    }
    throw const FormatException('下载地址无效');
  });

  static void _requireHttps(Uri url) {
    if (url.scheme != 'https' || url.host.isEmpty || url.userInfo.isNotEmpty) {
      throw const FormatException('请使用 HTTPS 地址');
    }
  }

  Future<T> _withClient<T>(
    Uri url,
    Duration timeout,
    Future<T> Function(HttpClient) run,
  ) async {
    _requireHttps(url);
    if (scope?._closed == true) throw const HttpException('请求已取消');
    final client = HttpClient()
      ..connectionTimeout = timeout < const Duration(seconds: 20)
          ? timeout
          : const Duration(seconds: 20);
    scope?._clients.add(client);
    try {
      return await run(client).timeout(timeout);
    } finally {
      scope?._clients.remove(client);
      client.close(force: true);
    }
  }
}
