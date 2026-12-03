import 'package:dio/dio.dart';

import '../constants/network_config.dart';
import 'cas_service.dart';
import 'talker.dart';

class YktBalanceResult {
  final String balance;
  final String cardNo;

  const YktBalanceResult({required this.balance, required this.cardNo});

  Map<String, dynamic> toJson() => {'balance': balance, 'cardNo': cardNo};

  factory YktBalanceResult.fromJson(Map<String, dynamic> j) => YktBalanceResult(
    balance: j['balance'] as String,
    cardNo: j['cardNo'] as String,
  );
}

class YktTransaction {
  final String time;
  final String location;
  final String amount;
  final String balance;
  final String type;

  /// Raw `zd` (交易终端). 转账/代扣经过「转帐前置机」，需要刷卡圈存后才写进卡片。
  final String terminal;

  const YktTransaction({
    required this.time,
    required this.location,
    required this.amount,
    required this.balance,
    required this.type,
    this.terminal = '',
  });

  Map<String, dynamic> toJson() => {
    'time': time,
    'location': location,
    'amount': amount,
    'balance': balance,
    'type': type,
    'terminal': terminal,
  };

  factory YktTransaction.fromJson(Map<String, dynamic> j) => YktTransaction(
    time: j['time'] as String,
    location: j['location'] as String,
    amount: j['amount'] as String,
    balance: j['balance'] as String,
    type: j['type'] as String,
    terminal: j['terminal'] as String? ?? '',
  );
}

List<YktTransaction> sortYktTransactionsNewestFirst(
  Iterable<YktTransaction> transactions,
) {
  final indexed = transactions.indexed.toList();
  indexed.sort((left, right) {
    final leftTime = _parseYktTransactionTime(left.$2.time);
    final rightTime = _parseYktTransactionTime(right.$2.time);
    if (leftTime == null && rightTime == null) {
      return left.$1.compareTo(right.$1);
    }
    if (leftTime == null) return 1;
    if (rightTime == null) return -1;
    final byTime = rightTime.compareTo(leftTime);
    return byTime != 0 ? byTime : left.$1.compareTo(right.$1);
  });
  return [for (final entry in indexed) entry.$2];
}

DateTime? _parseYktTransactionTime(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;
  return DateTime.tryParse(value) ??
      DateTime.tryParse(value.replaceAll('/', '-'));
}

class YktDetailResult {
  final YktBalanceResult balance;
  final List<YktTransaction> transactions;
  final String? txnError;

  const YktDetailResult({
    required this.balance,
    required this.transactions,
    this.txnError,
  });

  Map<String, dynamic> toJson() => {
    'balance': balance.toJson(),
    'transactions': transactions.map((t) => t.toJson()).toList(),
    'txnError': txnError,
  };

  factory YktDetailResult.fromJson(Map<String, dynamic> j) => YktDetailResult(
    balance: YktBalanceResult.fromJson(j['balance'] as Map<String, dynamic>),
    transactions: (j['transactions'] as List)
        .map((t) => YktTransaction.fromJson(t as Map<String, dynamic>))
        .toList(),
    txnError: j['txnError'] as String?,
  );
}

class YktService {
  YktService({CasService? casService})
    : _casService = casService ?? CasService();

  static const _casServiceUrl = 'http://myu.xzit.edu.cn/yikat-detail';
  final CasService _casService;

  Future<CasSession> _login(String username, String password) {
    // CAS issues tickets for the registered HTTP service identifier. Send
    // API requests directly over HTTPS so the session cookie is attached.
    return _casService.loginCas(
      username,
      password,
      serviceUrl: _casServiceUrl,
      httpsRedirectHosts: {
        Uri.parse(casBaseUrl).host,
        Uri.parse(myuBaseUrl).host,
      },
    );
  }

  Future<YktDetailResult> getDetail(
    String username,
    String password, {
    String? start,
    String? end,
  }) async {
    final session = await _login(username, password);
    final dio = session.dio;
    final headers = {'Referer': '$myuBaseUrl/yikat-detail'};

    try {
      // Fetch balance
      final r = await dio.get(
        '$myuBaseUrl/api/yikat/info',
        options: Options(
          responseType: ResponseType.json,
          headers: headers,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      if (r.statusCode != 200) throw AuthException('查询余额失败');

      final data = r.data;
      if (data is! Map<String, dynamic>) {
        throw AuthException('查询余额失败: 响应格式错误');
      }
      final items = (data['data'] as List?) ?? [];
      if (items.isEmpty) throw AuthException('未查询到一卡通信息');

      final first = items[0] as Map<String, dynamic>;
      final balance = YktBalanceResult(
        balance: '${first['ye'] ?? ''}',
        cardNo: '${first['kh'] ?? ''}',
      );

      // Fetch transactions in the given range (defaults to the last 30 days).
      String fmt(DateTime d) =>
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final now = DateTime.now();
      final startDate = start != null
          ? DateTime.parse(start)
          : now.subtract(const Duration(days: 30));
      final endDate = end != null ? DateTime.parse(end) : now;

      final transactions = <YktTransaction>[];
      String? txnError;
      try {
        final tr = await dio.post(
          '$myuBaseUrl/api/yikat/consumerList',
          data: {
            'currentPage': 1,
            'pageNumber': 50,
            'kssj': fmt(startDate),
            'jssj': fmt(endDate),
            'jylx': '',
          },
          options: Options(
            contentType: Headers.formUrlEncodedContentType,
            responseType: ResponseType.json,
            headers: headers,
            validateStatus: (s) => s != null && s < 500,
          ),
        );
        final payload = tr.data;
        final page = payload is Map ? payload['data'] : null;
        final trItems = page is Map ? page['items'] : null;
        if (tr.statusCode == 200 && trItems is List) {
          for (final item in trItems) {
            if (item is Map<String, dynamic>) {
              transactions.add(
                YktTransaction(
                  time: '${item['jysj'] ?? ''}',
                  location:
                      ((item['shdm']?.toString().trim().isNotEmpty ?? false)
                              ? item['shdm']
                              : item['zd'])
                          ?.toString() ??
                      '',
                  amount: '${item['jye'] ?? ''}',
                  // Raw API ledger balance. It is not a per-row display value:
                  // transfer rows repeat a batch snapshot, and the official
                  // web table only shows the current balance on its first row.
                  balance: '${item['ye'] ?? ''}',
                  type: '${item['jylxm'] ?? ''}',
                  terminal: '${item['zd'] ?? ''}',
                ),
              );
            }
          }
        } else {
          txnError = '交易流水查询失败 (HTTP ${tr.statusCode})';
        }
      } catch (e, stackTrace) {
        talker.error('一卡通流水异常', e.runtimeType, stackTrace);
        txnError = '交易流水查询失败';
      }

      return YktDetailResult(
        balance: balance,
        transactions: transactions,
        txnError: txnError,
      );
    } finally {
      session.close();
    }
  }
}
