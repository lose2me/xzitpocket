import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';

import '../constants/network_config.dart';
import '../utils/cas_encrypt.dart';
import 'talker.dart';
import 'dio_factory.dart';

class CasSession {
  final Dio dio;
  final CookieJar jar;

  CasSession(this.dio, this.jar);

  void close() => dio.close(force: true);
}

class CasService {
  static bool? _restAvailable;

  /// Reads the service identifier that the portal uses to start CAS login.
  /// An unavailable or unexpected redirect leaves the HTTPS entry URL usable.
  Future<String> discoverServiceUrl(String entryUrl) async {
    final dio = _createDio(CookieJar());
    const timeout = Duration(seconds: 5);
    dio.options
      ..connectTimeout = timeout
      ..receiveTimeout = timeout;
    try {
      final response = await dio.get<String>(
        entryUrl,
        options: Options(
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (status) =>
              status != null && status >= 300 && status < 400,
        ),
      );
      return casServiceUrlFromRedirect(
        entryUrl,
        response.headers.value('location'),
      );
    } on DioException {
      return entryUrl;
    } finally {
      dio.close(force: true);
    }
  }

  /// Get a Service Ticket for [serviceUrl] via REST protocol.
  /// Returns null if REST is unavailable.
  Future<String?> getServiceTicket(
    String username,
    String password,
    String serviceUrl,
  ) async {
    if (_restAvailable == false) return null;
    final jar = CookieJar();
    final dio = _createDio(jar);
    try {
      final tgtUrl = await _restGetTgt(dio, username, password);
      final st = await _restGetSt(dio, tgtUrl, serviceUrl);
      _restAvailable = true;
      return st;
    } on _RestUnavailableException {
      _restAvailable = false;
      return null;
    } on AuthException {
      rethrow;
    } catch (e, stackTrace) {
      talker.warning('CAS REST Service Ticket 获取异常', e, stackTrace);
      return null;
    } finally {
      dio.close(force: true);
    }
  }

  Future<CasSession> loginCas(
    String username,
    String password, {
    String? serviceUrl,
    Set<String> httpsRedirectHosts = const {},
  }) async {
    if (serviceUrl != null && _restAvailable != false) {
      try {
        return await _restLogin(
          username,
          password,
          serviceUrl: serviceUrl,
          httpsRedirectHosts: httpsRedirectHosts,
        );
      } on _RestUnavailableException {
        _restAvailable = false;
        talker.info('[AUTH] CAS REST\n不可用, 回退HTML');
      }
    }
    return _performCasLogin(
      username,
      password,
      serviceUrl: serviceUrl,
      httpsRedirectHosts: httpsRedirectHosts,
    );
  }

  Future<CasSession> loginJw(String username, String password) async {
    if (_restAvailable != false) {
      try {
        return await _restLoginJw(username, password);
      } on _RestUnavailableException {
        _restAvailable = false;
        talker.info('[AUTH] CAS REST\n不可用, 回退HTML');
      } on AuthException catch (error, stackTrace) {
        if (error.message != '教务系统 SSO 登录失败') rethrow;
        _restAvailable = false;
        talker.warning('CAS REST JW SSO 失败，回退 HTML', error, stackTrace);
      }
    }
    return _htmlLoginJw(username, password);
  }

  // ── REST Protocol ──

  Future<CasSession> _restLogin(
    String username,
    String password, {
    required String serviceUrl,
    required Set<String> httpsRedirectHosts,
  }) async {
    talker.info('[AUTH] CAS REST\n用户: $username, 服务: $serviceUrl');
    final jar = CookieJar();
    final dio = _createDio(jar);

    try {
      final tgtUrl = await _restGetTgt(dio, username, password);
      final st = await _restGetSt(dio, tgtUrl, serviceUrl);
      final sep = serviceUrl.contains('?') ? '&' : '?';
      await followRedirectsManually(
        dio,
        '$serviceUrl${sep}ticket=$st',
        httpsRedirectHosts: httpsRedirectHosts,
      );
      _restAvailable = true;
      talker.info('[AUTH] CAS REST\n登录成功: $username');
      return CasSession(dio, jar);
    } on _RestUnavailableException {
      dio.close(force: true);
      rethrow;
    } on AuthException {
      dio.close(force: true);
      rethrow;
    } catch (e, stackTrace) {
      dio.close(force: true);
      // The ticket was issued successfully. Retrying the same service via
      // HTML would repeat the mismatch and disable REST for unrelated tools.
      if (e is DioException &&
          httpsRedirectHosts.isNotEmpty &&
          casServiceUrlFromMismatch(serviceUrl, e) != null) {
        rethrow;
      }
      talker.warning('CAS REST 登录异常，回退 HTML', e, stackTrace);
      throw _RestUnavailableException();
    }
  }

  Future<CasSession> _restLoginJw(String username, String password) async {
    talker.info('[AUTH] CAS REST JW\n用户: $username');
    final jar = CookieJar();
    final dio = _createDio(jar);

    try {
      final tgtUrl = await _restGetTgt(dio, username, password);
      final st = await _restGetSt(dio, tgtUrl, jwSsoUrl);

      final sep = jwSsoUrl.contains('?') ? '&' : '?';
      var url = '$jwSsoUrl${sep}ticket=$st';
      for (var i = 0; i < 10; i++) {
        final resp = await dio.get(
          url,
          options: Options(
            responseType: ResponseType.plain,
            followRedirects: false,
            validateStatus: (s) =>
                s != null && (s < 400 || s == 302 || s == 301),
          ),
        );

        if (resp.statusCode == 301 || resp.statusCode == 302) {
          final loc = resp.headers.value('location');
          if (loc == null || loc.isEmpty) break;
          url = _resolveRedirect(url, loc);
          continue;
        }

        final body = resp.data as String? ?? '';
        if (resp.statusCode == 200 &&
            !body.contains('用户登录') &&
            !resp.realUri.toString().contains('cas/login')) {
          _restAvailable = true;
          talker.info('[AUTH] CAS REST JW\n登录成功: $username');
          return CasSession(dio, jar);
        }
        break;
      }

      dio.close(force: true);
      throw AuthException('教务系统 SSO 登录失败');
    } on _RestUnavailableException {
      dio.close(force: true);
      rethrow;
    } on AuthException {
      dio.close(force: true);
      rethrow;
    } catch (e, stackTrace) {
      talker.warning('CAS REST JW 登录异常，回退 HTML', e, stackTrace);
      dio.close(force: true);
      throw _RestUnavailableException();
    }
  }

  Future<String> _restGetTgt(Dio dio, String username, String password) async {
    final resp = await dio.post(
      '$casBaseUrl$casRestPath',
      data: {'username': username, 'password': password},
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        responseType: ResponseType.plain,
        followRedirects: false,
        validateStatus: (s) => s != null,
      ),
    );

    if (resp.statusCode == 404 || resp.statusCode == 405) {
      throw _RestUnavailableException();
    }

    if (resp.statusCode == 201) {
      final location = resp.headers.value('location');
      final body = resp.data?.toString() ?? '';
      final reference = location?.isNotEmpty == true
          ? location
          : RegExp(r'action="([^"]*)"').firstMatch(body)?.group(1);
      if (reference == null || reference.isEmpty) {
        throw _RestUnavailableException();
      }
      final issuer = Uri.parse(casBaseUrl);
      final ticketUrl = resp.realUri.resolve(reference);
      if (ticketUrl.host != issuer.host) throw _RestUnavailableException();
      // CAS can return an HTTP Location for the HTTPS REST ticket endpoint.
      return ticketUrl
          .replace(scheme: issuer.scheme, port: issuer.port)
          .toString();
    }

    if (resp.statusCode == 400) {
      throw AuthException('用户名或密码不正确');
    }

    throw _RestUnavailableException();
  }

  Future<String> _restGetSt(Dio dio, String tgtUrl, String serviceUrl) async {
    final resp = await dio.post(
      tgtUrl,
      data: {'service': serviceUrl},
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        responseType: ResponseType.plain,
        validateStatus: (s) => s != null && s < 500,
      ),
    );

    if (resp.statusCode == 200) {
      final st = (resp.data?.toString() ?? '').trim();
      if (st.isNotEmpty) return st;
    }

    throw AuthException('获取 Service Ticket 失败');
  }

  // ── HTML Login (fallback) ──

  Future<CasSession> _htmlLoginJw(String username, String password) async {
    final session = await _performCasLogin(
      username,
      password,
      logLabel: 'JW SSO',
    );

    var ssoUrl = jwSsoUrl;
    for (var i = 0; i < 10; i++) {
      final resp = await session.dio.get(
        ssoUrl,
        options: Options(
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (s) => s != null && (s < 400 || s == 302 || s == 301),
        ),
      );

      if (resp.statusCode == 301 || resp.statusCode == 302) {
        final loc = resp.headers.value('location');
        if (loc == null || loc.isEmpty) break;
        ssoUrl = _resolveRedirect(ssoUrl, loc);
        continue;
      }

      final body = resp.data as String? ?? '';
      if (resp.statusCode == 200 &&
          !body.contains('用户登录') &&
          !resp.realUri.toString().contains('cas/login')) {
        talker.info('[AUTH] JW SSO 登录成功\n$username');
        return session;
      }
      break;
    }

    session.close();
    talker.error('JW SSO 登录失败\n$username');
    throw AuthException('教务系统 SSO 登录失败');
  }

  Future<CasSession> _performCasLogin(
    String username,
    String password, {
    String? serviceUrl,
    String logLabel = 'CAS',
    Set<String> httpsRedirectHosts = const {},
  }) async {
    const maxAttempts = 3;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      talker.info(
        '[AUTH] $logLabel 登录${attempt > 1 ? ' (重试$attempt/$maxAttempts)' : ''}\n'
        '用户: $username${serviceUrl != null ? ', 服务: $serviceUrl' : ''}',
      );
      final jar = CookieJar();
      final dio = _createDio(jar);

      var loginUrl = '$casBaseUrl$casLoginPath';
      if (serviceUrl != null) {
        loginUrl += '?service=${Uri.encodeComponent(serviceUrl)}';
      }
      dio.options.headers['Referer'] = loginUrl;

      final page = await dio.get(
        loginUrl,
        options: Options(responseType: ResponseType.plain),
      );
      final html = page.data as String;
      final execution = _extractExecution(html);

      final pkResp = await dio.get('$casBaseUrl$casPubKeyPath');
      final pkJson = pkResp.data as Map<String, dynamic>;
      final encrypted = casEncryptPassword(
        password,
        pkJson['modulus'] as String,
        pkJson['exponent'] as String,
      );

      final resp = await dio.post(
        loginUrl,
        data: {
          'username': username,
          'password': encrypted,
          'execution': execution,
          '_eventId': 'submit',
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (status) =>
              status != null && (status < 400 || status == 302),
        ),
      );

      if (resp.statusCode == 302) {
        final loc = resp.headers.value('location');
        if (loc != null && loc.isNotEmpty) {
          try {
            await followRedirectsManually(
              dio,
              _resolveRedirect(loginUrl, loc),
              httpsRedirectHosts: httpsRedirectHosts,
            );
          } catch (_) {
            dio.close(force: true);
            rethrow;
          }
        }
        talker.info('[AUTH] $logLabel 登录成功\n$username');
        return CasSession(dio, jar);
      }

      final errMsg = _extractErrorMsg(resp.data as String? ?? '');
      dio.close(force: true);
      final isCredentialErr = errMsg.contains('密码') || errMsg.contains('用户名');
      if (isCredentialErr && attempt < maxAttempts) {
        talker.info(
          '[AUTH] $logLabel 登录重试\n'
          '第$attempt次失败(服务端偶发)，${500 * attempt}ms 后重试',
        );
        await Future.delayed(Duration(milliseconds: 500 * attempt));
        continue;
      }

      talker.error('$logLabel 登录失败\n$errMsg');
      if (isCredentialErr) {
        throw AuthException('用户名或密码不正确');
      }
      if (errMsg.contains('验证码')) {
        throw AuthException('需要验证码，请稍后再试');
      }
      throw AuthException(errMsg.isNotEmpty ? errMsg : '登录失败');
    }
    throw AuthException('登录失败');
  }

  // ── Helpers ──

  Dio _createDio(CookieJar jar) {
    return DioFactory.createNaked(
      cookieJar: jar,
      connectTimeout: requestTimeout,
      receiveTimeout: requestTimeout,
    );
  }

  String _extractExecution(String html) {
    var match = RegExp(
      r'name=["\x27]execution["\x27][^>]*value=["\x27]([^"\x27]+)',
      caseSensitive: false,
    ).firstMatch(html);
    match ??= RegExp(
      r'value=["\x27]([^"\x27]+)["\x27][^>]*name=["\x27]execution["\x27]',
      caseSensitive: false,
    ).firstMatch(html);
    if (match == null) throw AuthException('无法获取 CAS execution');
    return match.group(1)!;
  }

  String _extractErrorMsg(String html) {
    final match = RegExp(
      r'id=["\x27]errormsg["\x27][^>]*>(.*?)</p>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(html);
    if (match == null) return '';
    return match.group(1)!.replaceAll(RegExp(r'<[^>]+>'), '').trim();
  }
}

class _RestUnavailableException implements Exception {}

class AuthException implements Exception {
  final String message;
  AuthException(this.message);

  @override
  String toString() => message;
}

String casServiceUrlFromRedirect(String entryUrl, String? location) {
  if (location == null || location.isEmpty) return entryUrl;
  try {
    final entry = Uri.parse(entryUrl);
    final login = entry.resolve(location);
    final expectedLogin = Uri.parse('$casBaseUrl$casLoginPath');
    if (!_isDefaultWebAddress(login) ||
        login.host != expectedLogin.host ||
        login.path != expectedLogin.path) {
      return entryUrl;
    }

    final advertised = login.queryParameters['service'];
    if (advertised == null) return entryUrl;
    final service = Uri.parse(advertised);
    if (!_isDefaultWebAddress(service) ||
        service.replace(scheme: entry.scheme, port: entry.port) != entry) {
      return entryUrl;
    }
    return advertised;
  } on FormatException {
    return entryUrl;
  }
}

bool _isDefaultWebAddress(Uri uri) =>
    uri.hasAuthority &&
    uri.userInfo.isEmpty &&
    ((uri.scheme == 'https' && uri.port == 443) ||
        (uri.scheme == 'http' && uri.port == 80));

/// The portal can change the registered service between discovery and
/// validation. Only switch the identifier's scheme, never trust a URL from
/// an error response as a redirect target.
String? casServiceUrlFromMismatch(String serviceUrl, DioException error) {
  final response = error.response;
  if (response == null || response.statusCode != 500) return null;
  final service = Uri.tryParse(serviceUrl);
  final callback = response.realUri;
  if (service == null ||
      !_isDefaultWebAddress(service) ||
      service.hasQuery ||
      service.hasFragment ||
      callback.scheme != 'https' ||
      callback.host != service.host ||
      callback.port != 443 ||
      callback.path != service.path ||
      !callback.queryParameters.containsKey('ticket')) {
    return null;
  }
  final alternate = service.scheme == 'https'
      ? service.replace(scheme: 'http', port: 80)
      : service.replace(scheme: 'https', port: 443);
  final body = response.data.toString();
  if (body.contains('TicketValidationException') &&
      body.contains("original service was '$serviceUrl'") &&
      body.contains("supplied service was '$alternate'")) {
    return alternate.toString();
  }
  return null;
}

/// Manually follow redirects so CookieJar is consulted at each hop.
Future<Response<String>> followRedirectsManually(
  Dio dio,
  String url, {
  int maxRedirects = 10,
  Set<String> httpsRedirectHosts = const {},
}) async {
  var currentUrl = url;
  for (var i = 0; i < maxRedirects; i++) {
    if (httpsRedirectHosts.isNotEmpty) {
      final current = Uri.parse(currentUrl);
      if (current.scheme == 'http' &&
          httpsRedirectHosts.contains(current.host)) {
        currentUrl = current.replace(scheme: 'https', port: 443).toString();
      }
    }
    final resp = await dio.get<String>(
      currentUrl,
      options: Options(
        responseType: ResponseType.plain,
        followRedirects: false,
        validateStatus: (s) => s != null && (s < 400 || s == 302 || s == 301),
      ),
    );

    if (resp.statusCode == 301 || resp.statusCode == 302) {
      final loc = resp.headers.value('location');
      if (loc == null || loc.isEmpty) return resp;
      currentUrl = _resolveRedirect(currentUrl, loc);
      continue;
    }

    return resp;
  }
  throw AuthException('重定向次数过多');
}

String _resolveRedirect(String currentUrl, String location) {
  return location.startsWith('http')
      ? location
      : Uri.parse(currentUrl).resolve(location).toString();
}
