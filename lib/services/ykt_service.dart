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

typedef YktTransactionPage = ({List<YktTransaction> items, int? nextPage});

class YktDetailResult {
  final YktBalanceResult balance;
  final List<YktTransaction> transactions;
  final String? txnError;
  final int? nextPage;

  const YktDetailResult({
    required this.balance,
    required this.transactions,
    this.txnError,
    this.nextPage,
  });

  Map<String, dynamic> toJson() => {
    'balance': balance.toJson(),
    'transactions': transactions.map((t) => t.toJson()).toList(),
    'txnError': txnError,
    'nextPage': nextPage,
  };

  factory YktDetailResult.fromJson(Map<String, dynamic> j) => YktDetailResult(
    balance: YktBalanceResult.fromJson(j['balance'] as Map<String, dynamic>),
    transactions: (j['transactions'] as List)
        .map((t) => YktTransaction.fromJson(t as Map<String, dynamic>))
        .toList(),
    txnError: j['txnError'] as String?,
    nextPage: j['nextPage'] as int?,
  );
}

class YktService {
  YktService({CasService? casService})
    : _casService = casService ?? CasService();

  static const _portalEntry = '$myuBaseUrl/yikat-detail';
  final CasService _casService;

  Future<CasSession> _login(String username, String password) async {
    final serviceUrl = await _casService.discoverServiceUrl(_portalEntry);
    Future<CasSession> login(String service) => _casService.loginCas(
      username,
      password,
      serviceUrl: service,
      httpsRedirectHosts: {
        Uri.parse(casBaseUrl).host,
        Uri.parse(myuBaseUrl).host,
      },
    );

    try {
      return await login(serviceUrl);
    } on DioException catch (error) {
      final alternate = casServiceUrlFromMismatch(serviceUrl, error);
      if (alternate == null) rethrow;
      // A service ticket is single-use. Request a fresh one exactly once.
      return login(alternate);
    }
  }

  Future<YktDetailResult> getDetail(
    String username,
    String password, {
    String? start,
    String? end,
  }) async {
    final session = await _login(username, password);
    final dio = session.dio;
    final headers = {'Referer': _portalEntry};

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

      try {
        final firstPage = await _fetchTransactions(
          dio,
          start: fmt(startDate),
          end: fmt(endDate),
          page: 1,
        );
        return YktDetailResult(
          balance: balance,
          transactions: firstPage.items,
          nextPage: firstPage.nextPage,
        );
      } catch (e, stackTrace) {
        talker.error('一卡通流水异常', e.runtimeType, stackTrace);
        return YktDetailResult(
          balance: balance,
          transactions: const [],
          txnError: '交易流水查询失败',
        );
      }
    } finally {
      session.close();
    }
  }

  // 历史查询和翻页只读流水，不覆盖首页缓存或卡片当前余额。
  Future<YktTransactionPage> getTransactions(
    String username,
    String password, {
    required String start,
    required String end,
    required int page,
  }) async {
    final session = await _login(username, password);
    try {
      return await _fetchTransactions(
        session.dio,
        start: start,
        end: end,
        page: page,
      );
    } finally {
      session.close();
    }
  }

  Future<YktTransactionPage> _fetchTransactions(
    Dio dio, {
    required String start,
    required String end,
    required int page,
  }) async {
    const requestedSize = 50;
    final response = await dio.post(
      '$myuBaseUrl/api/yikat/consumerList',
      data: {
        'currentPage': page,
        'pageNumber': requestedSize,
        'kssj': start,
        'jssj': end,
        'jylx': '',
      },
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        responseType: ResponseType.json,
        headers: {'Referer': _portalEntry},
        validateStatus: (s) => s != null && s < 500,
      ),
    );
    final payload = response.data;
    final data = payload is Map ? payload['data'] : null;
    final rows = data is Map ? data['items'] : null;
    if (response.statusCode != 200 || data is! Map || rows is! List) {
      throw AuthException('交易流水查询失败');
    }
    // 兼容数字和数字字符串，拒绝门户忽略页码后重复返回第一页。
    int? number(String key) => int.tryParse(data[key]?.toString() ?? '');
    final current = number('currentPage') ?? page;
    final pageSize = number('pageSize') ?? requestedSize;
    final total = number('totalCount');
    if (current != page || pageSize <= 0) {
      throw AuthException('交易流水页码异常，请刷新重试');
    }
    final items = <YktTransaction>[];
    for (final item in rows) {
      if (item is! Map) throw AuthException('交易流水格式错误');
      final merchant = item['shdm']?.toString().trim() ?? '';
      final terminal = item['zd']?.toString() ?? '';
      items.add(
        YktTransaction(
          time: item['jysj']?.toString() ?? '',
          location: merchant.isNotEmpty ? merchant : terminal,
          amount: item['jye']?.toString() ?? '',
          balance: item['ye']?.toString() ?? '',
          type: item['jylxm']?.toString() ?? '',
          terminal: terminal,
        ),
      );
    }
    final more =
        items.isNotEmpty && total != null && current * pageSize < total;
    return (items: items, nextPage: more ? current + 1 : null);
  }
}
