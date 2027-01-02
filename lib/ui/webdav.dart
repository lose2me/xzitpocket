import 'dart:async';
import '../data/dav.dart';
import '../data/network.dart';
import '../data/webdav_settings.dart';
import 'backup_restore.dart';
import 'kit.dart';
import 'operation.dart';

enum _Task { probe, download, restore }

// Replacing a whole detail pane removes its routes without popping them.
void saveWebDavDraft(WebDavSettings settings, ValueChanged<String>? report) {
  unawaited(
    settings.save().catchError((Object error) {
      report?.call(messageFor(error));
    }),
  );
}

/// Search enters the editor without loading the backup directory. A normal
/// entry from BackupPage uses the settings already owned by that page.
class StoredWebDavPage extends StatefulWidget {
  const StoredWebDavPage({
    super.key,
    required this.embedded,
    required this.onFailure,
  });
  final bool embedded;
  final ValueChanged<String> onFailure;

  @override
  State<StoredWebDavPage> createState() => _StoredWebDavState();
}

class _StoredWebDavState extends State<StoredWebDavPage> {
  late final WebDavSettings settings;
  late final Future<void> load;

  @override
  void initState() {
    super.initState();
    final model = context.read;
    settings = WebDavSettings(model.secrets);
    load = settings.load();
  }

  @override
  void dispose() {
    saveWebDavDraft(settings, widget.onFailure);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: load,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.done &&
          !snapshot.hasError) {
        return WebDavPage(settings: settings, embedded: widget.embedded);
      }
      return PageShell(
        'WebDAV 云同步',
        embedded: widget.embedded,
        children: [
          if (snapshot.error case final error?)
            Text(context.tr(messageFor(error)))
          else
            const Center(child: CircularProgressIndicator()),
        ],
      );
    },
  );
}

class WebDavPage extends StatefulWidget {
  const WebDavPage({
    super.key,
    required this.settings,
    this.transport,
    this.embedded = false,
  });
  final bool embedded;
  final WebDavSettings settings;
  final Network? transport;

  @override
  State<WebDavPage> createState() => _WebDavPageState();
}

class _WebDavPageState extends State<WebDavPage> {
  WebDavSettings get settings => widget.settings;
  late final address = TextEditingController(text: settings.fields.server);
  late final folder = TextEditingController(text: settings.fields.path);
  late final user = TextEditingController(text: settings.fields.user);
  late final password = TextEditingController(text: settings.fields.password);
  final scope = NetworkScope();
  _Task? task;
  String? status;
  bool failed = false;

  @override
  void dispose() {
    scope.close();
    for (final c in [address, folder, user, password]) {
      c.dispose();
    }
    super.dispose();
  }

  void edit({bool server = false}) {
    if (server) password.clear();
    settings.edit((
      server: address.text.trim(),
      path: folder.text.trim(),
      user: user.text.trim(),
      password: password.text,
    ));
    setState(() {
      failed = false;
      status = null;
    });
  }

  Future<void> run(_Task action) async {
    if (task != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      task = action;
      status = null;
      failed = false;
    });
    final fields = settings.fields;
    bool active() =>
        mounted &&
        ModalRoute.isCurrentOf(context) == true &&
        settings.fields == fields;
    try {
      final dav = settings.client(widget.transport ?? Network(scope: scope));
      if (action == _Task.probe) {
        final exists = await dav.connect();
        if (!active()) return;
        settings.setVerified(true);
        status = exists ? '连接成功' : '连接成功（目录将自动创建）';
        await settings.save();
      } else {
        final files = await dav.list();
        if (!active()) return;
        if (files.isEmpty) throw const DavException('云端没有备份文件');
        final latest = files.first;
        final data = await dav.read(latest);
        if (!active() || !mounted) return;
        settings.setVerified(true);
        setState(() => task = _Task.restore);
        final restored = await restoreBackup(context, data, file: latest);
        if (!mounted) return;
        if (restored) {
          await settings.recordOperation(context.read.clock());
          status = '恢复成功';
        }
      }
    } on Exception catch (e) {
      if (!active()) return;
      if (action == _Task.probe ||
          e is NetworkStatus && (e.code == 401 || e.code == 403)) {
        settings.setVerified(false);
      }
      failed = true;
      status = switch (e) {
        NetworkStatus(code: 401) => '认证失败，请检查用户名和密码',
        NetworkStatus(code: 403) => '无访问权限，请检查账号权限或备份路径',
        _ => messageFor(e),
      };
    } finally {
      if (mounted) setState(() => task = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = settings.configured;
    final busy = task != null;
    final connected = settings.verified;
    final enabled = ready && !busy;
    final stamp = settings.lastOperation;
    final secondary = TextStyle(
      fontSize: 14,
      height: 1.55,
      letterSpacing: 0,
      color: context.summaryColor,
    );
    final message =
        status ??
        (task == _Task.probe
            ? '正在连接…'
            : ready
            ? '暂无操作记录'
            : '请先配置服务器信息');
    final detail = !ready
        ? context.tr('配置后即可使用云同步功能')
        : stamp == null
        ? context.tr('从未操作')
        : context.fmt('上次操作：%s', [
            '${stamp.iso} ${digits(stamp.hour)}:${digits(stamp.minute)}',
          ]);
    return PageShell(
      'WebDAV 云同步',
      embedded: widget.embedded,
      actions: [
        PageAction(
          connected ? NexioSymbol.ok : NexioSymbol.play,
          connected ? '已连接' : '测试连接',
          busy ? null : () => run(_Task.probe),
          color: connected ? const Color(0xff4caf50) : null,
        ),
      ],
      floatingBottom: true,
      bottom: pageButton(
        context,
        context.tr(switch (task) {
          _Task.download => '读取备份…',
          _Task.restore => '恢复中…',
          _ => '立即恢复',
        }),
        onPressed: enabled ? () => run(_Task.download) : null,
      ),
      children: [
        NexioSection(context.tr('服务器配置'), top: 7),
        AbsorbPointer(
          absorbing: busy,
          child: NexioCard(
            children: [
              EntryField(
                '服务器地址',
                address,
                hint: 'https://...',
                keyboard: TextInputType.url,
                maxLength: 1024,
                onChanged: (_) => edit(server: true),
              ),
              EntryField(
                '备份路径',
                folder,
                hint: '留空=根目录',
                maxLength: 512,
                onChanged: (_) => edit(),
              ),
              EntryField(
                '用户名',
                user,
                hint: '必填',
                maxLength: 256,
                onChanged: (_) => edit(),
              ),
              EntryField(
                '应用密码',
                password,
                obscure: true,
                hint: '必填',
                maxLength: 512,
                onChanged: (_) => edit(),
                onSubmitted: (_) => run(_Task.probe),
              ),
            ],
          ),
        ),
        gap,
        NexioCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                context.tr(message),
                style: secondary.copyWith(
                  color: failed
                      ? Theme.of(context).colorScheme.error
                      : connected
                      ? context.accent
                      : context.summaryColor,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(detail, style: secondary.copyWith(fontSize: 13)),
          ],
        ),
        for (final (heading, body) in [
          (
            '关联坚果云步骤：',
            '① 下载并安装坚果云客户端\n② 登录后前往「设置 → 第三方应用管理」获取应用密码\n③ 将应用密码填入上方「应用密码」',
          ),
          ('备份与恢复说明', '在「备份与同步」中选择备份到本机、云端或两者。点「立即恢复」可预览最新的云端备份，确认后再恢复。'),
        ])
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 26, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(heading),
                  style: TextStyle(
                    color: context.ink,
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                  ),
                ),
                smallGap,
                Text(context.tr(body), style: secondary.copyWith(fontSize: 13)),
              ],
            ),
          ),
      ],
    );
  }
}
