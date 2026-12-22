import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'talker.dart';

// Legacy unbound value written by earlier versions.
const _legacyPasswordKey = 'saved_password';
// Single JSON record keeps the student id and password in one atomic write.
const _savedCredentialsKey = 'saved_credentials_v1';

class CredentialStorage {
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(),
  );

  // The password that just passed a real login is authoritative for this
  // process. Secure storage can be unavailable (keystore reset, restored
  // backup, write failure); background refreshes must not silently fall back
  // to an older stored password while that happens.
  static String? _memoryStudentId;
  static String? _memoryPassword;

  /// Reads the password bound to [studentId]. A legacy entry without a bound
  /// student id is still accepted once; a mismatch returns null so one
  /// account can never authenticate another account's cached requests.
  static Future<String?> getSavedPassword({String? studentId}) async {
    final cached = _memoryPassword;
    if (cached != null && cached.isNotEmpty) {
      if (studentId == null ||
          _memoryStudentId == null ||
          _memoryStudentId == studentId) {
        return cached;
      }
    }
    try {
      final record = await _secureStorage.read(key: _savedCredentialsKey);
      if (record != null && record.isNotEmpty) {
        Object? decoded;
        try {
          decoded = jsonDecode(record);
        } on FormatException {
          // A malformed value cannot identify an account; try the legacy key.
          decoded = null;
        }
        if (decoded is Map) {
          final storedStudentId = decoded['studentId'];
          final storedPassword = decoded['password'];
          if (storedPassword is! String || storedPassword.isEmpty) return null;
          if (studentId != null &&
              storedStudentId is String &&
              storedStudentId.isNotEmpty &&
              storedStudentId != studentId) {
            return null;
          }
          _memoryPassword = storedPassword;
          _memoryStudentId = storedStudentId is String ? storedStudentId : null;
          return storedPassword;
        }
      }
      final legacy = await _secureStorage.read(key: _legacyPasswordKey);
      if (legacy == null || legacy.isEmpty) return null;
      _memoryPassword = legacy;
      _memoryStudentId = studentId;
      return legacy;
    } catch (error, stackTrace) {
      talker.warning('读取本地凭据失败', error.runtimeType, stackTrace);
      return null;
    }
  }

  static Future<void> setSavedPassword(String pwd, {String? studentId}) async {
    _memoryPassword = pwd;
    _memoryStudentId = studentId;
    try {
      if (studentId != null) {
        await _secureStorage.write(
          key: _savedCredentialsKey,
          value: jsonEncode({'studentId': studentId, 'password': pwd}),
        );
        // The bound record is authoritative; drop the unbound legacy value so
        // a later cold start cannot resurrect an older password.
        await _secureStorage.delete(key: _legacyPasswordKey);
      } else {
        await _secureStorage.write(key: _legacyPasswordKey, value: pwd);
      }
    } catch (error, stackTrace) {
      // Keep the in-memory credential; login itself already succeeded.
      talker.warning('保存本地凭据失败，本次会话使用内存凭据', error.runtimeType, stackTrace);
    }
  }

  static Future<void> clearPassword() async {
    _memoryPassword = null;
    _memoryStudentId = null;
    try {
      await _secureStorage.delete(key: _savedCredentialsKey);
      await _secureStorage.delete(key: _legacyPasswordKey);
    } catch (error, stackTrace) {
      talker.warning('清除本地凭据失败', error.runtimeType, stackTrace);
    }
  }
}
