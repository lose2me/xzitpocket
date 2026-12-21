import 'dart:convert';
import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/services/auth_service.dart';
import 'package:xzitpocket/services/cas_service.dart';
import 'package:xzitpocket/services/dio_factory.dart';
import 'package:xzitpocket/services/talker.dart';

const _schedule =
    '{"kbList":[{"kcmc":"数学","xqj":1,"jc":"1-2节","zcd":"1-16周"}],'
    '"xsxx":{"XH":"student"}}';
const _login = 'http://jwglxt.xzit.edu.cn/jwglxt/xtgl/login_slogin.html';

ResponseBody _reply(
  String body, {
  int status = 200,
  String? location,
  String? cookie,
  String? mime,
}) => ResponseBody.fromString(
  body,
  status,
  headers: {
    if (location != null) 'location': [location],
    if (cookie != null) 'set-cookie': [cookie],
    if (mime != null) 'content-type': [mime],
  },
);

Matcher _authError(String text) => throwsA(
  isA<AuthException>().having((e) => e.message, 'message', contains(text)),
);

void main() {
  test(
    'debug traces identify the failed hop without exposing secrets',
    () async {
      final log = StringBuffer();
      final subscription = talker.stream.listen((event) {
        log.writeln(event.generateTextMessage());
      });
      addTearDown(subscription.cancel);
      final school = _School()
        ..schedules.add(
          _reply('', status: 302, location: '$_login?ticket=secret-query'),
        );
      await school.auth.loginAndFetch('private-account', 'secret-password');
      await Future<void>.delayed(Duration.zero);
      final text = log.toString();
      for (final field in [
        'xskbcx_cxXsKb.html',
        'HTTP 302',
        '重建会话',
        'JSESSIONID=true',
        'Content-Type=text/plain',
        'login_slogin.html',
        'chars=0',
        'ms',
      ]) {
        expect(text, contains(field));
      }
      for (final value in [
        'private-account',
        'secret-password',
        'ST-1',
        'secret-query',
        'session1',
        '数学',
        'TGT-private',
      ]) {
        expect(text, isNot(contains(value)));
      }
    },
  );

  test('uses the registered CAS identifier but sends tickets and cookies over HTTPS', () async {
    final school = _School();
    final result = await school.auth.loginAndFetch('student', 'test');
    expect(result.studentId, 'student');
    expect(result.courses.single.title, '数学');
    expect(school.services, ['http://jwglxt.xzit.edu.cn/sso/zfiotlogin']);
    expect(school.requests.map((uri) => uri.scheme), everyElement('https'));
    expect(school.scheduleCookies, ['JSESSIONID=session1']);
    expect(school.closed, 1);
  });

  test(
    'reopens a fresh session once for an empty login redirect and commits once',
    () async {
      final school = _School()
        ..schedules.add(_reply('', status: 302, location: _login));
      var calls = 0;
      final result = await school.auth.loginAndFetchAll(
        'student',
        'test',
        onScheduleReady: (_) async {
          calls++;
        },
      );
      expect(calls, 1);
      expect(result.$1.courses.single.sessions, [1, 2]);
      expect(result.$2?.exams, isEmpty);
      expect(result.$3?.grades.single.name, '数学');
      expect(school.scheduleCookies, [
        'JSESSIONID=session1',
        'JSESSIONID=session2',
      ]);
      expect(school.tickets, ['ST-1', 'ST-2']);
      expect(school.closed, 2);
    },
  );

  test('stops after a second rejected session and never commits', () async {
    for (final rejected in [
      () => _reply('', status: 302, location: '/jwglxt/xtgl/login_slogin.html'),
      () => _reply(
        '',
        status: 302,
        location: 'https://ca.xzit.edu.cn/cas/login?service=test',
      ),
      () => _reply('', status: 401),
      () => _reply('<html>用户登录</html>'),
      () => _reply('<title>统一身份认证</title>'),
    ]) {
      final school = _School()..schedules.addAll([rejected(), rejected()]);
      await expectLater(
        school.auth.loginAndFetchAll(
          'student',
          'test',
          onScheduleReady: (_) async {
            fail('schedule must not be stored');
          },
        ),
        _authError('会话已失效'),
      );
      expect(school.logins, 2);
      expect(school.closed, 2);
    }
  });

  test(
    'unexpected redirects, invalid JSON and malformed rows fail without retry',
    () async {
      for (final response in [
        _reply(
          '',
          status: 302,
          location: 'https://other.invalid/login_slogin.html',
        ),
        _reply('', status: 302, location: '/notice'),
        _reply(''),
        _reply('<html>维护</html>', mime: 'text/html'),
        _reply('{', mime: 'application/json'),
        _reply('[]'),
        _reply('"message"'),
        _reply('{}'),
        _reply('{"kbList":"[]"}'),
        _reply('{"kbList":[""]}'),
        _reply('{"kbList":[{"kcmc":42}]}'),
        _reply('{"kbList":[],"xsxx":""}'),
      ]) {
        final school = _School()..schedules.add(response);
        await expectLater(
          school.auth.loginAndFetch('student', 'test'),
          _authError('课表'),
        );
        expect(school.logins, 1);
        expect(school.closed, 1);
      }
    },
  );

  test('accepts a schedule wrapped in one JSON string', () async {
    final school = _School()
      ..schedules.add(_reply(jsonEncode(_schedule), mime: 'application/json'));
    final result = await school.auth.loginAndFetch('student', 'test');
    expect(result.courses.single.title, '数学');
    expect(school.logins, 1);
  });

  test(
    'rejects SSO redirects to an unrelated host before following them',
    () async {
      final school = _School()
        ..callback = 'http://other.invalid/jwglxt/ticketlogin';
      await expectLater(
        school.auth.loginAndFetch('student', 'test'),
        _authError('异常跳转'),
      );
      expect(
        school.requests.map((uri) => uri.host),
        isNot(contains('other.invalid')),
      );
      expect(school.closed, 1);
      expect(school.logins, 1);
    },
  );

  test('a valid empty schedule is distinct from a missing schedule', () async {
    final school = _School()
      ..schedules.add(_reply(' {"kbList":[]} ', mime: 'application/json'));
    final result = await school.auth.loginAndFetch('student', 'test');
    expect(result.courses, isEmpty);
  });

  test('optional failures never restart a completed login', () async {
    final school = _School()
      ..exams = _reply('', status: 302, location: _login)
      ..grades = _reply('<html>维护</html>');
    final result = await school.auth.loginAndFetchAll('student', 'test');
    expect(result.$1.courses, hasLength(1));
    expect(result.$2, isNull);
    expect(result.$3, isNull);
    expect(school.logins, 1);
    expect(school.closed, 1);
  });

  test('does not retry a rejected password', () async {
    final school = _School()..rejectPassword = true;
    await expectLater(
      school.auth.loginAndFetch('student', 'test'),
      _authError('密码'),
    );
    expect(school.logins, 1);
    expect(school.closed, 1);
  });

  test('HTML login handles JSON text and rejects an invalid public key before submitting', () async {
    for (final key in [
      '<html>维护</html>',
      '[]',
      '{}',
      '{"modulus":"0","exponent":"3"}',
    ]) {
      final school = _School()..key = key;
      await expectLater(
        school.cas.loginCas('student', 'test'),
        _authError('公钥'),
      );
      expect(school.htmlPosts, 0);
      expect(school.closed, 1);
    }
    final school = _School();
    final session = await school.cas.loginCas('student', 'test');
    session.close();
    expect(school.htmlPosts, 1);
    expect(school.closed, 1);
  });
}

// Exercise the real Dio transformer, cookie jar and CAS redirect handling.
// Only the HTTP transport is replaced.
class _School {
  late final cas = CasService(createDio: _createDio);
  late final auth = AuthService(casService: cas);
  final requests = <Uri>[];
  final schedules = <ResponseBody>[];
  final scheduleCookies = <String>[];
  final services = <String>[];
  final tickets = <String>[];
  int logins = 0;
  int closed = 0;
  int htmlPosts = 0;
  bool rejectPassword = false;
  String callback = 'http://jwglxt.xzit.edu.cn/jwglxt/ticketlogin';
  String key = '{"modulus":"ffffffffffffffff","exponent":"10001"}';
  ResponseBody exams = _reply('{"items":[]}', mime: 'application/json');
  ResponseBody grades = _reply('{"items":[{"kcmc":"数学"}]}', mime: 'text/plain');

  Dio _createDio(CookieJar jar) =>
      DioFactory.createNaked(cookieJar: jar)
        ..httpClientAdapter = _Adapter(this);

  ResponseBody respond(RequestOptions request, String form) {
    final uri = request.uri;
    requests.add(uri);
    switch (uri.path) {
      case '/cas/v1/tickets':
        logins++;
        if (rejectPassword) return _reply('', status: 400);
        return _reply(
          '',
          status: 201,
          location: 'http://ca.xzit.edu.cn/cas/v1/tickets/TGT-private',
        );
      case '/cas/v1/tickets/TGT-private':
        services.add(Uri.splitQueryString(form)['service']!);
        return _reply('ST-$logins');
      case '/cas/login':
        if (request.method == 'GET') {
          return _reply('<input name="execution" value="test">');
        }
        htmlPosts++;
        return _reply('', status: 302, location: '/cas/home');
      case '/cas/v2/getPubKey':
        return _reply(key, mime: 'text/plain');
      case '/cas/home':
        return _reply('<html>OK</html>');
      case '/sso/zfiotlogin':
        tickets.add(uri.queryParameters['ticket']!);
        return _reply('', status: 302, location: callback);
      case '/jwglxt/ticketlogin':
        return _reply(
          '',
          status: 302,
          location: '/jwglxt/xtgl/index_initMenu.html',
          cookie: 'JSESSIONID=session$logins; Path=/jwglxt; Secure',
        );
      case '/jwglxt/xtgl/index_initMenu.html':
      case '/jwglxt/xsxxxggl/xsgrxxwh_cxXsgrxx.html':
      case '/jwglxt/xsxy/xsxyqk_cxXsxyqkIndex.html':
        return _reply('<html>OK</html>');
      case '/jwglxt/kbcx/xskbcx_cxXsKb.html':
        scheduleCookies.add(request.headers['cookie']?.toString() ?? '');
        return schedules.isEmpty
            ? _reply(_schedule, mime: 'text/plain')
            : schedules.removeAt(0);
      case '/jwglxt/kwgl/kscx_cxXsksxxIndex.html':
        return exams;
      case '/jwglxt/cjcx/cjcx_cxDgXscj.html':
        return request.method == 'GET' ? _reply('<html>OK</html>') : grades;
      default:
        throw StateError('Unexpected endpoint ${uri.path}');
    }
  }
}

class _Adapter implements HttpClientAdapter {
  final _School school;
  _Adapter(this.school);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = requestStream == null
        ? ''
        : await utf8.decoder.bind(requestStream).join();
    return school.respond(options, body);
  }

  @override
  void close({bool force = false}) => school.closed++;
}
