import Foundation
import SQLite3

final class LocalStore {
  private let database: OpaquePointer
  let directory: URL
  enum Failure: Error { case database }

  convenience init() throws {
    let base = try FileManager.default.url(
      for: .applicationSupportDirectory,
      in: .userDomainMask, appropriateFor: nil, create: true)
    try self.init(directory: base)
  }

  init(directory: URL) throws {
    self.directory = directory
    var handle: OpaquePointer?
    let path = directory.appendingPathComponent("nexio.db").path
    guard sqlite3_open(path, &handle) == SQLITE_OK, let handle else {
      sqlite3_close(handle)
      throw Failure.database
    }
    database = handle
    try execute("CREATE TABLE IF NOT EXISTS snapshot (id INTEGER PRIMARY KEY, body TEXT NOT NULL)")
  }
  deinit { sqlite3_close(database) }

  private func execute(_ sql: String) throws {
    guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else { throw Failure.database }
  }

  func load(previous: Bool) throws -> String? {
    var statement: OpaquePointer?
    let sql = "SELECT body FROM snapshot ORDER BY id DESC LIMIT 1 OFFSET " + (previous ? "1" : "0")
    guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
      throw Failure.database
    }
    defer { sqlite3_finalize(statement) }
    switch sqlite3_step(statement) {
    case SQLITE_ROW: return String(cString: sqlite3_column_text(statement, 0))
    case SQLITE_DONE: return nil
    default: throw Failure.database
    }
  }
  func save(_ text: String) throws {
    try execute("BEGIN IMMEDIATE")
    do {
      var statement: OpaquePointer?
      guard
        sqlite3_prepare_v2(database, "INSERT INTO snapshot(body) VALUES(?)", -1, &statement, nil)
          == SQLITE_OK
      else { throw Failure.database }
      defer { sqlite3_finalize(statement) }
      let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
      guard sqlite3_bind_text(statement, 1, text, -1, transient) == SQLITE_OK,
        sqlite3_step(statement) == SQLITE_DONE
      else { throw Failure.database }
      try execute(
        "DELETE FROM snapshot WHERE id NOT IN (SELECT id FROM snapshot ORDER BY id DESC LIMIT 2)")
      try execute("COMMIT")
    } catch {
      try? execute("ROLLBACK")
      throw error
    }
  }
}
