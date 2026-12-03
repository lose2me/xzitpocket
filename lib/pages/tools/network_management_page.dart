import 'dart:async';

import 'package:flutter_miuix/miuix.dart';

import '../../ui/app_theme.dart';

import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:flutter/widgets.dart';

import '../../services/cas_service.dart';
import '../../services/netauth_service.dart';
import '../../services/preferences_storage.dart';
import '../../services/talker.dart';
import '../../services/tools_data_manager.dart';
import '../../utils/snackbar_helper.dart';
import '../../ui/app_components.dart';
import 'operator_binding_page.dart';

class NetworkManagementPage extends StatefulWidget {
  final NetAuthResult result;
  final String account;
  final String password;
  final PreferencesStorage preferencesStorage;

  const NetworkManagementPage({
    super.key,
    required this.result,
    required this.account,
    required this.password,
    required this.preferencesStorage,
  });

  @override
  State<NetworkManagementPage> createState() => _NetworkManagementPageState();
}

class _NetworkManagementPageState extends State<NetworkManagementPage> {
  late NetAuthInfo _info;
  late List<NetAuthDevice> _devices;
  String? _unbindingMac;

  @override
  void initState() {
    super.initState();
    _info = widget.result.info;
    _devices = widget.result.devices;
    unawaited(_load());
  }

  Future<void> _load({bool forceRefresh = false}) async {
    try {
      final manager = ToolsDataManager.instance;
      NetAuthResult? result;
      if (forceRefresh) {
        result = await manager.refreshNetAuth(
          widget.account,
          widget.password,
          widget.preferencesStorage,
        );
      } else {
        await manager.loadNetAuth(
          widget.account,
          widget.password,
          widget.preferencesStorage,
        );
        result = manager.netAuth;
      }
      if (!mounted) return;
      if (result == null) {
        showAppSnackBar(context, '刷新失败', severity: ToastSeverity.error);
        return;
      }
      final refreshed = result;
      final changed =
          !identical(refreshed.info, _info) ||
          !identical(refreshed.devices, _devices);
      setState(() {
        if (changed) {
          _info = refreshed.info;
          _devices = refreshed.devices;
        }
      });
    } on AuthException catch (e, stackTrace) {
      talker.error('网络管理详情刷新失败', e, stackTrace);
      if (mounted) {
        showAppSnackBar(context, e.message, severity: ToastSeverity.error);
      }
    } catch (e, stackTrace) {
      talker.error('网络管理详情况刷新异常', e, stackTrace);
      if (mounted) {
        showAppSnackBar(context, '刷新失败', severity: ToastSeverity.error);
      }
    }
  }

  Future<void> _unbind(NetAuthDevice device) async {
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: '解绑此设备？',
      message: '${device.mac} 将立即下线。',
      confirmLabel: '解绑',
    );
    if (!confirmed || !mounted) return;

    setState(() => _unbindingMac = device.mac);
    try {
      final msg = await NetAuthService().unbindMac(
        widget.account,
        widget.password,
        device.mac,
      );
      if (!mounted) return;
      showAppSnackBar(context, msg, severity: ToastSeverity.success);
      await _load(forceRefresh: true);
    } on AuthException catch (e, stackTrace) {
      talker.error('网络管理设备解绑失败', e, stackTrace);
      if (mounted) {
        showAppSnackBar(context, e.message, severity: ToastSeverity.error);
      }
    } catch (e, stackTrace) {
      talker.error('网络管理设备解绑异常', e, stackTrace);
      if (mounted) {
        showAppSnackBar(context, '解绑失败', severity: ToastSeverity.error);
      }
    } finally {
      if (mounted) setState(() => _unbindingMac = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;

    return AppPage(
      title: '网络管理',
      onRefresh: () => _load(forceRefresh: true),
      child: AppPageListView(
        maxWidth: AppLayout.resultMaxWidth,
        topPadding: AppSpacing.lg,
        bottomPadding: AppSpacing.xxl,
        children: [
          Text('账号信息', style: theme.textStyles.title3),
          const SizedBox(height: AppSpacing.md),
          AppAdaptiveGrid(
            children: [
              _buildMetricCell(theme, '套餐', _info.group),
              _buildMetricCell(theme, '状态', _info.status),
              _buildMetricCell(
                theme,
                '已用时长',
                '${_info.usedHours.toStringAsFixed(1)} 小时',
              ),
              _buildMetricCell(
                theme,
                '已用流量',
                '${_info.usedFlowGb.toStringAsFixed(2)} GB',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            '绑定设备 (${_devices.length}/${_info.maxDevices})',
            style: theme.textStyles.title3,
          ),
          const SizedBox(height: AppSpacing.md),
          if (_devices.isEmpty)
            const AppStateView(
              icon: PhosphorIconsRegular.wifiSlash,
              title: '暂无绑定设备',
            )
          else
            ..._devices.map((d) => _buildDeviceTile(theme, d)),
          const SizedBox(height: AppSpacing.xl),
          AppButton(
            variant: AppButtonVariant.secondary,
            onPress: () => Navigator.of(context).push(
              appRoute(
                name: AppRouteNames.operatorBinding,
                builder: (_) => OperatorBindingPage(
                  account: widget.account,
                  password: widget.password,
                ),
              ),
            ),
            prefix: const Icon(PhosphorIconsRegular.creditCard),
            child: const Text('绑定运营商'),
          ),
        ],
      ),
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

  Widget _buildDeviceTile(MiuixThemeData theme, NetAuthDevice device) {
    final isUnbinding = _unbindingMac == device.mac;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.listGap),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Icon(
              device.online
                  ? PhosphorIconsRegular.wifiHigh
                  : PhosphorIconsRegular.wifiSlash,
              color: device.online
                  ? theme.colors.primary
                  : theme.colors.onSurfaceSecondary,
              size: 20,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    device.mac,
                    style: theme.textStyles.title4.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFamily: 'monospace',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '${device.type}  ${device.ip}',
                    style: theme.textStyles.body2.copyWith(
                      color: theme.colors.onSurfaceSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.micro),
                  Text(
                    device.lastTime,
                    style: theme.textStyles.body2.copyWith(
                      color: theme.colors.onSurfaceSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (isUnbinding)
              const SizedBox(
                width: 18,
                height: 18,
                child: MiuixCircularProgressIndicator(size: 20),
              )
            else
              AppIconButton(
                icon: PhosphorIconsRegular.linkBreak,
                onPress: () => _unbind(device),
                tooltip: '解绑',
                size: AppButtonSize.xs,
              ),
          ],
        ),
      ),
    );
  }
}
