import 'dart:async';
import 'dart:io' show Platform;

import '../data/archive.dart';
import '../data/backups.dart';
import '../data/backup_folder.dart';
import '../domain/schedule.dart';
import '../data/network.dart';
import '../data/webdav_settings.dart';
import 'backup_restore.dart';
import 'webdav.dart';
import 'kit.dart';
import 'operation.dart';
import 'backup_history.dart';

extension on BackupDestination {
  String get label => switch (this) {
    BackupDestination.local => '本机',
    BackupDestination.cloud => '云端',
    BackupDestination.both => '两者都',
  };
}

class BackupPage extends StatefulWidget {
  const BackupPage({
    super.key,
    this.embedded = false,
    this.transport,
    this.onDraftError,
  });
  final ValueChanged<String>? onDraftError;
  final bool embedded;
  final Network? transport;
  @override
  State<BackupPage> createState() => _BackupState();
}

class _BackupState extends State<BackupPage> with Operation {
  LocalBackups? local;
  WebDavBackups? dav;
  late final server = WebDavSettings(context.read.secrets);
  NetworkScope _scope = NetworkScope();
  int _remoteRevision = 0;
  bool _editing = false;

  @override
  void dispose() {
    if (_editing) saveWebDavDraft(server, widget.onDraftError);
    _scope.close();
    super.dispose();
  }

  FolderBackups? folder, downloads;
  Backups? get localTarget => folder ?? downloads ?? local;
  bool folderSupported = false, folderUnavailable = false;
  List<(String, Backups)> localFiles = [];
  List<String> remoteFiles = [];
  BackupDestination destination = BackupDestination.local;
  bool single = false;
  Schedule? target;
  bool get singleMode => single && !destination.usesCloud;

  @override
  void initState() {
    super.initState();
    final m = context.read;
    final dir = m.files;
    if (dir != null) local = LocalBackups(dir);
    destination =
        BackupDestination.values
            .where((e) => e.name == m.prefs['backupDestination'])
            .firstOrNull ??
        BackupDestination.local;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        perform(() async {
          final state = await FolderBackups.status(m.device);
          if (!mounted) return;
          setState(() {
            folderSupported = state.supported;
            folder = state.folder;
            downloads = state.downloads;
          });
          await refreshLocal();
          if (!mounted || !m.persistent) return;
          await server.load();
          if (mounted) loadAccount();
        });
      }
    });
  }

  Future<void> refreshLocal() async {
    final snapshots = await local?.list() ?? [];
    final external = <String, FolderBackups>{};
    var unavailable = false;
    // A user may grant access to the default download folder. Prefer that
    // grant for matching names and keep the private restore snapshots.
    for (final source in [downloads, folder].nonNulls) {
      try {
        for (final name in await source.list()) {
          external[name] = source;
        }
      } on Exception {
        if (source == localTarget) unavailable = true;
      }
    }
    if (!mounted) return;
    setState(() {
      localFiles = [
        for (final name in snapshots) (name, local!),
        for (final file in external.entries) (file.key, file.value),
      ];
      folderUnavailable = unavailable;
    });
  }

  Future<void> refresh() async {
    await refreshLocal();
    if (!mounted) return;
    unawaited(refreshRemote());
  }

  void loadAccount() {
    _scope.close();
    _scope = NetworkScope();
    setState(() {
      remoteFiles = [];
      dav = server.verified
          ? server.client(widget.transport ?? Network(scope: _scope))
          : null;
    });
    unawaited(refreshRemote());
  }

  // A slow server must not block local actions. Replacing the account or
  // creating a backup invalidates any older directory listing.
  Future<void> refreshRemote() async {
    final revision = ++_remoteRevision;
    final client = dav;
    if (client == null) return;
    try {
      final files = await client.list();
      if (mounted && revision == _remoteRevision) {
        setState(() => remoteFiles = files);
      }
    } on Exception catch (error) {
      if (mounted && revision == _remoteRevision) {
        context.toast(messageFor(error));
      }
    }
  }

  void setDestination(BackupDestination next) {
    context.read.put('backupDestination', next.name);
    setState(() => destination = next);
  }

  Future<void> configureFolder() async {
    final previous = folder;
    if (previous != null) {
      final action = await choose(context, previous.label, {
        0: '更换备份文件夹',
        1: '停止使用此文件夹',
      }, literalTitle: true);
      if (action == null || !mounted) return;
      if (action == 1) {
        if (!await confirm(
              context,
              '停止使用此文件夹',
              downloads == null
                  ? '保留文件夹内的所有备份。之后的本机备份将保存在应用内。'
                  : context.fmt('保留文件夹内的所有备份。之后的本机备份将保存到 %s。', [
                      downloads!.label,
                    ]),
              ok: '确定',
            ) ||
            !mounted) {
          return;
        }
        await previous.forget();
        if (!mounted) return;
        setState(() {
          folder = null;
          folderUnavailable = false;
        });
        await refreshLocal();
        return;
      }
    }
    final next = await FolderBackups.choose(
      context.read.device,
      chooseFrom: (options) async {
        if (!mounted) return null;
        return choose(context, '选择一个备份文件夹', options, literalOptions: true);
      },
    );
    if (next == null || !mounted) return;
    setState(() {
      folder = next;
      folderUnavailable = false;
    });
    setDestination(BackupDestination.local);
    await refreshLocal();
  }

  Future<bool> connect() async {
    final previous = context.read.schedule;
    _editing = true;
    await context.push<void>(
      WebDavPage(settings: server, transport: widget.transport),
    );
    if (!mounted) return false;
    _editing = false;
    await server.save();
    if (!mounted) return false;
    loadAccount();
    if (context.read.schedule != previous) {
      setState(() => target = null);
      await refreshLocal();
    }
    if (!mounted) return false;
    if (dav == null && destination.usesCloud) {
      setDestination(BackupDestination.local);
    }
    return dav != null;
  }

  Future<void> disconnect() async {
    await server.forget();
    if (!mounted) return;
    if (destination.usesCloud) setDestination(BackupDestination.local);
    loadAccount();
  }

  Future<void> chooseDestination(BackupDestination value) async {
    if (value.usesCloud && dav == null && !await connect()) return;
    if (mounted) setDestination(value);
  }

  Future<void> save({bool exportOnly = false}) async {
    if (!exportOnly && destination.usesCloud && dav == null) {
      // The configuration page can also restore a different schedule.
      // Returning from it must never upload the resulting library.
      await connect();
      return;
    }
    final m = context.read;
    final s = m.library.schedules.contains(target) ? target! : m.schedule;
    final archive = singleMode
        ? Archive(Library(schedules: [s]), single: true)
        : Archive(m.library);
    if (exportOnly) {
      final exported = await m.device.exportText(
        backupName(m.clock(), archive),
        archive.encode(),
      );
      if (mounted && exported) context.toast('导出成功');
      return;
    }
    final store = localTarget;
    final saved = await destination.save(archive, local: store, cloud: dav);
    if (!mounted) return;
    setState(() {
      if (saved.local?.name case final name?) {
        localFiles.insert(0, (name, store!));
        folderUnavailable = false;
      }
      if (saved.cloud?.name case final name?) {
        _remoteRevision++;
        remoteFiles.insert(0, name);
      }
    });
    if (saved.cloud?.name != null) await server.recordOperation(m.clock());
    if (!mounted) return;
    String status(BackupWrite write, String ok, String failed) {
      final error = write.error;
      return error == null
          ? context.tr(ok)
          : context.fmt(failed, [context.tr(messageFor(error))]);
    }

    final messages = [
      if (saved.local case final local?) status(local, '本机：备份成功', '本机：备份失败 %s'),
      if (saved.cloud case final cloud?) status(cloud, '云端：备份成功', '云端：备份失败 %s'),
    ];
    context.toast(messages.join('\n'), longDuration: true);
  }

  Future<void> restore(Archive archive, {String? remote}) async {
    if (!mounted ||
        !await restoreBackup(context, archive, file: remote) ||
        !mounted) {
      return;
    }
    if (remote != null) await server.recordOperation(context.read.clock());
    if (!mounted) return;
    setState(() => target = null);
    await refresh();
  }

  Future<void> chooseFile() async {
    final value = await context.read.device.pickText();
    if (value != null && mounted) await restore(Archive.decode(value));
  }

  Future<void> manage(String file, Backups store, BackupAction action) async {
    final device = context.read.device;
    if (action == BackupAction.restore) {
      return restore(
        await store.read(file),
        remote: store == dav ? file : null,
      );
    }
    if (action == BackupAction.export) {
      final data = await store.read(file);
      if (await device.exportText(file, data.encode()) && mounted) {
        context.toast('导出成功');
      }
      return;
    }
    if (await confirm(
      context,
      '删除备份',
      context.fmt(
        store == dav ? '确定删除云端备份 %s 吗？此操作无法撤销。' : '确定删除本机备份 %s 吗？此操作无法撤销。',
        [backupLabel(file)],
      ),
      ok: '删除',
      destructive: true,
    )) {
      await store.remove(file);
      if (mounted && store == dav) {
        await server.recordOperation(context.read.clock());
      }
      await refresh();
      if (mounted) context.toast('删除成功');
    }
  }

  String folderSummary(bool harmony) {
    if (folderUnavailable) return context.tr('请重新选择备份文件夹');
    if (folder case final selected?) {
      return "${context.tr('已授权')} ${selected.label}";
    }
    if (downloads case final directory?) {
      return context.fmt('未授权，备份仍保存到 %s，重装后需重新授权才能自动读取', [directory.label]);
    }
    return context.tr(
      harmony
          ? '在上级目录右上角选择「多选」，再勾选子文件夹。可通过「另存为文件」新建文件夹。'
          : '应用内备份随卸载清除，可选择系统文件夹长期保存',
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final harmony = Platform.operatingSystem == 'ohos';
    final current = m.library.schedules.contains(target) ? target! : m.schedule;
    final all = [...localFiles, for (final name in remoteFiles) (name, dav!)]
      ..sort((a, b) => Backups.newestFirst(a.$1, b.$1));
    final hint = switch (destination) {
      BackupDestination.local => '将写入本机存储',
      BackupDestination.cloud => '将上传到 WebDAV',
      BackupDestination.both => '将同时写入本机和 WebDAV',
    };
    return PageShell(
      '备份与同步',
      embedded: widget.embedded,
      floatingBottom: true,
      bottom: pageButton(
        context,
        context.tr(busy ? '处理中…' : '立即备份'),
        onPressed: busy ? null : () => perform(save),
      ),
      children: [
        BackupStatus(
          latest: all.firstOrNull?.$1,
          local: localFiles.length,
          cloud: remoteFiles.length,
          refresh: () => perform(refresh),
        ),
        NexioSection(context.tr('备份')),
        NexioCard(
          children: [
            OptionTile(
              '备份到',
              destination,
              {
                for (final choice in BackupDestination.values)
                  choice: choice.label,
              },
              (value) => perform(() => chooseDestination(value)),
              subtitle: hint,
            ),
            OptionTile<bool>(
              '备份模式',
              singleMode,
              const {false: '全部备份', true: '单独课表'},
              destination.usesCloud
                  ? null
                  : (value) => setState(() => single = value),
              subtitle: destination.usesCloud ? '云端备份固定为全部课表' : null,
            ),
            OptionTile<Schedule>(
              '选择课表',
              current,
              {for (final s in m.library.schedules) s: s.name},
              singleMode ? (value) => setState(() => target = value) : null,
              subtitle: singleMode ? null : '全部备份模式下无需选择',
              literalOptions: true,
            ),
          ],
        ),
        NexioSection(context.tr('备份历史')),
        BackupHistory(
          all,
          onAction: (name, store, action) =>
              perform(() => manage(name, store, action)),
        ),
        NexioSection(context.tr('其他操作')),
        NexioCard(
          children: [
            NexioTile(
              context.tr('WebDAV 云同步'),
              subtitle:
                  dav?.base.host ??
                  context.tr(server.configured ? '已保存，请测试连接' : '配置服务器地址与应用密码'),
              onTap: () => perform(connect),
            ),
            if (server.fields != WebDavSettings.defaults)
              NexioTile(context.tr('断开连接'), onTap: () => perform(disconnect)),
            if (folderSupported)
              NexioTile(
                context.tr('备份文件夹'),
                subtitle: folderSummary(harmony),
                onTap: () => perform(configureFolder),
              ),
            if (!folderSupported || harmony)
              NexioTile(
                context.tr('另存为文件'),
                subtitle: context.tr(
                  folderSupported ? '选择保存位置' : '本机备份随卸载清除，可另存到系统文件夹',
                ),
                onTap: () => perform(() => save(exportOnly: true)),
              ),
            NexioTile(
              context.tr('从文件恢复'),
              subtitle: context.tr('从其他位置选择备份文件进行恢复'),
              onTap: () => perform(chooseFile),
            ),
          ],
        ),
      ],
    );
  }
}
