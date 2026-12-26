import CryptoKit
import Flutter
import Security

enum SecretStore {
  private static func query(_ account: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Bundle.main.bundleIdentifier ?? "live.xuda.xzitpocket",
      kSecAttrAccount as String: account,
    ]
  }

  static func read(_ account: String) throws -> String? {
    var match = query(account)
    match[kSecReturnData as String] = true
    var item: CFTypeRef?
    let status = SecItemCopyMatching(match as CFDictionary, &item)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = item as? Data else {
      throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
    }
    return String(decoding: data, as: UTF8.self)
  }

  static func write(_ account: String, _ value: String?) throws {
    let match = query(account)
    var status: OSStatus
    if let value {
      let attributes: [String: Any] = [
        kSecValueData as String: Data(value.utf8),
        kSecAttrAccessible as String: account == "nexio.device"
          ? kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
          : kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
      ]
      status = SecItemUpdate(match as CFDictionary, attributes as CFDictionary)
      if status == errSecItemNotFound {
        let entry = match.merging(attributes) { _, new in new }
        status = SecItemAdd(entry as CFDictionary, nil)
      }
    } else {
      status = SecItemDelete(match as CFDictionary)
      if status == errSecItemNotFound { return }
    }
    if status != errSecSuccess {
      throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
    }
  }

  static func identifier() throws -> String {
    if let id = try read("nexio.device") { return id }
    let value = UUID().uuidString.lowercased()
    try write("nexio.device", value)
    return value
  }
}

enum AiEnvelope {
  static func process(_ call: FlutterMethodCall) throws -> Any {
    guard let fields = call.arguments as? [String: FlutterStandardTypedData],
      let key = fields["key"]?.data, let iv = fields["iv"]?.data, let data = fields["data"]?.data
    else { throw CryptoKitError.incorrectParameterSize }
    let secret = SymmetricKey(data: key)
    let nonce = try AES.GCM.Nonce(data: iv)
    if call.method == "sealAi" {
      let attributes = [
        kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
        kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
      ]
      guard let der = fields["publicKey"]?.data,
        let rsa = SecKeyCreateWithData(der as CFData, attributes as CFDictionary, nil),
        let wrapped = SecKeyCreateEncryptedData(rsa, .rsaEncryptionOAEPSHA256, key as CFData, nil)
      else { throw CryptoKitError.incorrectKeySize }
      let box = try AES.GCM.seal(data, using: secret, nonce: nonce)
      return [
        FlutterStandardTypedData(bytes: wrapped as Data),
        FlutterStandardTypedData(bytes: box.ciphertext + box.tag),
      ]
    }
    let box = try AES.GCM.SealedBox(
      nonce: nonce, ciphertext: data.dropLast(16), tag: data.suffix(16))
    return FlutterStandardTypedData(bytes: try AES.GCM.open(box, using: secret))
  }
}
