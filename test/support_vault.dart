import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/domain/values.dart';
import 'package:xzitpocket/platform/device.dart';

class VaultDevice extends Device {
  final data = <String, String>{};
  @override
  Future<T?> call<T>(String method, [Object? args]) async {
    if (method == 'readSecret') return data[args] as T?;
    expectSync(method, 'writeSecret');
    final item = object(args);
    if (item['value'] == null) {
      data.remove(item.str('name'));
    } else {
      data[item.str('name')] = item.str('value');
    }
    return null;
  }
}
