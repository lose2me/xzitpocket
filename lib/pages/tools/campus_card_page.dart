import 'dart:async';

import 'package:flutter_miuix/miuix.dart';

import '../../ui/app_theme.dart';

import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:flutter/widgets.dart';

import '../../services/cas_service.dart';
import '../../services/preferences_storage.dart';
import '../../services/talker.dart';
import '../../services/tools_data_manager.dart';
import '../../services/ykt_service.dart';
import '../../utils/snackbar_helper.dart';
import '../../ui/app_components.dart';
import '../../ui/date_range_calendar_sheet.dart';

/// 卡内余额 = 最新一条流水的余额列。
///
/// 一卡通中心返回的余额是最后一次写卡时的快照，转账后或长时间没刷卡就还是旧值；
/// 流水里的余额列才是卡片当下的余额（未圈存的前置机流水记的是写卡前的余额，
/// 正好也是当前余额）。没有可用流水时退回中心返回的余额。
/// [txns] 需按时间倒序（最新在前）。
String yktCardBalance(String infoBalance, List<YktTransaction> txns) {
  if (txns.isEmpty) return infoBalance;
  final newest = txns.first.balance.trim();
  return newest.isEmpty ? infoBalance : newest;
}

/// 未圈存金额 = 已在前置机记账、但还没写进卡片的流水净额（需求 4）。
///
/// 支付宝转账、电费代扣这类操作先在「转帐前置机」记账，再到联网卡机刷一次
/// （圈存）才会写进卡片。写卡之前，这些流水的余额列仍停在刷卡前的余额上，
/// 也就是和当前余额相同；写卡之后余额就往前走了。所以从最新一条往前扫，
/// 只要流水来自前置机且余额仍等于当前余额，就还没圈存。金额可正可负：
/// 充值为正，代扣（电费等）为负。
/// [txns] 需按时间倒序（最新在前）。余额无法解析或无流水时返回占位 `--`。
String yktUncommittedAmount(String balance, List<YktTransaction> txns) {
  final balanceValue = double.tryParse(balance.trim());
  if (balanceValue == null || txns.isEmpty) return '--';
  var pending = 0.0;
  for (final txn in txns) {
    if (!txn.terminal.contains('前置机')) break;
    final ledger = double.tryParse(txn.balance.trim());
    if (ledger == null || (ledger - balanceValue).abs() > 0.005) break;
    pending += double.tryParse(txn.amount.trim()) ?? 0;
  }
  return '${pending.toStringAsFixed(2)} 元';
}

class CampusCardPage extends StatefulWidget {
  final YktDetailResult? result;
  final String studentId;
  final String password;
  final PreferencesStorage preferencesStorage;

  const CampusCardPage({
    super.key,
    this.result,
    required this.studentId,
    required this.password,
    required this.preferencesStorage,
  });

  @override
  State<CampusCardPage> createState() => _CampusCardPageState();
}

class _CampusCardPageState extends State<CampusCardPage> {
  static const _pageSize = 7;
  bool _isQuerying = false;
  bool _isRefreshing = false;
  bool _customRange = false;
  String? _loadError;
  final _scrollController = ScrollController();
  int _visibleCount = _pageSize;

  YktDetailResult? _result;
  List<YktTransaction> _txns = const [];
  bool _transactionsFailed = false;
  late DateTime _startDate;
  late DateTime _endDate;

  /// 卡内余额。只在拉到「至今」的全量流水时更新：按区间查询历史时不能拿
  /// 区间末尾那条流水当余额。
  String _balance = '';
  final _rangeCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final result = widget.result;
    if (result != null) _setResult(result);
    _endDate = DateTime.now();
    // 后台默认已按「选择全部」范围拉取，页面显示的默认范围与之一致。
    _startDate = studentHistoryStartDate(widget.studentId, today: _endDate);
    _rangeCtrl.text = _rangeText();
    _scrollController.addListener(_onScroll);
    if (result == null ||
        !PreferencesStorage.isCacheValid(
          widget.preferencesStorage.getYktCacheTime(),
          const Duration(minutes: 5),
        )) {
      unawaited(_refresh(showError: false));
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _rangeCtrl.dispose();
    super.dispose();
  }

  void _setResult(YktDetailResult result) {
    _result = result;
    _txns = sortYktTransactionsNewestFirst(result.transactions);
    _transactionsFailed = result.txnError != null;
    _balance = yktCardBalance(result.balance.balance, _txns);
    _visibleCount = _pageSize;
  }

  Future<void> _refresh({bool showError = true}) async {
    if (_isRefreshing || _isQuerying) return;
    setState(() {
      _isRefreshing = true;
      _loadError = null;
    });
    try {
      final manager = ToolsDataManager.instance;
      final connected = await manager.checkInternetAvailable();
      if (!mounted) return;
      if (!connected) {
        _showRefreshError('请连接网络后重试', showToast: showError);
        return;
      }
      final result = await manager.refreshYkt(
        widget.studentId,
        widget.password,
        widget.preferencesStorage,
      );
      if (!mounted) return;
      if (result == null) {
        _showRefreshError('一卡通数据加载失败', showToast: showError);
        return;
      }
      if (!identical(result, _result)) setState(() => _setResult(result));
    } on AuthException catch (e, stackTrace) {
      talker.error('一卡通详情刷新失败', e, stackTrace);
      if (mounted) _showRefreshError(e.message, showToast: showError);
    } catch (e, stackTrace) {
      talker.error('一卡通详情刷新异常', e, stackTrace);
      if (mounted) _showRefreshError('一卡通数据加载失败', showToast: showError);
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  void _showRefreshError(String message, {required bool showToast}) {
    _loadError = message;
    if (showToast) {
      showAppSnackBar(context, message, severity: ToastSeverity.error);
    }
  }

  // 滚动接近底部时，自动加载更多交易。
  void _onScroll() {
    if (!mounted || _visibleCount >= _txns.length) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 240) {
      setState(() {
        _visibleCount = (_visibleCount + _pageSize)
            .clamp(0, _txns.length)
            .toInt();
      });
    }
  }

  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _queryRange() async {
    if (_isQuerying || _isRefreshing) return;
    if (_startDate.isAfter(_endDate)) {
      showAppSnackBar(context, '开始日期不能晚于结束日期', severity: ToastSeverity.warning);
      return;
    }
    setState(() => _isQuerying = true);
    try {
      final result = await ToolsDataManager.instance.queryYktRange(
        widget.studentId,
        widget.password,
        start: _startDate,
        end: _endDate,
      );
      if (!mounted) return;
      if (result == null) {
        showAppSnackBar(context, '查询失败', severity: ToastSeverity.error);
        return;
      }
      setState(() {
        _txns = sortYktTransactionsNewestFirst(result.transactions);
        _transactionsFailed = result.txnError != null;
        _visibleCount = _pageSize;
      });
    } on AuthException catch (e, stackTrace) {
      talker.error('一卡通区间查询失败', e, stackTrace);
      if (mounted) {
        showAppSnackBar(context, e.message, severity: ToastSeverity.error);
      }
    } catch (e, stackTrace) {
      talker.error('一卡通区间查询异常', e, stackTrace);
      if (mounted) {
        showAppSnackBar(context, '查询失败', severity: ToastSeverity.error);
      }
    } finally {
      if (mounted) setState(() => _isQuerying = false);
    }
  }

  String _rangeText() {
    if (_startDate == _endDate) return _fmt(_startDate);
    return '${_fmt(_startDate)} ~ ${_fmt(_endDate)}';
  }

  Widget _buildRangeField(MiuixThemeData theme) {
    return AppTextField(
      controller: _rangeCtrl,
      hint: '请选择日期范围',
      readOnly: true,
      enabled: !_isQuerying && !_isRefreshing,
      textAlign: TextAlign.center,
      onTap: _pickRange,
      suffix: _isQuerying
          ? const Padding(
              padding: EdgeInsets.only(right: AppSpacing.xs),
              child: MiuixCircularProgressIndicator(size: 20),
            )
          : null,
    );
  }

  Future<void> _pickRange() async {
    final picked = await Navigator.of(context).push<(DateTime, DateTime)>(
      appRoute(
        name: '/tools/campus-card/date-range',
        fullscreenDialog: true,
        builder: (_) => AppDateRangeCalendarPage(
          initial: (_startDate, _endDate),
          minDate: studentHistoryStartDate(widget.studentId),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final (start, end) = picked;
    setState(() {
      _startDate = start;
      _endDate = end;
      _customRange = true;
      _visibleCount = _pageSize;
      _rangeCtrl.text = _rangeText();
    });
    // 选中日期后自动查询。
    await _queryRange();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final result = _result;

    return AppPage(
      title: '一卡通查询',
      onRefresh: _customRange ? _queryRange : _refresh,
      refreshing: _isRefreshing || _isQuerying,
      child: result == null
          ? AppPageBody(
              child: _isRefreshing
                  ? const Center(child: MiuixCircularProgressIndicator())
                  : AppStateView(
                      icon: PhosphorIconsRegular.warningCircle,
                      title: _loadError ?? '一卡通数据加载失败',
                      description: '点击右上角刷新重试',
                    ),
            )
          : _buildDetails(theme, result.balance),
    );
  }

  Widget _buildDetails(MiuixThemeData theme, YktBalanceResult bal) {
    return AppPageListView(
      maxWidth: AppLayout.resultMaxWidth,
      topPadding: AppSpacing.lg,
      bottomPadding: AppSpacing.xxl,
      controller: _scrollController,
      children: [
        Text('卡片信息', style: theme.textStyles.title3),
        const SizedBox(height: AppSpacing.md),
        AppAdaptiveGrid(
          children: [
            _buildMetricCell(theme, '卡号', bal.cardNo),
            _buildMetricCell(theme, '余额', '$_balance 元'),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        Row(
          children: [
            Text('交易明细', style: theme.textStyles.title4),
            const Spacer(),
            // 未圈存金额放在「交易明细」行右侧，不再单独占一块。
            Text(
              '未圈存金额 ${yktUncommittedAmount(_balance, _txns)}',
              style: theme.textStyles.body2.copyWith(
                color: theme.colors.onSurfaceSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _buildRangeField(theme),
        const SizedBox(height: AppSpacing.lg),
        if (_transactionsFailed)
          const AppStateView(
            icon: PhosphorIconsRegular.warningCircle,
            title: '交易流水查询失败',
            description: '点击右上角刷新重试',
          )
        else if (_txns.isNotEmpty) ...[
          for (final (index, transaction) in _txns.take(_visibleCount).indexed)
            _buildTxnTile(
              theme,
              transaction,
              // Matches the campus-card website: only the first row shows the
              // card's current balance, the rest have no balance column.
              remainder: index == 0 ? _balance : null,
            ),
          if (_visibleCount < _txns.length) ...[
            const SizedBox(height: AppSpacing.md),
            const Center(child: MiuixCircularProgressIndicator(size: 20)),
          ],
        ] else
          const AppStateView(
            icon: PhosphorIconsRegular.tray,
            title: '暂无交易',
            description: '该时间范围内没有交易记录',
          ),
      ],
    );
  }

  Widget _buildMetricCell(MiuixThemeData theme, String label, String value) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textStyles.body2.copyWith(
              color: theme.colors.onSurfaceSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            value,
            style: theme.textStyles.body1.copyWith(fontWeight: FontWeight.w600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildTxnTile(
    MiuixThemeData theme,
    YktTransaction t, {
    String? remainder,
  }) {
    final isNeg = t.amount.startsWith('-');
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.listGap),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.location.isNotEmpty ? t.location : t.type,
                    style: theme.textStyles.title4.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    t.time,
                    style: theme.textStyles.body2.copyWith(
                      color: theme.colors.onSurfaceSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${isNeg ? '' : '+'}${t.amount}',
                  style: theme.textStyles.body1.copyWith(
                    fontWeight: FontWeight.w600,
                    color: isNeg ? theme.colors.error : theme.semantic.success,
                  ),
                ),
                if (remainder != null && remainder.trim().isNotEmpty)
                  Text(
                    '余 $remainder',
                    style: theme.textStyles.body2.copyWith(
                      color: theme.colors.onSurfaceSecondary,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
