import '../domain/values.dart';
import 'caldav.dart';
import 'dav.dart';
import 'network.dart';

class CalDavSource {
  const CalDavSource(this.server, this.user, this.password, this.calendar);
  final String server, user, password;
  final CalDavCalendar calendar;

  CalDav connect(Network network) =>
      CalDav(server, user, password, client: network);

  Json secret(String key) => {
    'key': key,
    'address': server,
    'user': user,
    'password': password,
    'url': calendar.url.toString(),
    'name': calendar.name,
    'color': calendar.color,
  };
  factory CalDavSource.fromSecret(Json data) => CalDavSource(
    data.str('address'),
    data.str('user'),
    data.str('password'),
    CalDavCalendar(
      Uri.parse(data.str('url')),
      data.str('name'),
      data['color'] as int?,
    ),
  );
}

/// Only anonymous IDs, timings and counts go into the local settings. Never
/// store a network exception verbatim: it can contain a URL, path or account.
class CalDavHistory {
  CalDavHistory(this.data);
  final Json data;
  static const intervals = [6, 12, 24, 72, 168];
  int get hours => data.integer('hours');
  String get key => data.str('key');
  String get targetId => data.str('target');
  int get last => data.integer('last');
  int get attempt => data.integer('attempt');
  int? get next => last > 0 && hours > 0
      ? last + hours * Duration.millisecondsPerHour
      : null;
  String get failure => data.str('failure');
  List<int> get counts => [
    data.integer('added'),
    data.integer('updated'),
    data.integer('removed'),
  ];

  bool due(DateTime now) {
    if (!intervals.contains(hours) || key.isEmpty || targetId.isEmpty) {
      return false;
    }
    final time = now.millisecondsSinceEpoch;
    final elapsed = time - attempt;
    if (failure.isNotEmpty &&
        elapsed >= 0 &&
        elapsed < 10 * Duration.millisecondsPerMinute) {
      return false;
    }
    return last == 0 || time < last || time >= next!;
  }
}

String calDavProblem(Object error) => switch (error) {
  NetworkStatus(digestOnly: true, code: 401) =>
    '服务器要求 Digest 认证，暂不支持，请改用 Basic 认证或应用专用密码',
  NetworkStatus(code: 401) => '账号或密码错误，请检查账号与密码（部分服务需使用应用专用密码）',
  NetworkStatus(code: 403) => '服务器拒绝访问（403）',
  NetworkStatus(code: 404) => '地址不存在（404），请检查服务器地址',
  NetworkStatus(code: 405 || 501) => '服务器不支持读取日历事件',
  NetworkStatus() => '服务器暂时不可用，请稍后重试',
  FormatException(message: '文件过大') => '服务器返回的数据过大',
  FormatException(message: '没有符合条件的课程') => '所选日历在学期范围内没有可导入的日程',
  DavException(:final message) => message,
  FormatException(message: '日历课程超出学期范围') => '日历课程超出学期范围',
  FormatException() => '服务返回了无效的 DAV 数据',
  _ => '网络请求失败，请检查网络或服务器地址',
};
