import '../domain/values.dart';
import 'services.dart';

enum FeedbackKind {
  bug('Bug 反馈'),
  feature('功能建议');

  const FeedbackKind(this.label);
  final String label;
}

class FeedbackItem {
  FeedbackItem(Json record)
    : id = record.str('id'),
      kind = record.str('type') == 'feature'
          ? FeedbackKind.feature
          : FeedbackKind.bug,
      title = record.str('title'),
      summary = record.str('summary'),
      content = record.str('content'),
      version = record.str('version'),
      status = record.str('status'),
      note = record.str('status_note'),
      created = record.str('created_at'),
      updated = record.str('updated_at'),
      timeline = objects(record['timeline']);

  final String id,
      title,
      summary,
      content,
      version,
      status,
      note,
      created,
      updated;
  final FeedbackKind kind;
  final List<Json> timeline;

  static int stage(String status) => switch (status) {
    'planned' => 1,
    'in_progress' => 2,
    'done' || 'pending_release' => 3,
    'released' => 4,
    'duplicate' || 'rejected' => -1,
    _ => 0,
  };
  static int compare(FeedbackItem a, FeedbackItem b) {
    final order = a.rank.compareTo(b.rank);
    return order == 0 ? b.updated.compareTo(a.updated) : order;
  }

  int get rank => switch (status) {
    'pending_release' => 0,
    'released' => 2,
    'duplicate' || 'rejected' => 3,
    _ => 1,
  };
  String label(String state) => switch (state) {
    'planned' => '已排期',
    'in_progress' => kind == FeedbackKind.bug ? '修复中' : '开发中',
    'done' || 'pending_release' => '待发版',
    'released' => '已发布',
    'pending' => '待处理',
    'duplicate' => '重复提交',
    'rejected' => '暂不采纳',
    _ => '已收到',
  };
}

typedef FeedbackPageData = ({List<FeedbackItem> items, bool more});

class FeedbackClient {
  FeedbackClient(this.session);
  final NexioSession session;
  static const maxTitle = 80, maxContent = 2000, maxEmail = 120, pageSize = 10;
  static final _mail = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static bool validEmail(String text) =>
      text.trim().isEmpty || _mail.hasMatch(text.trim());
  Future<String> submit({
    required FeedbackKind kind,
    required String title,
    required String content,
    required String email,
    required String locale,
  }) async {
    if (content.trim().length < 5) {
      throw const FormatException('再多写几个字吧（至少 5 个字）');
    }
    if (!validEmail(email)) throw const FormatException('邮箱格式看起来不对');
    if (title.length > maxTitle ||
        content.length > maxContent ||
        email.length > maxEmail) {
      throw const FormatException('内容超出长度限制');
    }
    final device = await session.profile();
    final result = await session.json(
      'feedback',
      body: {
        'type': kind.name,
        'title': title.trim(),
        'content': content.trim(),
        'email': email.trim(),
        'locale': locale,
        for (final key in [
          'device_id',
          'app_version',
          'platform',
          'os_version',
          'device_model',
        ])
          key: device[key],
      },
    );
    if (result['ok'] == false || result.containsKey('error')) {
      throw const FormatException('提交失败，请重试');
    }
    return result.str('id');
  }

  Future<FeedbackPageData> mine({String email = ''}) async {
    final profile = await session.profile();
    final result = await session.json(
      'feedback/mine',
      query: {
        'device_id': profile.str('device_id'),
        if (email.trim().isNotEmpty) 'email': email.trim(),
        'limit': '100',
      },
    );
    return (items: _records(result), more: false);
  }

  Future<void> delete(FeedbackItem item) async {
    if (item.id.isEmpty || item.status != 'pending') {
      throw const FormatException('删除失败');
    }
    final profile = await session.profile();
    final data = await session.json(
      'feedback/delete',
      body: {'device_id': profile['device_id'], 'id': item.id},
    );
    if (!data.flag('ok')) throw const FormatException('删除失败');
  }

  Future<FeedbackPageData> roadmap({int offset = 0, FeedbackKind? kind}) async {
    final result = await session.json(
      'feedback/roadmap',
      query: {
        'limit': '$pageSize',
        'offset': '$offset',
        if (kind != null) 'type': kind.name,
      },
    );
    final list = _records(result);
    return (items: list, more: list.isNotEmpty && result.flag('has_more'));
  }

  List<FeedbackItem> _records(Json data) {
    if (data['records'] is! List) throw const FormatException('返回数据无法解析');
    return objects(data['records']).map(FeedbackItem.new).toList();
  }
}
