import '../domain/values.dart';
import '../platform/secrets.dart';
import 'backups.dart';
import 'network.dart';

typedef WebDavFields = ({
  String server,
  String path,
  String user,
  String password,
});

/// Scoped to the backup screens. A draft can be reopened, but only a
/// successfully tested account can be used to refresh cloud history.
class WebDavSettings {
  WebDavSettings(this._secrets);

  static const _key = 'webdav';
  static const defaults = (
    server: 'https://dav.jianguoyun.com/dav/',
    path: WebDavBackups.defaultPath,
    user: '',
    password: '',
  );
  final SecretStore _secrets;
  WebDavFields _fields = defaults;
  WebDavFields get fields => _fields;
  bool get configured =>
      fields.server.isNotEmpty &&
      fields.user.isNotEmpty &&
      fields.password.isNotEmpty;
  bool _verified = false;
  bool get verified => _verified;
  DateTime? _lastOperation;
  DateTime? get lastOperation => _lastOperation;
  bool _dirty = false;

  Future<void> load() async {
    final record = await _secrets.read(_key);
    if (record.isEmpty) return;
    _fields = (
      server: record.str('server'),
      path: record.str('path'),
      user: record.str('user'),
      password: record.str('password'),
    );
    _verified = configured && record.flag('verified');
    _lastOperation = DateTime.tryParse(record.str('lastOperation'));
  }

  void edit(WebDavFields next) {
    if (_fields == next) return;
    if (fields.server != next.server ||
        fields.user != next.user ||
        fields.path != next.path) {
      _lastOperation = null;
    }
    _fields = next;
    _verified = false;
    _dirty = true;
  }

  WebDavBackups client(Network transport) => WebDavBackups(
    fields.server,
    fields.user,
    fields.password,
    path: fields.path,
    client: transport,
  );

  void setVerified(bool connected) {
    if (_verified == connected) return;
    _verified = connected;
    _dirty = true;
  }

  Future<void> recordOperation(DateTime time) async {
    _lastOperation = time;
    _dirty = true;
    await save();
  }

  Future<void> save() async {
    if (!_dirty) return;
    final snapshot = (_fields, _verified, _lastOperation);
    await _secrets.write(
      _key,
      fields == defaults
          ? null
          : {
              'server': fields.server,
              'path': fields.path,
              'user': fields.user,
              'password': fields.password,
              'verified': _verified,
              if (_lastOperation != null)
                'lastOperation': _lastOperation!.toIso8601String(),
            },
    );
    if (snapshot == (_fields, _verified, _lastOperation)) _dirty = false;
  }

  Future<void> forget() async {
    await _secrets.write(_key, null);
    _fields = defaults;
    _lastOperation = null;
    _verified = _dirty = false;
  }
}
