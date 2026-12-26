import Foundation

/// Only a label and a generation ID cross into Dart. The bookmark and all
/// coordinated I/O stay on the native channel's serial worker queue.
final class BackupFolder {
  private let prefs: UserDefaults
  private let key = "nexio.backupFolder"
  private let manager = FileManager.default
  private let limit = 8 * 1024 * 1024
  private static let modern = #"^backup_[0-9]{8}_[0-9]{6}(?:_[0-9a-z-]{1,40})?\.json\z"#
  private static let legacy = #"^[^./\\\x00-\x1f][^/\\\x00-\x1f]{0,199}_[0-9]{8}_[0-9]{6}\.json\z"#

  init(prefs: UserDefaults = .standard) { self.prefs = prefs }

  private var saved: [String: Any] { prefs.dictionary(forKey: key) ?? [:] }
  var status: [String: String] {
    guard let id = saved["id"] as? String, let label = saved["label"] as? String else { return [:] }
    return ["id": id, "label": label]
  }

  private func remember(_ url: URL, id: String) throws {
    let name = url.lastPathComponent
    guard !name.isEmpty else { throw CocoaError(.fileReadInvalidFileName) }
    let bookmark = try url.bookmarkData(
      options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
    prefs.set(["id": id, "label": name, "bookmark": bookmark] as [String: Any], forKey: key)
  }

  func select(_ url: URL) throws -> [String: String] {
    let accessed = url.startAccessingSecurityScopedResource()
    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
    try checkFolder(url)
    try remember(url, id: UUID().uuidString)
    return status
  }

  private func checkFolder(_ url: URL) throws {
    let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    guard url.isFileURL, values.isDirectory == true, values.isSymbolicLink != true else {
      throw CocoaError(.fileReadNoPermission)
    }
  }

  private func recognized(_ name: String) -> Bool {
    name.range(of: Self.modern, options: .regularExpression) != nil
      || name.range(of: Self.legacy, options: .regularExpression) != nil
  }

  func handle(_ action: String, id: String?, name: String? = nil, bytes: Data? = nil) throws -> Any
  {
    if action == "status" { return status }
    guard let id, id == status["id"] else { throw CocoaError(.fileReadNoPermission) }
    if action == "forget" {
      prefs.removeObject(forKey: key)
      return true
    }
    guard let bookmark = saved["bookmark"] as? Data else { throw CocoaError(.fileReadNoPermission) }
    var stale = false
    let folder = try URL(
      resolvingBookmarkData: bookmark, options: .withoutUI, relativeTo: nil,
      bookmarkDataIsStale: &stale)
    let accessed = folder.startAccessingSecurityScopedResource()
    defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
    try checkFolder(folder)
    if stale { try remember(folder, id: id) }
    if action == "list" {
      return try coordinateDocument(folder) { at in
        try manager.contentsOfDirectory(
          at: at, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
          options: [.skipsHiddenFiles]
        )
        .filter { recognized($0.lastPathComponent) && regularDocument($0) }
        .map(\.lastPathComponent)
      }
    }
    guard let name, recognized(name) else { throw CocoaError(.fileReadInvalidFileName) }
    let file = folder.appendingPathComponent(name, isDirectory: false)
    if action == "write" {
      guard name.range(of: Self.modern, options: .regularExpression) != nil,
        let bytes, !bytes.isEmpty, bytes.count <= limit
      else { throw CocoaError(.fileWriteInvalidFileName) }
      return try coordinateDocument(file, writing: []) { at in
        try bytes.write(to: at, options: .withoutOverwriting)
        return true
      }
    }
    guard regularDocument(file) else { throw CocoaError(.fileReadNoPermission) }
    if action == "remove" {
      return try coordinateDocument(file, writing: .forDeleting) { at in
        guard regularDocument(at) else { throw CocoaError(.fileReadNoPermission) }
        try manager.removeItem(at: at)
        return true
      }
    }
    guard action == "read" else { throw CocoaError(.fileReadUnknown) }
    return try coordinateDocument(file) { at in
      guard regularDocument(at) else { throw CocoaError(.fileReadNoPermission) }
      let input = try FileHandle(forReadingFrom: at)
      defer { try? input.close() }
      let data = try input.read(upToCount: limit + 1) ?? Data()
      guard data.count <= limit else { throw CocoaError(.fileReadTooLarge) }
      return data
    }
  }
}

func regularDocument(_ url: URL) -> Bool {
  let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
  return values?.isRegularFile == true && values?.isSymbolicLink != true
}

func coordinateDocument<T>(
  _ url: URL, writing: NSFileCoordinator.WritingOptions? = nil, _ action: (URL) throws -> T
) throws -> T {
  let coordinator = NSFileCoordinator()
  var error: NSError?
  var result: Result<T, Error>?
  if let writing {
    coordinator.coordinate(writingItemAt: url, options: writing, error: &error) { at in
      result = Result { try action(at) }
    }
  } else {
    coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &error) { at in
      result = Result { try action(at) }
    }
  }
  if let error { throw error }
  guard let result else { throw CocoaError(.fileReadUnknown) }
  return try result.get()
}
