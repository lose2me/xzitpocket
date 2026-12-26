import 'dart:math' show max;
import '../domain/values.dart';
import '../platform/ai_envelope.dart';
import 'ai.dart';
import 'services.dart';

class AiCapabilities {
  const AiCapabilities(this.enabled, this.model, this.quota);
  final bool enabled;
  final String model;
  final ({int used, int limit})? quota;

  factory AiCapabilities.parse(Json data) {
    if (data.str('error').isNotEmpty || !data.containsKey('enabled')) {
      throw const FormatException('暂时拿不到额度信息');
    }
    final shrink = object(object(data['quota'])['shrink']);
    final display = data.str('model_display').trim();
    final tasks = data['tasks'];
    return AiCapabilities(
      data['enabled'].toString() == 'true' &&
          (tasks is! List || tasks.contains(NexioAi.shrinkTask)),
      display.isEmpty ? data.str('model').trim() : display,
      shrink.isEmpty
          ? null
          : (
              used: max(0, shrink.integer('used')),
              limit: max(0, shrink.integer('limit')),
            ),
    );
  }
}

/// The first-party model only receives the task arguments the user reviewed.
/// Capabilities and connection tests use the same read-only operation.
class NexioAi {
  const NexioAi(this.session, this.envelope);
  final NexioSession session;
  final AiEnvelope envelope;
  static const shrinkTask = 'shrink_classrooms';

  Future<Json> _call(String path, [Json? task]) async {
    final id = (await session.profile()).str('device_id');
    final response = await envelope.exchange(
      {'device_id': id, ...?task},
      (body) => session.json(
        'ai/$path',
        body: body,
        limit: 384 * 1024,
        timeout: Duration(seconds: task == null ? 15 : 45),
      ),
    );
    if (!session.active) throw const FormatException('请先同意隐私政策');
    return response;
  }

  Future<AiCapabilities> capabilities() async =>
      AiCapabilities.parse(await _call('capabilities'));

  Future<({Map<String, String> aliases, int? remaining})> shorten(
    Map<String, int> labels,
  ) async {
    final names = labels.keys.toSet();
    validateLabels(names);
    List<String> inScope(int scope) => [
      for (final name in names)
        if (labels[name]! & scope != 0) name,
    ];
    final response = await _call('task', {
      'task': shrinkTask,
      'args': {'courses': inScope(2), 'classrooms': inScope(1)},
    });
    final lines = object(response['result'])['lines'];
    if (response['ok'].toString() != 'true' || lines is! List) {
      throw const FormatException('服务端未返回精简结果');
    }
    final remaining = response.integer('remaining', -1);
    return (
      aliases: lines.isEmpty
          ? <String, String>{}
          : checkedAliases(names, lines.whereType<String>().join('\n')),
      remaining: remaining < 0 ? null : remaining,
    );
  }
}
