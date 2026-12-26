import 'dart:convert';
import '../../domain/schedule.dart';
import '../../domain/values.dart';
import '../network.dart';
import '../transfer.dart';
import 'session.dart';

class CloudMcpConfig {
  const CloudMcpConfig({
    this.address = '',
    this.token = '',
    this.enabled = false,
  });
  final String address, token;
  final bool enabled;

  static const storageKey = 'mcp.cloud';
  factory CloudMcpConfig.read(Json data) => CloudMcpConfig(
    address: data.str('address'),
    token: data.str('token'),
    enabled: data.flag('enabled'),
  );

  Json? record() => !enabled && address.isEmpty && token.isEmpty
      ? null
      : {'address': address, 'token': token, 'enabled': enabled};

  Uri get endpoint {
    final url = Uri.tryParse(address.trim());
    if (address.length > 2048 ||
        url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasQuery ||
        url.hasFragment ||
        !const {'', '/', '/mcp'}.contains(url.path)) {
      throw const FormatException('请填写完整的 HTTPS MCP 地址，路径应为 /mcp');
    }
    return url.replace(path: '/mcp');
  }
}

typedef CloudStatus = ({bool hasSchedule, int revision});

/// Bound to the original endpoint and credential. Confirmation never resends
/// the timetable, even when the result of a previous request was lost.
class CloudPreview {
  CloudPreview._(this._cloud, this._pending, this.before, this.count);
  final CloudMcp _cloud;
  String? _pending;
  final CloudStatus before;
  final int count;

  Future<CloudStatus> confirm() async {
    final id = _pending;
    if (id == null) throw const FormatException('请重新生成上传预览');
    _pending = null;
    await _cloud._initialize();
    final reply = await _cloud._tool(CloudMcp._uploadTool(before), {
      'confirm': true,
      'pending_id': id,
    });
    final status = CloudMcp._status(reply);
    if (reply['ok'] != true ||
        !status.hasSchedule ||
        status.revision <= before.revision) {
      throw const FormatException('云端没有确认保存结果，请刷新状态后再试');
    }
    return status;
  }
}

/// Stateless JSON MCP used by personal timetable servers. Opening settings
/// and editing credentials are offline operations.
class CloudMcp {
  CloudMcp(CloudMcpConfig config, {this.network = const Network()})
    : _token = config.token.trim() {
    if (!config.enabled) throw const FormatException('云端连接已关闭');
    _endpoint = config.endpoint;
    if (!RegExp(r'^[\x21-\x7e]{0,4096}$').hasMatch(_token)) {
      throw const FormatException('Token 格式不正确');
    }
  }

  final Network network;
  final String _token;
  late final Uri _endpoint;
  int _requestId = 0;
  String _version = McpSession.versions.first;
  static const _invalid = FormatException('服务器没有返回有效的 MCP 响应');
  static const _syncTool = 'get_sync_status';
  static String _uploadTool(CloudStatus status) =>
      status.hasSchedule ? 'update_schedule_file' : 'import_schedule_file';

  Future<CloudStatus> inspect() async {
    await _initialize();
    final list = await _rpc('tools/list');
    if (!objects(list['tools']).any((item) => item['name'] == _syncTool)) {
      throw const FormatException('该服务器不提供个人课表云状态工具');
    }
    return _status(await _tool(_syncTool));
  }

  Future<CloudPreview> preview(Schedule schedule) async {
    final content = FileFormat.json.encode(schedule);
    if (utf8.encode(content).length > 2 * 1024 * 1024) {
      throw const FormatException('课表超过 2 MiB');
    }
    final count = schedule.courseCount;
    await _initialize();
    final before = _status(await _tool(_syncTool));
    final reply = await _tool(_uploadTool(before), {
      'filename': '手机课表.json',
      'content': content,
      'expected_revision': before.revision,
    });
    final id = reply.str('pendingId');
    if (reply['requiresConfirmation'] != true ||
        reply['baseRevision'] != before.revision ||
        id.length < 8 ||
        id.length > 256) {
      throw const FormatException('云端预览无效或版本已变化，请重新生成预览');
    }
    return CloudPreview._(this, id, before, count);
  }

  static CloudStatus _status(Json result) {
    final hasSchedule = result['hasSchedule'];
    final revision = result['revision'];
    if (hasSchedule is! bool || revision is! int || revision < 0) {
      throw _invalid;
    }
    return (hasSchedule: hasSchedule, revision: revision);
  }

  Future<void> _initialize() async {
    final info = await _rpc('initialize', {
      'protocolVersion': _version,
      'capabilities': <String, dynamic>{},
      'clientInfo': {'name': 'nexio-flutter-cloud-control', 'version': '1.0'},
    });
    final version = info.str('protocolVersion');
    if (!McpSession.versions.contains(version)) {
      throw const FormatException('服务器返回不支持的协议版本');
    }
    _version = version;
    await _rpc('notifications/initialized');
  }

  static Json _parse(String source) {
    try {
      if (jsonDecode(source) case final Json data) return data;
    } on FormatException {
      // Never propagate response text, including parser excerpts.
    }
    throw _invalid;
  }

  Future<Json> _tool(String name, [Json arguments = const {}]) async {
    final result = await _rpc('tools/call', {
      'name': name,
      'arguments': arguments,
    });
    if (result['isError'] == true) {
      throw const FormatException('云端拒绝操作，请检查课表格式或重新预览');
    }
    if (result['structuredContent'] case final Json data) return data;
    final text = objects(
      result['content'],
    ).where((c) => c['type'] == 'text').firstOrNull;
    return _parse(text?.str('text') ?? '');
  }

  Future<Json> _rpc(String method, [Json params = const {}]) async {
    final notification = method == 'notifications/initialized';
    final id = ++_requestId;
    final String response;
    try {
      response = await network.request(
        _endpoint,
        method: 'POST',
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Accept': 'application/json, text/event-stream',
          'MCP-Protocol-Version': _version,
          if (_token.isNotEmpty) 'Authorization': 'Bearer $_token',
        },
        body: jsonEncode({
          'jsonrpc': '2.0',
          if (!notification) 'id': id,
          'method': method,
          'params': params,
        }),
        limit: 1024 * 1024,
      );
    } on NetworkStatus catch (e) {
      throw FormatException(switch (e.code) {
        401 || 403 => '云端鉴权失败，请检查地址、Token 和服务器配置',
        >= 300 && < 400 => '为保护 Token，拒绝服务器重定向，请填写最终 HTTPS 地址',
        _ => '操作失败，请检查连接、Token 或云端版本后重试',
      });
    } on Exception {
      throw const FormatException('无法连接云端 MCP，请检查网络与 HTTPS 证书');
    }
    if (notification) return const {};
    final envelope = _parse(response);
    if (envelope['jsonrpc'] != '2.0' ||
        envelope['id'] != id ||
        envelope.containsKey('error') ||
        envelope['result'] is! Json) {
      throw _invalid;
    }
    return envelope['result'] as Json;
  }
}
