import '../domain/values.dart';
import 'services.dart';

class Appreciation {
  Appreciation(Json record)
    : nickname = record.str('nickname').trim().replaceAll(_brackets, '').trim(),
      amount = record['amount']?.toString() ?? '',
      time = record.str('time'),
      remark = record.str('remark').trim();

  static final _brackets = RegExp(r'^\[+|\]+$');
  final String nickname, amount, time, remark;
}

class AppreciationClient {
  const AppreciationClient(this.session);
  final NexioSession session;

  Future<({List<Appreciation> items, bool more})> recent(int offset) async {
    final data = await session.json(
      'appreciations',
      query: {'limit': '10', 'offset': '$offset'},
      timeout: const Duration(seconds: 5),
    );
    return (
      items: objects(data['records']).map(Appreciation.new).toList(),
      more: data.flag('has_more'),
    );
  }

  Future<List<Appreciation>> top() async {
    final data = await session.json(
      'appreciations/top',
      query: const {'limit': '3'},
      timeout: const Duration(seconds: 5),
    );
    return objects(data['records']).take(3).map(Appreciation.new).toList();
  }
}
