import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../constants/network_config.dart';
import '../utils/cas_encrypt.dart';
import '../utils/json_object.dart';
import 'auth_debug.dart';
import 'dio_factory.dart';
import 'talker.dart';

class CasSession {
  final Dio dio;
  final CookieJar jar;

  CasSession(this.dio, this.jar);

  void close() => dio.close(force: true);
}

class CasService {
  CasService({Dio Function(CookieJar)? createDio})
    : _dioFactory = createDio ?? _defaultDio;

  final Dio Function(CookieJar) _dioFactory;
  static final _jwRedirectHosts = {jwHost, Uri.parse(casBaseUrl).host};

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
    final jar = CookieJar();
    final dio = _createDio(jar);
    try {
      final tgtUrl = await _restGetTgt(dio, username, password);
      final st = await _restGetSt(dio, tgtUrl, serviceUrl);
      return st;
    } on _RestUnavailableException {
      return null;
    } on AuthException {
      rethrow;
    } catch (e, stackTrace) {
      talker.warning('CAS REST Service Ticket 获取异常', e.runtimeType, stackTrace);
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
    if (serviceUrl != null) {
      try {
        return await _restLogin(
          username,
          password,
          serviceUrl: serviceUrl,
          httpsRedirectHosts: httpsRedirectHosts,
        );
      } on _RestUnavailableException {
        // REST may be disabled on this deployment or hit a transient fault.
        // Fall back for this attempt only; the next login tries REST again.
        talker.info('[AUTH] 本次 CAS REST 请求不可用, 回退 HTML');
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
    if (kDebugMode) {
      final account = username.length > 4
          ? '***${username.substring(username.length - 2)}'
          : '***';
      talker.debug('[AUTH] 教务登录 账号=$account');
    }
    try {
      return await _restLoginJw(username, password);
    } on _RestUnavailableException {
      // Never disable REST process-wide: a wrong password, a single timeout or
      // one bad account must not force every later login onto the HTML path.
      talker.info('[AUTH] 本次 CAS REST 请求不可用, 回退 HTML');
    } on AuthException catch (error, stackTrace) {
      if (error.message != '教务系统 SSO 登录失败') rethrow;
      talker.warning('CAS REST JW SSO 失败，本次回退 HTML', error, stackTrace);
    }
    talker.debug('[AUTH] 教务登录使用 CAS HTML 表单');
    return _htmlLoginJw(username, password);
  }

  // ── REST Protocol ──

  Future<CasSession> _restLogin(
    String username,
    String password, {
    required String serviceUrl,
    required Set<String> httpsRedirectHosts,
  }) async {
    talker.info('[AUTH] CAS REST 登录');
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
      talker.info('[AUTH] CAS REST 登录成功');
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
      // HTML would only repeat the ticket-validation mismatch.
      if (e is DioException &&
          httpsRedirectHosts.isNotEmpty &&
          casServiceUrlFromMismatch(serviceUrl, e) != null) {
        rethrow;
      }
      talker.warning('CAS REST 登录异常，回退 HTML', e.runtimeType, stackTrace);
      throw _RestUnavailableException();
    }
  }

  Future<CasSession> _restLoginJw(String username, String password) async {
    final jar = CookieJar();
    final dio = _createDio(jar);
    try {
      final tgtUrl = await _restGetTgt(dio, username, password);
      talker.debug('[AUTH] CAS 已签发 TGT，申请教务服务票据 service=$jwCasServiceUrl');
      final st = await _restGetSt(dio, tgtUrl, jwCasServiceUrl);
      final callback = Uri.parse(jwSsoUrl)
          .replace(queryParameters: {'ticket': st});
      await _enterJw(dio, callback.toString());
      return CasSession(dio, jar);
    } on _RestUnavailableException {
      dio.close(force: true);
      rethrow;
    } on AuthException {
      dio.close(force: true);
      rethrow;
    } catch (e, stackTrace) {
      talker.warning('CAS REST JW 登录异常，回退 HTML', e.runtimeType, stackTrace);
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

    if (resp.statusCode == 404 ||
        resp.statusCode == 405 ||
        resp.statusCode == 501) {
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

    // The campus CAS reports bad credentials as 400 in its older REST
    // contract and as 401 (FailedLoginException) on the current deployment.
    // Both are credential errors: they must never disable REST globally.
    if (resp.statusCode == 400 || resp.statusCode == 401) {
      final body = (resp.data?.toString() ?? '').toLowerCase();
      if (body.contains('locked') || body.contains('disabled')) {
        throw AuthException('账号已被锁定或停用，请稍后再试或联系学校信息化中心');
      }
      throw AuthException('用户名或密码不正确');
    }

    if (resp.statusCode == 429) {
      throw AuthException('统一认证请求过于频繁，请稍后再试');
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
        followRedirects: false,
        validateStatus: (s) => s != null && s < 500,
      ),
    );

    if (resp.statusCode == 200) {
      final st = (resp.data?.toString() ?? '').trim();
      if (st.startsWith('ST-') && !st.contains(RegExp(r'\s'))) return st;
    }

    throw AuthException('获取 Service Ticket 失败');
  }

  // ── HTML Login (fallback) ──

  Future<CasSession> _htmlLoginJw(String username, String password) async {
    final session = await _performCasLogin(
      username,
      password,
      logLabel: 'JW SSO',
      httpsRedirectHosts: _jwRedirectHosts,
    );
    try {
      await _enterJw(session.dio, jwSsoUrl);
      return session;
    } catch (_) {
      session.close();
      rethrow;
    }
  }

  Future<void> _enterJw(Dio dio, String url) async {
    final response = await followRedirectsManually(
      dio,
      url,
      httpsRedirectHosts: _jwRedirectHosts,
    );
    final body = response.data ?? '';
    if (response.statusCode != 200 ||
        response.realUri.host != jwHost ||
        response.realUri.path.endsWith('/login_slogin.html') ||
        body.trim().isEmpty ||
        body.contains('用户登录')) {
      throw AuthException('教务系统 SSO 登录失败');
    }
    // Subsequent JW requests must expose login redirects to the caller.
    dio.options.followRedirects = false;
    talker.info('[AUTH] 教务 SSO 已完成，开始校验数据会话');
  }

  Future<CasSession> _performCasLogin(
    String username,
    String password, {
    String? serviceUrl,
    String logLabel = 'CAS',
    Set<String> httpsRedirectHosts = const {},
  }) async {
    talker.debug('[AUTH] $logLabel 获取登录页及公钥');
    final jar = CookieJar();
    final dio = _createDio(jar);
    try {
      var loginUrl = '$casBaseUrl$casLoginPath';
      if (serviceUrl != null) {
        loginUrl += '?service=${Uri.encodeComponent(serviceUrl)}';
      }
      dio.options.headers['Referer'] = loginUrl;
      final page = await followRedirectsManually(
        dio,
        loginUrl,
        httpsRedirectHosts: httpsRedirectHosts,
      );
      final execution = _extractExecution(page.data ?? '');
      final pkResp = await dio.get(
        '$casBaseUrl$casPubKeyPath',
        options: Options(
          responseType: ResponseType.plain,
          followRedirects: false,
        ),
      );
      final pkJson = tryDecodeJsonObject(pkResp.data);
      final modulus = pkJson?['modulus'];
      final exponent = pkJson?['exponent'];
      if (pkResp.statusCode != 200 ||
          modulus is! String ||
          exponent is! String ||
          // casEncryptPassword needs at least two 16-bit digits per modulus.
          !_validKeyPart(modulus, minBits: 17) ||
          !_validKeyPart(exponent)) {
        throw AuthException('统一认证公钥格式异常，请稍后重试');
      }
      talker.debug('[AUTH] $logLabel 公钥解析成功，提交认证表单');
      final encrypted = casEncryptPassword(password, modulus, exponent);
      final resp = await dio.post<String>(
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
        ),
      );

      if (resp.statusCode == 302) {
        final loc = resp.headers.value('location');
        // The CAS credential exchange has already succeeded: it set its TGC
        // cookie and returned a 302. With no registered service (the JW HTML
        // fallback) the Location is only CAS's default portal landing page;
        // following it adds unrelated redirects that can leave our host
        // allow-list or hit an HTTP-only page. Callers drive the real service
        // flow themselves (JW SSO, AGG, HQGL). With a service, complete the
        // landing redirects best-effort so a landing failure never turns a
        // successful authentication into a credential error.
        if (serviceUrl != null && loc != null && loc.isNotEmpty) {
          await _followLandingBestEffort(
            dio,
            _resolveRedirect(loginUrl, loc),
            httpsRedirectHosts: httpsRedirectHosts,
          );
        }
        talker.info('[AUTH] $logLabel 登录成功');
        return CasSession(dio, jar);
      }

      final errMsg = _extractErrorMsg(resp.data ?? '');
      if (_isCredentialErrorText(errMsg)) {
        throw AuthException('用户名或密码不正确');
      }
      if (errMsg.contains('验证码')) {
        throw AuthException('需要验证码，请稍后再试');
      }
      throw AuthException(errMsg.isNotEmpty ? errMsg : '登录失败');
    } catch (_) {
      dio.close(force: true);
      rethrow;
    }
  }

  static bool _validKeyPart(String value, {int minBits = 1}) {
    final number = BigInt.tryParse(value, radix: 16);
    return number != null &&
        number > BigInt.zero &&
        number.bitLength >= minBits;
  }

  static bool _isCredentialErrorText(String message) {
    final text = message.replaceAll(RegExp(r'\s+'), '');
    if (text.isEmpty) return false;
    // "密码错误次数过多/已锁定/已过期" are account state problems, not a
    // mistyped password; show those server messages verbatim instead.
    if (RegExp(r'次数|锁定|停用|冻结|过期|有效期|验证码|修改').hasMatch(text)) {
      return false;
    }
    return text.contains('用户名或密码') ||
        text.contains('账号或密码') ||
        text.contains('密码不正确') ||
        text.contains('密码错误') ||
        text.contains('用户名不存在') ||
        text.contains('账号不存在') ||
        text.contains('用户名错误');
  }

  /// Completes the service landing redirects after an HTML form login.
  /// Only trusted, default-port hosts are requested; anything else simply
  /// ends the best-effort walk while the authenticated session is kept.
  Future<void> _followLandingBestEffort(
    Dio dio,
    String url, {
    required Set<String> httpsRedirectHosts,
    int maxRedirects = 6,
  }) async {
    var currentUrl = url;
    for (var i = 0; i < maxRedirects; i++) {
      final current = Uri.tryParse(currentUrl);
      if (current == null ||
          !_isDefaultWebAddress(current) ||
          !httpsRedirectHosts.contains(current.host)) {
        return;
      }
      if (current.scheme == 'http') {
        currentUrl = current.replace(scheme: 'https', port: 443).toString();
      }
      final Response<String> resp;
      try {
        resp = await dio.get<String>(
          currentUrl,
          options: Options(
            responseType: ResponseType.plain,
            followRedirects: false,
            validateStatus: (s) => s != null && s < 500,
          ),
        );
      } on DioException catch (error, stackTrace) {
        talker.debug('CAS 登录后落地页加载失败', error.runtimeType, stackTrace);
        return;
      }
      final loc = resp.headers.value('location');
      if (const {301, 302, 303, 307, 308}.contains(resp.statusCode) &&
          loc != null &&
          loc.isNotEmpty) {
        currentUrl = _resolveRedirect(currentUrl, loc);
        continue;
      }
      return;
    }
  }

  // ── Helpers ──

  Dio _createDio(CookieJar jar) {
    final dio = _dioFactory(jar);
    if (kDebugMode) dio.interceptors.add(AuthDebugInterceptor());
    return dio;
  }

  static Dio _defaultDio(CookieJar jar) {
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
/// When supplied, [httpsRedirectHosts] restricts the chain to trusted hosts.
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
      if (!_isDefaultWebAddress(current) ||
          !httpsRedirectHosts.contains(current.host)) {
        if (current.host == Uri.parse(casBaseUrl).host &&
            current.path.contains('/modifyPwd')) {
          throw AuthException('统一身份认证要求先修改密码，请先在统一身份认证平台完成修改后重试');
        }
        throw AuthException('统一认证返回了异常跳转，请检查网络后重试');
      }
      if (current.scheme == 'http') {
        currentUrl = current.replace(scheme: 'https', port: 443).toString();
      }
    }
    talker.debug('[AUTH] 单点登录跳转 第${i + 1}/$maxRedirects 步');
    final resp = await dio.get<String>(
      currentUrl,
      options: Options(
        responseType: ResponseType.plain,
        followRedirects: false,
        validateStatus: (s) => s != null && s < 400,
      ),
    );

    if (const {301, 302, 303, 307, 308}.contains(resp.statusCode)) {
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
