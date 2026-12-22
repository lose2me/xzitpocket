import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/services/cas_service.dart';
import 'package:xzitpocket/services/dio_factory.dart';

ResponseBody _reply(
  String body, {
  int status = 200,
  String? location,
  String? mime,
}) => ResponseBody.fromString(
  body,
  status,
  headers: {
    if (location != null) 'location': [location],
    if (mime != null) 'content-type': [mime],
  },
);

Matcher _authError(Object message) =>
    throwsA(isA<AuthException>().having((e) => e.message, 'message', message));

/// Minimal CAS + JW server double. Only the HTTP transport is replaced.
class _Harness {
  final tgtStatuses = <int>[];
  final requestedHosts = <String>[];
  int tgtCalls = 0;
  int htmlLoginPosts = 0;
  String? htmlErrorText;

  late final cas = CasService(createDio: _createDio);

  Dio _createDio(CookieJar jar) =>
      DioFactory.createNaked(cookieJar: jar)
        ..httpClientAdapter = _Adapter(this);

  ResponseBody respond(RequestOptions request) {
    final uri = request.uri;
    requestedHosts.add(uri.host);
    switch (uri.path) {
      case '/cas/v1/tickets':
        tgtCalls++;
        final status = tgtStatuses.isEmpty ? 201 : tgtStatuses.removeAt(0);
        if (status == 201) {
          return _reply(
            '',
            status: 201,
            location: 'http://ca.xzit.edu.cn/cas/v1/tickets/TGT-$tgtCalls',
          );
        }
        if (status == 401) {
          return _reply(
            '{ "authentication_exceptions" : [ "FailedLoginException" ] }',
            status: 401,
            mime: 'application/json',
          );
        }
        return _reply('', status: status);
      case '/cas/login':
        if (request.method == 'GET') {
          return _reply('<input name="execution" value="exec-test">');
        }
        htmlLoginPosts++;
        if (htmlErrorText != null) {
          return _reply('<p id="errormsg">$htmlErrorText</p>');
        }
        // The live CAS lands on the myu portal after a service-less HTML
        // login. That host is outside the JW redirect allow-list.
        return _reply('', status: 302, location: 'http://myu.xzit.edu.cn/');
      case '/cas/v2/getPubKey':
        return _reply(
          '{"modulus":"ffffffffffffffff","exponent":"10001"}',
          mime: 'application/json',
        );
      case '/sso/zfiotlogin':
        if (uri.queryParameters.containsKey('ticket')) {
          return _reply('', status: 302, location: '/jwglxt/ticketlogin');
        }
        // Simulates CAS recognizing its TGC cookie for the browser flow.
        return _reply(
          '',
          status: 302,
          location: '/sso/zfiotlogin?ticket=ST-html',
        );
      case '/jwglxt/ticketlogin':
        return _reply(
          '',
          status: 302,
          location: '/jwglxt/xtgl/login_slogin.html',
        );
      case '/jwglxt/xtgl/login_slogin.html':
        return _reply(
          '',
          status: 302,
          location: '/jwglxt/xtgl/index_initMenu.html',
        );
      case '/jwglxt/xtgl/index_initMenu.html':
        return _reply('<html><title>教学管理信息服务平台</title>main</html>');
      default:
        if (uri.path.startsWith('/cas/v1/tickets/')) {
          return _reply('ST-$tgtCalls');
        }
        throw StateError('Unexpected endpoint ${uri.path}');
    }
  }
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.harness);
  final _Harness harness;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (requestStream != null) await requestStream.drain<void>();
    return harness.respond(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('a mistyped password (401) never disables REST for the next login', () async {
    final harness = _Harness()
      ..tgtStatuses.addAll([401, 201])
      // If the login wrongly falls back to HTML, the server rejects there too.
      ..htmlErrorText = '用户名或密码错误';

    await expectLater(
      harness.cas.loginJw('student', 'wrong-password'),
      _authError('用户名或密码不正确'),
    );
    expect(harness.tgtCalls, 1);
    expect(harness.htmlLoginPosts, 0);

    final session = await harness.cas.loginJw('student', 'right-password');
    session.close();
    expect(harness.tgtCalls, 2);
    expect(harness.htmlLoginPosts, 0);
  });

  test(
    'a REST 404 falls back to HTML for this attempt only, then REST is retried',
    () async {
      final harness = _Harness()..tgtStatuses.addAll([404, 201]);

      final first = await harness.cas.loginJw('student', 'password');
      first.close();
      expect(harness.tgtCalls, 1);
      expect(harness.htmlLoginPosts, 1);
      // The service-less HTML login must not chase CAS's default myu portal.
      expect(harness.requestedHosts, isNot(contains('myu.xzit.edu.cn')));

      final second = await harness.cas.loginJw('student', 'password');
      second.close();
      expect(harness.tgtCalls, 2);
      expect(harness.htmlLoginPosts, 1);
    },
  );

  test('HTML login failures keep account-state messages and only map real credential errors', () async {
    final harness = _Harness()..htmlErrorText = '密码已过期，请修改密码';
    await expectLater(
      harness.cas.loginCas('student', 'password'),
      _authError(contains('密码已过期')),
    );

    harness.htmlErrorText = '用户名或密码错误';
    await expectLater(
      harness.cas.loginCas('student', 'password'),
      _authError('用户名或密码不正确'),
    );
  });
}
