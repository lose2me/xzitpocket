import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/services/credential_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await CredentialStorage.clearPassword();
  });

  tearDown(() async {
    await CredentialStorage.clearPassword();
  });

  test('a saved password is only readable for its bound student id', () async {
    await CredentialStorage.setSavedPassword(
      'password-a',
      studentId: '2024001',
    );

    expect(
      await CredentialStorage.getSavedPassword(studentId: '2024001'),
      'password-a',
    );
    expect(
      await CredentialStorage.getSavedPassword(studentId: '2024002'),
      isNull,
    );
  });

  test(
    'the just-authenticated password survives a secure-storage reset',
    () async {
      await CredentialStorage.setSavedPassword(
        'fresh-password',
        studentId: '2024001',
      );
      // Simulates keystore/backup loss while the process is still running.
      FlutterSecureStorage.setMockInitialValues({});

      expect(
        await CredentialStorage.getSavedPassword(studentId: '2024001'),
        'fresh-password',
      );
      await CredentialStorage.clearPassword();
      expect(
        await CredentialStorage.getSavedPassword(studentId: '2024001'),
        isNull,
      );
    },
  );

  test(
    'a legacy unbound password is still readable during migration',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'saved_password': 'legacy-password',
      });

      expect(
        await CredentialStorage.getSavedPassword(studentId: '2024001'),
        'legacy-password',
      );
    },
  );

  test('saving a bound credential removes the legacy unbound copy', () async {
    FlutterSecureStorage.setMockInitialValues({
      'saved_password': 'old-password',
    });
    await CredentialStorage.setSavedPassword(
      'new-password',
      studentId: '2024001',
    );

    const storage = FlutterSecureStorage();
    expect(await storage.read(key: 'saved_password'), isNull);
    expect(
      await CredentialStorage.getSavedPassword(studentId: '2024001'),
      'new-password',
    );
  });
}
