import Flutter
import PhotosUI
import UIKit
import UniformTypeIdentifiers
import UserNotifications

final class DeviceBridge: NSObject, UIDocumentPickerDelegate, PHPickerViewControllerDelegate {
  private let queue = DispatchQueue(label: "nexio.local")
  private lazy var calendar = SystemCalendar()
  private let weather = WeatherLocation()
  private lazy var store = Result { try LocalStore() }
  private var completion: FlutterResult?
  private var photo = false
  private var selectingFolder = false
  private lazy var toasts = ToastPresenter()
  private let backupFolder = BackupFolder()
  private var export: URL?
  private let channel: FlutterMethodChannel

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "live.xuda.xzitpocket/device", binaryMessenger: messenger)
    super.init()
    ScheduleServices.shared.attach(channel)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func perform(_ result: @escaping FlutterResult, _ work: @escaping () throws -> Any?) {
    queue.async {
      do {
        let value = try work()
        DispatchQueue.main.async { result(value) }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "IO", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  static func chineseRanks(_ words: [String]) -> [Int] {
    let chinese = Locale(identifier: "zh-Hans-CN")
    func compare(_ i: Int, _ j: Int) -> ComparisonResult {
      words[i].compare(words[j], options: .caseInsensitive, locale: chinese)
    }
    let indices = words.indices.sorted { compare($0, $1) == .orderedAscending }
    var ranks = Array(repeating: 0, count: words.count)
    for (i, j) in zip(indices, indices.dropFirst()) {
      ranks[j] = ranks[i] + (compare(i, j) == .orderedSame ? 0 : 1)
    }
    return ranks
  }

  static func shareSheet(text: String, png: Data, in root: UIViewController)
    -> UIActivityViewController?
  {
    guard let image = UIImage(data: png) else { return nil }
    return activitySheet([image, text], in: root)
  }

  static func activitySheet(_ items: [Any], in root: UIViewController) -> UIActivityViewController {
    let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
    if let popover = sheet.popoverPresentationController {
      popover.sourceView = root.view
      popover.sourceRect = CGRect(
        x: root.view.bounds.midX, y: root.view.bounds.maxY - 12, width: 1, height: 1)
    }
    return sheet
  }

  private var controller: UIViewController? {
    var root = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }.first(where: { $0.isKeyWindow })?.rootViewController
    while let next = root?.presentedViewController { root = next }
    return root
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "toast":
      if let args = call.arguments as? [String: Any], let message = args["message"] as? String,
        let controller
      {
        toasts.show(message, longDuration: args["longDuration"] as? Bool == true, in: controller)
      }
      result(nil)
    case "readSecret":
      guard let name = call.arguments as? String else { result(nil); return }
      perform(result) { try SecretStore.read("secret." + name) }
    case "writeSecret":
      guard let args = call.arguments as? [String: Any], let name = args["name"] as? String
      else { result(nil); return }
      perform(result) {
        try SecretStore.write("secret." + name, args["value"] as? String)
        return nil
      }
    case "sealAi", "openAi":
      perform(result) { try AiEnvelope.process(call) }
    case "profile":
      let device = UIDevice.current
      let profile: [String: Any] = [
        "platform": "ios", "os_version": device.systemVersion, "sdk_level": 0,
        "brand": "Apple", "manufacturer": "Apple", "device_model": device.model,
        "app_version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
        "build": Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0,
      ]
      perform(result) {
        profile.merging(["device_id": try SecretStore.identifier()]) { original, _ in original }
      }
    case "openLink":
      guard let text = call.arguments as? String, let url = URL(string: text),
        url.scheme == "https", let host = url.host, !host.isEmpty, url.user == nil
      else {
        result(false)
        return
      }
      UIApplication.shared.open(url, options: [:]) { result($0) }
    case "chineseRanks":
      let words = call.arguments as? [String] ?? []
      perform(result) { Self.chineseRanks(words) }
    case "files": perform(result) { try self.store.get().directory.path }
    case "load":
      perform(result) { try self.store.get().load(previous: call.arguments as? Bool == true) }
    case "save":
      guard let value = call.arguments as? String else {
        result(nil)
        return
      }
      perform(result) {
        try self.store.get().save(value)
        return nil
      }
    case "initialPage": result(ScheduleServices.shared.takePage())
    case "takeScheduleDocument":
      guard let url = ScheduleServices.shared.takeScheduleDocument() else {
        result(nil)
        return
      }
      perform(result) { try Self.readIncomingSchedule(url) }
    case "status": ScheduleServices.shared.status(result)
    case "refresh": ScheduleServices.shared.refresh(call.arguments as? String ?? "", result: result)
    case "testReminder":
      ScheduleServices.shared.test(call.arguments as? [String: String] ?? [:], result)
    case "permission":
      if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
      }
      result(nil)
    case "weatherLocation": weather.request(result)
    case "calendarPermission": calendar.request { result($0) }
    case "calendarSync":
      let raw = call.arguments as? String ?? ""
      perform(result) { try self.calendar.replace(raw) }
    case "notifications":
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) {
        granted, _ in
        DispatchQueue.main.async { result(granted) }
      }
    case "shareLog":
      guard let root = controller, let bytes = call.arguments as? FlutterStandardTypedData else {
        result(FlutterError(code: "SHARE", message: "分享失败", details: nil))
        return
      }
      do {
        let file = FileManager.default.temporaryDirectory
          .appendingPathComponent("diagnostic-\(UUID().uuidString).txt")
        try bytes.data.write(to: file, options: [.atomic, .completeFileProtection])
        let sheet = Self.activitySheet([file], in: root)
        sheet.completionWithItemsHandler = { _, _, _, _ in
          try? FileManager.default.removeItem(at: file)
        }
        root.present(sheet, animated: true)
        result(nil)
      } catch {
        result(FlutterError(code: "SHARE", message: "分享失败", details: nil))
      }
    case "share":
      guard let root = controller, let items = call.arguments as? [String: Any],
        let text = items["text"] as? String, let bytes = items["image"] as? FlutterStandardTypedData,
        let sheet = Self.shareSheet(text: text, png: bytes.data, in: root)
      else {
        result(FlutterError(code: "SHARE", message: "分享失败", details: nil))
        return
      }
      root.present(sheet, animated: true)
      result(nil)
    case "backupFolder":
      let args = call.arguments as? [String: Any] ?? [:]
      let action = args["action"] as? String ?? ""
      if action != "choose" {
        perform(result) {
          let value = try self.backupFolder.handle(
            action, id: args["id"] as? String,
            name: args["name"] as? String, bytes: (args["bytes"] as? FlutterStandardTypedData)?.data
          )
          if let bytes = value as? Data { return FlutterStandardTypedData(bytes: bytes) }
          return value
        }
        return
      }
      guard let root = controller, completion == nil else {
        result(FlutterError(code: "BUSY", message: nil, details: nil))
        return
      }
      let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
      selectingFolder = true
      completion = result
      picker.delegate = self
      root.present(picker, animated: true)
    case "readText", "pickImage", "exportFile":
      guard let root = controller, completion == nil else {
        result(nil)
        return
      }
      photo = call.method == "pickImage"
      if photo && call.arguments as? Bool != true {
        var config = PHPickerConfiguration()
        config.selectionLimit = 1
        config.filter = .images
        config.preferredAssetRepresentationMode = .compatible
        let picker = PHPickerViewController(configuration: config)
        completion = result
        picker.delegate = self
        root.present(picker, animated: true)
        return
      }
      let picker: UIDocumentPickerViewController
      if call.method == "exportFile" {
        guard let args = call.arguments as? [String: Any], let name = args["name"] as? String,
          let bytes = args["bytes"] as? FlutterStandardTypedData
        else {
          result(false)
          return
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
          UUID().uuidString)
        let url = folder.appendingPathComponent((name as NSString).lastPathComponent)
        do {
          try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
          try bytes.data.write(to: url, options: .atomic)
        } catch {
          try? FileManager.default.removeItem(at: folder)
          result(FlutterError(code: "WRITE", message: error.localizedDescription, details: nil))
          return
        }
        export = folder
        picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
      } else {
        picker = UIDocumentPickerViewController(
          forOpeningContentTypes: photo ? [.image] : [.data], asCopy: false)
      }
      completion = result
      picker.delegate = self
      root.present(picker, animated: true)
    default: result(FlutterMethodNotImplemented)
    }
  }

  static func readIncomingSchedule(_ url: URL) throws -> Any {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    // Files may hand us a security-scoped original or an OS-managed Inbox
    // copy. Never let an open-URL request select another private app file.
    let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath()
    let parent = url.resolvingSymlinksInPath().deletingLastPathComponent()
    let copied =
      parent.path == home.appendingPathComponent("Documents/Inbox").path
      || parent.path
        == FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
        .appendingPathComponent("\(Bundle.main.bundleIdentifier ?? "")-Inbox").path
    guard copied || (scoped && !parent.path.hasPrefix(home.path + "/") && parent.path != home.path),
      regularDocument(url)
    else { throw CocoaError(.fileReadNoPermission) }
    return try coordinateDocument(url) { at in
      guard regularDocument(at) else { throw CocoaError(.fileReadNoPermission) }
      return try readFile(at, image: false)
    }
  }

  private static func readFile(_ url: URL, image: Bool) throws -> Any {
    let limit = (image ? 24 : 8) * 1024 * 1024
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    let data = try file.read(upToCount: limit + 1) ?? Data()
    guard data.count <= limit else { throw CocoaError(.fileReadTooLarge) }
    if image { return FlutterStandardTypedData(bytes: data) }
    guard let text = String(data: data, encoding: .utf8) else {
      throw CocoaError(.fileReadInapplicableStringEncoding)
    }
    return text
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let reply = completion else { return }
    completion = nil
    guard let provider = results.first?.itemProvider else {
      reply(nil)
      return
    }
    // Read before returning from this callback. The provider owns the temporary file.
    provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, error in
      do {
        guard let url else { throw error ?? CocoaError(.fileReadUnknown) }
        let data = try Self.readFile(url, image: true)
        DispatchQueue.main.async { reply(data) }
      } catch {
        DispatchQueue.main.async {
          reply(FlutterError(code: "PHOTO", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  private func releaseExport() {
    if let folder = export {
      try? FileManager.default.removeItem(at: folder)
      export = nil
    }
  }
  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    releaseExport()
    selectingFolder = false
    completion?(nil)
    completion = nil
  }
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL])
  {
    guard let reply = completion else { return }
    completion = nil
    let isFolder = selectingFolder
    selectingFolder = false
    if export != nil {
      releaseExport()
      reply(true)
      return
    }
    guard let url = urls.first else {
      reply(nil)
      return
    }
    if isFolder {
      perform(reply) { try self.backupFolder.select(url) }
      return
    }
    let image = photo
    perform(reply) {
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      return try Self.readFile(url, image: image)
    }
  }
}
