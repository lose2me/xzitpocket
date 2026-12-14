import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/services/netauth_service.dart';

void main() {
  test('reads the direct JSON profile', () {
    final info = parseNetAuthInfo('  {"userName":"sample","useFlag":1}');
    expect(info?.account, 'sample');
    expect(info?.status, '正常');
  });

  test(
    'braces and escaped quotes inside field values do not end the profile',
    () {
      for (final text in ['{', '}', r'"});', r'\', r'\"{', '含有 } 和 " 引号']) {
        final profile = jsonEncode({
          'userName': 'sample',
          'memo': text,
          'serviceDefault': {'defaultName': '校园网'},
          'userGroup': {'ipMaxCount': 3},
        });
        final info = parseNetAuthInfo(
          '<script>(function(user){})($profile);</script>',
        );
        expect(info?.className, text);
        expect(info?.group, '校园网');
        expect(info?.maxDevices, 3);
      }
    },
  );

  test('skips other callbacks before the profile and accepts whitespace', () {
    final info = parseNetAuthInfo('''
      (function(){})('notice');
      (function(){})( {notJson:true} );
      (function(){})({"enabled":true});
      (function(user){} ) (
        {"userRealName":"测试"}
      );
    ''');
    expect(info?.name, '测试');
  });

  test(
    'does not treat incomplete data or an unrelated response as a profile',
    () {
      for (final body in [
        '',
        '<form>请登录</form>',
        '{"error":"未登录"}',
        '(function(){})({"userName":"partial", "data":{}',
        '(function(){})({"userName":"incomplete',
      ]) {
        expect(parseNetAuthInfo(body), isNull);
      }
    },
  );
}
