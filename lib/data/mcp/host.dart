import '../../domain/values.dart';
import '../../platform/device.dart';
import '../model.dart';
import '../services.dart';
import 'local.dart';
import 'session.dart';

class LocalAccess {
  const LocalAccess({
    this.token = '',
    this.details = false,
    this.write = false,
  });
  final String token;
  final bool details, write;

  factory LocalAccess.read(Json data) => LocalAccess(
    token: data.str('token'),
    details: data.flag('details'),
    write: data.flag('write'),
  );

  Json record() => {'token': token, 'details': details, 'write': write};
}

/// The listener lives with the open database. A write still requires an
/// approval on a visible screen and a matching schedule revision.
class McpHost {
  McpHost(this._app, {this.port = LocalMcp.defaultPort});
  final AppModel _app;
  final int port;
  static const _key = 'mcp.local';
  LocalMcp? _server;
  LocalMcp? get server => _server;
  ApproveChange? approve;
  Future<void>? _restoring;
  int _generation = 0;

  Future<LocalAccess> read() async =>
      LocalAccess.read(await _app.secrets.read(_key));

  Future<void> save(LocalAccess access) =>
      _app.secrets.write(_key, access.record());

  Future<void> get ready => _restoring ?? Future.value();
  Future<void> restore() =>
      _restoring ??= _restore().whenComplete(() => _restoring = null);

  Future<void> _restore() async {
    if (!_app.prefs.flag('mcpEnabled') || server != null) return;
    final generation = _generation;
    try {
      final saved = await read();
      if (saved.token.isNotEmpty && generation == _generation) {
        await _start(saved);
      }
    } on Exception {
      // Never retry a failed bind with a later, unconfirmed settings draft.
    }
    if (generation == _generation && server == null) {
      _app.put('mcpEnabled', false);
    }
  }

  Future<void> enable(LocalAccess access) async {
    final generation = _generation;
    await ready;
    if (generation != _generation || server != null) return;
    final secured = LocalAccess(
      token: access.token.isEmpty ? newId() : access.token,
      details: access.details,
      write: access.write,
    );
    await save(secured);
    if (generation != _generation) return;
    await _start(secured);
    if (_server != null) _app.put('mcpEnabled', true);
  }

  Future<void> _start(LocalAccess access) async {
    if (!_app.onboarded || !NexioSession.accepted(_app.prefs)) {
      throw const FormatException('请先同意隐私政策');
    }
    final generation = _generation;
    final listener = await LocalMcp.start(
      McpSession(
        _app,
        privateDetails: access.details,
        approve: access.write ? _requestApproval : null,
      ),
      port: port,
      token: access.token,
    );
    if (generation != _generation) return listener.stop();
    _server = listener;
    if (Device.android) {
      try {
        await _app.device.call<void>('mcpForeground', true);
      } on Exception {
        await close();
        throw const FormatException('无法启动本地 MCP 服务');
      }
    }
  }

  Future<bool> _requestApproval(String text) {
    final ask = approve;
    if (ask == null) throw const FormatException('请在设备上打开 MCP 服务页确认');
    return ask(text);
  }

  Future<void> disable() async {
    final stopped = close();
    _app.put('mcpEnabled', false);
    await stopped;
  }

  Future<void> close() async {
    _generation++;
    final local = _server;
    _server = null;
    if (local == null) return;
    await local.stop();
    if (Device.android) await _app.device.call<void>('mcpForeground', false);
  }
}
