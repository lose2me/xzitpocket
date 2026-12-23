import 'dart:convert';
import '../../domain/schedule.dart';
import '../../domain/values.dart';
import '../model.dart';
import 'catalog.dart';
import 'query.dart';
import 'edit.dart';

typedef ApproveChange = Future<bool> Function(String summary);
typedef _Revision = ({Schedule record, String content});

class _Preview {
  _Preview(this.name, this.before, this.after, this.summary, this.created);
  final String id = newId();
  final String name, summary;
  final _Revision before;
  final Schedule after;
  final DateTime created;
}

class McpSession {
  McpSession(this.model, {this.privateDetails = false, this.approve});
  final AppModel model;
  final bool privateDetails;
  final ApproveChange? approve;
  _Preview? _pending;
  ({_Revision after, String before})? _undo;
  bool _closed = false, _committing = false;
  List<ScheduleTool> get available =>
      tools.where((t) => approve != null || !t.write).toList();

  void close() {
    _closed = true;
    _undo = null;
    _pending = null;
  }

  _Revision get _current =>
      (record: model.schedule, content: jsonEncode(model.schedule.toJson()));
  Schedule _decode(String data) => Schedule.fromJson(jsonDecode(data) as Json);

  Future<Json> invoke(String name, Json args) async {
    if (_closed) throw const FormatException('连接已关闭');
    final tool = available.where((t) => t.name == name).firstOrNull;
    if (tool == null) throw const FormatException('没有此工具或尚未授权');
    tool.validate(args);
    if (!tool.write) {
      return ScheduleQuery(
        model.schedule,
        model.clock(),
        privateDetails: privateDetails,
      ).call(name, args);
    }
    if (_committing) throw const FormatException('请先完成当前修改');
    if (args.flag('confirm')) return _commit(name, args.str('pending_id'));
    final before = _current;
    final Schedule draft;
    final String description;
    if (name == 'undo_last_change') {
      final undo = _undo;
      if (undo == null || undo.after != before) {
        throw const FormatException('没有可以撤回的修改');
      }
      draft = _decode(undo.before);
      description = '撤回上一次修改';
    } else {
      if (!privateDetails &&
          (args.containsKey('teacher') || args.containsKey('note'))) {
        throw const FormatException('教师和备注未授权');
      }
      draft = _decode(before.content);
      description = ScheduleEdit(draft, model.today, args).run(name);
    }
    draft.routine.validate();
    final summary = '「${draft.name}」$description';
    final item = _Preview(name, before, draft, summary, model.clock());
    _pending = item;
    return {
      'summary': summary,
      'pending_id': item.id,
      'applied': false,
      'expires_in': 300,
    };
  }

  bool _valid(_Preview preview) =>
      !_closed &&
      model.clock().difference(preview.created) < const Duration(minutes: 5) &&
      preview.before == _current;

  Future<Json> _commit(String name, String id) async {
    final p = _pending;
    if (p == null || p.id != id || p.name != name || !_valid(p)) {
      throw const FormatException('预览过期或课表已变化，请重新预览');
    }
    _pending = null;
    _committing = true;
    try {
      if (!await approve!(p.summary)) throw const FormatException('已取消修改');
      if (!_valid(p)) throw const FormatException('课表已变化，请重新预览');
      final index = model.library.selected;
      model.library.schedules[index] = p.after;
      final saved = _current;
      model.changed();
      await model.saved;
      if (model.saveError != null) {
        if (saved == _current) {
          model.library.schedules[index] = p.before.record;
          model.changed();
        }
        throw const FormatException('本机存储失败，请检查课表');
      }
      if (!_closed) {
        _undo = name == 'undo_last_change'
            ? null
            : (after: saved, before: p.before.content);
      }
      return {'applied': true, 'summary': p.summary};
    } finally {
      _committing = false;
    }
  }

  static const versions = ['2025-11-25', '2025-06-18', '2025-03-26'];
  Future<Json?> rpc(Json message) async {
    final id = message['id'];
    final method = message.str('method');
    Json error(int code, String detail) => {
      'jsonrpc': '2.0',
      'id': id is int || id is String ? id : null,
      'error': {'code': code, 'message': detail},
    };
    if (message.str('jsonrpc') != '2.0' ||
        id != null && id is! String && id is! int) {
      return error(-32600, 'Invalid request');
    }
    if (method.isEmpty &&
        id != null &&
        (message.containsKey('error') || message.containsKey('result'))) {
      return null;
    }
    if (method.isEmpty) return error(-32600, 'Invalid request');
    if (id == null) return null;
    if (message.containsKey('params') && message['params'] is! Json) {
      return error(-32602, 'Invalid params');
    }
    final params = object(message['params']);
    Json result;
    switch (method) {
      case 'initialize':
        final version = params.str('protocolVersion');
        result = {
          'protocolVersion': versions.contains(version)
              ? version
              : versions.first,
          'serverInfo': {'name': 'nexio-schedule', 'version': '3.0.0'},
          'capabilities': {
            'tools': {'listChanged': false},
          },
        };
      case 'ping':
        result = {};
      case 'tools/list':
        result = {
          'tools': [for (final t in available) t.describe()],
        };
      case 'tools/call':
        if (params['name'] is! String ||
            params.containsKey('arguments') && params['arguments'] is! Json) {
          return error(-32602, 'Invalid tool arguments');
        }
        try {
          final response = await invoke(
            params.str('name'),
            object(params['arguments']),
          );
          final text = jsonEncode(response);
          if (utf8.encode(text).length > 1024 * 1024) {
            throw const FormatException('结果过多，请缩小查询范围');
          }
          result = {
            'content': [
              {'type': 'text', 'text': text},
            ],
            'structuredContent': response,
            'isError': false,
          };
        } on FormatException catch (e) {
          result = {
            'isError': true,
            'content': [
              {
                'type': 'text',
                'text': e.source == null ? e.message : '请检查输入格式',
              },
            ],
          };
        }
      default:
        return error(-32601, 'Method not found');
    }
    return {'jsonrpc': '2.0', 'id': id, 'result': result};
  }
}
