import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/pages/tools/campus_card_page.dart';
import 'package:xzitpocket/services/cas_service.dart';
import 'package:xzitpocket/services/ykt_service.dart';

const _portal = 'https://myu.xzit.edu.cn/yikat-detail';
const _legacyPortal = 'http://myu.xzit.edu.cn/yikat-detail';

String _loginRedirect(String service, {String host = 'ca.xzit.edu.cn'}) =>
    Uri.https(host, '/cas/login', {'service': service}).toString();

DioException _ticketError(
  String original,
  String supplied, {
  String callback = '$_portal?ticket=test',
  int status = 500,
  String? message,
}) {
  final request = RequestOptions(path: callback);
  return DioException.badResponse(
    statusCode: status,
    requestOptions: request,
    response: Response<String>(
      requestOptions: request,
      statusCode: status,
      data:
          message ??
          'TicketValidationException: Ticket does not match supplied service. '
              "The original service was '$original' and the supplied service was '$supplied'.",
    ),
  );
}

void main() {
  test(
    'looks up the registered CAS service and queries both endpoints over HTTPS',
    () async {
      final cas = _TestCasService();
      final result = await YktService(casService: cas)
          .getDetail('student', 'password');

      expect(cas.discoveryEntry, _portal);
      expect(cas.service, _legacyPortal);
      expect(cas.httpsRedirectHosts, {'ca.xzit.edu.cn', 'myu.xzit.edu.cn'});
      expect(cas.requests, [
        'GET https://myu.xzit.edu.cn/api/yikat/info',
        'POST https://myu.xzit.edu.cn/api/yikat/consumerList',
      ]);
      expect(result.balance.balance, '21.00');
      expect(result.transactions, isEmpty);
      expect(result.txnError, isNull);
    },
  );

  test(
    'requests one fresh ticket when the portal changes the service scheme',
    () async {
      for (final (first, second) in [
        (_legacyPortal, _portal),
        (_portal, _legacyPortal),
      ]) {
        final cas = _TestCasService()
          ..advertised = first
          ..failures.add(_ticketError(first, second));
        await YktService(casService: cas).getDetail('student', 'password');
        expect(cas.attempts, [first, second]);
        expect(cas.httpsRedirectHosts, {'ca.xzit.edu.cn', 'myu.xzit.edu.cn'});
        expect(
          cas.requests,
          everyElement(contains(' https://myu.xzit.edu.cn/')),
        );
      }
    },
  );

  test('does not retry a second mismatch during a ledger query', () async {
    final cas = _TestCasService()
      ..failures.addAll([
        _ticketError(_legacyPortal, _portal),
        _ticketError(_portal, _legacyPortal),
      ]);
    await expectLater(
      YktService(casService: cas).getTransactions(
        'student',
        'password',
        start: '2026-12-01',
        end: '2026-12-02',
        page: 1,
      ),
      throwsA(isA<DioException>()),
    );
    expect(cas.attempts, [_legacyPortal, _portal]);
    expect(cas.requests, isEmpty);
  });

  test(
    'rejects unrelated errors, callbacks and service URLs without retrying',
    () async {
      for (final failure in [
        _ticketError(_legacyPortal, _portal, message: 'Internal Server Error'),
        _ticketError(_legacyPortal, _portal, callback: _portal),
        _ticketError(
          _legacyPortal,
          _portal,
          callback: 'https://other.invalid/yikat-detail?ticket=test',
        ),
        _ticketError(_legacyPortal, 'https://myu.xzit.edu.cn/another'),
        _ticketError(_legacyPortal, 'https://other.invalid/yikat-detail'),
        _ticketError(_legacyPortal, _portal, status: 403),
        AuthException('用户名或密码不正确'),
      ]) {
        final cas = _TestCasService()..failures.add(failure);
        await expectLater(
          YktService(casService: cas).getDetail('student', 'password'),
          throwsA(same(failure)),
        );
        expect(cas.attempts, [_legacyPortal]);
      }
    },
  );

  test(
    'keeps the next page in cache and fetches only the requested ledger page',
    () async {
      final cas = _TestCasService();
      cas.ledger = {
        'currentPage': 1,
        'pageSize': 1,
        'totalCount': '2',
        'items': [
          {'jysj': '2026-11-20 09:10:00', 'ye': '23.00'},
        ],
      };
      final service = YktService(casService: cas);
      final first = await service.getDetail('student', 'password');
      expect(first.nextPage, 2);
      expect(YktDetailResult.fromJson(first.toJson()).nextPage, 2);
      final legacy = first.toJson()..remove('nextPage');
      expect(YktDetailResult.fromJson(legacy).nextPage, isNull);

      cas.ledger = {
        'currentPage': '2',
        'pageSize': '1',
        'totalCount': 2,
        'items': [
          {'jysj': '2026-11-19 08:00:00', 'shdm': ' ', 'zd': '食堂'},
        ],
      };
      final second = await service.getTransactions(
        'student',
        'password',
        start: '2026-11-01',
        end: '2026-11-30',
        page: 2,
      );
      expect(cas.requests.where((r) => r.endsWith('/info')), hasLength(1));
      expect(cas.lastForm, {
        'currentPage': 2,
        'pageNumber': 50,
        'kssj': '2026-11-01',
        'jssj': '2026-11-30',
        'jylx': '',
      });
      expect(second.nextPage, isNull);
      expect(second.items.single.location, '食堂');
    },
  );

  test(
    'rejects a repeated first page and keeps card data on ledger failure',
    () async {
      final cas = _TestCasService();
      final service = YktService(casService: cas);
      cas.ledger = {'currentPage': 1, 'items': []};
      await expectLater(
        service.getTransactions(
          'student',
          'password',
          start: '2026-11-01',
          end: '2026-11-30',
          page: 2,
        ),
        throwsA(isA<AuthException>()),
      );
      cas.ledger = {'items': null};
      final result = await service.getDetail('student', 'password');
      expect(result.balance.balance, '21.00');
      expect(result.txnError, isNotNull);
      expect(result.nextPage, isNull);
    },
  );

  test('uses the service scheme advertised by the campus portal', () {
    expect(
      casServiceUrlFromRedirect(_portal, _loginRedirect(_portal)),
      _portal,
    );
    expect(
      casServiceUrlFromRedirect(_portal, _loginRedirect(_legacyPortal)),
      _legacyPortal,
    );
  });

  test('keeps the HTTPS entry for absent or unrelated login redirects', () {
    for (final location in [
      null,
      _loginRedirect(_legacyPortal, host: 'unrelated.invalid'),
      _loginRedirect('http://myu.xzit.edu.cn/other'),
      _loginRedirect('http://myu.xzit.edu.cn:8080/yikat-detail'),
    ]) {
      expect(casServiceUrlFromRedirect(_portal, location), _portal);
    }
  });

  test(
    'upgrades both the campus-card ticket callback and its redirect',
    () async {
      final dio = Dio();
      addTearDown(dio.close);
      final requests = <Uri>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request.uri);
            final redirect = request.uri.path == '/callback';
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: redirect ? 302 : 200,
                headers: Headers.fromMap({
                  if (redirect)
                    'location': ['http://myu.xzit.edu.cn/yikat-detail'],
                }),
                data: '',
              ),
            );
          },
        ),
      );

      await followRedirectsManually(
        dio,
        'http://myu.xzit.edu.cn/callback?ticket=test',
        httpsRedirectHosts: {'myu.xzit.edu.cn'},
      );
      expect(requests.map((uri) => uri.toString()), [
        'https://myu.xzit.edu.cn/callback?ticket=test',
        'https://myu.xzit.edu.cn/yikat-detail',
      ]);
    },
  );

  test('sums transfers that are still waiting for a card write', () {
    // 账号 25130100255：余额 9.48，待圈存 10.00。
    YktTransaction txn(String amount, String balance, String terminal) =>
        YktTransaction(
          time: '2026-10-26 22:05:13',
          location: '',
          amount: amount,
          balance: balance,
          type: '',
          terminal: terminal,
        );
    final txns = [
      txn('10', '9.48', '转帐前置机'),
      txn('-0.06', '9.48', '二期公寓水控'),
      txn('-0.85', '9.54', '二期公寓水控'),
    ];

    expect(yktUncommittedAmount('9.48', txns), '10.00 元');
  });

  test('keeps an unpaid deduction negative', () {
    // 账号 23010300238：余额 24.21，待圈存 -20.00（电费代扣还没刷卡）。
    final txns = [
      YktTransaction(
        time: '2026-10-24 09:12:00',
        location: '电费',
        amount: '-20',
        balance: '24.21',
        type: '持卡人消费',
        terminal: '转帐前置机',
      ),
      YktTransaction(
        time: '2026-10-20 11:40:00',
        location: '第二餐厅二层总',
        amount: '-7',
        balance: '44.21',
        type: '持卡人消费',
        terminal: '二期食堂',
      ),
    ];

    expect(yktUncommittedAmount('24.21', txns), '-20.00 元');
  });

  test('reports zero once a written transfer moved the balance', () {
    final txns = [
      YktTransaction(
        time: '2026-10-24 19:09:24',
        location: '',
        amount: '20',
        balance: '0.73',
        type: '支付宝转账',
        terminal: '转帐前置机',
      ),
    ];

    expect(yktUncommittedAmount('20.73', txns), '0.00 元');
  });

  test('takes the card balance from the newest transaction', () {
    // 账号 23010300238：一卡通中心返回 1.84，卡内实际是 24.21。
    final txns = [
      YktTransaction(
        time: '2026-10-26 02:00:19',
        location: '电费',
        amount: '-20',
        balance: '24.21',
        type: '代扣代缴',
        terminal: '转帐前置机',
      ),
      YktTransaction(
        time: '2026-10-24 16:57:00',
        location: '东校区公寓水控',
        amount: '-1.69',
        balance: '24.21',
        type: '持卡人消费',
        terminal: '东校区5.0水控',
      ),
    ];

    expect(yktCardBalance('1.84', txns), '24.21');
    expect(
      yktUncommittedAmount(yktCardBalance('1.84', txns), txns),
      '-20.00 元',
    );
  });

  test('falls back to the centre balance without transactions', () {
    expect(yktCardBalance('35.34', const []), '35.34');
  });
}

class _TestCasService extends CasService {
  String? discoveryEntry;
  String? service;
  String advertised = _legacyPortal;
  final failures = <Object>[];
  final attempts = <String?>[];
  Set<String> httpsRedirectHosts = {};
  final requests = <String>[];
  Map<String, dynamic> ledger = {'items': <Object>[]};
  Object? lastForm;

  @override
  Future<String> discoverServiceUrl(String entryUrl) async {
    discoveryEntry = entryUrl;
    return advertised;
  }

  @override
  Future<CasSession> loginCas(
    String username,
    String password, {
    String? serviceUrl,
    Set<String> httpsRedirectHosts = const {},
  }) async {
    service = serviceUrl;
    this.httpsRedirectHosts = httpsRedirectHosts;
    attempts.add(serviceUrl);
    if (failures.isNotEmpty) throw failures.removeAt(0);
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add('${request.method} ${request.uri}');
          if (request.method == 'POST') lastForm = request.data;
          final data = request.uri.path.endsWith('/info')
              ? {
                  'data': [
                    {'ye': '21.00', 'kh': 'test'},
                  ],
                }
              : {'data': ledger};
          handler.resolve(
            Response(requestOptions: request, statusCode: 200, data: data),
          );
        },
      ),
    );
    return CasSession(dio, CookieJar());
  }
}
