import 'package:dio/dio.dart';

import '../constants/network_config.dart';
import 'talker.dart';

/// Debug-only CAS and JW tracing. Never stringify a whole URL, header, body
/// or exception: even a path segment can contain a ticket or session ID.
class AuthDebugInterceptor extends Interceptor {
  static int _nextId = 0;
  static final _casHost = Uri.parse(casBaseUrl).host;
  final _requests = Expando<({int id, Stopwatch timer})>();

  static String _endpoint(Uri uri) {
    if (uri.host != _casHost && uri.host != jwHost) return '<其他站点>';
    final path = uri.path.split(';').first;
    final safePath = switch (path) {
      '/cas' ||
      '/cas/' ||
      '/cas/login' ||
      '/cas/v2/getPubKey' ||
      '/cas/v1/tickets' ||
      '/sso/zfiotlogin' ||
      '/jwglxt/ticketlogin' => path,
      _ when path.startsWith('/cas/v1/tickets/') => '/cas/v1/tickets/<TGT>',
      _ when RegExp(r'^/jwglxt/[a-zA-Z_]+/[a-zA-Z_]+\.html$').hasMatch(path) =>
        path,
      _ => '/…',
    };
    return '${uri.scheme}://${uri.host}$safePath';
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final uri = options.uri;
    if (uri.host == _casHost || uri.host == jwHost) {
      final id = ++_nextId;
      _requests[options] = (id: id, timer: Stopwatch()..start());
      final cookies = options.headers['cookie']?.toString() ?? '';
      talker.debug(
        '[AUTH #$id] → ${options.method} ${_endpoint(uri)} '
        'JSESSIONID=${cookies.contains('JSESSIONID=')} '
        'route=${cookies.contains('route=')} follow=${options.followRedirects}',
      );
    }
    handler.next(options);
  }

  void _finish(
    RequestOptions request,
    Response? response, [
    DioException? error,
  ]) {
    final trace = _requests[request];
    if (trace == null) return;
    trace.timer.stop();
    final headers = response?.headers;
    final location = headers?['location']?.firstOrNull;
    final redirect = location == null ? null : Uri.tryParse(location);
    final mime = headers?['content-type']?.firstOrNull?.split(';').first;
    final body = response?.data;
    final detail = body is String
        ? ' chars=${body.length} html=${body.trimLeft().startsWith('<')}'
        : '';
    final message =
        '[AUTH #${trace.id}] ← ${response?.statusCode ?? '-'} '
        '${trace.timer.elapsedMilliseconds}ms ${_endpoint(request.uri)} '
        'Content-Type=${mime ?? '-'} data=${body.runtimeType}$detail '
        'Set-Cookie=${headers?['set-cookie']?.length ?? 0}'
        '${redirect == null ? '' : ' Location=${_endpoint(request.uri.resolveUri(redirect))}'}';
    if (error == null) {
      talker.debug(message);
    } else {
      talker.warning(
        '$message ${error.type}',
        error.error.runtimeType,
        error.stackTrace,
      );
    }
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    _finish(response.requestOptions, response);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _finish(err.requestOptions, err.response, err);
    handler.next(err);
  }
}
