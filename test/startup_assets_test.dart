import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/translations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'startup retries a failed asset read and caches the successful result',
    () async {
      final bytes = await rootBundle.load('assets/data/translations.json');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var reads = 0;
      messenger.setMockMessageHandler(
        'flutter/assets',
        (_) async => ++reads == 1 ? null : bytes,
      );
      addTearDown(
        () => messenger.setMockMessageHandler('flutter/assets', null),
      );

      await expectLater(Translations.load(), throwsFlutterError);
      await Translations.load();
      expect(Translations.language(4).tr('时间'), 'Time');
      await Translations.load();
      expect(reads, 2);
    },
  );
}
