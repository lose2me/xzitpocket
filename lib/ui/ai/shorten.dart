import '../../data/ai.dart';
import '../../data/ai_providers.dart';
import '../../data/network.dart';
import '../../data/nexio_ai.dart';
import '../../data/services.dart';
import '../../domain/reminders.dart';
import '../../platform/ai_envelope.dart';
import '../../platform/secrets.dart';
import '../kit.dart';
import '../operation.dart';

class ShortenLabels extends StatefulWidget {
  const ShortenLabels({super.key, this.network, this.free, this.store});
  final Network? network;
  final NexioAi? free;
  final SecretStore? store;
  @override
  State<ShortenLabels> createState() => _ShortenState();
}

class _ShortenState extends State<ShortenLabels> with Operation {
  final _scope = NetworkScope();

  @override
  void dispose() {
    _scope.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NexioTile(
    context.tr('一键精简'),
    subtitle: context.tr('选择课程名和地点，预览简称后应用'),
    enabled: !busy,
    onTap: shorten,
    trailing: busy
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : null,
  );

  void shorten() => perform(() async {
    final m = context.read;
    final s = m.schedule;
    final names = <String, int>{};
    for (final item in s.allCourses) {
      for (final label in [(item.name, 2), (item.room, 1)]) {
        final name = label.$1.trim();
        if (name.isNotEmpty &&
            name.length <= 200 &&
            !name.contains(RegExp(r'[\r\n=＝]'))) {
          names[name] = (names[name] ?? 0) | label.$2;
        }
      }
    }
    if (names.isEmpty) throw const FormatException('请先添加课程');
    final store = widget.store ?? (m.persistent ? m.secrets : null);
    final config = AiSettings.read(
      await store?.read(AiSettings.storageKey) ?? {},
    );
    if (!mounted) return;
    final direct = config.provider == AiProvider.free
        ? null
        : AiClient(
            config.url,
            config.model,
            config.key,
            network: widget.network ?? Network(scope: _scope),
          );
    final host = direct?.endpoint.host ?? api('ai/task').host;
    final selected = await context.push<Set<String>>(
      _LabelSelection(names.keys.toList(), host, free: direct == null),
    );
    if (!mounted || selected == null || selected.isEmpty || m.schedule != s) {
      return;
    }
    final Map<String, String> result;
    int? remaining;
    if (direct != null) {
      result = await direct.shorten(selected);
    } else {
      final api = widget.free ?? NexioAi(m.session, AiEnvelope(m.device));
      final response = await api.shorten({
        for (final key in selected) key: names[key]!,
      });
      result = response.aliases;
      remaining = response.remaining;
    }
    if (!mounted || m.schedule != s) return;
    if (result.isEmpty) {
      context.toast('无需精简');
      return;
    }
    final accepted = await context.push<Set<String>>(
      _LabelSelection(result.keys.toList(), host, result: result),
    );
    if (!mounted || accepted == null || accepted.isEmpty || m.schedule != s) {
      return;
    }
    final settings = m.reminderSettings;
    final aliases = ShortLabel.parseAbbreviations(settings.str('aiAliases'));
    int scope = settings.integer('scope');
    for (final name in accepted) {
      scope |= names[name]!;
      aliases[name] = result[name]!;
    }
    m.updateReminders({
      'scope': scope,
      'useAiAliases': true,
      'aiAliases': aliases.entries
          .map((item) => '${item.key}=${item.value}')
          .join('\n'),
    });
    context.toast(
      remaining == null
          ? context.fmt('已精简 %d 条', [accepted.length])
          : context.fmt('已精简 %d 条，今天还能用 %d 次', [accepted.length, remaining]),
    );
  });
}

class _LabelSelection extends StatefulWidget {
  const _LabelSelection(
    this.names,
    this.host, {
    this.result,
    this.free = false,
  });
  final List<String> names;
  final String host;
  final bool free;
  final Map<String, String>? result;
  @override
  State<_LabelSelection> createState() => _SelectionState();
}

class _SelectionState extends State<_LabelSelection> {
  late final picked = widget.names.take(150).toSet();

  void toggle(String name, bool value) {
    if (value && picked.length >= 150) {
      context.toast('一次最多选择 150 条');
      return;
    }
    setState(() {
      if (value) {
        picked.add(name);
      } else {
        picked.remove(name);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.result != null;
    return PageShell(
      preview ? '预览简称' : '选择发送内容',
      bottom: NexioButton(
        '${context.tr(preview ? '应用' : '发送')} (${picked.length})',
        onPressed: picked.isEmpty ? null : () => Navigator.pop(context, picked),
      ),
      contentSliver: SliverList.builder(
        itemCount: widget.names.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Note(
              preview
                  ? '仅应用勾选的简称，课表保留原文。可在课程提醒中编辑或删除简称。'
                  : context.fmt(
                      widget.free
                          ? '仅向 %s 发送勾选的名称和用于计算免费额度的设备标识。每次最多 150 条。'
                          : '仅将勾选的名称发送至 %s。每次最多 150 条，服务商可能计费。',
                      [widget.host],
                    ),
            );
          }
          final name = widget.names[index - 1];
          const radius = Radius.circular(22);
          return Material(
            color: context.card,
            borderRadius: BorderRadius.vertical(
              top: index == 1 ? radius : Radius.zero,
              bottom: index == widget.names.length ? radius : Radius.zero,
            ),
            child: ToggleTile(
              name,
              picked.contains(name),
              (value) => toggle(name, value),
              subtitle: widget.result?[name],
              literal: true,
            ),
          );
        },
      ),
    );
  }
}
