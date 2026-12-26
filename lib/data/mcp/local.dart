import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../../domain/values.dart';
import 'session.dart';

/// A loopback-only Streamable HTTP listener. Each start has its own undo history.
class LocalMcp {
  LocalMcp._(this._server, this.session, this.token);
  static const defaultPort = 26611;
  static const address = 'http://127.0.0.1:$defaultPort/mcp';
  final HttpServer _server;
  final McpSession session;
  final String token;
  Uri get endpoint => Uri.parse('http://127.0.0.1:${_server.port}/mcp');
  bool _active = true;

  static Future<LocalMcp> start(
    McpSession session, {
    int port = defaultPort,
    String? token,
  }) async {
    final secret = token ?? newId();
    if (!RegExp(r'^[\x21-\x7e]{1,256}$').hasMatch(secret)) {
      throw const FormatException('Token 格式不正确');
    }
    final server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      port,
      shared: false,
    );
    server.idleTimeout = const Duration(seconds: 12);
    final instance = LocalMcp._(server, session, secret);
    server.listen(instance._receive, onError: (Object _) => instance.stop());
    return instance;
  }

  Future<void> stop() async {
    if (!_active) return;
    _active = false;
    session.close();
    await _server.close(force: true);
  }

  Future<void> _receive(HttpRequest request) async {
    final out = request.response;
    out.headers.set('Cache-Control', 'no-store');
    try {
      await _respond(request);
    } on TimeoutException {
      out.statusCode = 408;
    } on FormatException {
      out.statusCode = 400;
    } on Exception {
      if (_active) out.statusCode = 500;
    } finally {
      try {
        await out.close();
      } on Exception {
        // Client disconnected before receiving the response.
      }
    }
  }

  Future<void> _respond(HttpRequest request) async {
    final out = request.response;
    final headers = request.headers;
    if (!_active ||
        request.connectionInfo?.remoteAddress.isLoopback != true ||
        headers.host != '127.0.0.1' ||
        headers.port != _server.port ||
        headers['origin'] != null) {
      out.statusCode = 403;
      return;
    }
    if (request.uri.path != '/mcp' || request.uri.hasQuery) {
      out.statusCode = 404;
      return;
    }
    final auth = headers[HttpHeaders.authorizationHeader]?.singleOrNull;
    if (auth != 'Bearer $token' && auth != token) {
      out.headers.set('WWW-Authenticate', 'Bearer');
      out.statusCode = 401;
      return;
    }
    if (request.method != 'POST') {
      out.headers.set('Allow', 'POST');
      out.statusCode = 405;
      return;
    }
    final version = headers['mcp-protocol-version'];
    if (version != null &&
        !McpSession.versions.contains(version.singleOrNull)) {
      out.statusCode = 400;
      return;
    }
    if (headers.contentType?.mimeType != 'application/json') {
      out.statusCode = 415;
      return;
    }
    const limit = 65536;
    final bytes = <int>[];
    if (request.contentLength > limit) {
      out.statusCode = 413;
      return;
    }
    await for (final chunk in request.timeout(const Duration(seconds: 6))) {
      if (bytes.length + chunk.length > limit) {
        out.statusCode = 413;
        return;
      }
      bytes.addAll(chunk);
    }
    final parsed = jsonDecode(utf8.decode(bytes));
    if (parsed is! Json) {
      out.statusCode = 400;
      return;
    }
    final reply = await session.rpc(parsed);
    if (reply == null) {
      out.statusCode = 202;
      return;
    }
    out.headers.contentType = ContentType.json;
    out.write(jsonEncode(reply));
  }
}
