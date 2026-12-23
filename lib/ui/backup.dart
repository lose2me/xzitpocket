import 'dart:io' show Platform;

import '../data/archive.dart';
import '../data/backups.dart';
import '../data/backup_folder.dart';
import '../domain/schedule.dart';
import 'kit.dart';
import 'operation.dart';
import 'backup_history.dart';

extension on BackupDestination {
  String get label => switch (this) {
    BackupDestination.local => '本机',
    BackupDestination.cloud => '云端',
    BackupDestination.both => '两者都',
    BackupDestination.other => '选择其他位置',
  };
}

class BackupPage extends StatefulWidget {
  const BackupPage({super.key, this.embedded = false});
  final bool embedded;
  @override
  State<BackupPage> createState() => _BackupState();
}

class _BackupState extends State<BackupPage> with Operation {
  LocalBackups? local;
  WebDavBackups? dav;
  FolderBackups? folder;
  bool folderSupported = false, folderUnavailable = false;
  List<String> localFiles = [], folderFiles = [], remoteFiles = [];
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
          });
          await refresh();
        });
      }
    });
  }

  Future<void> refreshLocal() async {
    final files = await local?.list() ?? [];
    if (!mounted) return;
    setState(() => localFiles = files);
    try {
      final external = await folder?.list() ?? [];
      if (mounted) {
        setState(() {
          folderFiles = external;
          folderUnavailable = false;
        });
      }
    } on Exception {
      // A provider may be offline or the grant may have been revoked.
      // Keep private snapshots and WebDAV history accessible.
      if (mounted) {
        setState(() {
          folderFiles = [];
          folderUnavailable = true;
        });
      }
    }
  }

  Future<void> refresh() async {
    await refreshLocal();
    if (!mounted) return;
    final remote = await dav?.list() ?? [];
    if (mounted) setState(() => remoteFiles = remote);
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
              '保留文件夹内的所有备份。之后的本机备份将保存在应用内。',
              ok: '确定',
            ) ||
            !mounted) {
          return;
        }
        await previous.forget();
        if (!mounted) return;
        setState(() {
          folder = null;
          folderFiles = [];
          folderUnavailable = false;
        });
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
      folderFiles = [];
      folderUnavailable = false;
    });
    setDestination(BackupDestination.local);
    await refreshLocal();
  }

  Future<bool> connect() async {
    final client = await context.push<WebDavBackups>(_ServerPage());
    if (!mounted || client == null) return false;
    setState(() {
      dav = client;
      remoteFiles = [];
    });
    await refresh();
    return true;
  }

  Future<void> chooseDestination(BackupDestination value) async {
    if (value.usesCloud && dav == null && !await connect()) return;
    if (mounted) setDestination(value);
  }

  Future<void> save({bool exportOnly = false}) async {
    if (!exportOnly &&
        destination.usesCloud &&
        dav == null &&
        !await connect()) {
      return;
    }
    if (!mounted) return;
    final m = context.read;
    final s = m.library.schedules.contains(target) ? target! : m.schedule;
    final archive = singleMode
        ? Archive(Library(schedules: [s]), single: true)
        : Archive(m.library);
    if (exportOnly || destination == BackupDestination.other) {
      if (!await m.device.exportText(
        backupName(m.clock(), archive),
        archive.encode(),
      )) {
        return;
      }
    } else {
      final saved = await destination.save(
        archive,
        local: folder ?? local,
        cloud: dav,
      );
      if (!mounted) return;
      setState(() {
        if (saved.local != null) {
          (folder == null ? localFiles : folderFiles).insert(0, saved.local!);
          folderUnavailable = false;
        }
        if (saved.cloud != null) remoteFiles.insert(0, saved.cloud!);
      });
      if (destination == BackupDestination.both) {
        if (saved.cloud == null) throw const FormatException('本机备份成功，云端备份失败');
        if (saved.local == null) throw const FormatException('云端备份成功，本机备份失败');
      }
    }
    if (mounted) context.toast('备份成功');
  }

  Future<void> restore(Archive archive) async {
    if (!mounted) return;
    final m = context.read;
    final data = archive.library;
    final count = data.schedules.fold(0, (n, s) => n + s.courseCount);
    var note = archive.single
        ? context.fmt('将「%s」的 %s 门课程添加为新课表，保留当前数据。', [data.active.name, count])
        : !archive.hasAgenda
        ? context.fmt('将替换为 %s 张课表、%s 门课程，保留本机日程。恢复前会先备份当前数据到本机。', [
            data.schedules.length,
            count,
          ])
        : context.fmt('将用 %s 张课表、%s 门课程和 %s 项日程替换当前内容。恢复前会先备份当前数据到本机。', [
            data.schedules.length,
            count,
            data.agenda.length,
          ]);
    if (!archive.single) {
      final before = m.library.schedules.map((s) => s.name).toSet();
      final after = data.schedules.map((s) => s.name).toSet();
      final removed = before.difference(after);
      final changes = context.fmt('新增 %s 张，覆盖 %s 张，移除 %s 张。', [
        after.difference(before).length,
        after.intersection(before).length,
        removed.length,
      ]);
      note = '$note\n\n$changes';
      if (removed.isNotEmpty) {
        final names = removed.take(4).join('\n');
        note = '$note\n$names${removed.length > 4 ? '…' : ''}';
      }
    }
    if (!await confirm(
          context,
          '恢复备份',
          !archive.single && archive.hasAgenda && m.agendaSync.enabled
              ? '$note\n\n${context.tr('已开启日程同步，恢复后的日程与考试将替换本应用上次写入系统日历的日程与考试。')}'
              : note,
          ok: '恢复',
          destructive: !archive.single,
        ) ||
        !mounted) {
      return;
    }
    if (!archive.single) {
      if (local == null) throw const FormatException('无法创建恢复前备份');
      await local!.create(Archive(m.library), rollback: true);
    }
    if (!mounted) return;
    m.restore(archive);
    await m.saved;
    if (!mounted) return;
    context.toast(m.saveError ?? '恢复成功');
    if (mounted) setState(() => target = null);
    await refresh();
  }

  Future<void> chooseFile() async {
    final value = await context.read.device.pickText();
    if (value != null && mounted) await restore(Archive.decode(value));
  }

  Future<void> manage(String file, Backups store, BackupAction action) async {
    final device = context.read.device;
    if (action == BackupAction.restore) return restore(await store.read(file));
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
      await refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final harmony = Platform.operatingSystem == 'ohos';
    final current = m.library.schedules.contains(target) ? target! : m.schedule;
    final all = [
      for (final name in localFiles) (name, local!),
      for (final name in folderFiles) (name, folder!),
      for (final name in remoteFiles) (name, dav!),
    ]..sort((a, b) => Backups.newestFirst(a.$1, b.$1));
    final hint = switch (destination) {
      BackupDestination.local => '将写入本机存储',
      BackupDestination.cloud => '将上传到 WebDAV',
      BackupDestination.both => '将同时写入本机和 WebDAV',
      BackupDestination.other => '选择保存位置',
    };
    return PageShell(
      '备份与同步',
      embedded: widget.embedded,
      floatingBottom: true,
      bottom: NexioButton(
        context.tr(busy ? '处理中…' : '立即备份'),
        onPressed: busy ? null : () => perform(save),
      ),
      children: [
        BackupStatus(
          latest: all.firstOrNull?.$1,
          local: localFiles.length + folderFiles.length,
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
              subtitle: dav?.base.host ?? context.tr('配置服务器地址与应用密码'),
              onTap: () => perform(() async {
                if (await connect() && mounted && !destination.usesCloud) {
                  setDestination(BackupDestination.cloud);
                }
              }),
            ),
            if (dav != null)
              NexioTile(
                context.tr('断开连接'),
                onTap: () {
                  if (busy) return;
                  if (destination.usesCloud) {
                    setDestination(BackupDestination.local);
                  }
                  setState(() {
                    remoteFiles = [];
                    dav = null;
                  });
                },
              ),
            if (folderSupported)
              NexioTile(
                context.tr('备份文件夹'),
                subtitle: folderUnavailable
                    ? context.tr('请重新选择备份文件夹')
                    : folder?.label ??
                          (harmony
                              ? context.tr(
                                  '在上级目录右上角选择「多选」，再勾选子文件夹。可通过「另存为文件」新建文件夹。',
                                )
                              : context.tr('应用内备份随卸载清除，可选择系统文件夹长期保存')),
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
        const Note('备份文件是可读的 JSON 数据，请保存在可信的位置。壁纸文件和设备权限不会迁移。'),
      ],
    );
  }
}

class _ServerPage extends StatefulWidget {
  @override
  State<_ServerPage> createState() => _ServerState();
}

class _ServerState extends State<_ServerPage> with Operation {
  final address = TextEditingController(),
      user = TextEditingController(),
      password = TextEditingController(),
      folder = TextEditingController(text: 'NexioSchedule/backups');
  @override
  void dispose() {
    for (final c in [address, user, password, folder]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageShell(
    'WebDAV 云同步',
    bottom: NexioButton(
      busy ? context.tr('正在连接…') : context.tr('测试并连接'),
      onPressed: busy
          ? null
          : () => perform(() async {
              final dav = WebDavBackups(
                address.text,
                user.text.trim(),
                password.text,
                path: folder.text,
              );
              await dav.connect();
              if (context.mounted) Navigator.pop(context, dav);
            }),
    ),
    children: [
      NexioCard(
        children: [
          EntryField(
            '服务器地址',
            address,
            hint: 'https://…',
            keyboard: TextInputType.url,
            maxLength: 512,
          ),
          EntryField('用户名', user, hint: '请输入'),
          EntryField(
            '应用密码',
            password,
            obscure: true,
            hint: '请输入',
            maxLength: 512,
          ),
          EntryField('备份目录', folder, hint: '根目录'),
        ],
      ),
      const Note('仅支持 HTTPS。请使用服务提供商生成的应用密码。离开备份页后需要重新连接，应用不会保存密码。'),
    ],
  );
}
