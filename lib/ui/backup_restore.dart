import '../data/archive.dart';
import '../data/backups.dart';
import 'kit.dart';

/// Confirmation and installation use the same decoded snapshot, even if
/// the remote directory changes while the dialog is open.
Future<bool> restoreBackup(
  BuildContext context,
  Archive archive, {
  String? file,
}) async {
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
  if (file != null) note = '${backupLabel(file)}\n\n$note';
  if (!await confirm(
        context,
        '恢复备份',
        !archive.single && archive.hasAgenda && m.agendaSync.enabled
            ? '$note\n\n${context.tr('已开启日程同步，恢复后的日程与考试将替换本应用上次写入系统日历的日程与考试。')}'
            : note,
        ok: archive.single ? '恢复' : '覆盖恢复',
        destructive: !archive.single,
      ) ||
      !context.mounted) {
    return false;
  }
  if (!archive.single) {
    final home = m.files;
    if (home == null) throw const FormatException('无法创建恢复前备份');
    await LocalBackups(home).create(Archive(m.library), rollback: true);
  }
  if (!context.mounted) return false;
  m.restore(archive);
  await m.saved;
  if (!context.mounted) return false;
  context.toast(m.saveError ?? '恢复成功');
  return m.saveError == null;
}
