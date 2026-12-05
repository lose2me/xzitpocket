import SwiftUI
import NexioShared
import UserNotifications
import CryptoKit
import Security

@main
struct iOSApp: App {

    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Mirrors Android's `NexioApplication.onCreate()`: injects AppInfo/AppStorage/AppFiles. Must run before any Compose UI appears, or the first use throws.
        IosAppEntryKt.bootstrapNexioIos()
        IosAppEntryKt.installIosControlReporting(
            publicKey: { ControlKeychain.signingKey().map { ControlKeychain.token($0.publicKey.derRepresentation) } },
            sign: { message in
                guard let key = ControlKeychain.signingKey(),
                      let signature = try? key.signature(for: Data(message.utf8)) else { return nil }
                return ControlKeychain.token(signature.derRepresentation)
            },
            sha256: { SHA256.hash(data: Data($0.utf8)).map { String(format: "%02x", $0) }.joined() },
            random: { ControlKeychain.randomToken() },
            load: { ControlKeychain.read("session").flatMap { String(data: $0, encoding: .utf8) } },
            save: { _ = ControlKeychain.save("session", Data($0.utf8)) }
        )

        // Course reminders; must follow bootstrap, which sets up AppStorage (pre-class switch and lead minutes are unreadable before it).
        NativeCourseNotifier.install()
        NativeCourseLiveActivity.install()
        NativeWidgetSnapshot.install()

        // Delegate is app-level because routing calls into `IosCourseLiveActivity`, a singleton in the main process.
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
        IosCourseNotifier.shared.reconcile()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                // Files shared in from outside are held in a `mutableStateOf` by `IosSharedFileReceiver`, so the main UI recomposes and raises import confirmation automatically.
                .onOpenURL { url in
                    if url.scheme == "xzitpocket", url.host == "schedule" {
                        NativeWidgetSnapshot.refresh()
                    } else {
                        IosSharedFileReceiver.shared.onOpenURL(url: url.absoluteString)
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        IosAppEntryKt.iosControlForeground()
                        IosCourseNotifier.shared.reconcile()
                    }
                }
        }
    }
}

private enum ControlKeychain {
    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "live.xuda.xzitpocket.control",
            kSecAttrAccount as String: account,
        ]
    }

    static func read(_ account: String) -> Data? {
        var attributes = query(account)
        attributes[kSecReturnData as String] = true
        attributes[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(attributes as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    static func save(_ account: String, _ data: Data) -> Bool {
        let attributes = query(account)
        let changes = [kSecValueData as String: data]
        let status = SecItemUpdate(attributes as CFDictionary, changes as CFDictionary)
        if status != errSecItemNotFound { return status == errSecSuccess }
        var insert = attributes
        insert[kSecValueData as String] = data
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(insert as CFDictionary, nil) == errSecSuccess
    }

    static func signingKey() -> P256.Signing.PrivateKey? {
        if let existing = read("signing-key"), let key = try? P256.Signing.PrivateKey(rawRepresentation: existing) {
            return key
        }
        let key = P256.Signing.PrivateKey()
        return save("signing-key", key.rawRepresentation) ? key : nil
    }

    static func token(_ bytes: Data) -> String {
        bytes.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    static func randomToken() -> String {
        var generator = SystemRandomNumberGenerator()
        return token(Data((0..<24).map { _ in UInt8.random(in: .min ... .max, using: &generator) }))
    }
}

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {

    static let shared = NotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        NativeCourseNotifier.handleNotificationResponse(response)
    }

    /// Foreground delivery still shows a banner; a silent reminder while the app is open reads as "it never fired".
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        NativeCourseNotifier.handlePresented(
            userInfo: notification.request.content.userInfo
        )
        return [.banner, .list, .sound]
    }
}
