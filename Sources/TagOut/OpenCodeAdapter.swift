import Foundation

// MARK: - OpenCode v2 adapter (CLI-backed, verified against opencode 2.4.3 / 2.6.5)

/// Raw session shape from `opencode session list --format json` / `opencode api session.list`.
private struct OpenCodeSession: Decodable {
  struct Location: Decodable { var directory: String? }
  struct Time: Decodable { var updated: Int64?; var idle: Int64? }
  var id: String
  var title: String?
  var location: Location?
  var outcome: String?
  var parentID: String?
  var time: Time?
}

struct OpenCodeAdapter: HarnessAdapter {
  let id = "opencode"
  let opencodeBinary: String

  init(opencodeBinary: String? = nil) throws {
    guard let bin = opencodeBinary ?? which("opencode") else {
      throw ShellError.launchFailed("opencode not on PATH")
    }
    self.opencodeBinary = bin
  }

  private func map(_ s: OpenCodeSession, fallbackDir: String) -> HarnessSession {
    HarnessSession(
      id: s.id,
      title: s.title ?? s.id,
      directory: s.location?.directory ?? fallbackDir,
      liveness: s.outcome == nil ? .active : .done,
      updated: s.time?.updated.map { Date(timeIntervalSince1970: Double($0) / 1000) },
      parentID: s.parentID,
      idle: s.time?.idle.map { Date(timeIntervalSince1970: Double($0) / 1000) }
    )
  }

  func sessions(in directory: String) async throws -> [HarnessSession] {
    // `session list` scopes to the current project: run with cwd = repo dir.
    let data = try runShell(
      opencodeBinary,
      args: ["session", "list", "--format", "json"],
      cwd: directory,
      timeout: 15
    )
    let raw = try JSONDecoder().decode([OpenCodeSession].self, from: data)
    return raw.map { map($0, fallbackDir: directory) }
  }

  /// All sessions on this Mac (repo suggestions + session-tree sync), including
  /// subagent children. Uses the global `api session.list` — NOT cwd-scoped.
  func allSessions() async throws -> [HarnessSession] {
    let data = try runShell(
      opencodeBinary,
      args: ["api", "session.list", "--param", "limit=1000"],
      timeout: 15
    )
    struct Env: Decodable { var data: [OpenCodeSession]? }
    let env = try JSONDecoder().decode(Env.self, from: data)
    return (env.data ?? []).map { map($0, fallbackDir: "") }.filter { !$0.directory.isEmpty }
  }

  func exportSession(id: String, in directory: String) async throws -> Data {
    // Export contends with a live turn and scales with transcript size
    // (pre-compaction sessions can exceed the default 15s). The global
    // 20s lid budget in SyncEngine still bounds the whole queue.
    try runShell(
      opencodeBinary,
      args: ["session", "export", id],
      cwd: directory,
      timeout: 45
    )
  }

  /// Import one exported session. Refuses an existing id ("Session already
  /// exists"), so callers delete first when replacing.
  func importSession(data: Data, in directory: String) async throws {
    let tmp = FileManager.default.temporaryDirectory
      .appendingPathComponent("tagout-import-\(UUID().uuidString).json")
    try data.write(to: tmp)
    defer { try? FileManager.default.removeItem(at: tmp) }
    _ = try runShell(
      opencodeBinary,
      args: ["session", "import", tmp.path],
      cwd: directory,
      timeout: 90
    )
  }

  /// Delete a session and its child sessions.
  func deleteSession(id: String, in directory: String) async throws {
    _ = try runShell(
      opencodeBinary,
      args: ["session", "delete", id],
      cwd: directory,
      timeout: 60
    )
  }
}
